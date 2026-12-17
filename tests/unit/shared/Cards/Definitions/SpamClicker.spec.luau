--!strict
-- Spam Clicker (#14, plan card 5): Mid Upgrade, +25% fire rate and -10% damage (an upside and a drawback).
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local CardText = require(ReplicatedStorage.Shared.Cards.CardText)
local Cards = require(ReplicatedStorage.Shared.Cards)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function card(): Cards.Card
	local found = Cards.get("SpamClicker")
	assert(found, "SpamClicker is missing from the catalog")
	return found
end

describe("Spam Clicker", function()
	it("is in the catalog with the plan's values", function()
		expect(card()).toEqual({
			id = "SpamClicker",
			name = "Spam Clicker",
			rarity = "Mid",
			type = "Upgrade",
			target = "Self",
			image = "rbxassetid://138873287680007",
			effects = {
				{ kind = "stat", stat = "FireRate", mul = 1.25 },
				{ kind = "stat", stat = "Damage", mul = 0.9 },
			},
		})
	end)

	it("shows the upside and the drawback, both halved on a 3rd copy", function()
		expect(CardText.effectLine(card())).toBe("+25% fire rate, -10% damage")
		expect(CardText.effectLine(card(), 3)).toBe("+12.5% fire rate, -5% damage")
		expect(CardText.isHalfValue(card(), 3)).toBe(true)
	end)

	it("raises fire rate and lowers damage through the modifier stack", function()
		local one = CardBuild.new({ card() })
		expect(CardBuild.stat(one, "FireRate", 4)).toBeCloseTo(5, 6)
		expect(CardBuild.stat(one, "Damage", 20)).toBeCloseTo(18, 6)
		local three = CardBuild.new({ card(), card(), card() })
		expect(CardBuild.stat(three, "FireRate", 4)).toBeCloseTo(4 * 1.25 * 1.25 * 1.125, 6)
		expect(CardBuild.stat(three, "Damage", 20)).toBeCloseTo(20 * 0.9 * 0.9 * 0.95, 6)
	end)
end)

return nil
