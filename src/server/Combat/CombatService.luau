--!strict
-- Combat on the server (#4). A client sends Remotes.Fire ("I fired"); this service checks it in this order:
-- request limit, payload shape and values, shooter alive (and not knocked out this life), shot id newer, the client's
-- muzzle near the server's buffered chest of the shooter, chest in open space, reload, fire rate. An accepted shot is
-- fired from the SERVER's muzzle (its own chest of the shooter plus the aim, pulled back from a wall) and lands in the
-- same call (#309, ProjectileSim.trace): walls by a sphere cast the projectile's size, players where the shooter saw
-- them (position history, rewound by half its ping plus the interpolation delay, with the fire time backdate and the
-- rewind capped together). Remotes.ShotFired tells every client where it ended. A hit takes health off the target and
-- fires HitLanded (and Knockout once per life). The client never claims a hit. A shot that hit cover its shooter had
-- already left on their own screen is counted for the log (CombatStats.coverShots) and changes nothing.
-- Ammo is published on the Player as attributes `Ammo`, `MagSize` and `ReloadEndsAt` (server time, 0 when not
-- reloading) for the HUD. Each weapon has its own magazine; a respawn refills them. Per-player stats (hit rate,
-- snap speed, rejects, shot timing) are logged when the player leaves; they are evidence for a person to review,
-- never an automatic punishment.
-- Each accepted shot and the health each hit took are reported to #21's activity hooks (DataRuntime.shotAccepted,
-- damageDealt), so match rewards only pay players who took part. A hit a card shield takes counts as a hit (hit
-- stat, HitLanded, Mewing Streak restart) but reports only the health it took to #21.
-- #12 adds: the Noodle Sniper and weapon picks (Remotes.PickWeapon; each weapon keeps its own magazine, a pick
-- holds the next shot for WeaponConfig.SwapSeconds), the last shot in a magazine doing `lastShotMultiplier` (marked
-- `boosted`), dodges (Remotes.Dodge: charges, gap and i-frames from shared/Weapons/DodgeRules; a hit inside the
-- window does nothing, and a weapon shot is judged when it reaches the server (#309), so a dodge accepted before that
-- always counts; Remotes.Dodged tells every client), card hooks on every hit (Damage and the other weapon
-- stats through WeaponStats, the attacker's Mewing Streak, the victim's shield, Vampire Fangs healing from the
-- damage dealt capped at the victim's shield plus health) and the knockout ragdoll (Ragdoll.luau).
-- #177: everyone starts with the starter pistol; a weapon card in the build (setBuild) grants slot 2 and equips it,
-- and PickWeapon only swaps between held weapons (no pre-match pick any more). `CardWeapon` names slot 2.
-- State for the HUD is Player attributes: `Weapon`, `CardWeapon`, `Ammo`, `MagSize`, `ReloadEndsAt`, `DodgeCharges`,
-- `DodgeRechargeAt` (server time, 0 when full) and `Shield`; `FireRate` and `ReloadTime` (the held
-- weapon's, with cards) are for the client's pacing. `FallSpeedCut` (#205, 0 without Gravity Is Optional) is for
-- client/Movement/GlideController.
-- #205, for the effects (#207): `Healing` (true while a healing card's ticks raise health) and `UnderdogBonus` (Underdog
-- Arc's bonus now, 0 without). Both are nil until the first spawn: read that as false and 0. BotBody puts both on a bot's model, because a bot has no Player.
-- For the draft (#16): `setBuild` takes a player's new cards at any time, and `onKnockout` tells listeners the victim,
-- attacker and weapon of each weapon knockout (kill counts for the last-place tie-break). The Leader's curses (LeaderCurses)
-- come in through WeaponStats.get; `spendReload` spends a Butter Fingers use when a reload starts, and `refreshHeld`
-- republishes a player's pacing after the curses change.
-- #106: Curses thrown from the hand (AimedCurses) work the same way, and `throwCheck` says whether one is in range and
-- in sight.
-- #105: healing cards (Hot Spring) give health in ticks (`healTick`): HealClock says how long a body has stood still or
-- held its fire, and `setHealPause` is where RoundService says who is outside the Storm circle.
-- #205: RoundService also says how many are left (`setPlayersLeft`, asked when a Main Character Energy shot lands) and,
-- at each round start and end, how many round wins each player is behind the Leader (`setWinsBehind`, Underdog Arc).
-- DodgeCount counts how often a dodge in a round meets a weapon shot (#205, before Perfect Dodge gets built).
-- DeviceHits counts a round's shots and hits per input device (#309). The client names its device; only the log uses it.
-- #84: `hazardHits` is the one way map hazards (the food launchers) do damage: a flat amount through the victim's
-- rules only (spawn protection, dodge i-frames, the card shield, the Mewing Streak restart), never the attacker's
-- (no Damage cards, headshots, last-shot boost, Mewing Streak bonus or Vampire Fangs). Server code only.
-- First person (#60): nothing here depends on the camera. The muzzle height matches the first-person eye line
-- (CombatConfig.ChestHeight).
-- Spec: tests/integration/CombatService.spec.luau (rules: tests/unit/server/Combat/)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local CardBuild = require(script.Parent.Parent.Cards.CardBuild)
local LeaderCurses = require(script.Parent.Parent.Cards.LeaderCurses)
local DataRuntime = require(script.Parent.Parent.Data.DataRuntime)
local MatchStats = require(script.Parent.Parent.Rounds.MatchStats)
local RoundReport = require(script.Parent.Parent.Rounds.RoundReport)
local AimedCurses = require(script.Parent.AimedCurses)
local CombatConfig = require(script.Parent.CombatConfig)
local CombatStats = require(script.Parent.CombatStats)
local DeviceHits = require(script.Parent.DeviceHits)
local DodgeCount = require(script.Parent.DodgeCount)
local HealClock = require(script.Parent.HealClock)
local Magazine = require(script.Parent.Magazine)
local PositionHistory = require(script.Parent.PositionHistory)
local ProjectileSim = require(script.Parent.ProjectileSim)
local Ragdoll = require(script.Parent.Ragdoll)
local ShotRules = require(script.Parent.ShotRules)
local Streaks = require(script.Parent.Streaks)
local WeaponStats = require(script.Parent.WeaponStats)
local CharacterMovement = require(script.Parent.Parent.Movement.CharacterMovement)
local MovementEvidence = require(script.Parent.Parent.Movement.MovementEvidence)
local BananaPeels = require(script.Parent.Parent.Movement.BananaPeels)
local DodgeRules = require(ReplicatedStorage.Shared.Weapons.DodgeRules)
local ProjectileMath = require(ReplicatedStorage.Shared.Weapons.ProjectileMath)
local UnseenBarrier = require(ReplicatedStorage.Shared.Weapons.UnseenBarrier)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

-- What the service reads from a Player. Real Players fit; specs pass stand-ins.
export type Shooter = {
	UserId: number,
	Character: Model?,
	GetNetworkPing: (self: any) -> number,
	SetAttribute: (self: any, name: string, value: any) -> (),
}

-- What an accepted shot met, for specs (`request` returns it).
export type ShotResult = {
	kind: "Target" | "Wall" | "Expired" | "Dodged", -- Dodged: met a target inside its i-frames, nothing happened
	shotId: number,
	attacker: number,
	targetId: number?,
	position: Vector3,
	knockout: boolean,
	boosted: boolean, -- the shot that emptied its magazine (the Noodle Sniper's 2x last noodle)
	-- #114: the shot reached the target's head zone before its torso (ProjectileSim). Set from the path alone, so
	-- it can be true on a result that did no damage (Dodged, a ForceField).
	headshot: boolean,
	weaponId: string,
}

-- #84: one victim of a map hazard, and who the hit counts for (nil: nobody, as when a player hits themselves).
export type HazardHit = { victim: number, attacker: number? }
-- Missed: no damage (not tracked, already knocked out, spawn protection). Dodged: inside a dodge's i-frames.
export type HazardOutcome = "Hit" | "Knockout" | "Dodged" | "Missed"

type Combatant = {
	model: Model,
	humanoid: Humanoid?,
	history: PositionHistory.Ring,
	-- Set by the hit that took the last HP (or the Humanoid dying), cleared only by a new character, so regen or
	-- a heal before the respawn can't bring a knocked-out player back into the fight.
	knockedOut: boolean,
	target: ProjectileSim.Target,
	died: RBXScriptConnection?,
	dodge: DodgeRules.State, -- charges and i-frames, full again on a new character
	shield: number, -- card shield HP left this life (Bubble Wrap Armor)
	lastHitAt: number, -- server time of the last hit taken (or the character's start), for Mewing Streak
	dodgedAt: number?, -- the last accepted dodge, until its movement is logged (CombatStats.recordDodge)
	jumpWatch: RBXScriptConnection?, -- counts jumps into the player's MovementEvidence (#66)
	spinEndsAt: number?, -- a banana peel spin (#66): walk speed and jump height 0 until here (server time); also
	-- the model's `SpinEndsAt` attribute for clients
	spinStart: Vector3?, -- where the root was when it slipped, for the drift evidence
	spinDodges: number, -- dodges accepted during the spin: each dash's reach comes off the drift evidence
	slipImmuneUntil: number, -- no new slip before this (BananaPeels.Config.SlipGraceSeconds after a spin or a freeze)
	frozenUntil: number?, -- the Kitchen fridge (#244): walk speed and jump height 0 until here (server time); also the
	-- model's `FrozenUntil` attribute for clients, gone once it thaws
	heal: HealClock.Clock, -- #105: when it last moved and shot, for healing cards
	healing: boolean, -- #205: the last heal tick raised its health; the `Healing` attribute
	headScale: number, -- #114: the head zone's scale at the last sample (1; Melon Head grows it)
}

type PlayerState = {
	player: Shooter,
	limit: ShotRules.Limit,
	dodgeLimit: ShotRules.Limit,
	pickLimit: ShotRules.Limit,
	reloadLimit: ShotRules.Limit,
	deviceLimit: ShotRules.Limit,
	gate: ShotRules.FireGate,
	lastShotId: number?, -- nil until the first accepted id (ShotRules.checkShotId)
	magazines: Magazine.Store,
	stats: CombatStats.Stats,
	streaks: Streaks.Line, -- #314; read it through `streaksOf`
	streaksMatch: number, -- the match they were counted in (DataRuntime.matchesStarted)
	movement: MovementEvidence.Evidence, -- jumps against the air jump allowance (#66), evidence only
}

-- An accepted shot with what its hit needs. `weapon` is its weapon with the shooter's cards.
type Fired = {
	shot: ProjectileSim.Shot,
	weapon: WeaponConfig.Stats,
	boosted: boolean,
	counted: boolean, -- #25: whether MatchStats counted it, so its hit counts too
}

local HISTORY_SIZE = math.ceil(CombatConfig.HistoryHz * CombatConfig.HistorySeconds) + 1
local CHEST_OFFSET = Vector3.new(0, CombatConfig.ChestHeight, 0)
-- The server's muzzle stops this far short of a wall it would touch, so the first sphere cast starts clear of it
-- (a sphere cast misses parts its start already overlaps).
local MUZZLE_WALL_GAP = 0.05

local CombatService = {}

-- Keyed by CombatantId (UserId for players). Cleared on leave (forget) and when a character goes (untrack).
local combatants: { [number]: Combatant } = {}
local states: { [number]: PlayerState } = {}
-- #205: round wins behind the Leader this round, from RoundService; no entry for 0. Kept apart from the body and the
-- player state, because it is set before the round's bodies spawn.
local winsBehind: { [number]: number? } = {}
-- #205: how many are left in the round. nil: nobody counts (the Practice Range), so "the last two" never happens.
local playersLeft: (() -> number)? = nil
-- Every combatant's hitbox lookup, rebuilt only when one is tracked or untracked (never per step).
local targets: { ProjectileSim.Target } = {}
-- Character model to CombatantId, rebuilt with the targets (the peel check maps parts back to combatants).
local idOfModel: { [Instance]: number } = {}

local worldParams = RaycastParams.new()
worldParams.FilterType = Enum.RaycastFilterType.Exclude
worldParams.RespectCanCollide = true -- decoration that players walk through doesn't stop a chicken either
worldParams.IgnoreWater = true

-- Banana peels (#66) look only for characters.
local peelParams = OverlapParams.new()
peelParams.FilterType = Enum.RaycastFilterType.Include

-- The same filter for the open-space point test (openAt).
local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Exclude
overlapParams.RespectCanCollide = true
overlapParams.MaxParts = 1

-- Characters are checked by the rewound hitbox maths, never by the world cast. Also rebuilds the target list.
local function refreshCombatants()
	local exclude: { Instance } = {}
	table.clear(targets)
	table.clear(idOfModel)
	for id, combatant in combatants do
		table.insert(exclude, combatant.model)
		table.insert(targets, combatant.target)
		idOfModel[combatant.model] = id
	end
	worldParams.FilterDescendantsInstances = exclude
	overlapParams.FilterDescendantsInstances = exclude
	peelParams.FilterDescendantsInstances = exclude
end

-- Casts the world (no characters) from `from` along `displacement`, as a sphere of `radius` (a ray when 0).
-- Returns where the cast's centre is when it first touches something, the normal of what it touched and the point it
-- touched there (nil for a map's unseen barrier), or nil.
-- A sphere cast skips any part the sphere already touches where it starts (a shooter pressed against a wall is
-- closer to it than the projectile's radius), so a sphere cast also casts the ray down its middle and keeps the
-- nearer hit: a ray that starts outside a wall always meets its face.
local function castWorld(from: Vector3, displacement: Vector3, radius: number): (Vector3?, Vector3?, Vector3?)
	local length = displacement.Magnitude
	if length <= 0 then
		return nil, nil, nil
	end
	local ray = workspace:Raycast(from, displacement, worldParams)
	local sphere = if radius > 0 then workspace:Spherecast(from, radius, displacement, worldParams) else nil
	if sphere and (not ray or sphere.Distance < ray.Distance) then
		local mark = if UnseenBarrier.is(sphere.Instance) then nil else sphere.Position
		return from + displacement * (sphere.Distance / length), sphere.Normal, mark
	end
	if ray then
		return ray.Position, ray.Normal, if UnseenBarrier.is(ray.Instance) then nil else ray.Position
	end
	return nil, nil, nil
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
-- unions, trusses, overlapping parts) and not in a terrain voxel holding any material other than air or water.
-- Exact for parts; terrain is read at voxel size, and any fill counts as solid (C4-1, #12): a cast puts a partly
-- filled voxel's surface at its centre or edge, not where its occupancy says, so "half full" let a chest inside a
-- quarter-full wall shoot through it. The cost is a possible false reject with a chest right beside a terrain wall
-- (Cafeteria Clash has no terrain). Runs once per shot that passed the cheaper checks, never per frame. It checks
-- where the chest IS, not how it got there, so a lag spike round cover or a server move through a wall can't lock
-- an honest player out.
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
	return material == Enum.Material.Air or material == Enum.Material.Water or occupancies[1][1][1] <= 0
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
			dodgeLimit = ShotRules.newLimit(),
			pickLimit = ShotRules.newLimit(),
			reloadLimit = ShotRules.newLimit(),
			deviceLimit = ShotRules.newLimit(),
			gate = ShotRules.newFireGate(),
			lastShotId = nil,
			magazines = {},
			stats = CombatStats.new(),
			streaks = Streaks.new(),
			streaksMatch = DataRuntime.matchesStarted(),
			movement = MovementEvidence.new(),
		}
		states[player.UserId] = state
	end
	return state
end

-- Their hits, headshots and knockouts in a row (#314). They last for the match, over its rounds and new bodies, so the
-- first one asked for in the next match starts at 0. A bot that takes over a leaver's slot has its own state.
local function streaksOf(state: PlayerState): Streaks.Line
	local match = DataRuntime.matchesStarted()
	if state.streaksMatch ~= match then
		state.streaks, state.streaksMatch = Streaks.new(), match
	end
	return state.streaks
end

-- `id` is out, whatever did it: no more this life, their body ragdolls and what they did in a row ends (#314), unless it
-- was last round's body, whose death the round loop ignores too (#136).
local function knockOut(id: number, combatant: Combatant)
	combatant.knockedOut = true
	Ragdoll.knockOut(combatant.model)
	local state = states[id]
	if state and MatchStats.bodyIn(id) then
		Streaks.knockedOut(streaksOf(state))
	end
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

-- Shows the held weapon and its magazine on the HUD (a magazine never used this life starts full).
local function publishHeld(state: PlayerState, t: number)
	local id = state.player.UserId
	local weaponId = WeaponStats.equipped(id)
	state.player:SetAttribute("Weapon", weaponId)
	-- #177: the slot 2 weapon from a weapon card ("" for none), so the client knows what key 2 holds.
	state.player:SetAttribute("CardWeapon", WeaponStats.cardWeapon(id) or "")
	local stats = WeaponStats.get(id, weaponId, t)
	if stats then
		-- With cards, for the client's pacing (the server still checks every shot).
		state.player:SetAttribute("FireRate", stats.FireRate)
		state.player:SetAttribute("ReloadTime", stats.ReloadTime)
		local magSize = magSizeOf(stats)
		local mag = Magazine.pick(state.magazines, weaponId, magSize)
		Magazine.refresh(mag, t, magSize)
		publishAmmo(state, mag, magSize)
	end
end

local function publishDodge(state: PlayerState, dodge: DodgeRules.State)
	state.player:SetAttribute("DodgeCharges", dodge.charges)
	state.player:SetAttribute("DodgeRechargeAt", dodge.rechargeAt)
end

-- The combatant behind a player if it can act: a living character the service tracks, not knocked out this life.
local function aliveCombatant(player: Shooter): (Combatant?, BasePart?)
	local character = player.Character
	local root = character and rootOf(character)
	local combatant = combatants[player.UserId]
	if not character or not root or not combatant or combatant.model ~= character or not fighter(combatant) then
		return nil, nil
	end
	return combatant, root
end

-- Republishes a player's held weapon (pacing attributes and ammo) after something outside combat changed its stats:
-- #16 calls it for the old and new Leader when the curses change, #106 for a player whose Curse changes. Does nothing for an id with no player state.
function CombatService.refreshHeld(id: number, now: number?)
	local state = states[id]
	if state then
		publishHeld(state, now or workspace:GetServerTimeNow())
	end
end

-- A new match starts (#177; the draft's match reset calls it): nobody keeps a card weapon from the last match, cards
-- or not, so everyone tracked falls back to the starter pistol unless a build gives them a weapon card again.
function CombatService.newMatch(now: number?)
	WeaponStats.clearKept()
	local t = now or workspace:GetServerTimeNow()
	for _, state in states do
		publishHeld(state, t)
	end
end

-- The Practice Range (#24, #177): every weapon held, on keys 1 to 3, no card needed. Mirrored on workspace's
-- `AllWeaponsHeld` so the client's keys and weapon bar follow. Off in matches; the range server turns it on.
-- Never call it in a match place: it hands every player every weapon with no card, for the whole server.
function CombatService.setAllHeld(on: boolean)
	WeaponStats.setAllHeld(on)
	workspace:SetAttribute("AllWeaponsHeld", on)
	for _, state in states do
		publishHeld(state, workspace:GetServerTimeNow())
	end
end

-- Sets a body's walk speed and jump height from its cards and the round (#66, #205), or 0 while it spins on a banana
-- peel or is frozen (#244): with both, until the later one ends.
local function applyMovement(id: number, humanoid: Humanoid)
	local combatant = combatants[id]
	local held = combatant ~= nil and (combatant.spinEndsAt ~= nil or combatant.frozenUntil ~= nil)
	CharacterMovement.apply(humanoid, WeaponStats.buildOf(id), held, winsBehind[id])
end

-- Ends `id`'s freeze (#244) at `t`. No slip for the grace after, so a peel can't take over from the ice.
local function thaw(id: number, combatant: Combatant, t: number)
	combatant.frozenUntil = nil
	combatant.slipImmuneUntil = math.max(combatant.slipImmuneUntil, t + BananaPeels.Config.SlipGraceSeconds)
	combatant.model:SetAttribute("FrozenUntil", nil)
	local humanoid = fighter(combatant)
	if humanoid then
		applyMovement(id, humanoid)
	end
end

local function publishUnderdog(id: number)
	local state = states[id]
	if state then
		local bonus = CardBuild.underdogBonus(WeaponStats.buildOf(id), winsBehind[id] or 0)
		state.player:SetAttribute("UnderdogBonus", bonus)
	end
end

local function setHealing(id: number, combatant: Combatant, healing: boolean)
	if combatant.healing == healing then
		return
	end
	combatant.healing = healing
	local state = states[id]
	if state then
		state.player:SetAttribute("Healing", healing)
	end
end

-- A player's cards changed (#16 calls this instead of WeaponStats.setBuild, at any time): the server uses the new
-- build at once, the client's pacing attributes follow, and a magazine above the new size is trimmed. Max health and
-- the round-start shield still wait for the next character. A running reload keeps its end time and refills to the
-- new size when it ends. `now` is server time (`workspace:GetServerTimeNow()`, the default; specs pass their own),
-- never `os.clock()`: it is compared with reload end times in server time.
-- #177: a new weapon card in the build (one the player didn't hold before) puts its weapon in slot 2 and equips it at
-- once with a full magazine, holding the next shot for the swap time. A build with no weapon card leaves the starter
-- only (WeaponStats.equipped falls back to it). This is the only way a card weapon is granted.
-- `atOnce` (#105, a card played from the hand; hatimthegoat-ui, 2026-12-22): max health and shield don't wait. A
-- living body gets what this build has over the last one, so a later card never gives an earlier card's again.
function CombatService.setBuild(id: number, build: CardBuild.Build, now: number?, atOnce: boolean?)
	local t = now or workspace:GetServerTimeNow()
	local before = WeaponStats.cardWeapon(id)
	local maxBefore = WeaponStats.maxHealth(id)
	local shieldBefore = CardBuild.roundStartShield(WeaponStats.buildOf(id))
	WeaponStats.setBuild(id, build)
	local granted = WeaponStats.cardWeapon(id)
	local fresh = granted ~= nil and granted ~= before
	if fresh then
		WeaponStats.choose(id, granted :: string)
	end
	local combatant = combatants[id]
	if combatant and combatant.humanoid then
		-- Movement cards apply at once (#66), except during a banana peel spin or a freeze, which end on their own.
		applyMovement(id, combatant.humanoid)
	end
	local state = states[id]
	local living = if atOnce and combatant then fighter(combatant) else nil
	if living then
		local maxHealth = WeaponStats.maxHealth(id)
		living.MaxHealth = maxHealth
		living.Health = math.min(living.Health + math.max(maxHealth - maxBefore, 0), maxHealth)
		combatant.shield += math.max(CardBuild.roundStartShield(build) - shieldBefore, 0)
		if state then
			state.player:SetAttribute("Shield", combatant.shield)
		end
	end
	if not state then
		return
	end
	state.player:SetAttribute("AirJumps", CharacterMovement.airJumps(build))
	state.player:SetAttribute("FallSpeedCut", CharacterMovement.fallSpeedCut(build))
	publishUnderdog(id)
	if fresh then
		state.magazines[granted :: string] = nil -- a full magazine for the weapon the card just gave
		state.gate.nextShotAt =
			math.max(state.gate.nextShotAt, t + WeaponConfig.SwapSeconds + CombatConfig.FireRateGraceSeconds)
	end
	for weaponId, mag in state.magazines do
		local stats = WeaponStats.get(id, weaponId, t)
		if stats then
			mag.ammo = math.min(mag.ammo, magSizeOf(stats))
		end
	end
	publishHeld(state, t)
end

-- True while a combatant has a living body in the fight: from its spawn to the hit that knocks it out (#105).
function CombatService.canFight(id: number): boolean
	local combatant = combatants[id]
	return combatant ~= nil and fighter(combatant) ~= nil
end

local AXIS_BOTTOM = Vector3.new(0, CombatConfig.HitboxAxisBottom, 0)
local AXIS_TOP = Vector3.new(0, CombatConfig.HitboxAxisTop, 0)

-- Why a Curse thrown by `from` can't reach `to` (#106), or nil when it can: within `range` studs, root to root, and a
-- thin ray from the thrower's camera height (where shots start too, not the skin's lower head) to the target's head or
-- to the middle of their body meets no wall and no other living fighter. The others are judged where the thrower saw
-- them, with the same rewind as shots, so a target who has just stepped behind a corner on the server can still be hit.
-- Someone combat has no position for is not in sight, and a thrower pushed into a wall sees nobody, as with shots.
function CombatService.throwCheck(from: number, to: number, range: number, now: number?): ("TooFar" | "NoSight")?
	local thrower, target = combatants[from], combatants[to]
	if not thrower or not target then
		return "NoSight"
	end
	local state = states[from]
	local ping = if state then pingOf(state.player) else 0
	local seenAt = (now or workspace:GetServerTimeNow()) - ShotRules.rewindSeconds(ping)
	local throwerRoot, targetRoot = rootOf(thrower.model), PositionHistory.at(target.history, seenAt)
	if not throwerRoot or not targetRoot then
		return "NoSight"
	end
	local inRange = (targetRoot - throwerRoot.Position).Magnitude <= range -- false for a position that is no number
	if not inRange then
		return "TooFar"
	end

	local eye = throwerRoot.Position + CHEST_OFFSET
	if not openAt(eye) then -- a ray that starts inside a part doesn't meet it
		return "NoSight"
	end
	local function clear(point: Vector3): boolean
		for _, other in targets do
			local root = if other.id ~= from and other.id ~= to then other.positionAt(seenAt) else nil
			if
				root
				and ProjectileMath.segmentCapsule(
					eye,
					point,
					root + AXIS_BOTTOM,
					root + AXIS_TOP,
					CombatConfig.TorsoRadius
				)
			then
				return false
			end
		end
		return castWorld(eye, point - eye, 0) == nil
	end
	-- a head under Melon Head grows up from the neck, so its middle is higher
	local grown = CombatConfig.HeadRadius * (PositionHistory.headScaleAt(target.history, seenAt) - 1)
	local head = targetRoot + Vector3.new(0, CombatService.headOffset(to) + grown, 0)
	return if clear(head) or clear(targetRoot) then nil else "NoSight"
end

-- Handles one PickWeapon request (#12): a swap between the weapons the player holds (#177: the starter on key 1, the
-- weapon card's weapon on key 2). A weapon the player holds no card for is refused (`NotHeld`), so no client can
-- claim a card weapon. The pick holds the player's next shot for WeaponConfig.SwapSeconds and shows that weapon's
-- own magazine: a swap never refills one, and a reload keeps running while the weapon is put away. Allowed alive or
-- not (a pick between lives applies to the next character). Picking the held weapon is a no-op. Returns true when
-- the pick stands, or false and the reason.
function CombatService.pickWeapon(player: Shooter, payload: unknown, now: number?): (boolean, ShotRules.Reject?)
	local t = now or workspace:GetServerTimeNow()
	local state = stateOf(player)
	local function reject(reason: ShotRules.Reject): (boolean, ShotRules.Reject?)
		CombatStats.recordReject(state.stats, reason)
		return false, reason
	end
	if not ShotRules.allowRequest(state.pickLimit, t, CombatConfig.MaxPicksPerSecond) then
		return reject("RateLimited")
	end
	local weaponId, bad = ShotRules.parsePickWeapon(payload)
	if not weaponId then
		return reject((bad or "BadPayload") :: ShotRules.Reject)
	end
	local id = player.UserId
	if WeaponStats.equipped(id) == weaponId then
		return true, nil
	end
	if not WeaponStats.choose(id, weaponId) then
		return reject("NotHeld")
	end
	-- Plus the fire-rate grace allowShot gives, so the hold really is SwapSeconds.
	state.gate.nextShotAt =
		math.max(state.gate.nextShotAt, t + WeaponConfig.SwapSeconds + CombatConfig.FireRateGraceSeconds)
	publishHeld(state, t)
	return true, nil
end

-- A reload of the held weapon just started, by itself or by the player (#351). It took the (cursed) ReloadTime read
-- before, so it spends a use of each Butter Fingers now (HANDOFF §7). The client's pacing follows the uses left.
local function spendReload(state: PlayerState, t: number)
	local id = state.player.UserId
	local leaderSpent = LeaderCurses.spend(id, "ReloadTime", t)
	local aimedSpent = AimedCurses.spend(id, "ReloadTime", t)
	if leaderSpent or aimedSpent then
		publishHeld(state, t)
	end
end

-- Handles one Reload request (#351): the held weapon starts reloading if the player is alive, shots are missing and no
-- reload runs. The shots left stay in the magazine until it ends, and none of them can be fired. Returns true when the
-- reload started, or false and the reason.
function CombatService.reload(player: Shooter, payload: unknown, now: number?): (boolean, ShotRules.Reject?)
	local t = now or workspace:GetServerTimeNow()
	local state = stateOf(player)
	local function reject(reason: ShotRules.Reject): (boolean, ShotRules.Reject?)
		CombatStats.recordReject(state.stats, reason)
		return false, reason
	end
	if not ShotRules.allowRequest(state.reloadLimit, t, CombatConfig.MaxReloadsPerSecond) then
		return reject("RateLimited")
	end
	if payload ~= nil then
		return reject("BadPayload")
	end
	if not aliveCombatant(player) then
		return reject("NotAlive")
	end
	local weaponId = WeaponStats.equipped(player.UserId)
	local stats = WeaponStats.get(player.UserId, weaponId, t)
	assert(stats, `CombatService: no stats for equipped weapon {weaponId}`)
	local magSize = magSizeOf(stats)
	local mag = Magazine.pick(state.magazines, weaponId, magSize)
	local refused = Magazine.reload(mag, t, magSize, stats.ReloadTime)
	publishAmmo(state, mag, magSize) -- also when refused: the last reload may have ended just now
	if refused then
		return reject(refused :: ShotRules.Reject)
	end
	spendReload(state, t)
	return true, nil
end

-- Handles one InputDevice request (#309): what the player's shots are counted under in the log (DeviceHits), nothing
-- else. Returns true when it stands, or false and the reason.
function CombatService.inputDevice(player: Shooter, payload: unknown, now: number?): (boolean, ShotRules.Reject?)
	local t = now or workspace:GetServerTimeNow()
	local state = stateOf(player)
	local function reject(reason: ShotRules.Reject): (boolean, ShotRules.Reject?)
		CombatStats.recordReject(state.stats, reason)
		return false, reason
	end
	if not ShotRules.allowRequest(state.deviceLimit, t, CombatConfig.MaxDevicesPerSecond) then
		return reject("RateLimited")
	end
	local device = ShotRules.parseInputDevice(payload)
	if not device then
		return reject("BadPayload")
	end
	DeviceHits.set(player.UserId, device :: Types.InputDevice)
	return true, nil
end

-- Banana Drop (#66): an accepted dodge leaves a peel on the floor under the dodger (where the server has them,
-- within DROP_REACH below; none over a pit).
local DROP_REACH = Vector3.new(0, -20, 0)
local function dropPeels(id: number, combatant: Combatant, t: number)
	for _, drop in CardBuild.dodgeDrops(WeaponStats.buildOf(id)) do
		local root = rootOf(combatant.model)
		local floor = if root and drop.drop == "BananaPeel" then castWorld(root.Position, DROP_REACH, 0) else nil
		if floor then
			BananaPeels.drop(id, floor, drop.spinSeconds, t)
		end
	end
end

-- Handles one Dodge request (#12): request limit, payload, alive, then a charge (DodgeRules: charges and the gap
-- between dodges). An accepted dodge opens the i-frame window at the server's receive time and fires Dodged to
-- every client (feel's animation). The client moved its own character already; the server never moves it.
function CombatService.dodge(player: Shooter, payload: unknown, now: number?): (boolean, ShotRules.Reject?)
	local t = now or workspace:GetServerTimeNow()
	local state = stateOf(player)
	local function reject(reason: ShotRules.Reject): (boolean, ShotRules.Reject?)
		CombatStats.recordReject(state.stats, reason)
		return false, reason
	end
	if not ShotRules.allowRequest(state.dodgeLimit, t, DodgeRules.Config.RequestsPerSecond) then
		return reject("RateLimited")
	end
	local parsed, bad = ShotRules.parseDodge(payload)
	if not parsed then
		return reject((bad or "BadPayload") :: ShotRules.Reject)
	end
	local combatant = aliveCombatant(player)
	if not combatant then
		return reject("NotAlive")
	end
	local ok, why = DodgeRules.tryUse(combatant.dodge, t, DodgeRules.Config.GapGraceSeconds)
	if not ok then
		return reject((why or "TooSoon") :: ShotRules.Reject)
	end
	publishDodge(state, combatant.dodge)
	combatant.dodgedAt = t
	if combatant.spinEndsAt then
		combatant.spinDodges += 1 -- dodging out of a spin is allowed (#66); its dash isn't drift evidence
	end
	if combatant.frozenUntil then
		thaw(player.UserId, combatant, t) -- a dodge breaks the ice (#244), not a spin
	end
	MatchStats.dodge(player.UserId)
	if playersLeft and playersLeft() > 0 then -- in a running round
		DodgeCount.dodge(player.UserId, t, pingOf(player))
	end
	dropPeels(player.UserId, combatant, t)
	local dodged: Types.DodgedPayload = { combatantId = player.UserId, direction = parsed.direction, startedAt = t }
	Remotes.Dodged:FireAllClients(dodged)
	return true, nil
end

type KnockoutListener = (victim: number, attacker: number?, weaponId: string?) -> ()
type KnockoutConnection = { callback: KnockoutListener, connected: boolean }
local knockoutListeners: { KnockoutConnection } = {}

-- Calls `callback(victim, attacker, weaponId)` (CombatantIds and the weapon id) once per life for each weapon
-- knockout, at the end of the `request` that fired its Knockout: after everything else that shot does, so a listener may
-- call back into combat (forget a player, setBuild), and before anything deferred (the round loop's Died handler). A knockout by the map (storm, kill floor: Humanoid.Died) is not reported. A map hazard's knockout (#84,
-- `hazardHits`) is, at the end of that call, with `attacker` nil when nobody is credited. Each call runs in its own thread, so a listener that
-- errors or yields can't stop combat or the other listeners. Returns a function that stops it, at once: a listener
-- disconnected while others are being called isn't called later in that same round.
function CombatService.onKnockout(callback: KnockoutListener): () -> ()
	local connection: KnockoutConnection = { callback = callback, connected = true }
	table.insert(knockoutListeners, connection)
	return function()
		if connection.connected then
			connection.connected = false
			local index = table.find(knockoutListeners, connection)
			if index then
				table.remove(knockoutListeners, index)
			end
		end
	end
end

-- Tells every onKnockout listener about one knockout.
local function reportKnockout(victim: number, attacker: number?, weaponId: string)
	MatchStats.knockedOut(victim, RoundReport.combatCause(weaponId), attacker)
	local by = if attacker and attacker ~= victim then states[attacker] else nil
	if by then
		DataRuntime.knockout(by.player :: any) -- #331
	end
	-- A copy, so a listener that disconnects while being called doesn't make the loop skip the next one.
	for _, connection in table.clone(knockoutListeners) do
		if connection.connected then
			task.spawn(connection.callback, victim, attacker, weaponId)
		end
	end
end

type HitListener = (victim: number, from: Vector3, lethal: boolean) -> ()

-- Where a weapon hit came from, for the flinch side (#158): the shooter's chest, MuzzleForward back from the muzzle
-- along the aim, so a point-blank shot whose muzzle starts inside or past the victim still reads as from the shooter.
local function hitFrom(shot: ProjectileSim.Shot): Vector3
	return shot.origin - shot.direction * CombatConfig.MuzzleForward
end
local hitListeners: { HitListener } = {}

-- Calls `callback(victim, from, lethal)` for each weapon hit that lands (`from` the shooter's chest behind the muzzle) and each map hazard
-- hit (#84, `from` the landing ring's centre), a shield taking it whole included, not storm or kill-floor damage.
-- `from` is HitLanded's `from` too. It runs before
-- HitLanded goes to the clients, so a bot's flinch (BotBody.hit) starts before their hit-stop. Each call runs in its own thread, so a listener that errors can't stop the hit. Returns a function
-- that stops it.
function CombatService.onHit(callback: HitListener): () -> ()
	table.insert(hitListeners, callback)
	return function()
		local index = table.find(hitListeners, callback)
		if index then
			table.remove(hitListeners, index)
		end
	end
end

-- Applies a hit by `attacker` at server time `at`, when the shot reached the server. Returns "Knockout" if it knocked
-- the target out, "Dodged" if the target's i-frames took it (nothing happens), nil otherwise. A headshot (#114)
-- does the weapon's headshot multiplier, capped with the last-shot boost (ShotRules.hitMultiplier). The order (#310): the
-- gun's damage at that distance, cards, last shot, headshot, Mewing Streak and the other bonuses, then the cap on the
-- whole hit (CombatConfig.MaxHitDamage, #205), then the shield.
local function applyHit(
	fired: Fired,
	attacker: Combatant,
	targetId: number,
	position: Vector3,
	at: number,
	headshot: boolean
): ("Knockout" | "Dodged")?
	local shot = fired.shot
	local combatant = combatants[targetId]
	local humanoid = combatant and fighter(combatant)
	if not combatant or not humanoid then
		return nil
	end
	if combatant.model:FindFirstChildOfClass("ForceField") then
		return nil -- spawn protection: the chicken stops on the bubble, nothing is taken and no hit is shown
	end
	if DodgeRules.invulnerableAt(combatant.dodge, at) then
		return "Dodged"
	end

	-- Card hooks: the attacker's Mewing Streak, Underdog Arc and Main Character Energy (#205) on the damage, then the
	-- victim's shield takes it first. Any hit, even one the shield takes whole, restarts the victim's streak.
	local attackerBuild = WeaponStats.buildOf(shot.attacker)
	local bonus = CardBuild.streakMultiplier(attackerBuild, at - attacker.lastHitAt)
		* (1 + CardBuild.underdogBonus(attackerBuild, winsBehind[shot.attacker] or 0))
	if playersLeft and attackerBuild.lastTwo > 0 then
		bonus *= CardBuild.lastTwoMultiplier(attackerBuild, playersLeft())
	end
	local shieldBefore = combatant.shield
	local distance = (position - shot.origin).Magnitude -- #310: the server's own, from its muzzle to the hit
	local damage = WeaponStats.damageAt(shot.attacker, shot.weaponId, distance, at)
		* ShotRules.hitMultiplier(fired.weapon, fired.boosted, headshot)
	local capped = math.min(damage * bonus, CombatConfig.MaxHitDamage) -- #205: no one-shot at full health
	local toHealth, shieldLeft, dealt = CardBuild.absorb(shieldBefore, capped)
	combatant.shield = shieldLeft
	combatant.lastHitAt = at
	local before = humanoid.Health
	humanoid:TakeDamage(toHealth)
	local taken = before - math.max(humanoid.Health, 0) -- health can go below 0

	-- Vampire Fangs heals from the damage dealt, shield part included, but never from overkill.
	local healer = fighter(attacker)
	if healer then
		local heal = CardBuild.healOnHit(attackerBuild, math.min(dealt, shieldBefore + math.max(before, 0)))
		if heal > 0 then
			healer.Health = math.min(healer.Health + heal, healer.MaxHealth)
		end
	end

	if fired.counted then
		MatchStats.hit(shot.attacker, targetId)
	end
	local attackerState = states[shot.attacker]
	if attackerState then
		CombatStats.recordHit(attackerState.stats)
		DataRuntime.damageDealt(attackerState.player :: any, taken)
	end
	local victimState = states[targetId]
	if victimState and shieldBefore > 0 then
		victimState.player:SetAttribute("Shield", shieldLeft)
	end
	-- #314: only shots of a running round count, on a body of this round, like the match's stats
	local counts = fired.counted and MatchStats.bodyIn(targetId)
	if counts then
		DeviceHits.hit(shot.attacker)
	end
	local streaks = if attackerState and counts then streaksOf(attackerState) else nil
	local hitsInARow, headshotsInARow = 0, 0
	if streaks then
		hitsInARow, headshotsInARow = Streaks.hit(streaks, at, headshot)
	end

	local hit: Types.HitLandedPayload = {
		shotId = shot.shotId,
		attacker = shot.attacker,
		victim = targetId,
		weaponId = shot.weaponId,
		position = position,
		boosted = if fired.boosted then true else nil,
		shieldLeft = if shieldBefore > 0 then shieldLeft else nil,
		headshot = if headshot then true else nil,
		damage = dealt,
		from = hitFrom(shot),
		hitStreak = Streaks.shown(hitsInARow),
		headshotStreak = Streaks.shown(headshotsInARow),
	}
	for _, listener in table.clone(hitListeners) do
		task.spawn(listener, targetId, hit.from :: Vector3, humanoid.Health <= 0)
	end
	Remotes.HitLanded:FireAllClients(hit)

	if humanoid.Health <= 0 then
		knockOut(targetId, combatant)
		local inARow = if streaks then Streaks.knockout(streaks) else 0
		if attackerState and inARow >= 2 then
			DataRuntime.streakKnockout(attackerState.player :: any) -- each of these pays (Rewards)
		end
		local knockout: Types.KnockoutPayload = {
			victim = targetId,
			attacker = shot.attacker,
			weaponId = shot.weaponId,
			streak = Streaks.shown(inARow),
		}
		Remotes.Knockout:FireAllClients(knockout)
		return "Knockout"
	end
	return nil
end

-- #309: whether `shot`, which met a wall, hit cover its shooter had already left on their own screen: compares how far
-- the server's muzzle and the muzzle they claimed can see toward the point they aimed at (ShotRules.leftCover). A shot
-- that only brushed the cover with its side isn't counted. Only for the log.
local function leftCover(shot: ProjectileSim.Shot, claimed: Vector3, aim: Vector3): boolean
	local function wallAt(from: Vector3): (Vector3?, Vector3)
		local way = aim - from
		if way.Magnitude <= 0 then
			return nil, from
		end
		way = way.Unit * math.min(way.Magnitude, shot.maxRange)
		return castWorld(from, way, 0), from + way
	end
	local stop = wallAt(shot.origin)
	if not stop then
		return false
	end
	local claimedStop, claimedEnd = wallAt(claimed)
	return ShotRules.leftCover(shot.origin, stop, claimed, claimedStop or claimedEnd, aim)
end

-- Handles one Fire request: checks it, and lands an accepted shot at once (#309). Returns true, nil and what the shot met,
-- or false and the reason it was dropped. `now`, the moment the shot reached the server, defaults to the server clock
-- (specs pass their own). Dodges, streaks and heals are judged at that moment, never at the backdated fire time.
function CombatService.request(
	player: Shooter,
	payload: unknown,
	now: number?
): (boolean, ShotRules.Reject?, ShotResult?)
	local t = now or workspace:GetServerTimeNow()
	local state = stateOf(player)
	local function reject(reason: ShotRules.Reject): (boolean, ShotRules.Reject?, ShotResult?)
		CombatStats.recordReject(state.stats, reason)
		return false, reason, nil
	end

	if not ShotRules.allowRequest(state.limit, t) then
		return reject("RateLimited")
	end
	local fire, bad = ShotRules.parseFire(payload)
	if not fire then
		return reject((bad or "BadPayload") :: ShotRules.Reject)
	end

	local id = player.UserId
	local combatant, root = aliveCombatant(player)
	if not combatant or not root then
		return reject("NotAlive")
	end
	if not ShotRules.checkShotId(state.lastShotId, fire.shotId) then
		return reject("ShotIdNotNewer")
	end
	state.lastShotId = fire.shotId

	local weaponId = WeaponStats.equipped(id)
	local stats = WeaponStats.get(id, weaponId, t)
	assert(stats, `CombatService: no stats for equipped weapon {weaponId}`)

	local ping = pingOf(player)
	local startedAt = ShotRules.clampFiredAt(fire.firedAt, t, ping)

	-- The client's muzzle is a sanity check only: near where the server had the shooter's chest between the
	-- (clamped) fire time and now. The shot itself starts at the server's own muzzle, so a muzzle claimed over
	-- cover, round a corner or past a wall gains nothing. No ray to the claimed muzzle (#214): a player who just
	-- left cover is still behind it on the server, so the ray refused honest shots.
	local chest = root.Position + CHEST_OFFSET
	local distance = math.min(
		(fire.origin - chest).Magnitude,
		PositionHistory.minDistance(combatant.history, fire.origin - CHEST_OFFSET, startedAt, t)
	)
	if not ShotRules.originOk(distance) then
		return reject("OriginFar")
	end
	if not openAt(chest) then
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
	-- Once per reload: a running reload returned "Reloading" above, so a reload end set after tryUse means this call
	-- started it. Keep `wasReloading` if that early return ever moves, or every shot mid-reload would spend a use.
	local wasReloading = mag.reloadEndsAt ~= nil
	local used = Magazine.tryUse(mag, t, magSize, stats.ReloadTime)
	if not wasReloading and mag.reloadEndsAt then
		spendReload(state, t)
	end
	if not used then
		publishAmmo(state, mag, magSize)
		return reject("Reloading")
	end
	publishAmmo(state, mag, magSize)
	-- The round that emptied the magazine: the Noodle Sniper's last noodle does lastShotMultiplier (2x).
	local boosted = mag.ammo == 0 and stats.lastShotMultiplier > 1

	-- Aim again from the server's chest (#221). When that chest is still behind cover the shooter has already left on
	-- their own screen, the shot is accepted and ends on the cover.
	local direction = ShotRules.aimDirection(chest, fire.direction, fire.aim)
	local muzzle = muzzleFrom(chest, direction, stats.projectileRadius)
	local rewind = ShotRules.targetRewind(ping, t, startedAt)
	local shot: ProjectileSim.Shot = {
		shotId = fire.shotId,
		attacker = id,
		weaponId = weaponId,
		origin = muzzle,
		direction = direction,
		radius = stats.projectileRadius,
		maxRange = stats.maxRange,
		startedAt = startedAt,
		rewind = rewind,
	}
	local met = ProjectileSim.trace(shot, castWorld, targets, CardBuild.wallBounces(WeaponStats.buildOf(id)))

	local counted = MatchStats.shot(id)
	if counted then
		DeviceHits.shot(id)
	end
	HealClock.shot(combatant.heal, t)
	CombatStats.recordShot(state.stats, direction, startedAt)
	DodgeCount.shot(shot, castWorld, targets)
	DataRuntime.shotAccepted(player :: any)
	CombatStats.recordTiming(state.stats, t - fire.firedAt - ping / 2, startedAt > fire.firedAt, rewind)
	if (met.kind == "Wall" or met.bounces) and fire.aim and leftCover(shot, fire.origin, fire.aim) then
		CombatStats.recordLeavingCover(state.stats)
	end

	local broadcast: Types.ShotFiredPayload = {
		shotId = fire.shotId,
		attacker = id,
		weaponId = weaponId,
		origin = muzzle,
		direction = direction,
		endPosition = met.position,
		hit = if met.kind == "Target" then "Player" elseif met.mark then "Wall" else "None",
		normal = if met.mark then met.normal else nil,
		startedAt = startedAt,
		boosted = if boosted then true else nil,
		bounces = met.bounces,
	}
	Remotes.ShotFired:FireAllClients(broadcast)

	local victim = met.targetId
	if counted and not victim then
		Streaks.miss(streaksOf(state))
	end
	local headshot = met.headshot == true
	local outcome = nil
	if victim then
		local fired: Fired = { shot = shot, weapon = stats, boosted = boosted, counted = counted }
		outcome = applyHit(fired, combatant, victim, met.position, t, headshot)
		if outcome == "Dodged" then
			DodgeCount.met(victim, t)
		elseif outcome == "Knockout" then
			reportKnockout(victim, id, weaponId)
		end
	end
	return true,
		nil,
		{
			kind = if outcome == "Dodged" then "Dodged" else met.kind,
			shotId = fire.shotId,
			attacker = id,
			targetId = victim,
			position = met.position,
			knockout = outcome == "Knockout",
			boosted = boosted,
			headshot = headshot,
			weaponId = weaponId,
		}
end

-- #84: a map hazard (a food launcher's landing) hits `hits` at server time `at` for a flat `damage`, as `weaponId`.
-- Only the victim's rules apply: spawn protection and a knockout this life (Missed), dodge i-frames (Dodged), the
-- card shield first, and the Mewing Streak restart. No attacker card touches it. An attacker combat no longer keeps
-- (they quit, or went back to the menu, #135) is credited with nothing. Each victim gets a HitLanded at their own body
-- (`position` only when the body has no root; attacker 0 when nobody is credited, shotId 0) and, at 0 health, a
-- Knockout and the ragdoll. The credited attacker gets #21's damage dealt, but no shot stats (they never fired).
-- Knockouts reach the onKnockout listeners after every hit is applied. Returns each victim's outcome and the HitLanded
-- payloads sent. A damage that isn't a finite number of 0 or more does nothing. Server code only: no remote calls it.
function CombatService.hazardHits(
	weaponId: string,
	damage: number,
	position: Vector3,
	at: number,
	hits: { HazardHit }
): ({ [number]: HazardOutcome }, { Types.HitLandedPayload })
	local outcomes: { [number]: HazardOutcome } = {}
	local sent: { Types.HitLandedPayload } = {}
	if typeof(damage) ~= "number" or damage ~= damage or damage < 0 or damage == math.huge then
		return outcomes, sent
	end
	local knockouts: { HazardHit } = {}
	for _, hit in hits do
		local victim = hit.victim
		local combatant = combatants[victim]
		local humanoid = combatant and fighter(combatant)
		if not combatant or not humanoid or combatant.model:FindFirstChildOfClass("ForceField") then
			outcomes[victim] = "Missed"
		elseif DodgeRules.invulnerableAt(combatant.dodge, at) then
			outcomes[victim] = "Dodged"
		else
			local shieldBefore = combatant.shield
			local toHealth, shieldLeft = CardBuild.absorb(shieldBefore, damage)
			combatant.shield = shieldLeft
			combatant.lastHitAt = at
			local before = humanoid.Health
			humanoid:TakeDamage(toHealth)
			local taken = before - math.max(humanoid.Health, 0)
			local attackerState = if hit.attacker then states[hit.attacker] else nil
			local attacker = if attackerState then hit.attacker else nil
			if attackerState then
				DataRuntime.damageDealt(attackerState.player :: any, taken)
			end
			local victimState = states[victim]
			if victimState and shieldBefore > 0 then
				victimState.player:SetAttribute("Shield", shieldLeft)
			end
			local root = combatant.model.PrimaryPart
			local landed: Types.HitLandedPayload = {
				shotId = 0,
				attacker = attacker or 0,
				victim = victim,
				weaponId = weaponId,
				position = if root then root.Position else position,
				shieldLeft = if shieldBefore > 0 then shieldLeft else nil,
				from = position,
			}
			for _, listener in table.clone(hitListeners) do
				task.spawn(listener, victim, position, humanoid.Health <= 0)
			end
			Remotes.HitLanded:FireAllClients(landed)
			table.insert(sent, landed)
			if humanoid.Health <= 0 then
				knockOut(victim, combatant)
				local knockout: Types.KnockoutPayload = { victim = victim, attacker = attacker, weaponId = weaponId }
				Remotes.Knockout:FireAllClients(knockout)
				outcomes[victim] = "Knockout"
				table.insert(knockouts, { victim = victim, attacker = attacker })
			else
				outcomes[victim] = "Hit"
			end
		end
	end
	for _, hit in knockouts do
		reportKnockout(hit.victim, hit.attacker, weaponId)
	end
	return outcomes, sent
end

-- #101: may a map piece push `id` at server time `at`? Not with spawn protection, inside a dodge's i-frames, or
-- knocked out: what a hazard hit misses, a push misses too.
function CombatService.pushable(id: number, at: number): boolean
	local combatant = combatants[id]
	return combatant ~= nil
		and fighter(combatant) ~= nil
		and combatant.model:FindFirstChildOfClass("ForceField") == nil
		and not DodgeRules.invulnerableAt(combatant.dodge, at)
end

-- The Kitchen fridge (#244): freezes the feet of `id` at server time `t`, for `seconds`. No walking or jumping;
-- looking, shooting, reloading and cards still work, and a dodge breaks the ice. False: not frozen, because of what
-- `pushable` lists. A modified client can walk on; no damage depends on it.
function CombatService.freeze(id: number, t: number, seconds: number): boolean
	local combatant = combatants[id]
	local humanoid = combatant and fighter(combatant)
	if not combatant or not humanoid or not CombatService.pushable(id, t) then
		return false
	end
	combatant.frozenUntil = t + seconds
	combatant.model:SetAttribute("FrozenUntil", t + seconds)
	applyMovement(id, humanoid)
	return true
end

-- Thaws everyone at once (#244): the round ended. `now`: server time, the clock by default.
function CombatService.thawAll(now: number?)
	local t = now or workspace:GetServerTimeNow()
	for id, combatant in combatants do
		if combatant.frozenUntil then
			thaw(id, combatant, t)
		end
	end
end

local function stepFreezes(t: number)
	for id, combatant in combatants do
		local frozenUntil = combatant.frozenUntil
		if frozenUntil and t >= frozenUntil then
			thaw(id, combatant, frozenUntil)
		end
	end
end

-- Gives back dodge charges whose time is up and tells their HUDs. Once a dodge's i-frames are over, logs how far its
-- character moved sideways meanwhile (evidence only: a client can claim a dodge without dashing).
local function rechargeDodges(t: number)
	for id, combatant in combatants do
		local dodgedAt = combatant.dodgedAt
		local endsAt = dodgedAt and dodgedAt + DodgeRules.Config.IFrameSeconds
		local state = states[id]
		if dodgedAt and endsAt and t >= endsAt then
			combatant.dodgedAt = nil
			local p0 = PositionHistory.at(combatant.history, dodgedAt)
			local p1 = PositionHistory.at(combatant.history, endsAt)
			if state then
				local moved = if p0 and p1 then Vector3.new(p1.X - p0.X, 0, p1.Z - p0.Z).Magnitude else math.huge
				CombatStats.recordDodge(state.stats, moved)
			end
		end
		local dodge = combatant.dodge
		if dodge.rechargeAt > 0 and t >= dodge.rechargeAt then
			DodgeRules.refresh(dodge, t)
			if state then
				publishDodge(state, dodge)
			end
		end
	end
end

-- The most one dodge moves a character on the server's samples: the dash's push plus momentum (12 studs of push,
-- about 16 measured, #12), with slack. A spin's drift past this per accepted dodge is evidence.
local DASH_REACH = DodgeRules.Config.DashSpeed * DodgeRules.Config.DashSeconds * 1.5

-- The combatant id behind a character part if it can slip on a peel at `peelTime`: fighting, not spinning or frozen,
-- and past the grace after either. Walks up from the part (accessories and welded models sit inside the character).
local peelTime = 0
local function slipperOf(part: BasePart): number?
	local node: Instance? = part.Parent
	while node and node ~= workspace do
		local id = idOfModel[node]
		if id then
			local combatant = combatants[id]
			local can = combatant
				and not combatant.spinEndsAt
				and not combatant.frozenUntil
				and peelTime >= combatant.slipImmuneUntil
				and fighter(combatant)
			return if can then id else nil
		end
		node = node.Parent
	end
	return nil
end

-- Banana peels (#66): ends spins whose time is up (movement cards back, the sideways drift logged as evidence),
-- then spins whoever stepped on a peel: walk speed and jump height 0 for the peel's spinSeconds. The client
-- turns its own view (and so its character) for the spin from the model's `SpinEndsAt`.
local function stepPeels(t: number)
	for id, combatant in combatants do
		local endsAt = combatant.spinEndsAt
		if endsAt and t >= endsAt then
			combatant.spinEndsAt = nil
			combatant.slipImmuneUntil = endsAt + BananaPeels.Config.SlipGraceSeconds
			local humanoid = fighter(combatant)
			if humanoid then
				applyMovement(id, humanoid)
			end
			local state = states[id]
			local root = rootOf(combatant.model)
			local from = combatant.spinStart
			if state and root and from and not combatant.knockedOut then
				local drift = Vector3.new(root.Position.X - from.X, 0, root.Position.Z - from.Z).Magnitude
				MovementEvidence.spun(state.movement, math.max(drift - combatant.spinDodges * DASH_REACH, 0))
			elseif state then
				MovementEvidence.spun(state.movement, 0) -- knocked out (the ragdoll slides) or no position: never flagged
			end
		end
	end
	peelTime = t
	for _, slip in BananaPeels.step(t, peelParams, slipperOf) do
		local combatant = combatants[slip.victim]
		local humanoid = combatant and fighter(combatant)
		local root = combatant and rootOf(combatant.model)
		if combatant and humanoid then
			combatant.spinStart = if root then root.Position else nil
			combatant.spinDodges = 0
			combatant.spinEndsAt = t + slip.spinSeconds
			applyMovement(slip.victim, humanoid)
			combatant.model:SetAttribute("SpinEndsAt", t + slip.spinSeconds)
		end
	end
end

-- Whether healing cards are paused for a body at `position` (#105): nil for never. RoundService sets it (the Storm).
local healPaused: ((position: Vector3, t: number) -> boolean)? = nil
local nextHealTick = 0

-- Healing cards pause wherever `paused(position, server time)` is true, asked once per tick for each body that would
-- heal. The waits keep counting. nil: healing never pauses (the Practice Range has no Storm).
function CombatService.setHealPause(paused: ((position: Vector3, t: number) -> boolean)?)
	healPaused = paused
end

-- How many are still in the round, bots included (#205, Main Character Energy). RoundService sets it.
function CombatService.setPlayersLeft(count: (() -> number)?)
	playersLeft = count
end

-- How many round wins a combatant is behind the Leader (#205, Underdog Arc). RoundService sets it at the start of a
-- round, before anyone spawns, and back to 0 when the round ends. The walk speed and `UnderdogBonus` follow at once.
function CombatService.setWinsBehind(id: number, wins: number)
	winsBehind[id] = if wins > 0 then wins else nil
	local combatant = combatants[id]
	if combatant and combatant.humanoid then
		applyMovement(id, combatant.humanoid)
	end
	publishUnderdog(id)
end

-- Healing cards (#105, Hot Spring), every CombatConfig.HealTickSeconds: a tick of health for each living body whose
-- cards are past their wait, never above max health.
local function healTick(t: number)
	if t < nextHealTick then
		return
	end
	local tick = CombatConfig.HealTickSeconds
	-- from the tick that was due, not from this frame, or every tick comes a little late and 5 HP a second is 4.8;
	-- after a hitch the missed ticks are dropped
	nextHealTick = if t - nextHealTick < tick then nextHealTick + tick else t + tick
	for id, combatant in combatants do
		local clock = combatant.heal
		local heal = CardBuild.healTick(WeaponStats.buildOf(id), t - clock.movedAt, t - clock.shotAt, tick)
		local humanoid = if heal > 0 then fighter(combatant) else nil
		local root = if humanoid then rootOf(combatant.model) else nil
		local raised = false
		if humanoid and root and not (healPaused and healPaused(root.Position, t)) then
			local before = humanoid.Health
			humanoid.Health = math.min(before + heal, humanoid.MaxHealth)
			raised = humanoid.Health > before
		end
		setHealing(id, combatant, raised)
	end
end

-- Finishes reloads whose time is up and tells their HUDs.
local function finishReloads(t: number)
	for _, state in states do
		local id = state.player.UserId
		local held = WeaponStats.equipped(id)
		for weaponId, mag in state.magazines do
			local endsAt = mag.reloadEndsAt
			if endsAt and t >= endsAt then
				local stats = WeaponStats.get(id, weaponId, t)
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

-- What runs every frame besides the shots, which land in `request`: reloads, dodge charges, freezes, peels and healing
-- cards.
function CombatService.step(now: number?)
	local t = now or workspace:GetServerTimeNow()
	debug.profilebegin("Combat.step")
	finishReloads(t)
	rechargeDodges(t)
	stepFreezes(t)
	stepPeels(t)
	healTick(t)
	debug.profileend()
end

-- Records every tracked combatant's root position and head size at `now` (server time). Under Melon Head (#106) the
-- head zone grows, never the body capsule; shots rewound to before it still use the old head. The size is also the
-- model's `HeadScale` attribute, so clients can grow the drawn head by the same amount (#115).
function CombatService.sample(now: number?)
	local t = now or workspace:GetServerTimeNow()
	for id, combatant in combatants do
		local humanoid = combatant.humanoid
		if humanoid and humanoid.Health <= 0 and not combatant.knockedOut then
			knockOut(id, combatant) -- the storm or a fall; Died says the same, whenever it comes
		end
		local root = rootOf(combatant.model)
		if root then
			local headScale = AimedCurses.headScale(id, t)
			if headScale ~= combatant.headScale then
				combatant.headScale = headScale
				combatant.model:SetAttribute("HeadScale", headScale)
			end
			PositionHistory.push(combatant.history, t, root.Position, headScale)
			HealClock.sample(combatant.heal, root.Position, t)
			local state = states[id]
			if state and fighter(combatant) then -- a ragdoll's fling is no flight
				MovementEvidence.heightAt(state.movement, root.Position.Y) -- each flight's peak (#66, evidence)
			end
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
		local jumpWatch = old.jumpWatch
		if jumpWatch then
			jumpWatch:Disconnect()
		end
		setHealing(id, old, false)
		combatants[id] = nil
	end
end

-- Starts keeping a position history for a combatant's character, so it can be hit and can shoot. A new character
-- (a respawn) starts a new life: max health from the card build (100 HP base), full health, the build's shield,
-- full dodge charges, full magazines, joints that ragdoll on a knockout. `player` (nil for a bot) gets the HUD
-- attributes; `now` (server time, default the clock) starts Mewing Streak's count.
function CombatService.track(id: number, model: Model, player: Shooter?, now: number?)
	local t = now or workspace:GetServerTimeNow()
	dropCombatant(id)
	local history = PositionHistory.new(HISTORY_SIZE)
	local hasHead = false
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
			-- #114: only a model with a Head part has a head zone (every character and bot; bare test rigs don't).
			-- Asked only when a shot meets the body, so a Head added after spawn still counts. Once seen, it stays:
			-- a client that deletes its own Head can't make itself immune to headshots.
			headScaleAt = function(at: number): number?
				hasHead = hasHead or model:FindFirstChild("Head") ~= nil
				return if hasHead then PositionHistory.headScaleAt(history, at) else nil
			end,
			-- #307: the head height SkinService measured on the skin's model. Read once, here; never the live head,
			-- which the player's client moves. A body with none (bots, the fallback body) gets the default.
			headOffset = ProjectileSim.headOffset(model:GetAttribute("HeadOffset")),
		},
		died = nil,
		dodge = DodgeRules.new(),
		shield = CardBuild.roundStartShield(WeaponStats.buildOf(id)),
		lastHitAt = t,
		dodgedAt = nil,
		spinDodges = 0,
		slipImmuneUntil = -math.huge,
		heal = HealClock.new(t),
		healing = false,
		headScale = 1,
	}
	local humanoid = combatant.humanoid
	if humanoid then
		humanoid.MaxHealth = WeaponStats.maxHealth(id)
		humanoid.Health = humanoid.MaxHealth
		applyMovement(id, humanoid) -- Zoomies, Moon Shoes (#66), Underdog Arc (#205)
		Ragdoll.prepare(model)
		combatant.died = humanoid.Died:Connect(function()
			knockOut(id, combatant)
		end)
	end
	combatants[id] = combatant
	refreshCombatants()
	local state = if player then stateOf(player) else states[id]
	if state then
		table.clear(state.magazines)
		publishHeld(state, t)
		publishDodge(state, combatant.dodge)
		state.player:SetAttribute("Shield", combatant.shield)
		state.player:SetAttribute("AirJumps", CharacterMovement.airJumps(WeaponStats.buildOf(id)))
		state.player:SetAttribute("FallSpeedCut", CharacterMovement.fallSpeedCut(WeaponStats.buildOf(id)))
		state.player:SetAttribute("Healing", false)
		publishUnderdog(id)
		MovementEvidence.landed(state.movement) -- a new life starts on the ground (a death mid-air ends that flight)
		if humanoid then
			combatant.jumpWatch = MovementEvidence.watch(humanoid, state.movement, function()
				return CharacterMovement.airJumps(WeaponStats.buildOf(id))
			end)
		end
	end
end

-- How high combatant `id`'s head zone sits above its root (#307), for the bots' aim; the default for nobody.
function CombatService.headOffset(id: number): number
	local combatant = combatants[id]
	return combatant and combatant.target.headOffset or CombatConfig.HeadOffset
end

function CombatService.untrack(id: number)
	if combatants[id] then
		dropCombatant(id)
		refreshCombatants()
	end
end

-- A player's movement evidence (#66): jumps against the allowance and spins, for review and specs.
function CombatService.movementFor(id: number): MovementEvidence.Evidence?
	local state = states[id]
	return if state then state.movement else nil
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
				.. "late(mean=%.3f p95=%.3f s clamped=%d out=%d) meanRewind=%.3f s dodges=%d still=%d cover=%d",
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
			summary.timing.outOfRange,
			summary.timing.meanRewindSeconds,
			summary.dodges,
			summary.stillDodges,
			summary.coverShots
		)
	)
end

-- Drops everything kept for a player, logging their stats first. `keepPick`
-- (MENU mid-match, MatchEntryService): the cards go (a bot takes the slot with them), but the weapon the player's
-- weapon card gave stays theirs for the rest of the match (#162, #177; decided by hatimthegoat-ui on 2026-12-21).
-- Leaving the server drops that too; so does the next match (`newMatch`).
function CombatService.forget(player: Shooter, keepPick: boolean?)
	local id = player.UserId
	local state = states[id]
	if state and state.stats.shots + state.stats.hits > 0 then
		logSummary(id, CombatStats.summary(state.stats))
	end
	BananaPeels.clearOwner(id)
	local movement = if state then state.movement else nil
	if movement then
		MovementEvidence.landed(movement) -- score a flight still open at leave (#66, evidence)
	end
	if movement and (movement.jumps + movement.spins + movement.highFlights > 0 or movement.maxRise > 0) then
		print(MovementEvidence.line(id, movement))
	end
	winsBehind[id] = nil
	publishUnderdog(id) -- 0: MENU keeps the Player, and with it the attribute
	if state then
		state.player:SetAttribute("FallSpeedCut", 0)
	end
	CombatService.untrack(id)
	states[id] = nil
	WeaponStats.forget(id, keepPick)
end

local function watchCharacters(player: Player)
	local function onCharacter(character: Model)
		-- No health regeneration (GDD): drop the default regen script the engine puts in every character, whether
		-- it is there already or arrives later (kept here rather than an empty StarterCharacterScripts.Health, which
		-- would add a Rojo mapping into a service the Team Create place also edits).
		local function dropRegen(child: Instance)
			if child.Name == "Health" and child:IsA("Script") then
				child:Destroy()
			end
		end
		local regen = character:FindFirstChild("Health")
		if regen then
			dropRegen(regen)
		end
		character.ChildAdded:Connect(dropRegen)
		CombatService.track(player.UserId, character, player :: any)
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
	workspace:SetAttribute("AllWeaponsHeld", false)
	Remotes.Fire.OnServerEvent:Connect(function(player: Player, payload: unknown)
		if player.Parent == nil then
			return -- arrived after the player left (forget already ran); keep no state for them
		end
		CombatService.request(player :: any, payload)
	end)
	Remotes.Dodge.OnServerEvent:Connect(function(player: Player, payload: unknown)
		if player.Parent ~= nil then
			CombatService.dodge(player :: any, payload)
		end
	end)
	Remotes.PickWeapon.OnServerEvent:Connect(function(player: Player, payload: unknown)
		if player.Parent ~= nil then
			CombatService.pickWeapon(player :: any, payload)
		end
	end)
	Remotes.Reload.OnServerEvent:Connect(function(player: Player, payload: unknown)
		if player.Parent ~= nil then
			CombatService.reload(player :: any, payload)
		end
	end)
	Remotes.InputDevice.OnServerEvent:Connect(function(player: Player, payload: unknown)
		if player.Parent ~= nil then
			CombatService.inputDevice(player :: any, payload)
		end
	end)
	Players.PlayerAdded:Connect(watchCharacters)
	for _, player in Players:GetPlayers() do
		watchCharacters(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		CombatService.forget(player :: any)
		DeviceHits.forget(player.UserId)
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
