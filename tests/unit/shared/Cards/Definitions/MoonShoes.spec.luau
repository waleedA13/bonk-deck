--!strict
-- Moon Shoes (#14, plan card 2): Mid Upgrade, +40% jump height.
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
	local found = Cards.get("MoonShoes")
	assert(found, "MoonShoes is missing from the catalog")
	return found
end

describe("Moon Shoes", function()
	it("is in the catalog with the plan's values", function()
		expect(card()).toEqual({
			id = "MoonShoes",
			name = "Moon Shoes",
			rarity = "Mid",
			type = "Upgrade",
			target = "Self",
			image = "rbxassetid://94763276522030",
			effects = { { kind = "stat", stat = "JumpHeight", mul = 1.4 } },
		})
	end)

	it("shows +40% jump height, and half that on a 3rd copy", function()
		expect(CardText.effectLine(card())).toBe("+40% jump height")
		expect(CardText.effectLine(card(), 3)).toBe("+20% jump height")
		expect(CardText.isHalfValue(card(), 3)).toBe(true)
	end)

	it("raises jump height through the modifier stack, the 3rd copy at half value", function()
		expect(CardBuild.stat(CardBuild.new({ card() }), "JumpHeight", 7.2)).toBeCloseTo(7.2 * 1.4, 6)
		local three = CardBuild.new({ card(), card(), card() })
		expect(CardBuild.stat(three, "JumpHeight", 7.2)).toBeCloseTo(7.2 * 1.4 * 1.4 * 1.2, 6)
	end)
end)

return nil
