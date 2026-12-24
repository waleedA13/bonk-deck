--!strict
-- Underdog Arc (#205): +15% damage and move speed per round win behind the Leader, max +30%. Only packs give it.
-- In a real match, with the gap read at the start of each round: tests/integration/PackCards.spec.luau.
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
	local found = Cards.get("UnderdogArc")
	assert(found, "UnderdogArc is missing from the catalog")
	return found
end

describe("Underdog Arc", function()
	it("is in the catalog with the owner's values", function()
		expect(card()).toEqual({
			id = "UnderdogArc",
			name = "Underdog Arc",
			rarity = "Goated",
			type = "Upgrade",
			target = "Self",
			image = "rbxassetid://123264659201016",
			effects = { { kind = "underdog", bonus = 0.15, maxBonus = 0.3 } },
		})
	end)

	it("starts its line with the number", function()
		expect(CardText.effectLine(card())).toBe("+15% damage and move speed per round behind, max +30%")
	end)

	it("counts only the 1st copy", function()
		local one, three = CardBuild.new({ card() }), CardBuild.new({ card(), card(), card() })
		for behind = 0, 3 do
			expect(CardBuild.underdogBonus(three, behind)).toBe(CardBuild.underdogBonus(one, behind))
		end
		expect(CardText.effectLine(card(), 2)).toBe("No extra effect from another copy")
	end)
end)

return nil
