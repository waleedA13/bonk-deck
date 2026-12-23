--!strict
-- BotTakeover (#22, #168): a bot takes a leaver's slot. Cards move first so the bot's first life has the build; if
-- the round loop refuses the slot, the bot leaves the list, the cards go back to the leaver (so the leaver's own
-- removal ends them) and combat forgets the build the adopt gave the bot.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local BotTakeover = require(ServerScriptService.Server.Bots.BotTakeover)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local LEAVER = 42
local BOT = -1001

-- Steps that write what they did, in order. `handOver` answers `slotGiven`.
local function recorder(slotGiven: boolean): ({ string }, BotTakeover.Steps)
	local log: { string } = {}
	return log,
		{
			adopt = function(from: number, to: number)
				table.insert(log, `adopt {from} to {to}`)
			end,
			handOver = function(): boolean
				table.insert(log, "handOver")
				return slotGiven
			end,
			drop = function()
				table.insert(log, "drop")
			end,
			forget = function()
				table.insert(log, "forget")
			end,
		}
end

describe("BotTakeover.run", function()
	it("moves the leaver's cards to the bot, then hands it the slot", function()
		local log, steps = recorder(true)
		expect(BotTakeover.run(LEAVER, BOT, steps)).toBe(true)
		expect(log).toEqual({ `adopt {LEAVER} to {BOT}`, "handOver" })
	end)

	it("undoes it all when the slot is refused: bot dropped, cards back, combat forgets it", function()
		local log, steps = recorder(false)
		expect(BotTakeover.run(LEAVER, BOT, steps)).toBe(false)
		expect(log).toEqual({ `adopt {LEAVER} to {BOT}`, "handOver", "drop", `adopt {BOT} to {LEAVER}`, "forget" })
	end)
end)
