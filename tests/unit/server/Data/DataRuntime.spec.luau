--!strict
-- DataRuntime (#21): the hooks other server systems call (the match loop #13, combat #4, the warm-up #24). `start`
-- wires the real ProfileStore, Players and AnalyticsService and is checked by hand in Studio; these specs wire a
-- DataService on a fake store, an Analytics with fake loggers and a MatchActivity through `use`.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Analytics = require(ServerScriptService.Server.Data.Analytics)
local DataRuntime = require(ServerScriptService.Server.Data.DataRuntime)
local DataService = require(ServerScriptService.Server.Data.DataService)
local MatchActivity = require(ServerScriptService.Server.Data.MatchActivity)
local ProfileSchema = require(ServerScriptService.Server.Data.ProfileSchema)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

-- A stand-in Player with its own attributes (#24 publishes SeenWarmup on it).
local function fakePlayer(userId: number): Player
	local attributes: { [string]: any } = {}
	return (
		{
			Name = `P{userId}`,
			UserId = userId,
			SetAttribute = function(_self, name: string, value: any)
				attributes[name] = value
			end,
			GetAttribute = function(_self, name: string): any
				return attributes[name]
			end,
		} :: any
	) :: Player
end

local function fakeProfile(data: any?): any
	local function signal()
		return {
			Connect = function()
				return {}
			end,
		}
	end
	return {
		Data = data or ProfileSchema.template(),
		SessionLoadCount = 1,
		IsActive = function()
			return true
		end,
		EndSession = function() end,
		AddUserId = function() end,
		Save = function() end,
		OnSessionEnd = signal(),
		OnLastSave = signal(),
	}
end

type Logged = { player: Player, kind: string, a: any, b: any }

-- What the servers of one visit share (#24): the store with the player's save, and the dashboard. `trip`: whether the
-- player leaves for the Practice Range or back, so not for good.
type World = { store: any, logged: { Logged }, trip: boolean }

-- `data`: what every profile loads with (a fresh save when nil). `world`: this server is one of several (then no `data`).
local function setup(data: any?, world: World?)
	local logged: { Logged } = if world then world.logged else {}
	local analytics = Analytics.new({
		logStep = function(player: Player, step: number)
			table.insert(logged, { player = player, kind = "step", a = step })
		end,
		logCustom = function(player: Player, name: string, value: number)
			table.insert(logged, { player = player, kind = "custom", a = name, b = value })
		end,
		logEconomy = function() end,
		isInGame = function()
			return true
		end,
	})
	local activity = MatchActivity.new()
	local service = DataService.new({
		store = if world
			then world.store
			else {
				StartSessionAsync = function()
					return fakeProfile(if data then ProfileSchema.copy(data) else nil)
				end,
			},
		rules = {
			MinHumanFinishers = 2,
			LoserShare = 0.7,
			WinXp = 100,
			WinBrainCells = 50,
			XpLevelBase = 200,
			XpLevelStep = 100,
			MinActiveShots = 3,
			MinActiveDamage = 1,
			FirstMatchPacks = 1,
			StreakBrainCells = 2,
			MaxStreakBrainCells = 10,
		},
		kick = function() end,
		isInGame = function()
			return true
		end,
		activityOf = function(player: Player)
			return activity:get(player)
		end,
		onLoaded = function(player: Player, isNew: boolean, visit: Analytics.Visit?)
			analytics:playerAdded(player, isNew, visit)
		end,
		visitToCarry = function(player: Player)
			return if world and world.trip then analytics:carryVisit(player) else nil
		end,
	})
	DataRuntime.use(service, analytics, activity)
	return service, logged, analytics, activity
end

local function stepsOf(logged: { Logged }, player: Player): { number }
	local out = {}
	for _, entry in logged do
		if entry.player == player and entry.kind == "step" then
			table.insert(out, entry.a)
		end
	end
	return out
end

local function shoot(player: Player, times: number)
	for _ = 1, times do
		DataRuntime.shotAccepted(player)
	end
end

describe("DataRuntime", function()
	afterEach(function()
		DataRuntime.reset()
	end)

	it("does nothing and grants nothing before it is started", function()
		local player = fakePlayer(1)
		expect(function()
			DataRuntime.matchStarted({ player })
			DataRuntime.shotAccepted(player)
			DataRuntime.damageDealt(player, 10)
			DataRuntime.playPressed(player)
			DataRuntime.cardPicked(player)
			DataRuntime.knockout(player)
			DataRuntime.streakKnockout(player)
			DataRuntime.roundFinished({ player })
			DataRuntime.playerRemoving(player)
		end).never.toThrow()
		expect((next(DataRuntime.matchFinished({ matchId = "m1", finishers = { player }, winner = player })))).toBe(nil)
		expect(DataRuntime.markWarmupSeen(player)).toBe(false)
		expect(DataRuntime.get(player)).toBe(nil)
		expect(DataRuntime.deckFor(player)).toBe(nil)
		expect(DataRuntime.saveDeckRequest(player, { slot = 1, cards = {} }, 0)).toEqual({
			ok = false,
			reason = "NotLoaded",
		})
		expect(DataRuntime.openPackRequest(player, nil, 0)).toEqual({ ok = false, reason = "NotLoaded" })
		expect(DataRuntime.cardLevels(player)).toBe(nil)
		local results = {}
		DataRuntime.whenLoaded(player, function(loaded)
			table.insert(results, loaded)
		end)
		expect(results).toEqual({ false })
		-- Same as every other path: the callback runs on its own thread, never inline in the caller's.
		local callbackThread: thread? = nil
		DataRuntime.whenLoaded(player, function()
			callbackThread = coroutine.running()
		end)
		expect(callbackThread).never.toBe(nil)
		expect(callbackThread).never.toBe(coroutine.running())
	end)

	it("grants match rewards and walks the funnel through a full first match", function()
		local service, logged = setup()
		local a, b = fakePlayer(1), fakePlayer(2)
		service:playerAdded(a)
		service:playerAdded(b)
		DataRuntime.playPressed(a)
		expect(stepsOf(logged, a)).toEqual({ 1, 2 })
		DataRuntime.matchStarted({ a, b })
		shoot(a, 3)
		DataRuntime.damageDealt(b, 20) -- b never fired an accepted shot but dealt damage, so b took part
		DataRuntime.roundFinished({ a, b })
		expect(stepsOf(logged, a)).toEqual({ 1, 2, 3, 4, 5 })
		local granted = DataRuntime.matchFinished({ matchId = "m1", finishers = { a, b }, winner = a })
		expect(granted[a].brainCells).toBe(50)
		expect(granted[a].won).toBe(true)
		expect(granted[b].brainCells).toBe(35)
		expect(stepsOf(logged, a)).toEqual({ 1, 2, 3, 4, 5, 6 })
		expect(stepsOf(logged, b)).toEqual({ 1, 2, 3 }) -- never fired, so the later steps wait for step 4
		expect((DataRuntime.get(a) :: ProfileSchema.PlayerData).brainCells).toBe(50)
	end)

	it("says who is in their first match, until a match paid them (#332)", function()
		local player = fakePlayer(1)
		expect(DataRuntime.inFirstMatch(player)).toBe(false)
		local service = setup()
		service:playerAdded(player)
		expect(DataRuntime.inFirstMatch(player)).toBe(true)
		DataRuntime.matchStarted({ player })
		shoot(player, 3)
		DataRuntime.matchFinished({ matchId = "m1", finishers = { player } })
		expect(DataRuntime.inFirstMatch(player)).toBe(false)
	end)

	it("counts a new player's first knockout and first card once each, outside the funnel (#331)", function()
		local service, logged = setup()
		local player = fakePlayer(1)
		service:playerAdded(player)
		for _ = 1, 2 do
			DataRuntime.knockout(player)
			DataRuntime.cardPicked(player)
		end
		local names = {}
		for _, entry in logged do
			if entry.kind == "custom" then
				table.insert(names, entry.a)
			end
		end
		expect(names).toEqual({ "FirstKnockout", "FirstCardPicked" })
		expect(stepsOf(logged, player)).toEqual({ 1 })
	end)

	it("pays only players with activity counted from the server hooks", function()
		local service = setup()
		local a, b, idle = fakePlayer(1), fakePlayer(2), fakePlayer(3)
		for _, p in { a, b, idle } do
			service:playerAdded(p)
		end
		DataRuntime.matchStarted({ a, b, idle })
		shoot(a, 3)
		shoot(b, 3)
		shoot(idle, 2)
		local granted = DataRuntime.matchFinished({ matchId = "m1", finishers = { a, b, idle } })
		expect(granted[a]).never.toBe(nil)
		expect(granted[b]).never.toBe(nil)
		expect(granted[idle]).toBe(nil)
	end)

	it(
		"pays a new player's first match against bots, counted from the server hooks, and not the second (#330)",
		function()
			local service = setup()
			local player = fakePlayer(1)
			service:playerAdded(player)
			DataRuntime.matchStarted({ player })
			shoot(player, 2)
			expect((next(DataRuntime.matchFinished({ matchId = "m1", finishers = { player } })))).toBe(nil) -- 2 shots: idle
			DataRuntime.matchStarted({ player })
			shoot(player, 3)
			local first = DataRuntime.matchFinished({ matchId = "m2", finishers = { player }, winner = player })
			expect(first[player].brainCells).toBe(50)
			expect(first[player].packsGained).toBe(1)
			DataRuntime.matchStarted({ player })
			shoot(player, 3)
			expect((next(DataRuntime.matchFinished({ matchId = "m3", finishers = { player }, winner = player })))).toBe(
				nil
			)
		end
	)

	it("pays the streak bonus from the server's hook, and only for that match (#314)", function()
		local service = setup()
		local a, b = fakePlayer(1), fakePlayer(2)
		service:playerAdded(a)
		service:playerAdded(b)
		DataRuntime.matchStarted({ a, b })
		shoot(a, 3)
		shoot(b, 3)
		DataRuntime.streakKnockout(a)
		DataRuntime.streakKnockout(a)
		local first = DataRuntime.matchFinished({ matchId = "m1", finishers = { a, b }, winner = a })
		expect(first[a].streakBonus).toBe(4)
		expect(first[b].streakBonus).toBe(0)
		expect((DataRuntime.get(a) :: ProfileSchema.PlayerData).brainCells).toBe(54)

		DataRuntime.matchStarted({ a, b })
		shoot(a, 3)
		shoot(b, 3)
		local second = DataRuntime.matchFinished({ matchId = "m2", finishers = { a, b } })
		expect(second[a].streakBonus).toBe(0)
	end)

	it("counts the matches started, with or without player data (#314: streaks start over with each)", function()
		local before = DataRuntime.matchesStarted()
		DataRuntime.matchStarted({})
		expect(DataRuntime.matchesStarted()).toBe(before + 1)
		setup()
		DataRuntime.matchStarted({})
		DataRuntime.roundFinished({})
		expect(DataRuntime.matchesStarted()).toBe(before + 2)
	end)

	it("counts each match's activity on its own: a new match starts from zero", function()
		local service = setup()
		local a, b = fakePlayer(1), fakePlayer(2)
		service:playerAdded(a)
		service:playerAdded(b)
		DataRuntime.matchStarted({ a, b })
		shoot(a, 3)
		shoot(b, 3)
		DataRuntime.matchFinished({ matchId = "m1", finishers = { a, b } })
		DataRuntime.matchStarted({ a, b })
		shoot(a, 3)
		local second = DataRuntime.matchFinished({ matchId = "m2", finishers = { a, b } })
		expect((next(second))).toBe(nil) -- b was idle in match 2, so only 1 human took part
	end)

	it("gives a finisher who wasn't in matchStarted no activity from an earlier match", function()
		local service = setup()
		local a, b, late = fakePlayer(1), fakePlayer(2), fakePlayer(3)
		for _, p in { a, b, late } do
			service:playerAdded(p)
		end
		DataRuntime.matchStarted({ a, b, late })
		shoot(a, 3)
		shoot(b, 3)
		shoot(late, 3)
		-- `late` drops out of match A without leaving the server, so A pays only a and b and `late`'s count stays.
		DataRuntime.matchFinished({ matchId = "A", finishers = { a, b } })
		DataRuntime.matchStarted({ a, b })
		shoot(a, 3)
		-- `late` turns up in B's finishers without being in B's start roster.
		local granted = DataRuntime.matchFinished({ matchId = "B", finishers = { a, b, late } })
		expect(granted[late]).toBe(nil)
		expect((next(granted))).toBe(nil) -- only a took part in B, so fewer than 2
	end)

	it("pays and counts a repeated match once", function()
		local service, logged, analytics = setup()
		local a, b = fakePlayer(1), fakePlayer(2)
		service:playerAdded(a)
		service:playerAdded(b)
		DataRuntime.matchStarted({ a, b })
		shoot(a, 3)
		shoot(b, 3)
		DataRuntime.matchFinished({ matchId = "m1", finishers = { a, b }, winner = a })
		local again = DataRuntime.matchFinished({ matchId = "m1", finishers = { a, b }, winner = a })
		expect((next(again))).toBe(nil)
		expect((DataRuntime.get(a) :: ProfileSchema.PlayerData).brainCells).toBe(50)
		analytics:playerRemoving(a)
		local custom = {}
		for _, entry in logged do
			if entry.kind == "custom" then
				table.insert(custom, entry)
			end
		end
		expect(#custom).toBe(1)
		expect(custom[1].b).toBe(1) -- MatchesPerSession counts the match once
	end)

	it("tells the warm-up when the profile has loaded", function()
		local service = setup()
		local player = fakePlayer(1)
		local results = {}
		DataRuntime.whenLoaded(player, function(loaded)
			table.insert(results, loaded)
		end)
		service:playerAdded(player)
		expect(results).toEqual({ true })
	end)

	it("saves the warm-up flag", function()
		local service = setup()
		local player = fakePlayer(1)
		service:playerAdded(player)
		expect(DataRuntime.markWarmupSeen(player)).toBe(true)
		expect((DataRuntime.get(player) :: ProfileSchema.PlayerData).seenWarmup).toBe(true)
	end)

	-- SeenWarmup (#24): the main menu's Practice Range card wears NEW while the Player attribute is not true.
	describe("SeenWarmup", function()
		it("publishes the saved flag once the save is loaded", function()
			local fresh = setup()
			local newcomer = fakePlayer(1)
			fresh:playerAdded(newcomer)
			DataRuntime.publishWarmup(newcomer)
			expect(newcomer:GetAttribute("SeenWarmup")).toBe(false)

			local seen = ProfileSchema.template()
			seen.seenWarmup = true
			local returning = setup(seen)
			local veteran = fakePlayer(2)
			returning:playerAdded(veteran)
			DataRuntime.publishWarmup(veteran)
			expect(veteran:GetAttribute("SeenWarmup")).toBe(true)
		end)

		it("leaves the attribute unset while the save isn't loaded, so the menu doesn't guess", function()
			setup()
			local player = fakePlayer(1)
			DataRuntime.publishWarmup(player)
			expect(player:GetAttribute("SeenWarmup")).toBe(nil)
		end)

		it("shows the flag as soon as it is saved (the first range visit)", function()
			local service = setup()
			local player = fakePlayer(1)
			service:playerAdded(player)
			DataRuntime.publishWarmup(player)
			DataRuntime.markWarmupSeen(player)
			expect(player:GetAttribute("SeenWarmup")).toBe(true)
		end)

		it("saves the flag for every finisher of a match, paid or not", function()
			local service = setup()
			local a, b = fakePlayer(1), fakePlayer(2)
			service:playerAdded(a)
			service:playerAdded(b)
			DataRuntime.matchStarted({ a, b })
			-- nobody fired, so the match pays nothing, but both finished it
			local granted = DataRuntime.matchFinished({ matchId = "m1", finishers = { a, b } })
			expect((next(granted))).toBe(nil)
			for _, player in { a, b } do
				expect((DataRuntime.get(player) :: ProfileSchema.PlayerData).seenWarmup).toBe(true)
				expect(player:GetAttribute("SeenWarmup")).toBe(true)
			end
		end)

		it("saves nothing for a finisher whose save isn't loaded", function()
			local service = setup()
			local loaded, missing = fakePlayer(1), fakePlayer(2)
			service:playerAdded(loaded)
			DataRuntime.matchFinished({ matchId = "m1", finishers = { loaded, missing } })
			expect(missing:GetAttribute("SeenWarmup")).toBe(nil)
			expect(loaded:GetAttribute("SeenWarmup")).toBe(true)
		end)
	end)

	it(
		"gives a loaded player's deck to play, and answers SaveDeck requests with the server's verdict (#104)",
		function()
			local service = setup()
			local player = fakePlayer(1)
			service:playerAdded(player)
			local starter = DataRuntime.deckFor(player) :: { string }
			expect(#starter).toBe(25)

			-- 25 cards, 51 Aura
			local overCap = {}
			for _, pair in
				{
					{ "BubbleWrapArmor", 3 },
					{ "MewingStreak", 3 },
					{ "TripleJump", 3 },
					{ "FastHands", 3 },
					{ "VampireFangs", 3 },
					{ "RocketNoodles", 3 },
					{ "SauceTrail", 2 },
					{ "Zoomies", 3 },
					{ "ExtraCrispy", 2 },
				} :: { { any } }
			do
				for _ = 1, pair[2] do
					table.insert(overCap, pair[1])
				end
			end
			expect(DataRuntime.saveDeckRequest(player, { slot = 1, cards = overCap }, 1)).toEqual({
				ok = false,
				reason = "OverAuraCap",
			})

			local unknown = table.clone(starter)
			unknown[1] = "NotACard"
			expect(DataRuntime.saveDeckRequest(player, { slot = 1, cards = unknown }, 2)).toEqual({
				ok = false,
				reason = "UnknownCard",
				cardId = "NotACard",
			})
			expect(DataRuntime.deckFor(player)).toEqual(starter)

			local swapped = table.clone(starter)
			table.sort(swapped)
			expect(DataRuntime.saveDeckRequest(player, { slot = 1, cards = swapped }, 3)).toEqual({ ok = true })
			expect(DataRuntime.saveDeckRequest(player, "junk", 3)).toEqual({ ok = false, reason = "BadPayload" })
		end
	)
end)

describe("DataRuntime packs (#107)", function()
	afterEach(function()
		DataRuntime.reset()
	end)

	it("gives a loaded player's card levels and refuses OpenPack with no pack, or with something sent", function()
		local service = setup()
		local player = fakePlayer(1)
		service:playerAdded(player)
		expect((DataRuntime.cardLevels(player) :: any).Zoomies).toBe(1)
		expect(DataRuntime.openPackRequest(player, nil, 1)).toEqual({ ok = false, reason = "NoPacks", packs = 0 })
		expect(DataRuntime.openPackRequest(player, { count = 1 }, 1)).toEqual({ ok = false, reason = "BadPayload" })
	end)

	it("logs a PackOpened analytics event for an opened pack only, not for a refusal", function()
		local saved = ProfileSchema.template()
		saved.packs = 1
		local service, logged = setup(saved)
		local player = fakePlayer(1)
		service:playerAdded(player)
		expect((DataRuntime.openPackRequest(player, nil, 1) :: any).ok).toBe(true)
		expect((DataRuntime.openPackRequest(player, nil, 2) :: any).reason).toBe("NoPacks")
		local opened = 0
		for _, entry in logged do
			if entry.kind == "custom" and entry.a == "PackOpened" then
				opened += entry.b
			end
		end
		expect(opened).toBe(1)
	end)
end)

-- Three servers one after the other, each with its own DataService and Analytics (#24). The save is all they share, and
-- it goes through JSON here as it does in a DataStore.
describe("DataRuntime over a Practice Range trip (#24)", function()
	afterEach(function()
		DataRuntime.reset()
	end)

	local function newWorld(): World
		local save: string? = nil
		local sessions = 0
		return {
			logged = {},
			trip = false,
			store = {
				StartSessionAsync = function()
					sessions += 1
					local profile = fakeProfile(if save then HttpService:JSONDecode(save) else nil)
					profile.SessionLoadCount = sessions
					local lastSave: ((reason: string) -> ())? = nil
					profile.OnLastSave = {
						Connect = function(_self: any, listener: (reason: string) -> ())
							lastSave = listener
							return {}
						end,
					}
					profile.EndSession = function()
						if lastSave then
							lastSave("Manual")
						end
						save = HttpService:JSONEncode(profile.Data)
					end
					return profile
				end,
			},
		}
	end

	it("counts a new player who goes to the range first like anyone else, their practice shots left out", function()
		local world = newWorld()
		local player = fakePlayer(1)
		setup(nil, world):playerAdded(player) -- the main place
		world.trip = true
		DataRuntime.playerRemoving(player)

		setup(nil, world):playerAdded(player) -- the range
		DataRuntime.setPractice()
		shoot(player, 5)
		DataRuntime.playerRemoving(player)
		DataRuntime.reset()

		setup(nil, world):playerAdded(player) -- back in the main place
		DataRuntime.playPressed(player)
		DataRuntime.matchStarted({ player })
		expect(stepsOf(world.logged, player)).toEqual({ 1, 2, 3 })
		shoot(player, 3)
		DataRuntime.roundFinished({ player })
		DataRuntime.matchFinished({ matchId = "m1", finishers = { player } })
		DataRuntime.matchStarted({ player })
		world.trip = false
		DataRuntime.playerRemoving(player)

		expect(stepsOf(world.logged, player)).toEqual({ 1, 2, 3, 4, 5, 6, 7 })
		local matches = {}
		for _, entry in world.logged do
			if entry.kind == "custom" then
				table.insert(matches, `{entry.a} {entry.b}`)
			end
		end
		expect(matches).toEqual({ "MatchesPerSession 1" })
	end)
end)

return nil
