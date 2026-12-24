--!strict
-- Thicc Skin (#14, plan card 4): Mid Upgrade, +15 max HP (was +25 until the balance pass, #26).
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
	local found = Cards.get("ThiccSkin")
	assert(found, "ThiccSkin is missing from the catalog")
	return found
end

describe("Thicc Skin", function()
	it("is in the catalog with the balance pass values (#26)", function()
		expect(card()).toEqual({
			id = "ThiccSkin",
			name = "Thicc Skin",
			rarity = "Mid",
			type = "Upgrade",
			target = "Self",
			image = "rbxassetid://134123750903239",
			effects = { { kind = "stat", stat = "MaxHealth", add = 15 } },
		})
	end)

	it("shows +15 max HP, and half that on a 3rd copy", function()
		expect(CardText.effectLine(card())).toBe("+15 max HP")
		expect(CardText.effectLine(card(), 3)).toBe("+7.5 max HP")
		expect(CardText.isHalfValue(card(), 3)).toBe(true)
	end)

	it("adds max HP through the modifier stack, the 3rd copy at half value", function()
		expect(CardBuild.stat(CardBuild.new({ card() }), "MaxHealth", 100)).toBe(115)
		expect(CardBuild.stat(CardBuild.new({ card(), card(), card() }), "MaxHealth", 100)).toBe(137.5)
	end)
end)

return nil
