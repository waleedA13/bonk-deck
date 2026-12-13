--!strict
-- DataRuntime (#21): the hooks other server systems call (the match loop #13, combat #4, the warm-up #24). `start`
-- wires the real ProfileStore, Players and AnalyticsService and is checked by hand in Studio; these specs wire a
-- DataService on a fake store and an Analytics with fake loggers through `use`.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Analytics = require(ServerScriptService.Server.Data.Analytics)
local DataRuntime = require(ServerScriptService.Server.Data.DataRuntime)
local DataService = require(ServerScriptService.Server.Data.DataService)
local ProfileSchema = require(ServerScriptService.Server.Data.ProfileSchema)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local function fakePlayer(userId: number): Player
	return ({ Name = `P{userId}`, UserId = userId } :: any) :: Player
end

local function fakeProfile(): any
	return {
		Data = ProfileSchema.template(),
		SessionLoadCount = 1,
		IsActive = function()
			return true
		end,
		EndSession = function() end,
		AddUserId = function() end,
		Save = function() end,
		OnSessionEnd = {
			Connect = function()
				return {}
			end,
		},
	}
end

local function setup()
	local steps: { { player: Player, step: number } } = {}
	local analytics = Analytics.new({
		logStep = function(player: Player, step: number)
			table.insert(steps, { player = player, step = step })
		end,
		logCustom = function() end,
		logEconomy = function() end,
		isInGame = function()
			return true
		end,
	})
	local service = DataService.new({
		store = {
			StartSessionAsync = function()
				return fakeProfile()
			end,
		},
		rules = {
			MinHumanFinishers = 2,
			LoserShare = 0.7,
			WinXp = 100,
			WinBrainCells = 50,
			XpLevelBase = 200,
			XpLevelStep = 100,
		},
		kick = function() end,
		isInGame = function()
			return true
		end,
		onLoaded = function(player: Player, isNew: boolean)
			analytics:playerAdded(player, isNew)
		end,
	})
	DataRuntime.use(service, analytics)
	return service, steps
end

local function stepsOf(steps: { { player: Player, step: number } }, player: Player): { number }
	local out = {}
	for _, entry in steps do
		if entry.player == player then
			table.insert(out, entry.step)
		end
	end
	return out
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
			DataRuntime.roundFinished({ player })
		end).never.toThrow()
		expect((next(DataRuntime.matchFinished({ finishers = { player }, winnerId = 1 })))).toBe(nil)
		expect(DataRuntime.markWarmupSeen(player)).toBe(false)
		expect(DataRuntime.get(player)).toBe(nil)
	end)

	it("grants match rewards and walks the funnel through a full first match", function()
		local service, steps = setup()
		local a, b = fakePlayer(1), fakePlayer(2)
		service:playerAdded(a)
		service:playerAdded(b)
		DataRuntime.matchStarted({ a, b })
		DataRuntime.shotAccepted(a)
		DataRuntime.roundFinished({ a, b })
		local granted = DataRuntime.matchFinished({ finishers = { a, b }, winnerId = 1 })
		expect(granted[a]).toEqual({ xp = 100, brainCells = 50, won = true })
		expect(granted[b]).toEqual({ xp = 70, brainCells = 35, won = false })
		expect(stepsOf(steps, a)).toEqual({ 1, 2, 3, 4, 5 })
		expect(stepsOf(steps, b)).toEqual({ 1, 2 }) -- never fired, so steps 4 and 5 wait for step 3
		expect((DataRuntime.get(a) :: ProfileSchema.PlayerData).brainCells).toBe(50)
	end)

	it("saves the warm-up flag", function()
		local service = setup()
		local player = fakePlayer(1)
		service:playerAdded(player)
		expect(DataRuntime.markWarmupSeen(player)).toBe(true)
		expect((DataRuntime.get(player) :: ProfileSchema.PlayerData).seenWarmup).toBe(true)
	end)
end)
