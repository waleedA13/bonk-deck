--!strict
-- Extra Crispy (#14, plan card 3): Mid Upgrade, +15% damage, with the example flavour line from #5.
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
	local found = Cards.get("ExtraCrispy")
	assert(found, "ExtraCrispy is missing from the catalog")
	return found
end

describe("Extra Crispy", function()
	it("is in the catalog with the plan's values", function()
		expect(card()).toEqual({
			id = "ExtraCrispy",
			name = "Extra Crispy",
			rarity = "Mid",
			type = "Upgrade",
			target = "Self",
			flavour = "Fresh out of the fryer.",
			image = "rbxassetid://122853805634311",
			effects = { { kind = "stat", stat = "Damage", mul = 1.15 } },
		})
	end)

	it("shows +15% damage, and half that on a 3rd copy", function()
		expect(CardText.effectLine(card())).toBe("+15% damage")
		expect(CardText.effectLine(card(), 3)).toBe("+7.5% damage")
		expect(CardText.isHalfValue(card(), 3)).toBe(true)
	end)

	it("raises damage through the modifier stack, the 3rd copy at half value", function()
		expect(CardBuild.stat(CardBuild.new({ card() }), "Damage", 20)).toBeCloseTo(20 * 1.15, 6)
		local three = CardBuild.new({ card(), card(), card() })
		expect(CardBuild.stat(three, "Damage", 20)).toBeCloseTo(20 * 1.15 * 1.15 * 1.075, 6)
	end)
end)

return nil
