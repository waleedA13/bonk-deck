--!strict
-- Paper Plate Armor (#105): Sir Yapsalot's character card, +40 max HP and -10% move speed (design note).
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
	local found = Cards.get("PaperPlateArmor")
	assert(found, "PaperPlateArmor is missing from the catalog")
	return found
end

describe("Paper Plate Armor", function()
	it("is in the catalog as Sir Yapsalot's card, with the design note's values", function()
		expect(card()).toEqual({
			id = "PaperPlateArmor",
			name = "Paper Plate Armor",
			rarity = "Mid",
			type = "Upgrade",
			target = "Self",
			character = "SirYapsalot",
			image = "rbxassetid://86995385811317",
			effects = {
				{ kind = "stat", stat = "MaxHealth", add = 40 },
				{ kind = "stat", stat = "MoveSpeed", mul = 0.9 },
			} :: { any },
		})
	end)

	it("shows the upside and the drawback", function()
		expect(CardText.effectLine(card())).toBe("+40 max HP, -10% move speed")
	end)

	it("raises max HP and slows the player through the modifier stack", function()
		local build = CardBuild.new({ card() })
		expect(CardBuild.stat(build, "MaxHealth", 100)).toBe(140)
		expect(CardBuild.stat(build, "MoveSpeed", 16)).toBeCloseTo(14.4, 6)
	end)
end)

return nil
