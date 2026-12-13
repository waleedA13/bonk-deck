--!strict
-- DataService (#21) on a fake ProfileStore: what happens on each load outcome, on leave, on a session taken by
-- another server, and when match rewards are granted. Test runs have no real players or DataStores, so players are
-- stand-ins and the store hands out fake profiles that record what was done to them. ProfileStore itself (session
-- lock, autosave, BindToClose) is checked by hand in Studio (see the PR's manual checks).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local DataService = require(ServerScriptService.Server.Data.DataService)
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
	IsActive: (self: FakeProfile) -> boolean,
	EndSession: (self: FakeProfile) -> (),
	AddUserId: (self: FakeProfile, userId: number) -> (),
	Save: (self: FakeProfile) -> (),
	OnSessionEnd: any,
	endFromElsewhere: (self: FakeProfile) -> (),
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
	function profile.IsActive(self: FakeProfile)
		return self.active
	end
	function profile.EndSession(self: FakeProfile)
		self.ended += 1
		if self.active then
			self.active = false
			for _, listener in self.endListeners do
				listener()
			end
		end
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
	-- Another server took the session: ProfileStore ends it here without EndSession being called.
	function profile.endFromElsewhere(self: FakeProfile)
		self.active = false
		for _, listener in self.endListeners do
			listener()
		end
	end
	return profile
end

type Setup = {
	service: DataService.DataService,
	-- What the store returns for each key: a profile, nil (load failed) or "error" (StartSessionAsync throws).
	saved: { [string]: any },
	profiles: { [string]: FakeProfile },
	requests: { { key: string, cancel: () -> boolean } },
	kicked: { [Player]: string },
	left: { [Player]: boolean },
	loaded: { { player: Player, isNew: boolean } },
	earned: { { player: Player, amount: number, balance: number } },
	onStart: { fn: ((key: string) -> ())? },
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
		onStart = {},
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
		onLoaded = function(player: Player, isNew: boolean)
			table.insert(s.loaded, { player = player, isNew = isNew })
		end,
		onBrainCellsEarned = function(player: Player, amount: number, balance: number)
			table.insert(s.earned, { player = player, amount = amount, balance = balance })
		end,
	})
	return s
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
		expect(s.service:get(player)).toEqual(ProfileSchema.template())
		expect(s.kicked[player]).toBe(nil)
		expect(s.loaded).toEqual({ { player = player, isNew = true } })
	end)

	it("reports a returning player as not new and keeps their saved progress", function()
		local s = setup()
		local player = fakePlayer(7)
		s.saved.Player_7 = { schema = 1, level = 3, xp = 20, brainCells = 400, cosmetics = {} }
		s.service:playerAdded(player)
		local data = s.service:get(player) :: ProfileSchema.PlayerData
		expect(data.level).toBe(3)
		expect(data.brainCells).toBe(400)
		expect(data.seenWarmup).toBe(false) -- filled in: saved before the field existed
		expect(s.loaded[1].isNew).toBe(false)
	end)

	it("hands out a copy, so callers can't change the saved data behind DataService's back", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		local copy = s.service:get(player) :: ProfileSchema.PlayerData
		copy.brainCells = 999999
		expect((s.service:get(player) :: ProfileSchema.PlayerData).brainCells).toBe(0)
	end)

	it("kicks the player and keeps no data when the load fails or errors, so nothing can save over it", function()
		for _, outcome in { "nil", "error" } do
			local s = setup()
			local player = fakePlayer(5)
			s.saved.Player_5 = outcome
			s.service:playerAdded(player)
			expect(s.kicked[player]).never.toBe(nil)
			expect(s.service:isLoaded(player)).toBe(false)
			expect(s.service:get(player)).toBe(nil)
			expect(#s.loaded).toBe(0)
		end
	end)

	it("ends the session unchanged and kicks when the profile is from a newer version or invalid", function()
		local cases: { any } = {
			{ schema = ProfileSchema.CURRENT + 1, brainCells = 10, newField = "kept" },
			{ schema = 1, brainCells = -3 },
		}
		for _, saved in cases do
			local s = setup()
			local player = fakePlayer(9)
			local before = table.clone(saved)
			s.saved.Player_9 = saved
			s.service:playerAdded(player)
			local profile = s.profiles.Player_9
			expect(profile.ended).toBe(1)
			expect(profile.Data).toEqual(before) -- the data ProfileStore writes back is what was loaded
			expect(s.kicked[player]).never.toBe(nil)
			expect(s.service:isLoaded(player)).toBe(false)
		end
	end)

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

	it("doesn't cancel the load for a player still in the game", function()
		local s = setup()
		local player = fakePlayer(3)
		s.service:playerAdded(player)
		expect(s.requests[1].cancel()).toBe(false)
	end)

	it("loads a player once even if playerAdded runs twice", function()
		local s = setup()
		local player = fakePlayer(4)
		s.service:playerAdded(player)
		s.service:playerAdded(player)
		expect(#s.requests).toBe(1)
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
		local s = setup()
		local player = fakePlayer(12)
		s.service:playerAdded(player)
		s.profiles.Player_12:endFromElsewhere()
		expect(s.kicked[player]).never.toBe(nil)
		expect(s.service:isLoaded(player)).toBe(false)
		expect(s.service:loadedCount()).toBe(0)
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
		local granted = s.service:awardMatch({ finishers = { a, b, c }, winnerId = 2 })
		expect(granted[b]).toEqual({ xp = 100, brainCells = 50, won = true })
		expect(granted[a]).toEqual({ xp = 70, brainCells = 35, won = false })
		local dataA = s.service:get(a) :: ProfileSchema.PlayerData
		expect(dataA.xp).toBe(70)
		expect(dataA.brainCells).toBe(35)
		expect((s.service:get(b) :: ProfileSchema.PlayerData).brainCells).toBe(50)
		expect(s.profiles.Player_1.saves).toBe(1)
		expect(s.profiles.Player_2.saves).toBe(1)
		expect(#s.earned).toBe(3)
	end)

	it("levels players up with the XP carried over", function()
		local s = setup()
		local a, b = fakePlayer(1), fakePlayer(2)
		s.saved.Player_1 = { schema = 1, level = 1, xp = 150, brainCells = 0, cosmetics = {} }
		loadAll(s, { a, b })
		s.service:awardMatch({ finishers = { a, b }, winnerId = 1 })
		local data = s.service:get(a) :: ProfileSchema.PlayerData
		expect(data.level).toBe(2)
		expect(data.xp).toBe(50)
	end)

	it("pays nothing when fewer than 2 humans finish", function()
		local s = setup()
		local a = fakePlayer(1)
		loadAll(s, { a })
		local granted = s.service:awardMatch({ finishers = { a }, winnerId = 1 })
		expect((next(granted))).toBe(nil)
		expect((s.service:get(a) :: ProfileSchema.PlayerData).brainCells).toBe(0)
		expect(s.profiles.Player_1.saves).toBe(0)
		expect(#s.earned).toBe(0)
	end)

	it("doesn't count players who already left as finishers", function()
		local s = setup()
		local a, b = fakePlayer(1), fakePlayer(2)
		loadAll(s, { a, b })
		s.left[b] = true
		local granted = s.service:awardMatch({ finishers = { a, b }, winnerId = 1 })
		expect((next(granted))).toBe(nil)
	end)

	it("counts a human whose profile isn't loaded toward the 2, but grants them nothing", function()
		local s = setup()
		local a, b = fakePlayer(1), fakePlayer(2)
		s.saved.Player_2 = "nil"
		loadAll(s, { a, b })
		s.kicked = {}
		local granted = s.service:awardMatch({ finishers = { a, b }, winnerId = 2 })
		expect(granted[a]).toEqual({ xp = 70, brainCells = 35, won = false })
		expect(granted[b]).toBe(nil)
	end)

	it("grants nothing to a profile whose session is no longer active", function()
		local s = setup()
		local a, b = fakePlayer(1), fakePlayer(2)
		loadAll(s, { a, b })
		s.profiles.Player_2.active = false -- e.g. the server is shutting down and ProfileStore released it
		local granted = s.service:awardMatch({ finishers = { a, b }, winnerId = 1 })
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
		expect((s.service:get(player) :: ProfileSchema.PlayerData).seenWarmup).toBe(true)
	end)

	it("returns false for a player with no loaded profile", function()
		local s = setup()
		expect(s.service:markWarmupSeen(fakePlayer(1))).toBe(false)
	end)
end)
