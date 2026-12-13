--!strict
-- Combat on the server (#4). A client sends Remotes.Fire ("I fired"); this service checks it in this order:
-- request limit, payload shape and values, shooter alive, shot id newer, live shot cap, origin near the server's
-- buffered position of the shooter, muzzle not through a wall, reload, fire rate. An accepted shot is broadcast
-- (Remotes.ShotFired) and simulated here from its clamped fire time (ProjectileSim): walls by world cast, players
-- where the shooter saw them (position history, rewound by half its ping plus the interpolation delay, capped).
-- A hit takes health off the target and fires HitLanded (and Knockout at 0 HP). The client never claims a hit.
-- Ammo is published on the Player as attributes `Ammo`, `MagSize` and `ReloadEndsAt` (server time, 0 when not
-- reloading) for the HUD. Per-player stats (hit rate, snap speed, rejects) are logged when the player leaves;
-- they are evidence for a person to review, never an automatic punishment.
-- Spec: tests/integration/CombatService.spec.luau (rules: tests/unit/server/Combat/)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local CombatConfig = require(script.Parent.CombatConfig)
local CombatStats = require(script.Parent.CombatStats)
local Magazine = require(script.Parent.Magazine)
local PositionHistory = require(script.Parent.PositionHistory)
local ProjectileSim = require(script.Parent.ProjectileSim)
local ShotRules = require(script.Parent.ShotRules)
local WeaponStats = require(script.Parent.WeaponStats)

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

type Combatant = { model: Model, history: PositionHistory.Ring }

type PlayerState = {
	player: Shooter,
	limit: ShotRules.Limit,
	gate: ShotRules.FireGate,
	lastShotId: number,
	magazine: Magazine.Magazine?,
	magazineWeapon: string?,
	stats: CombatStats.Stats,
	liveShots: number,
}

type LiveShot = { shot: ProjectileSim.Shot, damage: number }

local HISTORY_SIZE = math.ceil(CombatConfig.HistoryHz * CombatConfig.HistorySeconds) + 1

local CombatService = {}

-- Keyed by CombatantId (UserId for players). Cleared on leave (forget) and when a character goes (untrack).
local combatants: { [number]: Combatant } = {}
local states: { [number]: PlayerState } = {}
local liveShots: { LiveShot } = {}

local worldParams = RaycastParams.new()
worldParams.FilterType = Enum.RaycastFilterType.Exclude
worldParams.RespectCanCollide = true -- decoration that players walk through doesn't stop a chicken either
worldParams.IgnoreWater = true

-- Characters are checked by the rewound hitbox maths, never by the world cast.
local function refreshFilter()
	local exclude: { Instance } = {}
	for _, combatant in combatants do
		table.insert(exclude, combatant.model)
	end
	worldParams.FilterDescendantsInstances = exclude
end

local function castWorld(from: Vector3, displacement: Vector3): Vector3?
	local result = workspace:Raycast(from, displacement, worldParams)
	return if result then result.Position else nil
end

local function rootOf(model: Model): BasePart?
	local root = model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function livingHumanoid(model: Model): Humanoid?
	local humanoid = model:FindFirstChildOfClass("Humanoid")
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
			magazine = nil,
			magazineWeapon = nil,
			stats = CombatStats.new(),
			liveShots = 0,
		}
		states[player.UserId] = state
	end
	return state
end

local function publishAmmo(state: PlayerState, magSize: number)
	local mag = state.magazine
	if not mag then
		return
	end
	state.player:SetAttribute("Ammo", mag.ammo)
	state.player:SetAttribute("MagSize", magSize)
	state.player:SetAttribute("ReloadEndsAt", mag.reloadEndsAt or 0)
end

