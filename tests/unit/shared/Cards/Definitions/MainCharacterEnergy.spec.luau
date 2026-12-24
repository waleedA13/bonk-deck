--!strict
-- Main Character Energy (#205): +35% damage while exactly 2 players are left in the round. Only packs give it.
-- In a real round, read when the shot lands: tests/integration/PackCards.spec.luau.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local CardText = require(ReplicatedStorage.Shared.Cards.CardText)
local Cards = require(ReplicatedStorage.Shared.Cards)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function card(): Cards.Card
	local found = Cards.get("MainCharacterEnergy")
	assert(found, "MainCharacterEnergy is missing from the catalog")
	return found
end

describe("Main Character Energy", function()
	it("is in the catalog with the owner's values", function()
		expect(card()).toEqual({
			id = "MainCharacterEnergy",
			name = "Main Character Energy",
			rarity = "Based",
			type = "Upgrade",
			target = "Self",
			image = "rbxassetid://97853673001334",
			effects = { { kind = "lastTwo", bonus = 0.35 } },
		})
	end)

	it("starts its line with the number", function()
		expect(CardText.effectLine(card())).toBe("+35% damage while only 2 players are left")
	end)

	it("gives its bonus with exactly 2 players left", function()
		local build = CardBuild.new({ card() })
		expect(CardBuild.lastTwoMultiplier(build, 3)).toBe(1)
		expect(CardBuild.lastTwoMultiplier(build, 2)).toBeCloseTo(1.35, 6)
		expect(CardBuild.lastTwoMultiplier(build, 1)).toBe(1)
	end)
end)

return nil
