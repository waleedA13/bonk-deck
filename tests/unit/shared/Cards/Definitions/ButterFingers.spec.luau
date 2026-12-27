--!strict
-- Butter Fingers (#16, plan card 15): Based Curse on the Leader, their next 2 reloads take twice as long (50% longer until
-- the balance pass, #26).
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Curse = require(ServerScriptService.Server.Cards.Curse)
local CardText = require(ReplicatedStorage.Shared.Cards.CardText)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local WHO = if Config.Hands.Enabled then "the target" else "the Leader"

local function card(): Cards.Card
	local found = Cards.get("ButterFingers")
	assert(found, "ButterFingers is missing from the catalog")
	return found
end

describe("Butter Fingers", function()
	it("is in the catalog with the balance pass values (#26)", function()
		expect(card()).toEqual({
			id = "ButterFingers",
			name = "Butter Fingers",
			rarity = "Based",
			type = "Curse",
			target = "Leader",
			image = "rbxassetid://121594653177295",
			effects = { { kind = "curse", stat = "ReloadTime", mul = 2, uses = 2 } },
		})
	end)

	it("shows its effect line, the same on every copy", function()
		expect(CardText.effectLine(card())).toBe(`+100% reload time on {WHO}'s next 2 reloads`)
		expect(CardText.effectLine(card(), 3)).toBe(`+100% reload time on {WHO}'s next 2 reloads`)
	end)

	it("makes a 1.6 s reload 3.2 s for two reloads, then 1.6 s again", function()
		local curses = {}
		Curse.apply(curses, card(), 100, 160)
		expect(Curse.value(curses, "ReloadTime", 1.6, 101)).toBeCloseTo(3.2, 6)
		Curse.spend(curses, "ReloadTime", 101)
		expect(Curse.value(curses, "ReloadTime", 1.6, 102)).toBeCloseTo(3.2, 6)
		Curse.spend(curses, "ReloadTime", 102)
		expect(Curse.value(curses, "ReloadTime", 1.6, 103)).toBe(1.6)
	end)
end)

return nil
