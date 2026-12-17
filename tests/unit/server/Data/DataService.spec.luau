--!strict
-- DataService (#21) on a fake ProfileStore: what happens on each load outcome, on leave, when a session ends because
-- another server took it or the server shuts down, and when match rewards are granted. Test runs have no real
-- players or DataStores, so players are stand-ins and the store hands out fake profiles that record what was done to
-- them. ProfileStore itself (session lock, autosave, BindToClose) is checked by hand in Studio (the live save checks
-- issue).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local DataService = require(ServerScriptService.Server.Data.DataService)
local Config = require(ReplicatedStorage.Shared.Config)
local ProfileSchema = require(ServerScriptService.Server.Data.ProfileSchema)
local Rewards = require(ServerScriptService.Server.Data.Rewards)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local RULES: Rewards.Rules = {
	MinHumanFinishers = 2,
	LoserShare = 0.7,
	WinXp = 100,
	WinBrainCells = 50,
	XpLevelBase = 200,
	XpLevelStep = 100,
	MinActiveShots = 3,
	MinActiveDamage = 1,
}

local function fakePlayer(userId: number): Player
	return ({ Name = `P{userId}`, UserId = userId } :: any) :: Player
end

type FakeProfile = {
	Data: any,
	SessionLoadCount: number,
	active: boolean,
	ended: number,
	saves: number,
	userIds: { number },
	endListeners: { () -> () },
	lastSaveListeners: { (reason: string) -> () },
	IsActive: (self: FakeProfile) -> boolean,
	EndSession: (self: FakeProfile) -> (),
	AddUserId: (self: FakeProfile, userId: number) -> (),
	Save: (self: FakeProfile) -> (),
	OnSessionEnd: any,
	OnLastSave: any,
	finish: (self: FakeProfile, reason: string?) -> (),
}

local function fakeProfile(data: any, loadCount: number): FakeProfile
	local profile = {} :: FakeProfile
	profile.Data = data
	profile.SessionLoadCount = loadCount
	profile.active = true
	profile.ended = 0
	profile.saves = 0
	profile.userIds = {}
	profile.endListeners = {}
	profile.lastSaveListeners = {}
	function profile.IsActive(self: FakeProfile)
		return self.active
	end
	-- How ProfileStore ends a session (SaveProfileAsync): OnLastSave with the reason, then OnSessionEnd. A session
	-- lost to another server without a message has no last save: `reason` nil.
	function profile.finish(self: FakeProfile, reason: string?)
		if not self.active then
			return
		end
		if reason then
			for _, listener in self.lastSaveListeners do
				listener(reason)
			end
		end
		self.active = false
		for _, listener in self.endListeners do
			listener()
		end
	end
	function profile.EndSession(self: FakeProfile)
		self.ended += 1
		self:finish("Manual")
	end
	function profile.AddUserId(self: FakeProfile, userId: number)
		table.insert(self.userIds, userId)
	end
	function profile.Save(self: FakeProfile)
		self.saves += 1
	end
	profile.OnSessionEnd = {
		Connect = function(_self: any, listener: () -> ())
			table.insert(profile.endListeners, listener)
			return {}
		end,
	}
	profile.OnLastSave = {
		Connect = function(_self: any, listener: (reason: string) -> ())
			table.insert(profile.lastSaveListeners, listener)
			return {}
		end,
	}
	return profile
end

type Setup = {
	service: DataService.DataService,
	-- What the store returns for each key: saved data, "nil" (load failed), "error" (StartSessionAsync throws) or
	-- "hang" (keeps retrying, as during an outage, until Cancel returns true).
	saved: { [string]: any },
	profiles: { [string]: FakeProfile },
	requests: { { key: string, cancel: () -> boolean } },
	kicked: { [Player]: string },
	left: { [Player]: boolean },
	loaded: { { player: Player, isNew: boolean } },
	earned: { { player: Player, amount: number, balance: number } },
	activity: { [Player]: { shots: number, damage: number } },
	onStart: { fn: ((key: string) -> ())? },
	clock: { now: number },
}

local function setup(): Setup
	local s = {
		saved = {},
		profiles = {},
		requests = {},
		kicked = {},
		left = {},
		loaded = {},
		earned = {},
		activity = {},
		onStart = {},
		clock = { now = 0 },
	} :: Setup
	local store = {
		StartSessionAsync = function(_self: any, key: string, params: { Cancel: () -> boolean }): FakeProfile?
			table.insert(s.requests, { key = key, cancel = params.Cancel })
			if s.onStart.fn then
				s.onStart.fn(key)
			end
			local saved = s.saved[key]
			if saved == "error" then
				error("already loaded in this session")
			elseif saved == "nil" then
				return nil
			elseif saved == "hang" then
				-- ProfileStore retries a failing DataStore until Cancel says stop (bounded here so a broken Cancel
				-- fails the spec instead of hanging the run).
				for _ = 1, 1000 do
					if params.Cancel() then
						return nil
					end
					s.clock.now += 10
				end
				error("the load was never cancelled")
			end
			local profile = fakeProfile(saved or ProfileSchema.template(), if saved then 5 else 1)
			s.profiles[key] = profile
			return profile
		end,
	}
	s.service = DataService.new({
		store = store :: any,
		rules = RULES,
		kick = function(player: Player, message: string)
			s.kicked[player] = message
		end,
		isInGame = function(player: Player)
			return not s.left[player]
		end,
		activityOf = function(player: Player)
			return s.activity[player] or { shots = 10, damage = 0 }
		end,
		clock = function()
			return s.clock.now
		end,
		onLoaded = function(player: Player, isNew: boolean)
			table.insert(s.loaded, { player = player, isNew = isNew })
		end,
		onBrainCellsEarned = function(player: Player, amount: number, balance: number)
			table.insert(s.earned, { player = player, amount = amount, balance = balance })
		end,
	})
	return s
end

local function dataOf(s: Setup, player: Player): ProfileSchema.PlayerData
	return s.service:get(player) :: ProfileSchema.PlayerData
end

describe("DataService loading", function()
	it("starts a session keyed Player_<UserId>, links the UserId and serves the data", function()
		local s = setup()
		local player = fakePlayer(42)
		s.service:playerAdded(player)
		expect(s.requests[1].key).toBe("Player_42")
		local profile = s.profiles.Player_42
		expect(profile.userIds).toEqual({ 42 })
		expect(s.service:isLoaded(player)).toBe(true)
		expect(s.service:get(player)).toEqual((select(2, ProfileSchema.prepare(ProfileSchema.template()))))
		expect(s.kicked[player]).toBe(nil)
		expect(s.loaded).toEqual({ { player = player, isNew = true } })
	end)

	it("reports a returning player as not new and keeps their saved progress", function()
		local s = setup()
		local player = fakePlayer(7)
		s.saved.Player_7 = { schema = 1, level = 3, xp = 20, brainCells = 400, cosmetics = {} }
		s.service:playerAdded(player)
		local data = dataOf(s, player)
		expect(data.level).toBe(3)
		expect(data.brainCells).toBe(400)
		expect(data.seenWarmup).toBe(false) -- filled in: saved before the field existed
		expect(s.loaded[1].isNew).toBe(false)
	end)

	it("hands out a copy, so callers can't change the saved data behind DataService's back", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		local copy = dataOf(s, player)
		copy.brainCells = 999999
		expect(dataOf(s, player).brainCells).toBe(0)
	end)

	it("kicks the player and keeps no data when the load fails or errors, so nothing can save over it", function()
		for _, outcome in { "nil", "error" } do
			local s = setup()
			local player = fakePlayer(5)
			s.saved.Player_5 = outcome
			s.service:playerAdded(player)
			expect(s.kicked[player]).toBe(DataService.Messages.LoadFailed)
			expect(s.service:isLoaded(player)).toBe(false)
			expect(s.service:get(player)).toBe(nil)
			expect(#s.loaded).toBe(0)
		end
	end)

	it(
		"gives up after the load deadline during an outage and kicks, instead of a silent player who never saves",
		function()
			local s = setup()
			local player = fakePlayer(5)
			s.saved.Player_5 = "hang"
			s.service:playerAdded(player)
			expect(s.clock.now >= DataService.LOAD_TIMEOUT_SECONDS).toBe(true)
			expect(s.clock.now <= DataService.LOAD_TIMEOUT_SECONDS + 10).toBe(true)
			expect(s.kicked[player]).toBe(DataService.Messages.LoadFailed)
			expect(s.service:isLoaded(player)).toBe(false)
		end
	)

	it("doesn't cancel a load before the deadline for a player still in the game", function()
		local s = setup()
		local player = fakePlayer(3)
		s.service:playerAdded(player)
		expect(s.requests[1].cancel()).toBe(false)
		s.clock.now = DataService.LOAD_TIMEOUT_SECONDS - 1
		expect(s.requests[1].cancel()).toBe(false)
		s.clock.now = DataService.LOAD_TIMEOUT_SECONDS + 1
		expect(s.requests[1].cancel()).toBe(true)
	end)

	it("ends the session unchanged and kicks when the profile is from a newer version", function()
		local s = setup()
		local player = fakePlayer(9)
		local saved = { schema = ProfileSchema.CURRENT + 1, brainCells = 10, newField = "kept" }
		local before = table.clone(saved)
		s.saved.Player_9 = saved
		s.service:playerAdded(player)
		local profile = s.profiles.Player_9
		expect(profile.ended).toBe(1)
		expect(profile.Data).toEqual(before) -- the data ProfileStore writes back is what was loaded
		expect(s.kicked[player]).toBe(DataService.Messages.NewerVersion)
		expect(s.service:isLoaded(player)).toBe(false)
	end)

	it(
		"ends the session unchanged and kicks with a message that doesn't promise a rejoin helps on invalid data",
		function()
			local s = setup()
			local player = fakePlayer(9)
			local saved = { schema = 1, brainCells = -3 }
			s.saved.Player_9 = saved
			s.service:playerAdded(player)
			local profile = s.profiles.Player_9
			expect(profile.ended).toBe(1)
			expect(profile.Data).toEqual({ schema = 1, brainCells = -3 })
			expect(s.kicked[player]).toBe(DataService.Messages.NeedsRepair)
			expect((string.find(string.lower(DataService.Messages.NeedsRepair), "rejoin", 1, true))).toBe(nil)
		end
	)

	it("cancels the load for a player who left, and ends a session that loaded after they left", function()
		local s = setup()
		local player = fakePlayer(3)
		s.onStart.fn = function()
			s.left[player] = true
		end
		s.service:playerAdded(player)
		expect(s.requests[1].cancel()).toBe(true)
		expect(s.profiles.Player_3.ended).toBe(1)
		expect(s.service:isLoaded(player)).toBe(false)
		expect(s.kicked[player]).toBe(nil)
		expect(#s.loaded).toBe(0)
	end)

	it("loads a player once even if playerAdded runs twice", function()
		local s = setup()
		local player = fakePlayer(4)
		s.service:playerAdded(player)
		s.service:playerAdded(player)
		expect(#s.requests).toBe(1)
	end)
end)

describe("DataService.whenLoaded", function()
	it("calls back with true right away for a loaded player", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		local results = {}
		s.service:whenLoaded(player, function(loaded)
			table.insert(results, loaded)
		end)
		expect(results).toEqual({ true })
	end)

	it("waits for a load in progress, then calls back once with the outcome", function()
		local cases: { { saved: string?, expected: boolean } } = {
			{ saved = nil, expected = true },
			{ saved = "nil", expected = false },
		}
		for _, case in cases do
			local s = setup()
			local player = fakePlayer(1)
			s.saved.Player_1 = case.saved
			local results = {}
			s.onStart.fn = function()
				s.service:whenLoaded(player, function(loaded)
					table.insert(results, loaded)
				end)
				expect(#results).toBe(0)
			end
			s.service:playerAdded(player)
			expect(results).toEqual({ case.expected })
		end
	end)

	it("calls back false for a refused profile and for a player who leaves before loading", function()
		local s = setup()
		local refused, leaver = fakePlayer(1), fakePlayer(2)
		s.saved.Player_1 = { schema = 1, brainCells = -1 }
		local results: { [Player]: boolean } = {}
		s.service:whenLoaded(refused, function(loaded)
			results[refused] = loaded
		end)
		s.service:whenLoaded(leaver, function(loaded)
			results[leaver] = loaded
		end)
		s.service:playerAdded(refused)
		s.left[leaver] = true
		s.service:playerRemoving(leaver)
		expect(results[refused]).toBe(false)
		expect(results[leaver]).toBe(false)
	end)
end)

describe("DataService.whenLoaded after leaving", function()
	it("calls back false for a player whose playerRemoving already ran, and keeps nothing for them", function()
		local s = setup()
		local loaded, neverLoaded = fakePlayer(1), fakePlayer(2)
		s.service:playerAdded(loaded)
		-- Another PlayerRemoving handler can run after DataService's, while the player is still parented to Players.
		s.service:playerRemoving(loaded)
		s.service:playerRemoving(neverLoaded)
		local results: { [Player]: boolean } = {}
		s.service:whenLoaded(loaded, function(ok)
			results[loaded] = ok
		end)
		s.service:whenLoaded(neverLoaded, function(ok)
			results[neverLoaded] = ok
		end)
		expect(results[loaded]).toBe(false)
		expect(results[neverLoaded]).toBe(false)
		expect(s.service:waitingCount()).toBe(0)
	end)
end)

describe("DataService sessions", function()
	it("ends the session (saving and releasing the lock) when the player leaves", function()
		local s = setup()
		local player = fakePlayer(11)
		s.service:playerAdded(player)
		s.left[player] = true
		s.service:playerRemoving(player)
		expect(s.profiles.Player_11.ended).toBe(1)
		expect(s.service:isLoaded(player)).toBe(false)
		expect(s.service:loadedCount()).toBe(0)
		expect(s.kicked[player]).toBe(nil)
	end)

	it("kicks the player and drops the profile when another server takes the session", function()
		for _, reason in { "External", "none" } do
			local s = setup()
			local player = fakePlayer(12)
			s.service:playerAdded(player)
			s.profiles.Player_12:finish(if reason == "none" then nil else reason)
			expect(s.kicked[player]).toBe(DataService.Messages.SessionTaken)
			expect(s.service:isLoaded(player)).toBe(false)
			expect(s.service:loadedCount()).toBe(0)
		end
	end)

	it("says the server is shutting down when the session ends for a shutdown", function()
		local s = setup()
		local player = fakePlayer(12)
		s.service:playerAdded(player)
		s.profiles.Player_12:finish("Shutdown")
		expect(s.kicked[player]).toBe(DataService.Messages.Shutdown)
		expect(s.service:isLoaded(player)).toBe(false)
	end)
end)

describe("DataService.awardMatch", function()
	local function loadAll(s: Setup, players: { Player })
		for _, player in players do
			s.service:playerAdded(player)
		end
	end

	it("grants XP and Brain Cells to every finisher, the winner in full, and saves each profile", function()
		local s = setup()
		local a, b, c = fakePlayer(1), fakePlayer(2), fakePlayer(3)
		loadAll(s, { a, b, c })
		local granted, accepted = s.service:awardMatch({ matchId = "m1", finishers = { a, b, c }, winner = b })
		expect(accepted).toBe(true)
		expect(granted[b]).toEqual({
			xp = 100,
			brainCells = 50,
			won = true,
			levelsGained = 0,
			level = 1,
			levelXp = 100,
			brainCellsTotal = 50,
		})
		expect(granted[a]).toEqual({
			xp = 70,
			brainCells = 35,
			won = false,
			levelsGained = 0,
			level = 1,
			levelXp = 70,
			brainCellsTotal = 35,
		})
		expect(dataOf(s, a).xp).toBe(70)
		expect(dataOf(s, a).brainCells).toBe(35)
		expect(dataOf(s, b).brainCells).toBe(50)
		expect(s.profiles.Player_1.saves).toBe(1)
		expect(s.profiles.Player_2.saves).toBe(1)
		expect(#s.earned).toBe(3)
	end)

	it("levels players up with the XP carried over and reports the level-up", function()
		local s = setup()
		local a, b = fakePlayer(1), fakePlayer(2)
		s.saved.Player_1 = { schema = 1, level = 1, xp = 150, brainCells = 0, cosmetics = {} }
		loadAll(s, { a, b })
		local granted = s.service:awardMatch({ matchId = "m1", finishers = { a, b }, winner = a })
		expect(granted[a].levelsGained).toBe(1)
		expect(granted[a].level).toBe(2)
		expect(granted[a].levelXp).toBe(50)
		expect(dataOf(s, a).level).toBe(2)
		expect(dataOf(s, a).xp).toBe(50)
	end)

	it("pays a match once: a repeated match id grants nothing and saves nothing", function()
		local s = setup()
		local a, b = fakePlayer(1), fakePlayer(2)
		loadAll(s, { a, b })
		s.service:awardMatch({ matchId = "m1", finishers = { a, b }, winner = a })
		local again, accepted = s.service:awardMatch({ matchId = "m1", finishers = { a, b }, winner = a })
		expect(accepted).toBe(false)
		expect((next(again))).toBe(nil)
		expect(dataOf(s, a).brainCells).toBe(50)
		expect(s.profiles.Player_1.saves).toBe(1)
		expect(#s.earned).toBe(2)
		local other = s.service:awardMatch({ matchId = "m2", finishers = { a, b }, winner = a })
		expect(other[a]).never.toBe(nil)
	end)

	it("pays a match once even if a second call for it comes in while the first is still granting", function()
		local s = setup()
		local a, b = fakePlayer(1), fakePlayer(2)
		loadAll(s, { a, b })
		local inner: { [Player]: any }? = nil
		local service = s.service
		-- The first grant's callback runs before awardMatch returns: a nested call for the same match must pay nothing.
		local calls = 0
		local deps = (service :: any)._deps
		deps.onBrainCellsEarned = function()
			calls += 1
			if calls == 1 then
				inner = service:awardMatch({ matchId = "m1", finishers = { a, b }, winner = a })
			end
		end
		service:awardMatch({ matchId = "m1", finishers = { a, b }, winner = a })
		expect(inner).toEqual({})
		expect(dataOf(s, a).brainCells).toBe(50)
		expect(dataOf(s, b).brainCells).toBe(35)
	end)

	it("refuses a match id that isn't a short non-empty string, paying nothing", function()
		local s = setup()
		local a, b = fakePlayer(1), fakePlayer(2)
		loadAll(s, { a, b })
		local bads: { any } = { "", string.rep("x", 101), 5, false }
		for i = 1, #bads + 1 do
			local bad = bads[i] -- the last one is nil
			local granted, accepted = s.service:awardMatch({ matchId = bad, finishers = { a, b }, winner = a })
			expect(accepted).toBe(false)
			expect((next(granted))).toBe(nil)
		end
		expect(dataOf(s, a).brainCells).toBe(0)
	end)

	it("keeps a bounded number of paid match ids", function()
		local s = setup()
		local a, b = fakePlayer(1), fakePlayer(2)
		loadAll(s, { a, b })
		for i = 1, DataService.PAID_MATCH_MEMORY + 20 do
			s.service:awardMatch({ matchId = `m{i}`, finishers = { a, b }, winner = nil })
		end
		expect(s.service:paidMatchCount()).toBe(DataService.PAID_MATCH_MEMORY)
		-- The most recent ids are still remembered.
		local _, accepted = s.service:awardMatch({
			matchId = `m{DataService.PAID_MATCH_MEMORY + 20}`,
			finishers = { a, b },
		})
		expect(accepted).toBe(false)
	end)

	it("pays only finishers who took part, and an idle finisher doesn't count toward the 2", function()
		local s = setup()
		local a, b, c = fakePlayer(1), fakePlayer(2), fakePlayer(3)
		loadAll(s, { a, b, c })
		s.activity[c] = { shots = 0, damage = 0 }
		local granted = s.service:awardMatch({ matchId = "m1", finishers = { a, b, c }, winner = a })
		expect(granted[a]).never.toBe(nil)
		expect(granted[b]).never.toBe(nil)
		expect(granted[c]).toBe(nil)
		s.activity[b] = { shots = 0, damage = 0 }
		local alone = s.service:awardMatch({ matchId = "m2", finishers = { a, b, c }, winner = a })
		expect((next(alone))).toBe(nil)
	end)

	it("pays nothing when fewer than 2 humans finish", function()
		local s = setup()
		local a = fakePlayer(1)
		loadAll(s, { a })
		local granted = s.service:awardMatch({ matchId = "m1", finishers = { a }, winner = a })
		expect((next(granted))).toBe(nil)
		expect(dataOf(s, a).brainCells).toBe(0)
		expect(s.profiles.Player_1.saves).toBe(0)
		expect(#s.earned).toBe(0)
	end)

	it("doesn't count players who already left as finishers", function()
		local s = setup()
		local a, b = fakePlayer(1), fakePlayer(2)
		loadAll(s, { a, b })
		s.left[b] = true
		local granted = s.service:awardMatch({ matchId = "m1", finishers = { a, b }, winner = a })
		expect((next(granted))).toBe(nil)
	end)

	it("pays every finisher the loser's share when no human won, or the winner isn't a finisher", function()
		local s = setup()
		local a, b, c = fakePlayer(1), fakePlayer(2), fakePlayer(3)
		loadAll(s, { a, b, c })
		local botWon = s.service:awardMatch({ matchId = "m1", finishers = { a, b } })
		expect(botWon[a].won).toBe(false)
		expect(botWon[b].won).toBe(false)
		s.left[c] = true
		local winnerLeft = s.service:awardMatch({ matchId = "m2", finishers = { a, b }, winner = c })
		expect(winnerLeft[a].won).toBe(false)
	end)

	it("counts a human whose profile isn't loaded toward the 2, but grants them nothing", function()
		local s = setup()
		local a, b = fakePlayer(1), fakePlayer(2)
		s.saved.Player_2 = "nil"
		loadAll(s, { a, b })
		s.kicked = {}
		local granted = s.service:awardMatch({ matchId = "m1", finishers = { a, b }, winner = b })
		expect(granted[a].brainCells).toBe(35)
		expect(granted[b]).toBe(nil)
	end)

	it("grants nothing to a profile whose session is no longer active", function()
		local s = setup()
		local a, b = fakePlayer(1), fakePlayer(2)
		loadAll(s, { a, b })
		s.profiles.Player_2.active = false -- e.g. the server is shutting down and ProfileStore released it
		local granted = s.service:awardMatch({ matchId = "m1", finishers = { a, b }, winner = a })
		expect(granted[a]).never.toBe(nil)
		expect(granted[b]).toBe(nil)
		expect(s.profiles.Player_2.saves).toBe(0)
	end)
end)

describe("DataService.markWarmupSeen", function()
	it("sets the saved flag for a loaded player", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		expect(s.service:markWarmupSeen(player)).toBe(true)
		expect(dataOf(s, player).seenWarmup).toBe(true)
	end)

	it("returns false for a player with no loaded profile", function()
		local s = setup()
		expect(s.service:markWarmupSeen(fakePlayer(1))).toBe(false)
	end)
end)

-- Decks (#104) ----------------------------------------------------------------------------------------------------

-- `n` copies of each id in `counts`.
local function deckOf(counts: { { any } }): { string }
	local cards = {}
	for _, pair in counts do
		for _ = 1, pair[2] do
			table.insert(cards, pair[1])
		end
	end
	return cards
end

-- A legal 25-card deck (29 Aura) that isn't the starter deck, in no particular order.
local CUSTOM = deckOf({
	{ "Zoomies", 3 },
	{ "BananaDrop", 3 },
	{ "ExtraCrispy", 3 },
	{ "MoonShoes", 3 },
	{ "ThiccSkin", 3 },
	{ "SpamClicker", 3 },
	{ "BiggerMag", 3 },
	{ "FastHands", 2 },
	{ "VampireFangs", 2 },
})

-- 25 cards, 51 Aura.
local OVER_CAP = deckOf({
	{ "BubbleWrapArmor", 3 },
	{ "MewingStreak", 3 },
	{ "TripleJump", 3 },
	{ "FastHands", 3 },
	{ "VampireFangs", 3 },
	{ "RocketNoodles", 3 },
	{ "SauceTrail", 2 },
	{ "Zoomies", 3 },
	{ "ExtraCrispy", 2 },
})

local function sorted(cards: { string }): { string }
	local copy = table.clone(cards)
	table.sort(copy)
	return copy
end

local function starterDeck(s: Setup, player: Player): { string }
	return dataOf(s, player).decks[1].cards
end

describe("DataService.deckFor", function()
	it("plays a new player's starter deck", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		local cards = s.service:deckFor(player) :: { string }
		expect(#cards).toBe(Config.Deck.MinCards)
		expect(cards).toEqual(starterDeck(s, player))
	end)

	it("plays the saved deck when it is legal", function()
		local s = setup()
		local player = fakePlayer(2)
		s.saved.Player_2 = { schema = 2, decks = { { cards = sorted(CUSTOM) } } }
		s.service:playerAdded(player)
		expect(s.service:deckFor(player)).toEqual(sorted(CUSTOM))
	end)

	it("plays an Auto Build deck for a saved deck the rules refuse now, and keeps the saved one unchanged", function()
		local illegal: { { string } } = {
			{ "Zoomies", "Zoomies", "ExtraCrispy" }, -- too few, e.g. after a card was removed
			OVER_CAP, -- over the cap, e.g. after a rarity or cap change
			(function()
				local cards = sorted(CUSTOM)
				cards[1] = "RetiredCard" -- a card the catalog no longer has
				return cards
			end)(),
		}
		for _, cards in illegal do
			local s = setup()
			local player = fakePlayer(3)
			s.saved.Player_3 = { schema = 2, decks = { { cards = table.clone(cards) } } }
			s.service:playerAdded(player)
			expect(s.service:isLoaded(player)).toBe(true)
			local playing = s.service:deckFor(player) :: { string }
			expect(#playing).toBe(Config.Deck.MinCards)
			expect(playing).never.toEqual(cards)
			expect(dataOf(s, player).decks[1].cards).toEqual(cards)
		end
	end)

	it("hands out a copy, and nil for a player who isn't loaded", function()
		local s = setup()
		local player = fakePlayer(4)
		s.service:playerAdded(player)
		local cards = s.service:deckFor(player) :: { string }
		cards[1] = "Changed"
		expect(starterDeck(s, player)[1]).never.toBe("Changed")
		expect(s.service:deckFor(fakePlayer(99))).toBe(nil)
	end)
end)

describe("DataService.saveDeck", function()
	it("saves a legal deck sorted, without changing the list it was given", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		local cards = table.clone(CUSTOM)
		local ok, reason, cardId = s.service:saveDeck(player, 1, cards)
		expect(ok).toBe(true)
		expect(reason).toBe(nil)
		expect(cardId).toBe(nil)
		expect(dataOf(s, player).decks).toEqual({ { cards = sorted(CUSTOM) } })
		expect(cards).toEqual(CUSTOM)
		expect(s.service:deckFor(player)).toEqual(sorted(CUSTOM))
	end)

	it("refuses 51 Aura and a card the player can't own, keeping the saved deck", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		local before = starterDeck(s, player)

		local ok, reason = s.service:saveDeck(player, 1, OVER_CAP)
		expect(ok).toBe(false)
		expect(reason).toBe("OverAuraCap")

		local cards = table.clone(CUSTOM)
		cards[1] = "NotACard"
		local ok2, reason2, cardId2 = s.service:saveDeck(player, 1, cards)
		expect(ok2).toBe(false)
		expect(reason2).toBe("UnknownCard")
		expect(cardId2).toBe("NotACard")

		expect(starterDeck(s, player)).toEqual(before)
	end)

	it("refuses with NotLoaded when there is no active session", function()
		local s = setup()
		expect((select(2, s.service:saveDeck(fakePlayer(1), 1, CUSTOM)))).toBe("NotLoaded")

		local player = fakePlayer(2)
		s.service:playerAdded(player)
		s.profiles.Player_2.active = false
		expect((select(2, s.service:saveDeck(player, 1, CUSTOM)))).toBe("NotLoaded")
	end)

	it("refuses a slot past the saved slots with BadPayload", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		for _, slot in { 0, Config.Deck.MaxSavedDecks + 1 } do
			expect((select(2, s.service:saveDeck(player, slot, CUSTOM)))).toBe("BadPayload")
		end
	end)
end)

describe("DataService.deckState", function()
	it("gives a copy of the owned cards and saved decks, or nil when not loaded", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		local state = s.service:deckState(player) :: any
		expect(state.ownedCards).toEqual(dataOf(s, player).ownedCards)
		expect(state.decks).toEqual(dataOf(s, player).decks)
		state.decks[1].cards[1] = "Changed"
		expect(starterDeck(s, player)[1]).never.toBe("Changed")
		expect(s.service:deckState(fakePlayer(2))).toBe(nil)
	end)
end)
