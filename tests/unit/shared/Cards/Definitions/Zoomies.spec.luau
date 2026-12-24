--!strict
-- Zoomies (#14, plan card 1): Mid Upgrade, +20% move speed.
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
	local found = Cards.get("Zoomies")
	assert(found, "Zoomies is missing from the catalog")
	return found
end

describe("Zoomies", function()
	it("is in the catalog with the plan's values", function()
		expect(card()).toEqual({
			id = "Zoomies",
			name = "Zoomies",
			rarity = "Mid",
			type = "Upgrade",
			target = "Self",
			image = "rbxassetid://114545021940983",
			effects = { { kind = "stat", stat = "MoveSpeed", mul = 1.2 } },
		})
	end)

	it("shows +20% move speed, and half that on a 3rd copy", function()
		expect(CardText.effectLine(card())).toBe("+20% move speed")
		expect(CardText.effectLine(card(), 3)).toBe("+10% move speed")
		expect(CardText.isHalfValue(card(), 3)).toBe(true)
	end)

	it("raises move speed through the modifier stack, the 3rd copy at half value", function()
		expect(CardBuild.stat(CardBuild.new({ card() }), "MoveSpeed", 16)).toBeCloseTo(16 * 1.2, 6)
		local three = CardBuild.new({ card(), card(), card() })
		expect(CardBuild.stat(three, "MoveSpeed", 16)).toBeCloseTo(16 * 1.2 * 1.2 * 1.1, 6)
	end)
end)

return nil
