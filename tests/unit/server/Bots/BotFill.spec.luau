--!strict
-- BotFill (#22): how many bots to add (positive) or remove (negative) at a moment of the round loop.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local BotConfig = require(ServerScriptService.Server.Bots.BotConfig)
local BotFill = require(ServerScriptService.Server.Bots.BotFill)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local MAX = BotConfig.MaxPlayers
local AFTER = BotConfig.FillAfterSeconds

local function decide(fields: { [string]: any }): number
	local given: { [string]: any } = {
		phase = "Intermission",
		waiting = true,
		waitedSeconds = 0,
		humans = 1,
		bots = 0,
	}
	for k, v in fields do
		given[k] = v
	end
	return BotFill.decide(given :: any)
end

describe("BotFill.decide", function()
	it("leaves a player alone in the lobby for the first 30 s, then fills every empty slot", function()
		expect(decide({ waitedSeconds = AFTER - 0.1 })).toBe(0)
		expect(decide({ waitedSeconds = AFTER })).toBe(MAX - 1)
	end)

	it("fills the empty slots as soon as a countdown starts with 2 or more players", function()
		expect(decide({ waiting = false, humans = 2 })).toBe(MAX - 2)
		expect(decide({ waiting = false, humans = 2, bots = 4 })).toBe(0)
	end)

	it("adds no bot during a match: a leaver's slot is taken over instead", function()
		for _, phase in { "Round", "Draft", "MatchEnd" } do
			expect(decide({ phase = phase, waiting = false, humans = 3, bots = 0, waitedSeconds = 999 })).toBe(0)
		end
	end)

	it("makes room for a joining player by removing a bot, only between matches", function()
		expect(decide({ waiting = false, humans = 2, bots = 5 })).toBe(-1)
		expect(decide({ phase = "MatchEnd", waiting = false, humans = 2, bots = 5 })).toBe(-1)
		-- mid-match a bot may hold a leaver's round wins: the joiner waits for the next match's lobby
		expect(decide({ phase = "Round", waiting = false, humans = 2, bots = 5 })).toBe(0)
		expect(decide({ phase = "Draft", waiting = false, humans = 2, bots = 5 })).toBe(0)
	end)

	it("removes every bot when no player is left", function()
		expect(decide({ phase = "Round", humans = 0, bots = 5 })).toBe(-5)
		expect(decide({ humans = 0, bots = 0 })).toBe(0)
	end)
end)
