--!strict
-- Server-side analytics (#21): the onboarding funnel for new players, matches per session for everyone, and Brain
-- Cells earned. Test runs have no real players and AnalyticsService only logs in published games, so players are
-- stand-ins and the loggers are fakes that record each call. The real calls are checked on a published place
-- (Creator Hub can take a day to show them).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Analytics = require(ServerScriptService.Server.Data.Analytics)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function fakePlayer(name: string): Player
	return ({ Name = name } :: any) :: Player
end

type Call = { player: Player, kind: string, a: any, b: any, c: any }

local function setup()
	local calls: { Call } = {}
	local left: { [Player]: boolean } = {}
	local failing = { on = false }
	local warnings: { string } = {}
	local function record(kind: string)
		return function(player: Player, a: any, b: any, c: any)
			if failing.on then
				error("rate limited")
			end
			table.insert(calls, { player = player, kind = kind, a = a, b = b, c = c })
		end
	end
	local analytics = Analytics.new({
		logStep = record("step"),
		logCustom = record("custom"),
		logEconomy = record("economy"),
		isInGame = function(player: Player)
			return not left[player]
		end,
		warn = function(message: string)
			table.insert(warnings, message)
		end,
	})
	return analytics, calls, left, failing, warnings
end

local function stepsOf(calls: { Call }, player: Player): { number }
	local out = {}
	for _, call in calls do
		if call.player == player and call.kind == "step" then
			table.insert(out, call.a)
		end
	end
	return out
end

local function customOf(calls: { Call }, player: Player): { Call }
	local out = {}
	for _, call in calls do
		if call.player == player and call.kind == "custom" then
			table.insert(out, call)
		end
	end
	return out
end

-- One full match for `players`: started, one round finished, match finished.
local function playMatch(analytics: Analytics.Analytics, players: { Player })
	analytics:matchStarted(players)
	analytics:roundFinished(players)
	analytics:matchFinished(players)
end

describe("Analytics funnel", function()
	it("logs Joined as step 1 for a new player", function()
		local analytics, calls = setup()
		local player = fakePlayer("A")
		analytics:playerAdded(player, true)
		expect(#calls).toBe(1)
		expect(calls[1].kind).toBe("step")
		expect(calls[1].a).toBe(1)
		expect(calls[1].b).toBe("Joined")
	end)

	it("logs all six steps once, in order, over a new player's first two matches", function()
		local analytics, calls = setup()
		local player = fakePlayer("A")
		analytics:playerAdded(player, true)
		analytics:matchStarted({ player })
		analytics:shotAccepted(player)
		analytics:shotAccepted(player)
		analytics:roundFinished({ player })
		analytics:roundFinished({ player })
		analytics:matchFinished({ player })
		playMatch(analytics, { player })
		playMatch(analytics, { player })
		expect(stepsOf(calls, player)).toEqual({ 1, 2, 3, 4, 5, 6 })
	end)

	it("holds the steps after First shot for a player who never fires", function()
		local analytics, calls = setup()
		local player = fakePlayer("A")
		analytics:playerAdded(player, true)
		playMatch(analytics, { player })
		analytics:matchStarted({ player })
		expect(stepsOf(calls, player)).toEqual({ 1, 2 })
		analytics:shotAccepted(player)
		expect(stepsOf(calls, player)).toEqual({ 1, 2, 3, 4, 5, 6 })
	end)

	it("logs no funnel steps for a returning player", function()
		local analytics, calls = setup()
		local player = fakePlayer("A")
		analytics:playerAdded(player, false)
		analytics:shotAccepted(player)
		playMatch(analytics, { player })
		playMatch(analytics, { player })
		expect(stepsOf(calls, player)).toEqual({})
	end)

	it("only counts matches for the players in them", function()
		local analytics, calls = setup()
		local a, b = fakePlayer("A"), fakePlayer("B")
		analytics:playerAdded(a, true)
		analytics:playerAdded(b, true)
		analytics:matchStarted({ a })
		expect(stepsOf(calls, a)).toEqual({ 1, 2 })
		expect(stepsOf(calls, b)).toEqual({ 1 })
	end)

	it("ignores players it isn't tracking and players who left", function()
		local analytics, calls, left = setup()
		local stranger = fakePlayer("S")
		analytics:shotAccepted(stranger)
		playMatch(analytics, { stranger })
		expect(#calls).toBe(0)
		local player = fakePlayer("A")
		analytics:playerAdded(player, true)
		left[player] = true
		analytics:matchStarted({ player })
		expect(stepsOf(calls, player)).toEqual({ 1 })
	end)

	it("never lets a logging error reach gameplay", function()
		local analytics, calls, _, failing = setup()
		local player = fakePlayer("A")
		failing.on = true
		expect(function()
			analytics:playerAdded(player, true)
			playMatch(analytics, { player })
			analytics:brainCellsEarned(player, 10, 10, "MatchReward")
			analytics:playerRemoving(player)
		end).never.toThrow()
		expect(#calls).toBe(0)
	end)
end)

describe("Analytics matches per session", function()
	it("logs how many matches the player finished this session when they leave, new or returning", function()
		local analytics, calls = setup()
		local newPlayer, returning = fakePlayer("N"), fakePlayer("R")
		analytics:playerAdded(newPlayer, true)
		analytics:playerAdded(returning, false)
		playMatch(analytics, { newPlayer, returning })
		playMatch(analytics, { returning })
		analytics:playerRemoving(newPlayer)
		analytics:playerRemoving(returning)
		local n = customOf(calls, newPlayer)
		expect(#n).toBe(1)
		expect(n[1].a).toBe("MatchesPerSession")
		expect(n[1].b).toBe(1)
		local r = customOf(calls, returning)
		expect(#r).toBe(1)
		expect(r[1].b).toBe(2)
	end)

	it("logs 0 for a player who left before finishing a match (a first-play bounce)", function()
		local analytics, calls = setup()
		local player = fakePlayer("A")
		analytics:playerAdded(player, true)
		analytics:matchStarted({ player })
		analytics:playerRemoving(player)
		local c = customOf(calls, player)
		expect(#c).toBe(1)
		expect(c[1].b).toBe(0)
	end)

	it("forgets a player on leave, so a second leave logs nothing", function()
		local analytics, calls = setup()
		local player = fakePlayer("A")
		analytics:playerAdded(player, false)
		analytics:playerRemoving(player)
		analytics:playerRemoving(player)
		expect(#customOf(calls, player)).toBe(1)
		expect(analytics:trackedCount()).toBe(0)
	end)

	it("keeps a player's count if playerAdded runs twice", function()
		local analytics, calls = setup()
		local player = fakePlayer("A")
		analytics:playerAdded(player, true)
		playMatch(analytics, { player })
		analytics:playerAdded(player, true)
		analytics:playerRemoving(player)
		expect(customOf(calls, player)[1].b).toBe(1)
		expect(stepsOf(calls, player)).toEqual({ 1, 2 })
	end)
end)

describe("Analytics warnings", function()
	it("warns once per kind of logging that fails, so one failing kind doesn't hide another", function()
		local analytics, _, _, failing, warnings = setup()
		local a, b = fakePlayer("A"), fakePlayer("B")
		failing.on = true
		analytics:playerAdded(a, true)
		analytics:playerAdded(b, true)
		expect(#warnings).toBe(1) -- two funnel failures, one warning
		analytics:brainCellsEarned(a, 10, 10, "MatchReward")
		analytics:brainCellsEarned(b, 10, 10, "MatchReward")
		expect(#warnings).toBe(2)
		analytics:playerRemoving(a)
		analytics:playerRemoving(b)
		expect(#warnings).toBe(3)
	end)
end)

describe("Analytics Brain Cells", function()
	it("logs nothing when no Brain Cells were earned", function()
		local analytics, calls = setup()
		local player = fakePlayer("A")
		analytics:playerAdded(player, false)
		analytics:brainCellsEarned(player, 0, 100, "MatchReward")
		expect(#calls).toBe(0)
	end)

	it("logs Brain Cells earned as an economy source with the new balance", function()
		local analytics, calls = setup()
		local player = fakePlayer("A")
		analytics:playerAdded(player, false)
		analytics:brainCellsEarned(player, 35, 135, "MatchReward")
		expect(#calls).toBe(1)
		expect(calls[1].kind).toBe("economy")
		expect(calls[1].a).toBe(35)
		expect(calls[1].b).toBe(135)
		expect(calls[1].c).toBe("MatchReward")
	end)

	it("logs Brain Cells from pack duplicates past the top level under their own source (#107)", function()
		local analytics, calls = setup()
		local player = fakePlayer("A")
		analytics:playerAdded(player, false)
		analytics:brainCellsEarned(player, 50, 185, "PackDuplicate")
		expect(#calls).toBe(1)
		expect(calls[1].kind).toBe("economy")
		expect(calls[1].a).toBe(50)
		expect(calls[1].b).toBe(185)
		expect(calls[1].c).toBe("PackDuplicate")
	end)
end)

describe("Analytics packs (#107)", function()
	it("logs a PackOpened custom event of 1 for each opened pack", function()
		local analytics, calls = setup()
		local player = fakePlayer("A")
		analytics:playerAdded(player, false)
		analytics:packOpened(player)
		analytics:packOpened(player)
		local logged = customOf(calls, player)
		expect(#logged).toBe(2)
		expect(logged[1].a).toBe("PackOpened")
		expect(logged[1].b).toBe(1)
	end)

	it("logs nothing for a player who left", function()
		local analytics, calls, left = setup()
		local player = fakePlayer("A")
		analytics:playerAdded(player, false)
		left[player] = true
		analytics:packOpened(player)
		expect(#calls).toBe(0)
	end)
end)
