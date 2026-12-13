--!strict
-- Zoomies (#14, plan card 1): Mid Upgrade, +20% move speed.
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
	local found = Cards.get("Zoomies")
	assert(found, "Zoomies is missing from the catalog")
	return found
end

describe("Zoomies", function()
	it("loads from the catalog as the plan states it, and is valid", function()
		local zoomies = card()
		expect(zoomies.name).toBe("Zoomies")
		expect(zoomies.rarity).toBe("Mid")
		expect(zoomies.type).toBe("Upgrade")
		expect(zoomies.target).toBe("Self")
		expect(zoomies.flavour).toBeNil()
		expect(zoomies.effects).toEqual({ { kind = "stat", stat = "MoveSpeed", mul = 1.2 } })
		expect(CardValidator.validate(zoomies)).toEqual({})
	end)

	it("shows +20% move speed, and +10% on a 3rd copy", function()
		expect(CardText.effectLine(card())).toBe("+20% move speed")
		expect(CardText.effectLine(card(), 3)).toBe("+10% move speed")
		expect(CardText.isHalfValue(card(), 3)).toBe(true)
	end)

	it("raises move speed through the modifier stack", function()
		expect(CardBuild.stat(CardBuild.new({ card() }), "MoveSpeed", 16)).toBeCloseTo(19.2, 6)
		local three = CardBuild.new({ card(), card(), card() })
		expect(CardBuild.stat(three, "MoveSpeed", 16)).toBeCloseTo(16 * 1.2 * 1.2 * 1.1, 6)
	end)
end)

return nil
