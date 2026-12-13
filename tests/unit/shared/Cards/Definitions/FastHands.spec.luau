--!strict
-- Fast Hands (#14, plan card 9): Based Upgrade, reload 40% faster (reload time x0.6, README and HANDOFF §7).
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
	local found = Cards.get("FastHands")
	assert(found, "FastHands is missing from the catalog")
	return found
end

describe("Fast Hands", function()
	it("loads from the catalog as the plan states it, and is valid", function()
		local hands = card()
		expect(hands.name).toBe("Fast Hands")
		expect(hands.rarity).toBe("Based")
		expect(hands.type).toBe("Upgrade")
		expect(hands.target).toBe("Self")
		expect(hands.flavour).toBe("Reload like the lunch bell just rang.")
		expect(hands.effects).toEqual({ { kind = "stat", stat = "ReloadTime", mul = 0.6 } })
		expect(CardValidator.validate(hands)).toEqual({})
	end)

	it("shows -40% reload time, and -20% on a 3rd copy", function()
		expect(CardText.effectLine(card())).toBe("-40% reload time")
		expect(CardText.effectLine(card(), 3)).toBe("-20% reload time")
		expect(CardText.isHalfValue(card(), 3)).toBe(true)
	end)

	it("shortens reload time through the modifier stack", function()
		expect(CardBuild.stat(CardBuild.new({ card() }), "ReloadTime", 2)).toBeCloseTo(1.2, 6)
		local three = CardBuild.new({ card(), card(), card() })
		expect(CardBuild.stat(three, "ReloadTime", 2)).toBeCloseTo(2 * 0.6 * 0.6 * 0.8, 6)
	end)
end)

return nil
