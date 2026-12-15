--!strict
-- Combat on the server (#4). A client sends Remotes.Fire ("I fired"); this service checks it in this order:
-- request limit, payload shape and values, shooter alive (and not knocked out this life), shot id newer, live
-- shot cap, the client's muzzle near the server's buffered chest of the shooter, chest in open space, the
-- client's muzzle not through a wall, reload, fire rate. An accepted shot is fired from the SERVER's muzzle (its
-- own chest of the shooter plus the aim, pulled back from a wall), broadcast (Remotes.ShotFired) and simulated
-- here from its clamped fire time (ProjectileSim): walls by a sphere cast the projectile's size, players where the
-- shooter saw them (position history, rewound by half its ping plus the interpolation delay, with the fire time
-- backdate and the rewind capped together). A hit takes health off the target and fires HitLanded (and Knockout
-- once per life). The client never claims a hit.
-- Ammo is published on the Player as attributes `Ammo`, `MagSize` and `ReloadEndsAt` (server time, 0 when not
-- reloading) for the HUD. Each weapon has its own magazine; a respawn refills them. Per-player stats (hit rate,
-- snap speed, rejects, shot timing) are logged when the player leaves; they are evidence for a person to review,
-- never an automatic punishment.
-- Each accepted shot and the health each hit took are reported to #21's activity hooks (DataRuntime.shotAccepted,
-- damageDealt), so match rewards only pay players who took part. Card shields and heals (#12) change what a hit
-- deals; #12 then reports `dealt` from CardBuild.absorb instead.
-- First person (#60): nothing here depends on the camera. The muzzle height matches the first-person eye line
-- (CombatConfig.ChestHeight).
-- Spec: tests/integration/CombatService.spec.luau (rules: tests/unit/server/Combat/)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local DataRuntime = require(script.Parent.Parent.Data.DataRuntime)
local CombatConfig = require(script.Parent.CombatConfig)
local CombatStats = require(script.Parent.CombatStats)
local Magazine = require(script.Parent.Magazine)
local PositionHistory = require(script.Parent.PositionHistory)
local ProjectileSim = require(script.Parent.ProjectileSim)
local ShotRules = require(script.Parent.ShotRules)
local WeaponStats = require(script.Parent.WeaponStats)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

-- What the service reads from a Player. Real Players fit; specs pass stand-ins.
export type Shooter = {
	UserId: number,
	Character: Model?,
	GetNetworkPing: (self: any) -> number,
	SetAttribute: (self: any, name: string, value: any) -> (),
}

export type StepResult = {
	kind: "Target" | "Wall" | "Expired",
	shotId: number,
	attacker: number,
	targetId: number?,
	position: Vector3,
	knockout: boolean,
}

type Combatant = {
	model: Model,
	humanoid: Humanoid?,
	history: PositionHistory.Ring,
	-- Set by the hit that took the last HP (or the Humanoid dying), cleared only by a new character, so regen or
	-- a heal before the respawn can't bring a knocked-out player back into the fight.
	knockedOut: boolean,
	target: ProjectileSim.Target,
	died: RBXScriptConnection?,
}

type PlayerState = {
	player: Shooter,
	limit: ShotRules.Limit,
	gate: ShotRules.FireGate,
	lastShotId: number,
	magazines: Magazine.Store,
	stats: CombatStats.Stats,
	liveShots: number,
}

type LiveShot = { shot: ProjectileSim.Shot, damage: number }

local HISTORY_SIZE = math.ceil(CombatConfig.HistoryHz * CombatConfig.HistorySeconds) + 1
local CHEST_OFFSET = Vector3.new(0, CombatConfig.ChestHeight, 0)
-- The server's muzzle stops this far short of a wall it would touch, so the first sphere cast starts clear of it
-- (a sphere cast misses parts its start already overlaps).
local MUZZLE_WALL_GAP = 0.05
local NO_RESULTS: { StepResult } = table.freeze({})

local CombatService = {}

-- Keyed by CombatantId (UserId for players). Cleared on leave (forget) and when a character goes (untrack).
local combatants: { [number]: Combatant } = {}
local states: { [number]: PlayerState } = {}
local liveShots: { LiveShot } = {}
-- Every combatant's hitbox lookup, rebuilt only when one is tracked or untracked (never per step).
local targets: { ProjectileSim.Target } = {}

local worldParams = RaycastParams.new()
worldParams.FilterType = Enum.RaycastFilterType.Exclude
worldParams.RespectCanCollide = true -- decoration that players walk through doesn't stop a chicken either
worldParams.IgnoreWater = true

-- The same filter for the open-space point test (openAt).
local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Exclude
overlapParams.RespectCanCollide = true
overlapParams.MaxParts = 1

-- Characters are checked by the rewound hitbox maths, never by the world cast. Also rebuilds the target list.
local function refreshCombatants()
	local exclude: { Instance } = {}
	table.clear(targets)
	for _, combatant in combatants do
		table.insert(exclude, combatant.model)
		table.insert(targets, combatant.target)
	end
	worldParams.FilterDescendantsInstances = exclude
	overlapParams.FilterDescendantsInstances = exclude
end

-- Casts the world (no characters) from `from` along `displacement`, as a sphere of `radius` (a ray when 0).
-- Returns where the cast's centre is when it first touches something, or nil.
-- A sphere cast skips any part the sphere already touches where it starts (a shooter pressed against a wall is
-- closer to it than the projectile's radius), so a sphere cast also casts the ray down its middle and keeps the
-- nearer hit: a ray that starts outside a wall always meets its face.
local function castWorld(from: Vector3, displacement: Vector3, radius: number): Vector3?
	local length = displacement.Magnitude
	if length <= 0 then
		return nil
	end
	local ray = workspace:Raycast(from, displacement, worldParams)
	if radius <= 0 then
		return if ray then ray.Position else nil
	end
	local sphere = workspace:Spherecast(from, radius, displacement, worldParams)
	if sphere and (not ray or sphere.Distance < ray.Distance) then
		return from + displacement * (sphere.Distance / length)
	end
	return if ray then ray.Position else nil
end

-- A small ball used only as the shape of a point test. Never parented: GetPartsInPart takes a part anywhere.
local pointProbe = Instance.new("Part")
pointProbe.Name = "CombatPointProbe"
pointProbe.Shape = Enum.PartType.Ball
pointProbe.Size = Vector3.new(0.2, 0.2, 0.2)
pointProbe.Anchored = true
pointProbe.CanCollide = false
pointProbe.CanQuery = false
pointProbe.CanTouch = false

local VOXEL = 4 -- terrain's voxel size

-- True when `point` is in open space: inside no collidable part's real shape (blocks, cylinders, wedges, meshes,
-- unions, trusses, overlapping parts) and not in a solid terrain voxel (the 4-stud voxel holding it is at least
-- half full of a material other than air or water). Exact for parts; terrain is read at voxel size. Runs once per
-- shot that passed the cheaper checks, never per frame. It checks where the chest IS, not how it got there, so a
-- lag spike round cover or a server move through a wall can't lock an honest player out.
local function openAt(point: Vector3): boolean
	pointProbe.CFrame = CFrame.new(point)
	if #workspace:GetPartsInPart(pointProbe, overlapParams) > 0 then
		return false
	end
	local corner = Vector3.new(
		math.floor(point.X / VOXEL) * VOXEL,
		math.floor(point.Y / VOXEL) * VOXEL,
		math.floor(point.Z / VOXEL) * VOXEL
	)
	local materials, occupancies =
		workspace.Terrain:ReadVoxels(Region3.new(corner, corner + Vector3.one * VOXEL), VOXEL)
	local material = materials[1][1][1]
	return material == Enum.Material.Air or material == Enum.Material.Water or occupancies[1][1][1] < 0.5
end

-- The server's muzzle: MuzzleForward along the aim from the shooter's chest, pulled back to just short of a wall
-- the projectile would touch on the way.
local function muzzleFrom(chest: Vector3, direction: Vector3, radius: number): Vector3
	local reach = direction * CombatConfig.MuzzleForward
	local touch = castWorld(chest, reach, radius)
	if not touch then
		return chest + reach
	end
	return chest + direction * math.max((touch - chest).Magnitude - MUZZLE_WALL_GAP, 0)
end

local function rootOf(model: Model): BasePart?
	local root = model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- The combatant's Humanoid if it can still fight: alive, and not knocked out this life.
local function fighter(combatant: Combatant): Humanoid?
	if combatant.knockedOut then
		return nil
	end
	local humanoid = combatant.humanoid
	if not humanoid or humanoid.Parent ~= combatant.model then
		humanoid = combatant.model:FindFirstChildOfClass("Humanoid")
		combatant.humanoid = humanoid
	end
	return if humanoid and humanoid.Health > 0 then humanoid else nil
end

local function pingOf(player: Shooter): number
	local ok, ping = pcall(player.GetNetworkPing, player)
	return if ok and typeof(ping) == "number" then ping else 0
end

local function stateOf(player: Shooter): PlayerState
	local state = states[player.UserId]
	if not state then
		state = {
			player = player,
			limit = ShotRules.newLimit(),
			gate = ShotRules.newFireGate(),
			lastShotId = 0,
			magazines = {},
			stats = CombatStats.new(),
			liveShots = 0,
		}
		states[player.UserId] = state
	end
	return state
end

-- Card stats can make these fractional (#12); a magazine holds whole rounds and a fire rate is never 0.
local function magSizeOf(stats: WeaponConfig.Stats): number
	return math.max(math.floor(stats.MagSize), 1)
end

local function fireIntervalOf(stats: WeaponConfig.Stats): number
	return 1 / math.max(stats.FireRate, 1e-3)
end

local function publishAmmo(state: PlayerState, mag: Magazine.Magazine, magSize: number)
	state.player:SetAttribute("Ammo", mag.ammo)
	state.player:SetAttribute("MagSize", magSize)
	state.player:SetAttribute("ReloadEndsAt", mag.reloadEndsAt or 0)
end

-- A new character: every magazine is full again, and the HUD shows the held weapon's.
local function refillMagazines(state: PlayerState)
	table.clear(state.magazines)
	local id = state.player.UserId
	local weaponId = WeaponStats.equipped(id)
	local stats = WeaponStats.get(id, weaponId)
	if stats then
		local magSize = magSizeOf(stats)
		publishAmmo(state, Magazine.pick(state.magazines, weaponId, magSize), magSize)
	end
end

-- Handles one Fire request. Returns true when the shot was accepted, or false and the reason it was dropped.
-- `now` defaults to the server clock (specs pass their own).
function CombatService.request(player: Shooter, payload: unknown, now: number?): (boolean, ShotRules.Reject?)
	local t = now or workspace:GetServerTimeNow()
	local state = stateOf(player)
	local function reject(reason: ShotRules.Reject): (boolean, ShotRules.Reject?)
		CombatStats.recordReject(state.stats, reason)
		return false, reason
	end

	if not ShotRules.allowRequest(state.limit, t) then
		return reject("RateLimited")
	end
	local fire, bad = ShotRules.parseFire(payload)
	if not fire then
		return reject((bad or "BadPayload") :: ShotRules.Reject)
	end

	local id = player.UserId
	local character = player.Character
	local root = character and rootOf(character)
	local combatant = combatants[id]
	if not character or not root or not combatant or combatant.model ~= character or not fighter(combatant) then
		return reject("NotAlive")
	end
	if not ShotRules.checkShotId(state.lastShotId, fire.shotId) then
		return reject("ShotIdNotNewer")
	end
	state.lastShotId = fire.shotId
	if state.liveShots >= CombatConfig.MaxLiveShotsPerPlayer then
		return reject("TooManyLive")
	end

	local weaponId = WeaponStats.equipped(id)
	local stats = WeaponStats.get(id, weaponId)
	assert(stats, `CombatService: no stats for equipped weapon {weaponId}`)

	local ping = pingOf(player)
	local startedAt = ShotRules.clampFiredAt(fire.firedAt, t, ping)

	-- The client's muzzle is a sanity check only: near where the server had the shooter's chest between the
	-- (clamped) fire time and now, and not through a wall from the chest. The shot itself starts at the server's
	-- own muzzle, so a muzzle claimed over cover or round a corner gains nothing.
	local chest = root.Position + CHEST_OFFSET
	local distance = math.min(
		(fire.origin - chest).Magnitude,
		PositionHistory.minDistance(combatant.history, fire.origin - CHEST_OFFSET, startedAt, t)
	)
	if not ShotRules.originOk(distance) then
		return reject("OriginFar")
	end
	if not openAt(chest) or castWorld(chest, fire.origin - chest, 0) then
		return reject("OriginBlocked")
	end

	local magSize = magSizeOf(stats)
	local mag = Magazine.pick(state.magazines, weaponId, magSize)
	Magazine.refresh(mag, t, magSize)
	if mag.reloadEndsAt then
		publishAmmo(state, mag, magSize)
		return reject("Reloading")
	end
	if not ShotRules.allowShot(state.gate, t, fireIntervalOf(stats)) then
		return reject("TooFast")
	end
	if not Magazine.tryUse(mag, t, magSize, stats.ReloadTime) then
		publishAmmo(state, mag, magSize)
		return reject("Reloading")
	end
	publishAmmo(state, mag, magSize)

	local muzzle = muzzleFrom(chest, fire.direction, stats.projectileRadius)
	local rewind = ShotRules.targetRewind(ping, t, startedAt)
	local shot = ProjectileSim.newShot({
		shotId = fire.shotId,
		attacker = id,
		weaponId = weaponId,
		origin = muzzle,
		direction = fire.direction,
		speed = stats.ProjectileSpeed,
		gravity = stats.projectileGravity,
		radius = stats.projectileRadius,
		maxRange = stats.maxRange,
		startedAt = startedAt,
		rewind = rewind,
	})
	table.insert(liveShots, { shot = shot, damage = stats.Damage })
	state.liveShots += 1
	CombatStats.recordShot(state.stats, fire.direction, startedAt)
	DataRuntime.shotAccepted(player :: any)
	CombatStats.recordTiming(state.stats, t - fire.firedAt - ping / 2, startedAt > fire.firedAt, rewind)

	local broadcast: Types.ShotFiredPayload = {
		shotId = fire.shotId,
		attacker = id,
		weaponId = weaponId,
		origin = muzzle,
		direction = fire.direction,
		speed = stats.ProjectileSpeed,
		startedAt = startedAt,
	}
	Remotes.ShotFired:FireAllClients(broadcast)
	return true, nil
end

-- Applies a server-confirmed hit. Returns true if it knocked the target out.
local function applyHit(live: LiveShot, targetId: number, position: Vector3): boolean
	local shot = live.shot
	local combatant = combatants[targetId]
	local humanoid = combatant and fighter(combatant)
	if not combatant or not humanoid then
		return false -- knocked out by an earlier shot this frame, or gone
	end
	if combatant.model:FindFirstChildOfClass("ForceField") then
		return false -- spawn protection: the chicken stops on the bubble, nothing is taken and no hit is shown
	end
	local attackerState = states[shot.attacker]
	local before = humanoid.Health
	humanoid:TakeDamage(live.damage)
	if attackerState then
		CombatStats.recordHit(attackerState.stats)
		DataRuntime.damageDealt(attackerState.player :: any, before - math.max(humanoid.Health, 0)) -- health can go below 0
	end

	local hit: Types.HitLandedPayload = {
		shotId = shot.shotId,
		attacker = shot.attacker,
		victim = targetId,
		weaponId = shot.weaponId,
		position = position,
	}
	Remotes.HitLanded:FireAllClients(hit)

	if humanoid.Health <= 0 then
		combatant.knockedOut = true
		local knockout: Types.KnockoutPayload =
			{ victim = targetId, attacker = shot.attacker, weaponId = shot.weaponId }
		Remotes.Knockout:FireAllClients(knockout)
		return true
	end
	return false
end

-- Finishes reloads whose time is up and tells their HUDs.
local function finishReloads(t: number)
	for _, state in states do
		local id = state.player.UserId
		local held = WeaponStats.equipped(id)
		for weaponId, mag in state.magazines do
			local endsAt = mag.reloadEndsAt
			if endsAt and t >= endsAt then
				local stats = WeaponStats.get(id, weaponId)
				if stats then
					local magSize = magSizeOf(stats)
					Magazine.refresh(mag, t, magSize)
					if weaponId == held then
						publishAmmo(state, mag, magSize)
					end
				end
			end
		end
	end
end

-- Advances every live shot to `now` and applies what they hit. Returns what finished this step (a shared empty
-- table when nothing did, so a quiet step allocates nothing).
function CombatService.step(now: number?): { StepResult }
	local t = now or workspace:GetServerTimeNow()
	debug.profilebegin("Combat.step")
	finishReloads(t)

	local finished = NO_RESULTS
	for i = #liveShots, 1, -1 do
		local live = liveShots[i]
		local result = ProjectileSim.step(live.shot, t, castWorld, targets)
		if result then
			table.remove(liveShots, i)
			local attackerState = states[live.shot.attacker]
			if attackerState then
				attackerState.liveShots -= 1
			end
			local knockout = false
			if result.kind == "Target" and result.targetId then
				knockout = applyHit(live, result.targetId, result.position)
			end
			if finished == NO_RESULTS then
				finished = {}
			end
			table.insert(finished, {
				kind = result.kind,
				shotId = live.shot.shotId,
				attacker = live.shot.attacker,
				targetId = result.targetId,
				position = result.position,
				knockout = knockout,
			})
		end
	end
	debug.profileend()
	return finished
end

-- Records every tracked combatant's root position at `now` (server time).
function CombatService.sample(now: number?)
	local t = now or workspace:GetServerTimeNow()
	for _, combatant in combatants do
		local root = rootOf(combatant.model)
		if root then
			PositionHistory.push(combatant.history, t, root.Position)
		end
	end
end

local function dropCombatant(id: number)
	local old = combatants[id]
	if old then
		local died = old.died
		if died then
			died:Disconnect()
		end
		combatants[id] = nil
	end
end

-- Starts keeping a position history for a combatant's character, so it can be hit and can shoot. A new character
-- (a respawn) starts a new life and refills the player's magazines.
function CombatService.track(id: number, model: Model)
	dropCombatant(id)
	local history = PositionHistory.new(HISTORY_SIZE)
	local combatant: Combatant
	combatant = {
		model = model,
		humanoid = model:FindFirstChildOfClass("Humanoid"),
		history = history,
		knockedOut = false,
		target = {
			id = id,
			positionAt = function(at: number): Vector3?
				return if fighter(combatant) then PositionHistory.at(history, at) else nil
			end,
		},
		died = nil,
	}
	local humanoid = combatant.humanoid
	if humanoid then
		combatant.died = humanoid.Died:Connect(function()
			combatant.knockedOut = true
		end)
	end
	combatants[id] = combatant
	refreshCombatants()
	local state = states[id]
	if state then
		refillMagazines(state)
	end
end

function CombatService.untrack(id: number)
	if combatants[id] then
		dropCombatant(id)
		refreshCombatants()
	end
end

-- Live shots a player has in the air.
function CombatService.liveShotCount(id: number): number
	local state = states[id]
	return if state then state.liveShots else 0
end

function CombatService.statsFor(id: number): CombatStats.Summary?
	local state = states[id]
	return if state then CombatStats.summary(state.stats) else nil
end

local function logSummary(id: number, summary: CombatStats.Summary)
	local rejects = {}
	for reason, count in summary.rejects do
		table.insert(rejects, `{reason}={count}`)
	end
	table.sort(rejects)
	print(
		string.format(
			"[Combat] stats %d shots=%d hits=%d hitRate=%.2f maxSnap=%.0f deg/s meanSnap=%.0f deg/s rejects={%s} "
				.. "late(mean=%.3f p95=%.3f s clamped=%d) meanRewind=%.3f s",
			id,
			summary.shots,
			summary.hits,
			summary.hitRate,
			summary.maxSnapDegPerSecond,
			summary.meanSnapDegPerSecond,
			table.concat(rejects, ","),
			summary.timing.meanLateSeconds,
			summary.timing.p95LateSeconds,
			summary.timing.clamped,
			summary.timing.meanRewindSeconds
		)
	)
end

-- Drops everything kept for a player (and their shots still in the air), logging their stats first.
function CombatService.forget(player: Shooter)
	local id = player.UserId
	local state = states[id]
	if state and state.stats.shots + state.stats.hits > 0 then
		logSummary(id, CombatStats.summary(state.stats))
	end
	states[id] = nil
	CombatService.untrack(id)
	for i = #liveShots, 1, -1 do
		if liveShots[i].shot.attacker == id then
			table.remove(liveShots, i)
		end
	end
end

local function watchCharacters(player: Player)
	local function onCharacter(character: Model)
		CombatService.track(player.UserId, character)
	end
	player.CharacterAdded:Connect(onCharacter)
	player.CharacterRemoving:Connect(function(character: Model)
		local combatant = combatants[player.UserId]
		if combatant and combatant.model == character then
			CombatService.untrack(player.UserId)
		end
	end)
	if player.Character then
		onCharacter(player.Character)
	end
end

function CombatService.start()
	Remotes.Fire.OnServerEvent:Connect(function(player: Player, payload: unknown)
		if player.Parent == nil then
			return -- arrived after the player left (forget already ran); keep no state for them
		end
		CombatService.request(player :: any, payload)
	end)
	Players.PlayerAdded:Connect(watchCharacters)
	for _, player in Players:GetPlayers() do
		watchCharacters(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		CombatService.forget(player :: any)
	end)

	local sampleEvery = 1 / CombatConfig.HistoryHz
	local sinceSample = sampleEvery -- the first frame samples
	RunService.Heartbeat:Connect(function(dt: number)
		local due
		due, sinceSample = PositionHistory.sampleDue(sinceSample, dt, sampleEvery)
		if due then
			CombatService.sample()
		end
		CombatService.step()
	end)
end

return CombatService
