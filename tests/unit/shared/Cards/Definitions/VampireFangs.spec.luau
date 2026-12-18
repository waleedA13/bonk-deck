--!strict
-- Vampire Fangs (Plastic) (#14, plan card 10): Based Upgrade, heal 20% of damage dealt. Damage into a shield counts
-- as dealt (HANDOFF §7), so the heal reads the `dealt` that CardBuild.absorb returns.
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
	local found = Cards.get("VampireFangs")
	assert(found, "VampireFangs is missing from the catalog")
	return found
end

describe("Vampire Fangs (Plastic)", function()
	it("is in the catalog with the plan's values", function()
		expect(card()).toEqual({
			id = "VampireFangs",
			name = "Vampire Fangs (Plastic)",
			rarity = "Based",
			type = "Upgrade",
			target = "Self",
			image = "rbxassetid://109185419039419",
			effects = { { kind = "onHit", healFraction = 0.2 } },
		})
	end)

	it("shows the 20% heal, and half that on a 3rd copy", function()
		expect(CardText.effectLine(card())).toBe("20% of the damage you deal heals you")
		expect(CardText.effectLine(card(), 3)).toBe("10% of the damage you deal heals you")
		expect(CardText.isHalfValue(card(), 3)).toBe(true)
	end)

	it("heals a share of the damage dealt through the onHit handler, the 3rd copy at half", function()
		expect(CardBuild.healOnHit(CardBuild.new({ card() }), 50)).toBeCloseTo(10, 6)
		expect(CardBuild.healOnHit(CardBuild.new({ card(), card(), card() }), 100)).toBeCloseTo(50, 6)
	end)

	it("heals on damage a shield takes whole", function()
		local _, _, dealt = CardBuild.absorb(30, 20)
		expect(CardBuild.healOnHit(CardBuild.new({ card() }), dealt)).toBeCloseTo(4, 6)
	end)
end)

return nil
