--!strict
-- The round state machine (#13): Intermission, then Round and Draft in turn, then MatchEnd, then a new
-- Intermission. Each phase's length comes from Config.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local RoundFlow = require(ServerScriptService.Server.Rounds.RoundFlow)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("RoundFlow.duration", function()
	it("takes every phase length from Config", function()
		expect(RoundFlow.duration("Intermission")).toBe(Config.Round.IntermissionSeconds)
		expect(RoundFlow.duration("Round")).toBe(Config.Round.RoundSeconds)
		expect(RoundFlow.duration("Draft")).toBe(Config.Draft.Seconds)
		expect(RoundFlow.duration("MatchEnd")).toBe(Config.Round.MatchEndSeconds)
	end)
end)

describe("RoundFlow.after", function()
	it("starts round 1 after the intermission, with enough players", function()
		expect(RoundFlow.after("Intermission", { players = 2, matchOver = false })).toBe("Round")
	end)

	it("keeps waiting in the intermission with too few players", function()
		expect(Config.Match.MinPlayers).toBe(2)
		expect(RoundFlow.after("Intermission", { players = 1, matchOver = false })).toBe("Intermission")
		expect(RoundFlow.after("Intermission", { players = 0, matchOver = false })).toBe("Intermission")
	end)

	it("drafts between rounds and ends the match when it is won", function()
		expect(RoundFlow.after("Round", { players = 6, matchOver = false })).toBe("Draft")
		expect(RoundFlow.after("Round", { players = 6, matchOver = true })).toBe("MatchEnd")
		expect(RoundFlow.after("Draft", { players = 6, matchOver = false })).toBe("Round")
		expect(RoundFlow.after("MatchEnd", { players = 6, matchOver = true })).toBe("Intermission")
	end)

	it("ends the match early when too few are left to play it (one player would win every round alone)", function()
		expect(RoundFlow.after("Round", { players = 1, matchOver = false })).toBe("MatchEnd")
		expect(RoundFlow.after("Draft", { players = 1, matchOver = false })).toBe("MatchEnd")
		expect(RoundFlow.after("Draft", { players = 0, matchOver = false })).toBe("MatchEnd")
	end)
end)

describe("RoundFlow.picksOpen", function()
	it("opens weapon picks only before the match (GDD: pick 1 per match)", function()
		expect(RoundFlow.picksOpen("Intermission")).toBe(true)
		expect(RoundFlow.picksOpen("Round")).toBe(false)
		expect(RoundFlow.picksOpen("Draft")).toBe(false)
		expect(RoundFlow.picksOpen("MatchEnd")).toBe(false)
	end)
end)
