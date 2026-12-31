--!strict
-- DataService (#21) on a fake ProfileStore: what happens on each load outcome, on leave, when a session ends because
-- another server took it or the server shuts down, and when match rewards are granted. Test runs have no real
-- players or DataStores, so players are stand-ins and the store hands out fake profiles that record what was done to
-- them. ProfileStore itself (session lock, autosave, BindToClose) is checked by hand in Studio (the live save checks
-- issue).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Analytics = require(ServerScriptService.Server.Data.Analytics)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local Cards = require(ReplicatedStorage.Shared.Cards)
local DataService = require(ServerScriptService.Server.Data.DataService)
local Config = require(ReplicatedStorage.Shared.Config)
local ProfileSchema = require(ServerScriptService.Server.Data.ProfileSchema)
local PackRoller = require(ServerScriptService.Server.Packs.PackRoller)
local Rewards = require(ServerScriptService.Server.Data.Rewards)
local Types = require(ReplicatedStorage.Shared.Types)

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
	FirstMatchPacks = 1,
	StreakBrainCells = 2,
	MaxStreakBrainCells = 10,
}

-- The seed of the server Random each spec's service rolls packs with (#107).
local SEED = 107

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
	loaded: { { player: Player, isNew: boolean, visit: Analytics.Visit? } },
	travelling: { [Player]: Analytics.Visit }, -- players on their way to or from the Practice Range (#24)
	epoch: { now: number }, -- os.time
	earned: { { player: Player, amount: number, balance: number, source: string } },
	activity: { [Player]: { shots: number, damage: number, streakKnockouts: number? } },
	onStart: { fn: ((key: string) -> ())? },
	clock: { now: number },
	delayed: { { seconds: number, fn: () -> () } }, -- held pack saves (#107), run by hand
}

local function setup(): Setup
	local s = {
		saved = {},
		profiles = {},
		requests = {},
		kicked = {},
		left = {},
		loaded = {},
		travelling = {},
		epoch = { now = 1_800_000_000 },
		earned = {},
		activity = {},
		onStart = {},
		clock = { now = 0 },
		delayed = {},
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
			local activity: { shots: number, damage: number, streakKnockouts: number? } = s.activity[player]
				or { shots = 10, damage = 0 }
			return {
				shots = activity.shots,
				damage = activity.damage,
				streakKnockouts = activity.streakKnockouts or 0,
			}
		end,
		clock = function()
			return s.clock.now
		end,
		rng = Random.new(SEED),
		onLoaded = function(player: Player, isNew: boolean, visit: Analytics.Visit?)
			table.insert(s.loaded, { player = player, isNew = isNew, visit = visit })
		end,
		visitToCarry = function(player: Player)
			return s.travelling[player]
		end,
		now = function()
			return s.epoch.now
		end,
		onBrainCellsEarned = function(player: Player, amount: number, balance: number, source: string)
			table.insert(s.earned, { player = player, amount = amount, balance = balance, source = source })
		end,
		delay = function(seconds: number, fn: () -> ())
			table.insert(s.delayed, { seconds = seconds, fn = fn })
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

	-- The usual order (seen on a Studio stop, #171): PlayerRemoving first, so the leave saves and the shutdown finds no
	-- session. The player can still be parented to Players while PlayerRemoving runs, so `left` stays unset here.
	it("saves on the leave and kicks nobody when a shutdown makes the player leave first", function()
		local s = setup()
		local player = fakePlayer(12)
		s.service:playerAdded(player)
		s.service:playerRemoving(player)
		expect(s.profiles.Player_12.ended).toBe(1)
		s.profiles.Player_12:finish("Shutdown")
		expect(s.kicked[player]).toBe(nil)
		expect(s.service:loadedCount()).toBe(0)
	end)

	-- The race: the player is gone, but the shutdown ends the session before PlayerRemoving reaches DataService.
	it("kicks nobody when a shutdown ends the session of a player who is already gone", function()
		local s = setup()
		local player = fakePlayer(12)
		s.service:playerAdded(player)
		s.left[player] = true
		s.profiles.Player_12:finish("Shutdown")
		expect(s.kicked[player]).toBe(nil)
		expect(s.service:loadedCount()).toBe(0)
	end)

	-- The fallback (#171): not seen on a live server yet.
	it("says the server is shutting down if a shutdown ends the session while the player is still in", function()
		local s = setup()
		local player = fakePlayer(12)
		s.service:playerAdded(player)
		s.profiles.Player_12:finish("Shutdown")
		expect(s.kicked[player]).toBe(DataService.Messages.Shutdown)
		expect(s.service:isLoaded(player)).toBe(false)
	end)
end)

-- A Practice Range trip (#24) goes on in another server, and the save is all the two share: the last save of the old
-- server holds what the visit counted so far, and the next server takes it out.
describe("DataService visits over a Practice Range trip (#24)", function()
	local VISIT: Analytics.Visit = { matches = 2, steps = { "Joined", "PressedPlay" }, events = { "FirstKnockout" } }

	local function savedAt(at: number): any
		return { at = at, matches = 2, steps = { "Joined", "PressedPlay" }, events = { "FirstKnockout" } }
	end

	it("puts the visit and the time into the last save of a player who leaves on a trip", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		s.travelling[player] = VISIT
		s.service:playerRemoving(player)
		expect(s.profiles.Player_1.ended).toBe(1)
		expect(s.profiles.Player_1.Data.visit).toEqual(savedAt(s.epoch.now))
	end)

	-- "External" was seen in the local trip checks: the next server can ask for the save before this one notices that the
	-- player went.
	for _, reason in { "External", "Shutdown" } do
		it(`puts it in too when the session ends before the player is seen leaving ({reason})`, function()
			local s = setup()
			local player = fakePlayer(1)
			s.service:playerAdded(player)
			s.travelling[player] = VISIT
			s.profiles.Player_1:finish(reason)
			expect(s.profiles.Player_1.Data.visit).toEqual(savedAt(s.epoch.now))
		end)
	end

	it("saves no visit for a player who quits", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		s.service:playerRemoving(player)
		expect(s.profiles.Player_1.Data.visit).toBe(nil)
	end)

	it("hands the visit to the next server once, and takes it out of the save", function()
		local s = setup()
		local player = fakePlayer(1)
		local saved = ProfileSchema.template() :: any
		saved.visit = savedAt(s.epoch.now - DataService.VISIT_GAP_SECONDS)
		s.saved.Player_1 = saved
		s.service:playerAdded(player)
		local visit = s.loaded[1].visit :: Analytics.Visit
		expect(visit.matches).toBe(2)
		expect(visit.steps).toEqual(VISIT.steps)
		expect(visit.events).toEqual(VISIT.events)
		expect(s.loaded[1].isNew).toBe(false)
		expect(s.profiles.Player_1.Data.visit).toBe(nil)
		s.service:playerRemoving(player) -- quits here: nothing to go on with next time
		expect(s.profiles.Player_1.Data.visit).toBe(nil)
	end)

	it("leaves the visit in the save for a player who goes before it has loaded", function()
		local s = setup()
		local player = fakePlayer(1)
		local saved = ProfileSchema.template() :: any
		saved.visit = savedAt(s.epoch.now)
		s.saved.Player_1 = saved
		s.onStart.fn = function()
			s.left[player] = true
		end
		s.service:playerAdded(player)
		expect(#s.loaded).toBe(0)
		expect(s.profiles.Player_1.Data.visit).toEqual(savedAt(s.epoch.now))
	end)

	it("drops a visit older than any trip: that player quit on the way", function()
		local s = setup()
		local player = fakePlayer(1)
		local saved = ProfileSchema.template() :: any
		saved.visit = savedAt(s.epoch.now - DataService.VISIT_GAP_SECONDS - 1)
		s.saved.Player_1 = saved
		s.service:playerAdded(player)
		expect(s.loaded[1].visit).toBe(nil)
		expect(s.profiles.Player_1.Data.visit).toBe(nil)
	end)
end)

-- A save no match has paid yet is a newcomer's (#330); this one was paid before.
local function paidBefore(): ProfileSchema.PlayerData
	local data = ProfileSchema.template()
	data.firstMatchPaid = true
	return data
end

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
			xpToNext = 200,
			brainCellsTotal = 50,
			packsGained = 1, -- everyone's first paid match (#330)
			streakBonus = 0,
		})
		expect(granted[a]).toEqual({
			xp = 70,
			brainCells = 35,
			won = false,
			levelsGained = 0,
			level = 1,
			levelXp = 70,
			xpToNext = 200,
			brainCellsTotal = 35,
			packsGained = 1, -- everyone's first paid match (#330)
			streakBonus = 0,
		})
		expect(dataOf(s, a).xp).toBe(70)
		expect(dataOf(s, a).brainCells).toBe(35)
		expect(dataOf(s, b).brainCells).toBe(50)
		expect(s.profiles.Player_1.saves).toBe(1)
		expect(s.profiles.Player_2.saves).toBe(1)
		expect(#s.earned).toBe(3)
		expect(s.earned[1].source).toBe("MatchReward")
	end)

	it("pays the streak bonus on top (#314), with its own source name and the balance after each part", function()
		local s = setup()
		local a, b = fakePlayer(1), fakePlayer(2)
		loadAll(s, { a, b })
		s.activity[b] = { shots = 10, damage = 0, streakKnockouts = 2 }
		local granted = s.service:awardMatch({ matchId = "m1", finishers = { a, b }, winner = a })
		expect(granted[a].streakBonus).toBe(0)
		expect(granted[a].brainCellsTotal).toBe(50)
		expect(granted[b].brainCells).toBe(35) -- the match's own pay stays apart
		expect(granted[b].streakBonus).toBe(4)
		expect(granted[b].brainCellsTotal).toBe(39)
		expect(dataOf(s, b).brainCells).toBe(39)
		expect(s.profiles.Player_2.saves).toBe(1)
		local ofB = {}
		for _, entry in s.earned do
			if entry.player == b then
				table.insert(ofB, `{entry.source} +{entry.amount} = {entry.balance}`)
			else
				expect(entry.source).toBe("MatchReward")
			end
		end
		expect(ofB).toEqual({ "MatchReward +35 = 35", "StreakBonus +4 = 39" })
	end)

	it("pays the streak bonus once: a repeated match id adds nothing (#314)", function()
		local s = setup()
		local a, b = fakePlayer(1), fakePlayer(2)
		loadAll(s, { a, b })
		s.activity[a] = { shots = 10, damage = 0, streakKnockouts = 9 }
		s.service:awardMatch({ matchId = "m1", finishers = { a, b }, winner = a })
		s.service:awardMatch({ matchId = "m1", finishers = { a, b }, winner = a })
		expect(dataOf(s, a).brainCells).toBe(60)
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
		expect(granted[a].xpToNext).toBe(300)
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

	it("pays nothing when fewer than 2 humans finish, past a player's first paid match", function()
		local s = setup()
		local a = fakePlayer(1)
		s.saved.Player_1 = paidBefore()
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
		s.saved.Player_1 = paidBefore()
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

-- What `player` gets for a match with only bots in it, where MinHumanFinishers alone would pay nobody.
local function award(s: Setup, matchId: string, player: Player, won: boolean?): DataService.Grant?
	local granted =
		s.service:awardMatch({ matchId = matchId, finishers = { player }, winner = if won then player else nil })
	return granted[player]
end

describe("DataService.awardMatch, the first paid match of an account (#330)", function()
	it("pays a new player's match against bots with XP, Brain Cells and one pack, in one save with the mark", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		local saved: any = nil
		local profile = s.profiles.Player_1
		function profile.Save(self: FakeProfile)
			self.saves += 1
			saved = ProfileSchema.copy(self.Data)
		end
		local granted = s.service:awardMatch({ matchId = "m1", finishers = { player } })
		expect(granted[player]).toEqual({
			xp = 70,
			brainCells = 35,
			won = false,
			levelsGained = 0,
			level = 1,
			levelXp = 70,
			xpToNext = 200,
			brainCellsTotal = 35,
			packsGained = 1,
			streakBonus = 0,
		})
		expect(profile.saves).toBe(1)
		expect({ saved.xp, saved.brainCells, saved.packs, saved.firstMatchPaid }).toEqual(
			{ 70, 35, 1, true } :: { any }
		)
	end)

	it("pays it once: not for the next match, a repeated match id, or after a rejoin on another server", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		expect(award(s, "m1", player, true)).never.toBe(nil)
		expect(award(s, "m1", player, true)).toBe(nil)
		expect(award(s, "m2", player, true)).toBe(nil)
		s.service:playerRemoving(player)

		local other = setup() -- another server: nothing remembered but the save
		other.saved.Player_1 = ProfileSchema.copy(s.profiles.Player_1.Data)
		local again = fakePlayer(1)
		other.service:playerAdded(again)
		expect(award(other, "m3", again, true)).toBe(nil)
		expect(dataOf(other, again).xp).toBe(100)
		expect(dataOf(other, again).packs).toBe(1)
	end)

	it("keeps the first match open for a player who didn't take part", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		s.activity[player] = { shots = 2, damage = 0 }
		expect(award(s, "m1", player)).toBe(nil)
		expect(dataOf(s, player).firstMatchPaid).toBe(false)
		s.activity[player] = { shots = 3, damage = 0 }
		expect((award(s, "m2", player) :: DataService.Grant).packsGained).toBe(1)
	end)

	it("adds the pack to a first match with other humans too, and to no one's later match", function()
		local s = setup()
		local new, old = fakePlayer(1), fakePlayer(2)
		s.saved.Player_2 = paidBefore()
		s.service:playerAdded(new)
		s.service:playerAdded(old)
		local granted = s.service:awardMatch({ matchId = "m1", finishers = { new, old }, winner = old })
		expect(granted[new].packsGained).toBe(1)
		expect(granted[old].packsGained).toBe(0)
		local later = s.service:awardMatch({ matchId = "m2", finishers = { new, old }, winner = old })
		expect(later[new].packsGained).toBe(0)
		expect(dataOf(s, new).packs).toBe(1)
	end)

	it("adds the pack to the ones for levels gained in the same match", function()
		local s = setup()
		local player = fakePlayer(1)
		local rules = table.clone(RULES)
		rules.WinXp = 520 -- two levels
		local deps = (s.service :: any)._deps
		deps.rules = rules
		s.service:playerAdded(player)
		local grant = award(s, "m1", player, true) :: DataService.Grant
		expect(grant.levelsGained).toBe(2)
		expect(grant.packsGained).toBe(2 * Config.Packs.PacksPerLevel + 1)
	end)

	it("gives an older save that was already paid no second first match", function()
		local s = setup()
		local player = fakePlayer(1)
		s.saved.Player_1 = { schema = 4, level = 1, xp = 70, brainCells = 35 }
		s.service:playerAdded(player)
		expect(award(s, "m1", player)).toBe(nil)
		expect(dataOf(s, player).packs).toBe(0)
	end)

	it("pays and marks nothing without an active session: a failed load, or a save released at shutdown", function()
		local s = setup()
		local failed, released = fakePlayer(1), fakePlayer(2)
		s.saved.Player_1 = "nil"
		s.service:playerAdded(failed)
		s.service:playerAdded(released)
		local profile = s.profiles.Player_2
		profile.active = false
		expect(award(s, "m1", failed)).toBe(nil)
		expect(award(s, "m2", released)).toBe(nil)
		expect({ profile.Data.xp, profile.Data.packs, profile.Data.firstMatchPaid }).toEqual({ 0, 0, false } :: { any })
		expect(profile.saves).toBe(0)
	end)
end)

-- #332: the bots go easier on them.
describe("DataService.inFirstMatch", function()
	it("is true from the load until a match pays the player, however many matches that takes", function()
		local s = setup()
		local player = fakePlayer(1)
		expect(s.service:inFirstMatch(player)).toBe(false) -- not loaded yet
		s.service:playerAdded(player)
		expect(s.service:inFirstMatch(player)).toBe(true)
		s.activity[player] = { shots = 0, damage = 0 }
		award(s, "m1", player) -- took no part: not paid
		expect(s.service:inFirstMatch(player)).toBe(true)
		s.activity[player] = { shots = 10, damage = 0 }
		award(s, "m2", player)
		expect(s.service:inFirstMatch(player)).toBe(false)
	end)

	it("is false for a player paid before, a failed load and a save that was released", function()
		local s = setup()
		local paid, failed, released = fakePlayer(1), fakePlayer(2), fakePlayer(3)
		s.saved.Player_1 = paidBefore()
		s.saved.Player_2 = "nil"
		for _, player in { paid, failed, released } do
			s.service:playerAdded(player)
		end
		s.profiles.Player_3.active = false
		expect({
			s.service:inFirstMatch(paid),
			s.service:inFirstMatch(failed),
			s.service:inFirstMatch(released),
		}).toEqual({ false, false, false })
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

-- Packs and card levels (#107) -------------------------------------------------------------------------------------

-- A schema 3 save with `packs` unopened packs and the pity count at `pity`, every card in the game at `level`, so a pack
-- holds only duplicates. `startersOnly`: just the starter cards, like a new player.
local function packSave(packs: number, pity: number, level: number?, startersOnly: boolean?): { [string]: any }
	local data = ProfileSchema.template() :: any
	data.packs = packs
	data.packPity = pity
	if not startersOnly then
		for _, card in Cards.all() do
			data.ownedCards[card.id] = {}
		end
	end
	for _, card in data.ownedCards do
		card.level = level or 1
		card.dupes = (level or 1) - 1
	end
	return data
end

describe("DataService packs (#107)", function()
	it("grants one unopened pack for each level gained in a match, and reports it", function()
		local s = setup()
		local a, b = fakePlayer(1), fakePlayer(2)
		s.saved.Player_1 = { schema = 1, level = 1, xp = 150, brainCells = 0, cosmetics = {} }
		s.saved.Player_2 = paidBefore()
		s.service:playerAdded(a)
		s.service:playerAdded(b)
		local granted = s.service:awardMatch({ matchId = "m1", finishers = { a, b }, winner = a })
		expect(granted[a].packsGained).toBe(1)
		expect(granted[b].packsGained).toBe(0)
		expect(dataOf(s, a).packs).toBe(Config.Packs.PacksPerLevel)
		expect(dataOf(s, b).packs).toBe(0)
		expect(s.service:packCount(a)).toBe(1)
		expect(s.service:packCount(fakePlayer(3))).toBe(nil)
	end)

	it(
		"opens one pack: rolls on the server, levels the cards you own, counts toward the pity pack and saves",
		function()
			local s = setup()
			local player = fakePlayer(1)
			s.saved.Player_1 = packSave(2, 0)
			s.service:playerAdded(player)
			local before = dataOf(s, player)
			local expectedIds = PackRoller.roll(before.ownedCards, 0, Random.new(SEED))

			local ok, reason, cards, packs = s.service:openPack(player)
			expect(ok).toBe(true)
			expect(reason).toBe(nil)
			expect(packs).toBe(1)
			local opened = cards :: { Types.PackCard }
			expect(#opened).toBe(Config.Packs.CardsPerPack)
			local after = dataOf(s, player)
			for i, card in opened do
				expect(card.cardId).toBe(expectedIds[i])
				expect(card.new).toBe(false)
				expect(card.level).toBe(2)
				expect(card.brainCells).toBe(0)
				expect(after.ownedCards[card.cardId]).toEqual({ level = 2, dupes = 1 })
			end
			expect(after.packs).toBe(1)
			expect(after.packPity).toBe(1)
			expect(after.brainCells).toBe(before.brainCells)
			expect(s.profiles.Player_1.saves).toBe(1)
			expect(#s.earned).toBe(0) -- no Brain Cells from this pack, so nothing to log
		end
	)

	it("makes the 10th pack the pity pack and starts counting again", function()
		local s = setup()
		local player = fakePlayer(1)
		s.saved.Player_1 = packSave(1, Config.Packs.PityEvery - 1)
		s.service:playerAdded(player)
		expect((s.service:openPack(player))).toBe(true)
		expect(dataOf(s, player).packPity).toBe(0)
	end)

	it("turns duplicates of level 5 cards into Brain Cells, keeping the level", function()
		local s = setup()
		local player = fakePlayer(1)
		s.saved.Player_1 = packSave(1, 0, Config.Packs.MaxCardLevel)
		s.service:playerAdded(player)
		local _, _, cards = s.service:openPack(player)
		for _, card in cards :: { Types.PackCard } do
			expect(card.level).toBe(Config.Packs.MaxCardLevel)
			expect(card.brainCells).toBe(Config.Packs.MaxLevelDupeBrainCells)
		end
		local total = Config.Packs.CardsPerPack * Config.Packs.MaxLevelDupeBrainCells
		expect(dataOf(s, player).brainCells).toBe(total)
		-- one analytics source for the pack, apart from match rewards
		expect(s.earned).toEqual({ { player = player, amount = total, balance = total, source = "PackDuplicate" } })
	end)

	-- The pity pack always holds a card you don't own, so this never depends on the roll.
	it("adds a card you don't own yet at level 1, with no Brain Cells for it", function()
		local s = setup()
		local player = fakePlayer(1)
		s.saved.Player_1 = packSave(1, Config.Packs.PityEvery - 1, Config.Packs.MaxCardLevel, true)
		s.service:playerAdded(player)
		local owned = dataOf(s, player).ownedCards
		local _, _, cards = s.service:openPack(player)
		local opened = cards :: { Types.PackCard }
		expect(owned[opened[1].cardId]).toBeNil()
		local total = 0
		for _, card in opened do
			local new = owned[card.cardId] == nil
			local cells = if new then 0 else Config.Packs.MaxLevelDupeBrainCells
			expect(card.new).toBe(new)
			expect(card.level).toBe(if new then 1 else Config.Packs.MaxCardLevel)
			expect(card.brainCells).toBe(cells)
			total += cells
			if new then
				expect(dataOf(s, player).ownedCards[card.cardId]).toEqual({ level = 1, dupes = 0 })
			end
		end
		expect(dataOf(s, player).brainCells).toBe(total)
	end)

	it("refuses with NoPacks and changes and saves nothing when the player has no pack", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		local before = dataOf(s, player)
		local ok, reason, cards = s.service:openPack(player)
		expect(ok).toBe(false)
		expect(reason).toBe("NoPacks")
		expect(cards).toBe(nil)
		expect(dataOf(s, player)).toEqual(before)
		expect(s.profiles.Player_1.saves).toBe(0)
	end)

	it("refuses with NotLoaded when there is no active session", function()
		local s = setup()
		expect((select(2, s.service:openPack(fakePlayer(1))))).toBe("NotLoaded")
		local player = fakePlayer(2)
		s.saved.Player_2 = packSave(3, 0)
		s.service:playerAdded(player)
		s.profiles.Player_2.active = false
		expect((select(2, s.service:openPack(player)))).toBe("NotLoaded")
		expect(dataOf(s, player).packs).toBe(3)
	end)

	it("saves the first opened pack right away and holds the next saves to one every SaveEverySeconds", function()
		local s = setup()
		local player = fakePlayer(1)
		s.saved.Player_1 = packSave(10, 0)
		s.service:playerAdded(player)
		local profile = s.profiles.Player_1
		local every = Config.Packs.SaveEverySeconds

		s.service:openPack(player)
		expect(profile.saves).toBe(1)

		s.clock.now = 1
		s.service:openPack(player)
		s.clock.now = 2
		s.service:openPack(player)
		expect(profile.saves).toBe(1) -- held
		expect(#s.delayed).toBe(1) -- one held save covers both opens
		expect(s.delayed[1].seconds).toBe(every - 1)

		s.clock.now = every
		s.delayed[1].fn()
		expect(profile.saves).toBe(2)
		expect(dataOf(s, player).packs).toBe(7) -- the held save wrote all three opens (one document)

		s.clock.now = every + 1
		s.service:openPack(player)
		expect(profile.saves).toBe(2)
		expect(#s.delayed).toBe(2)
		expect(s.delayed[2].seconds).toBe(every - 1) -- counted from the held save, not the first one

		s.clock.now = 3 * every
		s.delayed[2].fn()
		s.clock.now = 5 * every
		s.service:openPack(player)
		expect(profile.saves).toBe(4) -- long enough after the last save: right away again
		expect(#s.delayed).toBe(2)
	end)

	it("leaves a held save to the leave save, which writes every opened pack", function()
		local s = setup()
		local player = fakePlayer(1)
		s.saved.Player_1 = packSave(3, 0)
		s.service:playerAdded(player)
		local profile = s.profiles.Player_1
		s.service:openPack(player)
		s.clock.now = 1
		s.service:openPack(player)
		expect(profile.saves).toBe(1)

		s.service:playerRemoving(player)
		expect(profile.ended).toBe(1) -- EndSession saves profile.Data, which holds both opens
		expect(profile.Data.packs).toBe(1)
		expect(profile.Data.packPity).toBe(2)
		s.delayed[1].fn()
		expect(profile.saves).toBe(1) -- the held save skips an ended session

		-- back on this server: the first open saves right away again
		s.saved.Player_1 = profile.Data
		s.clock.now = 2
		s.service:playerAdded(player)
		s.service:openPack(player)
		expect(s.profiles.Player_1.saves).toBe(1)
		expect(s.profiles.Player_1).never.toBe(profile)
	end)

	it("gives each owned card's level for builds, a copy, and nil when not loaded", function()
		local s = setup()
		local player = fakePlayer(1)
		local saved = packSave(0, 0)
		saved.ownedCards.Zoomies = { level = 4, dupes = 3 }
		s.saved.Player_1 = saved
		s.service:playerAdded(player)
		local levels = s.service:cardLevels(player) :: { [string]: number }
		expect(levels.Zoomies).toBe(4)
		expect(levels.ExtraCrispy).toBe(1)
		levels.Zoomies = 1
		expect((s.service:cardLevels(player) :: any).Zoomies).toBe(4)
		expect(s.service:cardLevels(fakePlayer(2))).toBe(nil)
	end)

	-- #310 changed what Rocket Noodles does. Saves hold only its id, level and copies.
	it("keeps an owned Rocket Noodles at its level and copies", function()
		local s = setup()
		local player = fakePlayer(1)
		local saved = packSave(0, 0)
		saved.ownedCards.RocketNoodles = { level = 4, dupes = 3 }
		s.saved.Player_1 = saved
		s.service:playerAdded(player)
		expect(dataOf(s, player).ownedCards.RocketNoodles).toEqual({ level = 4, dupes = 3 })
		local build = CardBuild.new({ Cards.get("RocketNoodles") } :: any, s.service:cardLevels(player) :: any)
		expect(CardBuild.farDamageMultiplier(build, 100)).toBeCloseTo(1 + 0.45 * 1.06, 6)
	end)
end)

-- Skins (#182) ----------------------------------------------------------------------------------------------------

describe("DataService equipped skin (#182)", function()
	it('reads "" for a new player and for a save from before #182, and the pick once one is saved', function()
		local s = setup()
		local new = fakePlayer(1)
		s.service:playerAdded(new)
		expect(s.service:equippedSkin(new)).toBe("")
		local old = fakePlayer(2)
		s.saved.Player_2 = { schema = 3, level = 2, xp = 0, brainCells = 0, cosmetics = {} }
		s.service:playerAdded(old)
		expect(s.service:equippedSkin(old)).toBe("")
		local picked = fakePlayer(3)
		s.saved.Player_3 = { schema = 3, level = 1, equippedSkin = "CapyBaraBa" }
		s.service:playerAdded(picked)
		expect(s.service:equippedSkin(picked)).toBe("CapyBaraBa")
	end)

	it("writes the pick into the active session, where the autosave and the leave save keep it", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		expect(s.service:setEquippedSkin(player, "CapyBaraBa")).toBe(true)
		expect(s.service:equippedSkin(player)).toBe("CapyBaraBa")
		expect(s.profiles.Player_1.Data.equippedSkin).toBe("CapyBaraBa")
		s.service:playerRemoving(player)
		expect(s.profiles.Player_1.ended).toBe(1)
		expect(s.profiles.Player_1.Data.equippedSkin).toBe("CapyBaraBa")
	end)

	it("writes nothing without an active session, and reads nil", function()
		local s = setup()
		local player = fakePlayer(1)
		expect(s.service:setEquippedSkin(player, "CapyBaraBa")).toBe(false)
		expect(s.service:equippedSkin(player)).toBe(nil)
		s.service:playerAdded(player)
		local profile = s.profiles.Player_1
		profile.active = false -- another server took the session
		expect(s.service:setEquippedSkin(player, "CapyBaraBa")).toBe(false)
		expect(profile.Data.equippedSkin).toBe("")
	end)

	it("refuses an id the save can't hold, so a bad write never blocks the next load", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		expect(s.service:setEquippedSkin(player, string.rep("a", 65))).toBe(false)
		expect(s.service:setEquippedSkin(player, "")).toBe(false)
		expect(s.service:equippedSkin(player)).toBe("")
	end)
end)

-- Shop (#450) -----------------------------------------------------------------------------------------------------

describe("DataService equipped shop items (#450)", function()
	it("reads nothing equipped for a new player and an older save, and the saved picks once there are some", function()
		local s = setup()
		local new = fakePlayer(1)
		s.service:playerAdded(new)
		expect(s.service:equippedShopItems(new)).toEqual({})
		local old = fakePlayer(2)
		s.saved.Player_2 = { schema = 4, level = 2, equippedSkin = "CapyBaraBa" }
		s.service:playerAdded(old)
		expect(s.service:equippedShopItems(old)).toEqual({})
		local picked = fakePlayer(3)
		s.saved.Player_3 = { schema = 5, equippedShopItems = { WinCrown = "BigCheese" } }
		s.service:playerAdded(picked)
		expect(s.service:equippedShopItems(picked)).toEqual({ WinCrown = "BigCheese" })
	end)

	it("writes one slot at a time into the active session, and the leave save keeps it", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		expect(s.service:setEquippedShopItem(player, "KnockoutEffect", "PopQuiz")).toBe(true)
		expect(s.service:setEquippedShopItem(player, "WinCrown", "BigCheese")).toBe(true)
		expect(s.service:setEquippedShopItem(player, "KnockoutEffect", nil)).toBe(true)
		s.service:playerRemoving(player)
		expect(s.profiles.Player_1.ended).toBe(1)
		expect(s.profiles.Player_1.Data.equippedShopItems).toEqual({ WinCrown = "BigCheese" })
	end)

	it("hands out a copy, so nobody changes a save by accident", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		local copy = s.service:equippedShopItems(player) :: { [string]: string }
		copy.WinCrown = "BigCheese"
		expect(s.service:equippedShopItems(player)).toEqual({})
	end)

	it("writes nothing without an active session, and reads nil", function()
		local s = setup()
		local player = fakePlayer(1)
		expect(s.service:setEquippedShopItem(player, "WinCrown", "BigCheese")).toBe(false)
		expect(s.service:equippedShopItems(player)).toBe(nil)
		s.service:playerAdded(player)
		local profile = s.profiles.Player_1
		profile.active = false -- another server took the session
		expect(s.service:setEquippedShopItem(player, "WinCrown", "BigCheese")).toBe(false)
		expect(profile.Data.equippedShopItems).toEqual({})
	end)

	it("refuses a name the save can't hold, so a bad write never blocks the next load", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		expect(s.service:setEquippedShopItem(player, "WinCrown", string.rep("a", 65))).toBe(false)
		expect(s.service:setEquippedShopItem(player, "WinCrown", "")).toBe(false)
		expect(s.service:setEquippedShopItem(player, "", "BigCheese")).toBe(false)
		expect(s.service:equippedShopItems(player)).toEqual({})
	end)
end)

return nil