-- The magazine for the weapon the player holds now (a new full one if the weapon changed).
local function magazineFor(state: PlayerState, weaponId: string, magSize: number): Magazine.Magazine
	local current = state.magazine
	if current and state.magazineWeapon == weaponId then
		return current
	end
	local fresh = Magazine.new(magSize)
	state.magazine = fresh
	state.magazineWeapon = weaponId
	return fresh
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
	if not character or not root or not livingHumanoid(character) then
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

	-- Origin: near where the server had the shooter between the (clamped) fire time and now.
	local distance = (fire.origin - root.Position).Magnitude
	local combatant = combatants[id]
	if combatant then
		distance = math.min(distance, PositionHistory.minDistance(combatant.history, fire.origin, startedAt, t))
	end
	if not ShotRules.originOk(distance) then
		return reject("OriginFar")
	end
	local chest = root.Position + Vector3.new(0, CombatConfig.ChestHeight, 0)
	if castWorld(chest, fire.origin - chest) then
		return reject("OriginBlocked")
	end

	local mag = magazineFor(state, weaponId, stats.magSize)
	Magazine.refresh(mag, t, stats.magSize)
	if mag.reloadEndsAt then
		publishAmmo(state, stats.magSize)
		return reject("Reloading")
	end
	if not ShotRules.allowShot(state.gate, t, stats.fireInterval) then
		return reject("TooFast")
	end
	if not Magazine.tryUse(mag, t, stats.magSize, stats.reloadSeconds) then
		publishAmmo(state, stats.magSize)
		return reject("Reloading")
	end
	publishAmmo(state, stats.magSize)

	local shot = ProjectileSim.newShot({
		shotId = fire.shotId,
		attacker = id,
		weaponId = weaponId,
		origin = fire.origin,
		direction = fire.direction,
		speed = stats.projectileSpeed,
		gravity = stats.projectileGravity,
		radius = stats.projectileRadius,
		maxRange = stats.maxRange,
		startedAt = startedAt,
		rewind = ShotRules.rewindSeconds(ping),
	})
	table.insert(liveShots, { shot = shot, damage = stats.damage })
	state.liveShots += 1
	CombatStats.recordShot(state.stats, fire.direction, startedAt)

	local broadcast: Types.ShotFiredPayload = {
		shotId = fire.shotId,
		attacker = id,
		weaponId = weaponId,
		origin = fire.origin,
		direction = fire.direction,
		speed = stats.projectileSpeed,
		startedAt = startedAt,
	}
	Remotes.ShotFired:FireAllClients(broadcast)
	return true, nil
end

-- Applies a server-confirmed hit. Returns true if it knocked the target out.
local function applyHit(live: LiveShot, targetId: number, position: Vector3): boolean
	local shot = live.shot
	local combatant = combatants[targetId]
	local humanoid = combatant and livingHumanoid(combatant.model)
	if not humanoid then
		return false -- knocked out by an earlier shot this frame, or gone
	end
	local attackerState = states[shot.attacker]
	if attackerState then
		CombatStats.recordHit(attackerState.stats)
	end
	humanoid:TakeDamage(live.damage)

	local hit: Types.HitLandedPayload = {
		shotId = shot.shotId,
		attacker = shot.attacker,
		victim = targetId,
		weaponId = shot.weaponId,
		position = position,
	}
	Remotes.HitLanded:FireAllClients(hit)

	if humanoid.Health <= 0 then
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
		local mag = state.magazine
		local weaponId = state.magazineWeapon
		if mag and weaponId and mag.reloadEndsAt and t >= mag.reloadEndsAt then
			local stats = WeaponStats.get(state.player.UserId, weaponId)
			if stats then
				Magazine.refresh(mag, t, stats.magSize)
				publishAmmo(state, stats.magSize)
			end
		end
	end
end

-- Advances every live shot to `now` and applies what they hit. Returns what finished this step.
function CombatService.step(now: number?): { StepResult }
	local t = now or workspace:GetServerTimeNow()
	finishReloads(t)

	local targets: { ProjectileSim.Target } = {}
	for id, combatant in combatants do
		if livingHumanoid(combatant.model) then
			local history = combatant.history
			table.insert(targets, {
				id = id,
				positionAt = function(at: number): Vector3?
					return PositionHistory.at(history, at)
				end,
			})
		end
	end

	local finished: { StepResult } = {}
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

-- Starts keeping a position history for a combatant's character, so it can be hit and can shoot.
function CombatService.track(id: number, model: Model)
	combatants[id] = { model = model, history = PositionHistory.new(HISTORY_SIZE) }
	refreshFilter()
end

function CombatService.untrack(id: number)
	if combatants[id] then
		combatants[id] = nil
		refreshFilter()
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
			"[Combat] stats %d shots=%d hits=%d hitRate=%.2f maxSnap=%.0f deg/s meanSnap=%.0f deg/s rejects={%s}",
			id,
			summary.shots,
			summary.hits,
			summary.hitRate,
			summary.maxSnapDegPerSecond,
			summary.meanSnapDegPerSecond,
			table.concat(rejects, ",")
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
	local sinceSample = math.huge
	RunService.Heartbeat:Connect(function(dt: number)
		sinceSample += dt
		if sinceSample >= sampleEvery then
			sinceSample = 0
			CombatService.sample()
		end
		CombatService.step()
	end)
end

return CombatService
