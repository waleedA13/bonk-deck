--!strict
-- Moon Shoes (#14, plan card 2): Mid Upgrade, +40% jump height.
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
	local found = Cards.get("MoonShoes")
	assert(found, "MoonShoes is missing from the catalog")
	return found
end

describe("Moon Shoes", function()
	it("loads from the catalog as the plan states it, and is valid", function()
		local moonShoes = card()
		expect(moonShoes.name).toBe("Moon Shoes")
		expect(moonShoes.rarity).toBe("Mid")
		expect(moonShoes.type).toBe("Upgrade")
		expect(moonShoes.target).toBe("Self")
		expect(moonShoes.flavour).toBe("Gravity is more of a suggestion now.")
		expect(moonShoes.effects).toEqual({ { kind = "stat", stat = "JumpHeight", mul = 1.4 } })
		expect(CardValidator.validate(moonShoes)).toEqual({})
	end)

	it("shows +40% jump height, and +20% on a 3rd copy", function()
		expect(CardText.effectLine(card())).toBe("+40% jump height")
		expect(CardText.effectLine(card(), 3)).toBe("+20% jump height")
		expect(CardText.isHalfValue(card(), 3)).toBe(true)
	end)

	it("raises jump height through the modifier stack", function()
		expect(CardBuild.stat(CardBuild.new({ card() }), "JumpHeight", 50)).toBeCloseTo(70, 6)
		local three = CardBuild.new({ card(), card(), card() })
		expect(CardBuild.stat(three, "JumpHeight", 50)).toBeCloseTo(50 * 1.4 * 1.4 * 1.2, 6)
	end)
end)

return nil
