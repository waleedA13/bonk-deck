--!strict
-- Vampire Fangs (Plastic) (#14, plan card 10): Based Upgrade, heal 20% of damage dealt.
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
	local found = Cards.get("VampireFangs")
	assert(found, "VampireFangs is missing from the catalog")
	return found
end

describe("Vampire Fangs (Plastic)", function()
	it("loads from the catalog as the plan states it, and is valid", function()
		local fangs = card()
		expect(fangs.name).toBe("Vampire Fangs (Plastic)")
		expect(fangs.rarity).toBe("Based")
		expect(fangs.type).toBe("Upgrade")
		expect(fangs.target).toBe("Self")
		expect(fangs.flavour).toBe("Costume shop fangs. Somehow they still work.")
		expect(fangs.effects).toEqual({ { kind = "onHit", healFraction = 0.2 } })
		expect(CardValidator.validate(fangs)).toEqual({})
	end)

	it("shows the 20% heal, and 10% on a 3rd copy", function()
		expect(CardText.effectLine(card())).toBe("20% of the damage you deal heals you")
		expect(CardText.effectLine(card(), 3)).toBe("10% of the damage you deal heals you")
		expect(CardText.isHalfValue(card(), 3)).toBe(true)
	end)

	it("heals part of the damage dealt through the onHit handler", function()
		expect(CardBuild.healOnHit(CardBuild.new({ card() }), 50)).toBeCloseTo(10, 6)
		expect(CardBuild.healOnHit(CardBuild.new({ card(), card(), card() }), 50)).toBeCloseTo(25, 6)
	end)
end)

return nil
