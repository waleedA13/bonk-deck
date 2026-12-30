--!strict
-- Bots (#22): fill empty slots, take over leavers, move on the map's BotNode graph, shoot and draft.
-- One loop drives every bot (ThinkHz, staggered). A bot plays through the same server paths as a player: its shots
-- go through CombatService.request as a stand-in shooter (same origin, rate, ammo and hit checks), its picks through
-- DraftService.pick, its slot through RoundService.addParticipant / handOver. It never writes WalkSpeed or
-- JumpHeight (CombatService sets them from the build, a Banana spin included) and never drops peels. A bot that
-- slips on a peel (#66) has no client to turn it, so this file turns its facing one full circle over the spin
-- (SpinRules.track / lookAt) and holds its fire until the spin ends.
-- Rules are pure and specced: BotFill (when to add or remove, which bot goes), BotDraft (picks), BotAim (reaction and
-- spread), BotNav (routes, cover, storm margin), BotTarget (who to shoot), BotJump (jumps in a fight), BotSkins (who
-- wears what), BotTakeover (a leaver takeover and its undo). This file is the wiring, checked in Studio.
-- Rewards: bots are never Players, so #21's 2-human guard and `winner = nil` for a bot need nothing here.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Cards = require(ReplicatedStorage.Shared.Cards)
local SpinRules = require(ReplicatedStorage.Shared.Movement.SpinRules)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local CombatConfig = require(script.Parent.Parent.Combat.CombatConfig)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local PositionHistory = require(script.Parent.Parent.Combat.PositionHistory)
local DataRuntime = require(script.Parent.Parent.Data.DataRuntime)
local DraftService = require(script.Parent.Parent.Draft.DraftService)
local HandRounds = require(script.Parent.Parent.Hands.HandRounds)
local HandService = require(script.Parent.Parent.Hands.HandService)
local MapService = require(script.Parent.Parent.Maps.MapService)
local RoundService = require(script.Parent.Parent.Rounds.RoundService)
local BotAim = require(script.Parent.BotAim)
local BotBody = require(script.Parent.BotBody)
local BotConfig = require(script.Parent.BotConfig)
local BotDraft = require(script.Parent.BotDraft)
local BotFill = require(script.Parent.BotFill)
local BotJump = require(script.Parent.BotJump)
local BotNav = require(script.Parent.BotNav)
local BotSkins = require(script.Parent.BotSkins)
local BotTakeover = require(script.Parent.BotTakeover)
local BotTarget = require(script.Parent.BotTarget)

local AIM = BotConfig.Aim
local JUMP = BotConfig.Jump
local MOVE = BotConfig.Move
local CHEST = Vector3.new(0, CombatConfig.ChestHeight, 0)
local THINK_EVERY = 1 / BotConfig.ThinkHz
local FILL_EVERY = 0.5 -- seconds between fill checks
local COVER_SECONDS = 2.5 -- how long a bot hides once in cover
local COVER_COOLDOWN = 6 -- before it hides again
local FACING_DOT = math.cos(math.rad(3)) -- turn the facing only when it is off by more than this
-- studs/s across the floor: far above any walk speed a card gives; up, 1.5 times this (Moon Shoes jumps reach
-- about 63). Only a shove or a fling gets past it.
local FLING_SPEED = 75
local HERE_STUDS = 3 -- re-pick the start node after moving this far
-- BotNodes sit 2.5 studs up (HANDOFF); a bot's root is about 3 up, its chest about 4.5
local KNEE_FROM_ROOT = Vector3.new(0, 1.5, 0)
local KNEE_FROM_NODE = Vector3.new(0, 1, 0)
local CHEST_FROM_NODE = Vector3.new(0, 2, 0)
-- studs: the widest projectile of any weapon, so a bot only fires where every weapon's shot fits
local SHOT_RADIUS = (function(): number
	local widest = 0
	for _, stats in WeaponConfig.Weapons do
		widest = math.max(widest, stats.projectileRadius)
	end
	return widest
end)()
local MAX_CAST = 1024 -- studs: a longer Spherecast is an error, which would stop every bot's think for that frame

type Shooter = CombatService.Shooter

type Bot = {
	id: number,
	name: string,
	slot: number,
	theme: BotDraft.Theme,
	shooter: Shooter,
	attributes: { [string]: any }, -- what CombatService publishes to it (Ammo, FireRate, ReloadEndsAt...)
	takeover: boolean, -- holds a leaver's slot (#22): never removed mid-match to seat a player (#135)
	model: Model?,
	humanoid: Humanoid?,
	root: BasePart?,
	align: AlignOrientation?, -- turns it toward `facing`
	connections: { RBXScriptConnection },
	aim: BotAim.Aim,
	facing: Vector3?, -- where it turns to each frame while it has a target
	spin: SpinRules.Spin?, -- a Banana spin (#66) in progress
	nextShotAt: number,
	shotId: number,
	nextThinkAt: number,
	lastThinkAt: number,
	goal: BotNav.Node?,
	route: { BotNav.Node }?,
	step: number,
	strafeUntil: number,
	coverUntil: number,
	coverReadyAt: number,
	jumpAt: number, -- #430: the next jump, if it is in a fight then
	airUntil: number, -- on its way through the air until then
	progressAt: number,
	progressDistance: number,
	here: BotNav.Node?, -- the node it walks from, kept until it moves a few studs
	hereFrom: Vector3,
}

type Target = BotTarget.Target

local BotService = {}

local bots: { [number]: Bot } = {}
local replaced: { [number]: boolean } = {} -- #135: players whose slot a bot took this match (once per match)
local nextId = BotConfig.FirstId
local graph: BotNav.Graph? = nil
local graphRead = false
local rng = Random.new()
-- Where each target's body was lately. A new body starts a new one: the old body's spots are somewhere else on the map.
local histories: { [number]: { body: Model, ring: PositionHistory.Ring } } = {}
local targets: { Target } = {}
local targetsAt = -math.huge
local waitingSince: number? = nil
local nextFillAt = 0
local started = false

local function now(): number
	return workspace:GetServerTimeNow()
end

local function botCount(): number
	local n = 0
	for _ in bots do
		n += 1
	end
	return n
end

-- The loaded map's BotNode graph (#6), read once per map (#98); nil on a map without one (bots then walk straight
-- at things).
local function navGraph(): BotNav.Graph?
	if graphRead then
		return graph
	end
	graphRead = true
	local data: { BotNav.NodeData } = {}
	for _, part in CollectionService:GetTagged("BotNode") do
		local id = part:GetAttribute("NodeId")
		-- only the map in play: a tagged copy kept elsewhere (a template in storage, another map) would add
		-- duplicate ids
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) and MapService.contains(part) and id ~= nil then
			local links = part:GetAttribute("Links")
			table.insert(data, {
				id = tostring(id),
				position = part.Position,
				links = if typeof(links) == "string" then links else "",
			})
		end
	end
	if #data > 0 then
		graph = BotNav.build(data)
	end
	return graph
end

local function freeSlot(): number
	local used: { [number]: boolean } = {}
	for _, bot in bots do
		used[bot.slot] = true
	end
	local slot = 1
	while used[slot] do
		slot += 1
	end
	return slot
end

local function freeName(): string
	local used: { [string]: boolean } = {}
	for _, bot in bots do
		used[bot.name] = true
	end
	local names = BotConfig.Names
	local start = rng:NextInteger(1, #names)
	for i = 0, #names - 1 do
		local name = names[(start + i - 1) % #names + 1]
		if not used[name] then
			return name
		end
	end
	return `{names[start]}{rng:NextInteger(2, 99)}`
end

local function newBot(): Bot
	local id = nextId
	nextId -= 1
	local attributes: { [string]: any } = {}
	local shooter: Shooter = {
		UserId = id,
		Character = nil,
		GetNetworkPing = function(_self: any): number
			return 0
		end,
		SetAttribute = function(_self: any, name: string, value: any)
			attributes[name] = value
			BotBody.attributeChanged(id, name, value) -- #158: its body's fire and reload clips
		end,
	}
	return {
		id = id,
		takeover = false,
		name = freeName(),
		slot = freeSlot(),
		theme = BotDraft.pickTheme(rng),
		shooter = shooter,
		attributes = attributes,
		model = nil,
		humanoid = nil,
		root = nil,
		align = nil,
		connections = {},
		aim = BotAim.new(),
		facing = nil,
		spin = nil,
		nextShotAt = 0,
		shotId = 0,
		nextThinkAt = now() + rng:NextNumber(0, THINK_EVERY),
		lastThinkAt = now(),
		goal = nil,
		route = nil,
		step = 1,
		strafeUntil = 0,
		coverUntil = 0,
		coverReadyAt = 0,
		jumpAt = 0,
		airUntil = 0,
		progressAt = now(),
		progressDistance = math.huge,
		here = nil,
		hereFrom = Vector3.zero,
	}
end

local function dropBody(bot: Bot)
	for _, connection in bot.connections do
		connection:Disconnect()
	end
	table.clear(bot.connections)
	local model = bot.model
	bot.model, bot.humanoid, bot.root, bot.align = nil, nil, nil, nil
	bot.shooter.Character = nil
	if model then
		model:Destroy()
	end
end

local function resetMind(bot: Bot)
	BotAim.drop(bot.aim)
	bot.facing = nil
	bot.goal, bot.route, bot.step = nil, nil, 1
	bot.airUntil = 0
	bot.progressAt, bot.progressDistance = now(), math.huge
	bot.here = nil
end

-- What the players in the match wear, for BotSkins.
local function playerSkins(): { string }
	local skins = {}
	for _, player in RoundService.players() do
		local skin = player:GetAttribute("EquippedSkin") -- SkinService sets it once the save has loaded
		if typeof(skin) == "string" then
			table.insert(skins, skin)
		end
	end
	return skins
end

-- The respawn RoundService calls for this bot: a fresh body at `at`, tracked by combat. May yield (the first rig).
local function respawnFor(bot: Bot): RoundService.Respawn
	return function(at: CFrame): Model?
		-- first, before anything yields: two bots spawning at once never pick the same skin
		local skin = BotSkins.body(bot.id, ReplicatedStorage:FindFirstChild("Skins"), playerSkins(), rng)
		local model = BotBody.new(bot.id, bot.name, bot.slot, at, skin)
		if not model then
			return nil
		end
		if bots[bot.id] ~= bot then
			model:Destroy() -- removed while the body was built
			return nil
		end
		local old = bot.model
		for _, connection in bot.connections do
			connection:Disconnect()
		end
		table.clear(bot.connections)
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		local root = model:FindFirstChild("HumanoidRootPart")
		if not humanoid or not root or not root:IsA("BasePart") then
			model:Destroy()
			return nil
		end
		local align = root:FindFirstChild("BotFacing")
		bot.model, bot.humanoid, bot.root = model, humanoid, root
		bot.align = if align and align:IsA("AlignOrientation") then align else nil
		bot.shooter.Character = model
		resetMind(bot)
		model:SetAttribute("InRound", RoundService.phase() == "Round")
		local health = humanoid.Health
		table.insert(
			bot.connections,
			humanoid.HealthChanged:Connect(function(value: number)
				if value < health then
					BotAim.disturb(bot.aim)
				end
				health = value
			end)
		)
		table.insert(
			bot.connections,
			humanoid.Died:Connect(function()
				model:SetAttribute("InRound", false)
				if bot.align then
					bot.align.Enabled = false -- let the ragdoll fall
				end
				BotAim.drop(bot.aim)
				bot.facing = nil
			end)
		)
		-- #177: a bot spawns with the starter pistol like everyone; its weapon cards from the draft (BotDraft) give it
		-- the Chicken Blaster or the Noodle Sniper through DraftService, the same way as a player's.
		CombatService.track(bot.id, model, bot.shooter)
		HandRounds.playAll(bot.id, bot.theme, now()) -- #105: nothing while hands are off or outside a round
		if old and old ~= model then
			old:Destroy() -- last life's ragdoll; combat already dropped it for the new body
		end
		return model
	end
end

local function addBot()
	local bot = newBot()
	bots[bot.id] = bot
	RoundService.addParticipant(bot.id, respawnFor(bot), nil, bot.name)
end

local function removeBot(bot: Bot)
	if bots[bot.id] ~= bot then
		return
	end
	bots[bot.id] = nil
	histories[bot.id] = nil
	RoundService.removeParticipant(bot.id)
	DraftService.forget(bot.id)
	HandService.forget(bot.id)
	CombatService.forget(bot.shooter)
	BotSkins.forget(bot.id)
	dropBody(bot)
end

-- The bot to remove when room is needed (BotFill.toRemove: the fewest round wins, the newest on a tie).
local function botToRemove(wins: { [number]: number }): Bot?
	local list: { BotFill.Ranked } = {}
	for _, bot in bots do
		table.insert(list, { id = bot.id, wins = wins[bot.id] or 0 })
	end
	local id = BotFill.toRemove(list)
	return if id then bots[id] else nil
end

-- #135: a player pressed PLAY while the match is full. Removes the bot BotFill.seatFor picks to seat them; false
-- if none can go. RoundService calls it in the lobby and at a phase start, before anyone spawns.
local function makeSeat(phase: string): boolean
	local snap = RoundService.snapshot()
	local list: { BotFill.SeatBot } = {}
	for _, bot in bots do
		table.insert(list, {
			id = bot.id,
			wins = snap.wins[bot.id] or 0,
			takeover = bot.takeover,
			leads = bot.id == snap.leader or bot.id == snap.winner,
		})
	end
	local id = BotFill.seatFor(list, phase)
	local bot = if id then bots[id] else nil
	if bot == nil then
		return false
	end
	removeBot(bot)
	return true
end

local function fill(t: number)
	local snap = RoundService.snapshot()
	local waiting = snap.phase == "Intermission" and snap.endsAt == 0
	-- #135: only players who pressed PLAY are in the match; each one still in the menu keeps a seat free (BotFill).
	-- The wait runs from the first player in the server, so time in the menu is queue time and a late PLAY fills at
	-- once.
	local humans = #RoundService.players()
	local inServer = #Players:GetPlayers()
	if waiting and inServer > 0 then
		waitingSince = waitingSince or t
	else
		waitingSince = nil
	end
	local change = BotFill.decide({
		phase = snap.phase,
		waiting = waiting,
		waitedSeconds = if waitingSince then t - waitingSince else 0,
		humans = humans,
		bots = botCount(),
		inMenu = math.max(inServer - humans, 0),
	})
	for _ = 1, change do
		addBot()
	end
	for _ = 1, -change do
		local bot = botToRemove(snap.wins)
		if bot then
			removeBot(bot)
		end
	end
end

-- A player is leaving mid-match (Round or Draft), from the server or to the main menu (#135), with another player
-- still in the match: a bot takes the slot with its cards, Curses and round wins (plan: leavers). Cards first, so
-- the bot's first life has the build.
local function takeOver(leaverId: number)
	if bots[leaverId] then
		return
	end
	local snap = RoundService.snapshot()
	if not table.find(snap.participants, leaverId) then
		return
	end
	local othersLeft = false
	local skin: any = nil -- the leaver's
	for _, player in RoundService.players() do -- #135: another player still in the match, not one in the menu
		if player.UserId ~= leaverId then
			othersLeft = true
		else
			skin = player:GetAttribute("EquippedSkin")
		end
	end
	if
		not BotFill.takesOver({
			phase = snap.phase,
			participants = #snap.participants,
			othersLeft = othersLeft,
			replacedBefore = replaced[leaverId] == true,
			-- a dealt hand (#105) is no stake: everyone always has one, so the limit of one bot per player would
			-- never hold
			hasStake = (snap.wins[leaverId] or 0) > 0 or snap.leader == leaverId or #DraftService.cardsOf(leaverId) > 0,
		})
	then
		return
	end
	local bot = newBot()
	bot.takeover = true
	bots[bot.id] = bot
	if typeof(skin) == "string" then
		BotSkins.give(bot.id, skin)
	end
	-- BotTakeover: cards first, then the slot; if the loop refuses, the bot goes, the cards go back to the leaver (so
	-- the leaver's own removal ends them) and combat forgets the build the adopt gave the bot's id
	local tookOver = BotTakeover.run(leaverId, bot.id, {
		adopt = function(from: number, to: number)
			DraftService.adopt(from, to)
			HandRounds.adopt(from, to) -- #105
		end,
		handOver = function(): boolean
			return RoundService.handOver(leaverId, bot.id, respawnFor(bot), nil, bot.name)
		end,
		drop = function()
			bots[bot.id] = nil
			BotSkins.forget(bot.id)
		end,
		forget = function()
			CombatService.forget(bot.shooter)
		end,
	})
	if not tookOver then
		warn(`[Bots] couldn't take over {leaverId}'s slot`)
		return
	end
	replaced[leaverId] = true
end

-- Each bot picks once, a moment into the draft (like a player reading the cards), through the same pick as players.
local function draft(snap: RoundService.Snapshot)
	for _, bot in bots do
		task.delay(rng:NextNumber(1.5, 4.5), function()
			if bots[bot.id] ~= bot or RoundService.phase() ~= "Draft" then
				return
			end
			local offered = DraftService.offersFor(bot.id)
			if not offered then
				return
			end
			local offers = {}
			for _, cardId in offered do
				local card = Cards.get(cardId)
				if card then
					table.insert(offers, card)
				end
			end
			local leader = snap.leader
			local gap = if leader then (snap.wins[leader] or 0) - (snap.wins[bot.id] or 0) else 0
			-- best first; last place has 2 picks, everyone else 1, so stop at the first refusal
			for _, cardId in BotDraft.choose(offers, 2, { theme = bot.theme, leaderGap = math.max(gap, 0) }) do
				if not DraftService.pick(bot.id, cardId) then
					break
				end
			end
		end)
	end
end

local function onPhase(phase: string, snap: RoundService.Snapshot)
	table.clear(histories)
	for _, bot in bots do
		resetMind(bot)
		if phase == "Intermission" then
			bot.takeover = false -- a new match: every slot starts at 0 wins, so it is a fill bot like the rest
		end
		local model = bot.model
		if model and phase ~= "Round" then
			model:SetAttribute("InRound", false)
		end
	end
	if phase == "Intermission" then
		table.clear(replaced) -- a new match: each player's slot may be taken over once again
	end
	if phase == "Draft" then
		draft(snap)
	end
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true
rayParams.RespectCanCollide = true -- like combat's world check: decoration shots pass through doesn't block sight
local bodies: { Instance } = {} -- every character and bot body: the sight checks look through them

-- Everyone a bot could shoot this moment (players and bots in the round, alive), with position history. Only
-- called while a Round runs (think checks the phase).
local function refreshTargets(t: number)
	if t - targetsAt < THINK_EVERY / 2 then
		return
	end
	targetsAt = t
	table.clear(targets)
	table.clear(bodies)
	local seen: { [number]: boolean } = {}
	local function consider(id: number, model: Model?, inRound: boolean, player: Player?)
		local root = model and model:FindFirstChild("HumanoidRootPart")
		local humanoid = model and model:FindFirstChildOfClass("Humanoid")
		if model and inRound and root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
			seen[id] = true
			local kept = histories[id]
			local history = if kept and kept.body == model
				then kept
				else { body = model, ring = PositionHistory.new(AIM.HistorySamples) }
			histories[id] = history
			PositionHistory.push(history.ring, t, root.Position)
			local firstMatch = player ~= nil and DataRuntime.inFirstMatch(player)
			table.insert(targets, { id = id, position = root.Position, firstMatch = firstMatch })
		end
	end
	for _, player in Players:GetPlayers() do
		consider(player.UserId, player.Character, player:GetAttribute("InRound") == true, player)
		if player.Character then
			table.insert(bodies, player.Character)
		end
	end
	for _, bot in bots do
		local model = bot.model
		consider(bot.id, model, model ~= nil and model:GetAttribute("InRound") == true)
		if model then
			table.insert(bodies, model)
		end
	end
	-- set once here, not per cast (assigning the list copies it)
	rayParams.FilterDescendantsInstances = bodies
	for id in histories do
		if not seen[id] then
			histories[id] = nil
		end
	end
end

-- A clear line from `from` to `to` through the map (bodies never block the check: `bodies` is the filter).
local function clearLine(from: Vector3, to: Vector3): boolean
	return workspace:Raycast(from, to - from, rayParams) == nil
end

-- Room for a shot from `from` to `to`: a sphere as wide as the chunkiest projectile (or `radius`), so a bot never
-- fires along a gap that only a thin ray gets through (the shot would hit the edge every time).
local function clearShot(from: Vector3, to: Vector3, radius: number?): boolean
	local path = to - from
	return path.Magnitude <= MAX_CAST and workspace:Spherecast(from, radius or SHOT_RADIUS, path, rayParams) == nil
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- BotTarget picks; the sight check is a Spherecast from the bot's chest to the target's.
local function pickTarget(bot: Bot, root: BasePart): Target?
	local eye = root.Position + CHEST
	return BotTarget.pick(
		{ id = bot.id, position = root.Position, look = root.CFrame.LookVector, current = bot.aim.target },
		targets,
		function(target: Target): boolean
			return clearShot(eye, target.position + CHEST)
		end
	)
end

local function shoot(bot: Bot, root: BasePart, target: Target, t: number)
	if not BotAim.canFire(bot.aim, t) or t < bot.nextShotAt then
		return
	end
	local reloadEndsAt = bot.attributes.ReloadEndsAt
	if typeof(reloadEndsAt) == "number" and reloadEndsAt > t then
		return
	end
	local history = histories[target.id]
	local origin = root.Position + CHEST
	local weaponId = bot.attributes.Weapon
	local lag = BotAim.trackingLag(weaponId, (target.position - origin).Magnitude)
	local seenAt = BotAim.seenAt(history and history.ring, t, lag, target.position)
	local held = WeaponConfig.Weapons[weaponId]
	local radius = if held then held.projectileRadius else SHOT_RADIUS
	local aimAt = BotAim.aimPoint(
		origin,
		seenAt,
		CombatService.headOffset(target.id),
		radius,
		function(to: Vector3): boolean
			return clearShot(origin, to, radius)
		end
	)
	local direction = BotAim.direction(origin, aimAt, bot.aim.errorDeg, rng)
	bot.shotId += 1
	CombatService.request(bot.shooter, { shotId = bot.shotId, origin = origin, direction = direction, firedAt = t })
	local fireRate = bot.attributes.FireRate
	local interval = 1 / (if typeof(fireRate) == "number" and fireRate > 0 then fireRate else 3)
	bot.nextShotAt = t + interval * rng:NextNumber(1.05, 1.35) -- a little under the weapon's rate, like a person
end

-- Can the bot walk straight from `position` to `node`? Checked at knee height, under the top of Low cover (3.5
-- studs, HANDOFF): a ray at the root's height would pass over it.
local function walkable(position: Vector3, node: BotNav.Node): boolean
	return clearLine(position - KNEE_FROM_ROOT, node.position - KNEE_FROM_NODE)
end

local function setGoal(bot: Bot, goal: BotNav.Node?, from: BotNav.Node?, g: BotNav.Graph, position: Vector3)
	if goal == bot.goal and bot.route then
		return
	end
	bot.goal = goal
	local route = if goal and from then BotNav.route(g, from, goal) else nil
	bot.route = route
	-- skip the start node only when the next one is in a straight line; otherwise walk to the start first
	bot.step = if route and #route > 1 and walkable(position, route[2]) then 2 else 1
	bot.progressAt, bot.progressDistance = now(), math.huge
end

-- The node the bot walks from: the nearest it can walk straight to, worked out again after a few studs.
local function nodeHere(bot: Bot, g: BotNav.Graph, position: Vector3): BotNav.Node?
	if bot.here == nil or (flat(position) - flat(bot.hereFrom)).Magnitude > HERE_STUDS then
		bot.here = BotNav.nearest(g, position, function(node: BotNav.Node): boolean
			return walkable(position, node)
		end)
		bot.hereFrom = position
	end
	return bot.here
end

-- #430: a jump now and then in a fight, on the way to `node`. Where there is no room for one, it asks again next think.
local function maybeJump(bot: Bot, humanoid: Humanoid, root: BasePart, node: BotNav.Node, wants: boolean, t: number)
	if t < bot.jumpAt then
		return
	end
	if wants then
		local centre, radius = RoundService.storm(t)
		local jump = BotJump.plan({
			position = root.Position,
			node = node.position,
			walkSpeed = humanoid.WalkSpeed,
			jumpHeight = humanoid.JumpHeight,
			gravity = workspace.Gravity,
			centre = centre,
			radius = radius,
		})
		if
			not jump
			or humanoid.FloorMaterial == Enum.Material.Air
			or not BotJump.hasRoom(jump, humanoid.Parent :: Instance)
		then
			return
		end
		humanoid.Jump = true
		bot.airUntil = t + jump.seconds
	end
	bot.jumpAt = t + rng:NextNumber(JUMP.EveryMin, JUMP.EveryMax)
end

local function move(bot: Bot, humanoid: Humanoid, root: BasePart, target: Target?, t: number)
	if t < bot.airUntil then
		return -- it lands on the line to its node; up there it would see over cover and pick another way
	end
	local position = root.Position
	local centre, radius = RoundService.storm(t)
	local g = navGraph()
	if not g then
		-- no node graph: walk at the target, or to the middle of the circle
		local to = if target then target.position elseif centre then centre else nil
		if to then
			humanoid:MoveTo(to)
		end
		return
	end
	local here = nodeHere(bot, g, position)
	if not here then
		return
	end
	local function safe(node: BotNav.Node): boolean
		return BotNav.insideStorm(node.position, centre, radius)
	end

	local low = humanoid.Health < humanoid.MaxHealth * MOVE.CoverWhenHealthBelow
	local hiding = t < bot.coverUntil -- heading for, or sitting in, cover
	if hiding then
		bot.strafeUntil = t -- stays on its cover route; strafes again as soon as it leaves cover
	elseif target and low and t >= bot.coverReadyAt then
		local threat = target.position + CHEST
		local cover = BotNav.cover(g, here, function(node: BotNav.Node): boolean
			-- seen if the threat can see the bot's chest standing there: Low cover doesn't hide a standing bot
			return not safe(node) or clearLine(threat, node.position + CHEST_FROM_NODE)
		end, 3)
		if cover then
			setGoal(bot, cover, here, g, position)
			bot.coverUntil = t + COVER_SECONDS + (cover.position - position).Magnitude / 16
			bot.coverReadyAt = bot.coverUntil + COVER_COOLDOWN
		end
	elseif centre and not BotNav.insideStorm(position, centre, radius) then
		local near = BotNav.nearest(g, centre)
		if near and BotNav.insideStorm(near.position, centre, radius) then
			setGoal(bot, near, here, g, position)
		else
			-- the last circle has no node in it: walk straight in
			bot.goal, bot.route = nil, nil
			humanoid:MoveTo(centre)
			return
		end
	elseif target and (target.position - position).Magnitude > MOVE.FightRange then
		local near = BotNav.nearest(g, target.position)
		if near and safe(near) then
			setGoal(bot, near, here, g, position)
		end
	elseif target then
		if t >= bot.strafeUntil or bot.route == nil then
			local options = {}
			for _, node in here.links do
				if safe(node) then
					table.insert(options, node)
				end
			end
			if #options > 0 then
				setGoal(bot, options[rng:NextInteger(1, #options)], here, g, position)
			end
			bot.strafeUntil = t + rng:NextNumber(1, 2.2)
		end
	elseif bot.route == nil then
		for _ = 1, 4 do
			local goal = BotNav.wander(g, here, rng)
			if goal and safe(goal) then
				setGoal(bot, goal, here, g, position)
				break
			end
		end
		if bot.route == nil and centre then
			setGoal(bot, BotNav.nearest(g, centre), here, g, position)
		end
	end

	local route = bot.route
	if not route then
		return
	end
	local node = route[bot.step]
	if not node then
		bot.route = nil
		return
	end
	local distance = (flat(node.position) - flat(position)).Magnitude
	if distance <= MOVE.ReachStuds then
		bot.step += 1
		bot.progressAt, bot.progressDistance = t, math.huge
		node = route[bot.step]
		if not node then
			bot.route = nil -- arrived
			return
		end
		distance = (flat(node.position) - flat(position)).Magnitude
	end
	if distance < bot.progressDistance - 1 then
		bot.progressAt, bot.progressDistance = t, distance
	elseif t - bot.progressAt > MOVE.StuckSeconds then
		humanoid.Jump = true -- a lip or a body in the way; try again from wherever it ends up
		bot.goal, bot.route, bot.here = nil, nil, nil
		bot.progressAt = t
		return
	end
	humanoid:MoveTo(node.position)
	maybeJump(bot, humanoid, root, node, BotJump.wants(target, t < bot.coverUntil), t)
end

-- The Banana spin (#66) the bot is in, from its model's `SpinEndsAt`, or nil.
local function spinOf(bot: Bot, root: BasePart, t: number): SpinRules.Spin?
	local model = bot.model
	bot.spin = SpinRules.track(bot.spin, model and model:GetAttribute("SpinEndsAt"), t, root.CFrame.LookVector)
	return bot.spin
end

local function think(bot: Bot, t: number, phase: string)
	local humanoid, root = bot.humanoid, bot.root
	local dt = t - bot.lastThinkAt
	bot.lastThinkAt = t
	if not humanoid or not root or humanoid.Health <= 0 or phase ~= "Round" then
		return
	end
	local spin = spinOf(bot, root, t)
	if spin then
		-- Dizzy (#66): no shots until the spin ends, and wide ones for a moment after.
		bot.nextShotAt = math.max(bot.nextShotAt, spin.endsAt)
		BotAim.disturb(bot.aim)
		bot.facing = nil
		return
	end
	refreshTargets(t)
	local target = pickTarget(bot, root)
	if target then
		BotAim.acquire(bot.aim, target.id, t, rng, target.firstMatch)
		BotAim.settle(bot.aim, dt)
		bot.facing = target.position
		shoot(bot, root, target, t)
		if BotAim.canFire(bot.aim, t) then
			HandRounds.throwCurse(bot.id, target.id, t) -- #106: nothing while hands are off
		end
	else
		BotAim.drop(bot.aim)
		bot.facing = nil
	end
	move(bot, humanoid, root, target, t)
end

-- Turns a fighting bot toward its target while it walks (Humanoid.AutoRotate would face where it walks).
local function face(bot: Bot)
	local humanoid, root, align, facing = bot.humanoid, bot.root, bot.align, bot.facing
	if not humanoid or not root or not align or humanoid.Health <= 0 then
		return
	end
	local t = now()
	local spin = spinOf(bot, root, t)
	if spin then
		-- Every frame of the spin: a full turn in about 1 s is far past FACING_DOT's few degrees. Afterwards the
		-- check below finds AutoRotate off and puts it back the way the bot's facing needs.
		humanoid.AutoRotate = false
		align.Enabled = true
		align.CFrame = CFrame.lookAt(Vector3.zero, SpinRules.lookAt(spin.look, spin.startedAt, spin.endsAt, t))
		return
	end
	local flatLook = if facing then flat(facing - root.Position) else Vector3.zero
	local turning = flatLook.Magnitude > 0.1
	if humanoid.AutoRotate == turning then
		humanoid.AutoRotate = not turning
		align.Enabled = turning
	end
	-- a replicated property: written only when the aim moves by a few degrees
	if turning and align.CFrame.LookVector:Dot(flatLook.Unit) < FACING_DOT then
		align.CFrame = CFrame.lookAt(Vector3.zero, flatLook)
	end
end

-- Bots have no knockback (#22): a speed like this only comes from a body shoving or flinging it. Its own
-- movement stays far under the limit.
local function unfling(bot: Bot)
	local root, humanoid = bot.root, bot.humanoid
	if not root or not humanoid or humanoid.Health <= 0 then
		return
	end
	local v = root.AssemblyLinearVelocity
	if Vector3.new(v.X, 0, v.Z).Magnitude > FLING_SPEED or v.Y > FLING_SPEED * 1.5 then
		root.AssemblyLinearVelocity = Vector3.new(0, math.min(v.Y, 0), 0)
		root.AssemblyAngularVelocity = Vector3.zero
	end
end

local function step()
	local t = now()
	if t >= nextFillAt then
		nextFillAt = t + FILL_EVERY
		fill(t)
	end
	local phase = RoundService.phase()
	for _, bot in bots do
		if t >= bot.nextThinkAt then
			bot.nextThinkAt = t + THINK_EVERY
			think(bot, t, phase)
		end
		face(bot)
		unfling(bot)
	end
end

-- For the Studio check: the bots and their state.
function BotService.list(): { [number]: Bot }
	return bots
end

function BotService.start()
	if started then
		return
	end
	started = true
	RoundService.onPhase(onPhase)
	RoundService.onLeaving(takeOver)
	RoundService.setSeatMaker(makeSeat)
	CombatService.onHit(BotBody.hit) -- #158: its body's flinch, from the hit's side
	MapService.onLoaded(function()
		-- a new map (#98): its own nodes, and no bot keeps a route or start node from the old one
		graph, graphRead = nil, false
		for _, bot in bots do
			bot.goal, bot.route, bot.here = nil, nil, nil
		end
	end)
	RunService.Heartbeat:Connect(step)
end

return BotService
