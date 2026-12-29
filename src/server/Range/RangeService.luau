--!strict
-- The Practice Range place's server (#24). `init.server.luau` starts only first person, player data, skins and
-- combat in the range, then this, and nothing else: no round loop, draft, bots, maps or hazards, so there are no
-- rounds and no match can finish or pay out. The client (`src/client/Range/`, feel) runs the targets, dummies,
-- lobs, test and stats locally; this file only gives it a body, a gun and a way home.
--   Spawn     every player spawns in their saved skin (SkinService.spawn, #182; Players.CharacterAutoLoads off) at
--             the room's SpawnLocation, holding RangeConfig.SpawnWeapon: the first spawn waits for the save (at most
--             RangeRules.FirstSpawnWaitSeconds) so the skin is the saved one, and a respawn comes RespawnSeconds after
--             a fall off the room. A load that throws is tried again (RangeRules.trySpawn); one that never works
--             sends the player home, and a player still with no body once that trip is over is asked to rejoin
--             (kicked with a message).
--   Weapons   CombatService.setAllHeld(true) (#177): every weapon is held, so the rack's picks and keys 1 to 3 work
--             with no card. Only here: init.server.luau starts this file in the range place only.
--   No damage every character gets RangeRules.shield (a hidden ForceField), so Humanoid:TakeDamage does nothing.
--   Rack      each `RangeRack` part gets a wordless ProximityPrompt; using it hands out the next of
--             RangeConfig.RackWeapons through CombatService.pickWeapon. The server checks its own cooldown and that
--             the player's root stands within RackReach of the rack (a prompt can be fired from anywhere).
--   SeenWarmup every visit writes the flag to the loaded profile (DataRuntime.markWarmupSeen; true after the first;
--             durable at the next autosave or the session end) and logs one PracticeRangeVisit custom event, so the
--             event counts visits.
--   Counts    a trip here doesn't end the player's play of the game (Analytics): a new player's funnel goes on in the
--             main place, practice shots left out (DataRuntime.setPractice), and MatchesPerSession is logged here only
--             for a player who quits here.
--   Way home  LeavePracticeRange (the exit pad): RangeRules.leave, then a teleport to the experience's start place.
-- Rules spec: tests/unit/server/Range/RangeRules.spec.luau. The wiring is checked in Studio with the flag set.

local AnalyticsService = game:GetService("AnalyticsService")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local DataRuntime = require(script.Parent.Parent.Data.DataRuntime)
local WeaponStats = require(script.Parent.Parent.Combat.WeaponStats)
local RangeConfig = require(script.Parent.RangeConfig)
local RangeRules = require(script.Parent.RangeRules)
local RangeTravel = require(script.Parent.RangeTravel)
local SkinService = require(script.Parent.Parent.Skins.SkinService)

local RangeService = {}

local RACK_TAG = "RangeRack"
local PROMPT_NAME = "RackPrompt"
local PROMPT_DISTANCE = 10
local HOME_CHECK_SECONDS = 5
local NO_BODY_MESSAGE = "Your character couldn't load. Please rejoin."
local FIRST_SPAWN_POLL_SECONDS = 0.1

local leaveLimits: { [Player]: RangeRules.Limit } = {}
-- characters already given the shield and the respawn hook, so one character never gets two respawns (a character
-- from before start can reach characterAdded twice: the deferred CharacterAdded and the `existing` branch)
local handled: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any
-- players being spawned now (one spawn at a time each, so a respawn and the first spawn never load twice), and
-- players already set up (playerAdded runs once each, whether PlayerAdded or the start loop got there first)
local spawning: { [Player]: boolean } = {}
local joined: { [Player]: boolean } = {}
local rackLimits: { [Player]: RangeRules.Limit } = {}
local started = false

-- Whether this server is the Practice Range (the configured place, or Studio with the Workspace flag).
function RangeService.isRange(): boolean
	return RangeRules.isRange(
		RangeConfig.Places,
		game.GameId,
		game.PlaceId,
		RunService:IsStudio(),
		workspace:GetAttribute(RangeConfig.StudioFlag)
	)
end

-- Tells clients which place this is, in the range and in the main place alike (init.server.luau, before either starts).
function RangeService.tellClients()
	RangeRules.tellClients(workspace, RangeConfig.Places, game.GameId, RangeService.isRange())
end

-- Whether `player` is still here with no living character (so a spawn is still needed).
local function needsBody(player: Player): boolean
	if player.Parent ~= Players then
		return false
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return not (humanoid and humanoid.Health > 0)
end

local function spawnOnce(player: Player)
	local result = RangeRules.trySpawn({
		load = function()
			SkinService.spawn(player) -- in the saved skin; passes a load error on, so trySpawn tries again
		end,
		wait = function(seconds: number)
			task.wait(seconds)
		end,
		wanted = function(): boolean
			return needsBody(player)
		end,
	})
	if result ~= "Failed" then
		return
	end
	-- nothing else gives a range player a body (CharacterAutoLoads is off): send them back to the menu, and if that
	-- trip fails too (or there is no start place), ask them to rejoin rather than leave them with no body
	warn(`[Range] spawn of {player.UserId} gave up; sending them back`)
	local places = RangeRules.placesFor(RangeConfig.Places, game.GameId)
	if places.Start > 0 and not RangeTravel.busy(player) then
		RangeTravel.go(player, places.Start, nil)
	end
	repeat
		task.wait(HOME_CHECK_SECONDS)
	until not RangeTravel.busy(player)
	if needsBody(player) then
		player:Kick(NO_BODY_MESSAGE)
	end
end

-- One spawn at a time per player: a second call while one runs does nothing, as the running one gives the body.
local function spawn(player: Player)
	if spawning[player] then
		return
	end
	spawning[player] = true
	local ok, err = pcall(function(): any
		spawnOnce(player)
		return nil
	end)
	spawning[player] = nil
	if not ok then
		warn(`[Range] spawn of {player.UserId} failed: {err}`)
	end
end

local function characterAdded(player: Player, character: Model)
	if handled[character] then
		return
	end
	handled[character] = true
	RangeRules.shield(character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Died:Once(function()
			task.delay(RangeConfig.RespawnSeconds, function()
				if player.Character == character then
					spawn(player)
				end
			end)
		end)
	end
end

local function playerAdded(player: Player)
	if joined[player] then
		return
	end
	joined[player] = true
	WeaponStats.choose(player.UserId, RangeConfig.SpawnWeapon)
	player.CharacterAdded:Connect(function(character: Model)
		characterAdded(player, character)
	end)
	local existing = player.Character
	if existing then
		characterAdded(player, existing) -- spawned before start turned CharacterAutoLoads off
	end
	-- SkinService's own whenLoaded (connected at its start, before this) sets EquippedSkin first
	local settled = false
	DataRuntime.whenLoaded(player, function(loaded: boolean)
		settled = true
		if loaded and player.Parent ~= nil then
			DataRuntime.markWarmupSeen(player)
			pcall(AnalyticsService.LogCustomEvent, AnalyticsService, player, "PracticeRangeVisit", 1)
		end
	end)
	task.spawn(function()
		local since = os.clock()
		while
			not RangeRules.firstSpawnReady(settled or player:GetAttribute("EquippedSkin") ~= nil, os.clock() - since)
		do
			task.wait(FIRST_SPAWN_POLL_SECONDS)
		end
		if needsBody(player) then
			spawn(player)
		end
	end)
end

-- One use of rack `rack` by `player` (the prompt's Triggered). Hands out the next rack weapon when the player stands
-- at the rack, alive, off the rack's cooldown.
local function useRack(player: Player, rack: BasePart)
	local limit = rackLimits[player] or RangeRules.newLimit()
	rackLimits[player] = limit
	if not RangeRules.allow(limit, os.clock(), RangeConfig.RackCooldownSeconds) then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid and humanoid.Health > 0) then
		return
	end
	if not RangeRules.inReach(root.Position, rack.Position, RangeConfig.RackReach) then
		return
	end
	local weaponId = RangeRules.nextRackWeapon(WeaponStats.equipped(player.UserId), RangeConfig.RackWeapons)
	CombatService.pickWeapon(player :: any, { weaponId = weaponId })
end

-- Puts the rack's prompt on a `RangeRack` part (once).
local function watchRack(instance: Instance)
	if not instance:IsA("BasePart") or instance:FindFirstChild(PROMPT_NAME) then
		return
	end
	local rack: BasePart = instance
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.ActionText = "" -- wordless: the rack and the weapon bar show what happens
	prompt.ObjectText = ""
	prompt.HoldDuration = 0
	prompt.GamepadKeyCode = Enum.KeyCode.DPadDown -- not the default X, which reloads (#351)
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Triggered:Connect(function(player: Player)
		useRack(player, rack)
	end)
	prompt.Parent = rack
end

local function leave(player: Player, payload: unknown)
	local limit = leaveLimits[player] or RangeRules.newLimit()
	leaveLimits[player] = limit
	local places = RangeRules.placesFor(RangeConfig.Places, game.GameId)
	local reason: RangeRules.Refusal? = RangeRules.leave(limit, payload, {
		startPlaceId = places.Start,
		busy = RangeTravel.busy(player),
	}, os.clock())
	if reason then
		local answer: Types.RangeTeleportRefusal? = RangeRules.clientReason(reason)
		if answer then
			RangeTravel.tell(player, answer)
		end
		return
	end
	RangeTravel.go(player, places.Start, nil) -- a public server of the start place, back to the main menu
end

function RangeService.start()
	if started then
		return
	end
	started = true
	print("[Range] this server is the Practice Range")
	-- place content the Rojo build doesn't carry (HANDOFF Known issues): copied from the main place by hand
	for _, name in { "Skins", "Weapons" } do
		if not ReplicatedStorage:FindFirstChild(name) then
			warn(`[Range] ReplicatedStorage.{name} is missing: copy it from the main place (HANDOFF, Practice Range)`)
		end
	end
	Players.CharacterAutoLoads = false
	CombatService.setAllHeld(true) -- the range place only (see the note at the function)
	DataRuntime.setPractice()
	RangeTravel.start()

	Remotes.LeavePracticeRange.OnServerEvent:Connect(function(player: Player, payload: unknown)
		if player.Parent ~= nil then
			leave(player, payload)
		end
	end)
	Remotes.OpenPracticeRange.OnServerEvent:Connect(function() end) -- already here: dropped
	-- No match and no main menu here (#258): only a changed client sends SetReady. Dropped, so requests don't queue.
	Remotes.SetReady.OnServerEvent:Connect(function() end)

	for _, rack in CollectionService:GetTagged(RACK_TAG) do
		watchRack(rack)
	end
	CollectionService:GetInstanceAddedSignal(RACK_TAG):Connect(watchRack)

	Players.PlayerAdded:Connect(playerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(playerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		leaveLimits[player], rackLimits[player] = nil, nil
		spawning[player], joined[player] = nil, nil
	end)
end

return RangeService
