--!strict
-- Extra Crispy (#14, plan card 3): Mid Upgrade, +15% damage.
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local CardText = require(ReplicatedStorage.Shared.Cards.CardText)
local CardValidator = require(ReplicatedStorage.Shared.Cards.CardValidator)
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
	it("loads from the catalog as the plan states it, and is valid", function()
		local crispy = card()
		expect(crispy.name).toBe("Extra Crispy")
		expect(crispy.rarity).toBe("Mid")
		expect(crispy.type).toBe("Upgrade")
		expect(crispy.target).toBe("Self")
		expect(crispy.flavour).toBe("Fresh out of the fryer.")
		expect(crispy.effects).toEqual({ { kind = "stat", stat = "Damage", mul = 1.15 } })
		expect(CardValidator.validate(crispy)).toEqual({})
	end)

	it("shows +15% damage, and +7.5% on a 3rd copy", function()
		expect(CardText.effectLine(card())).toBe("+15% damage")
		expect(CardText.effectLine(card(), 3)).toBe("+7.5% damage")
		expect(CardText.isHalfValue(card(), 3)).toBe(true)
	end)

	it("raises damage through the modifier stack", function()
		expect(CardBuild.stat(CardBuild.new({ card() }), "Damage", 20)).toBeCloseTo(23, 6)
		local three = CardBuild.new({ card(), card(), card() })
		expect(CardBuild.stat(three, "Damage", 20)).toBeCloseTo(20 * 1.15 * 1.15 * 1.075, 6)
	end)
end)

return nil
