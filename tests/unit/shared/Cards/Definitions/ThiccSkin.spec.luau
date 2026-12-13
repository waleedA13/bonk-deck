--!strict
-- Thicc Skin (#14, plan card 4): Mid Upgrade, +25 max HP.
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
	local found = Cards.get("ThiccSkin")
	assert(found, "ThiccSkin is missing from the catalog")
	return found
end

describe("Thicc Skin", function()
	it("loads from the catalog as the plan states it, and is valid", function()
		local skin = card()
		expect(skin.name).toBe("Thicc Skin")
		expect(skin.rarity).toBe("Mid")
		expect(skin.type).toBe("Upgrade")
		expect(skin.target).toBe("Self")
		expect(skin.flavour).toBe("Built like a cafeteria vending machine.")
		expect(skin.effects).toEqual({ { kind = "stat", stat = "MaxHealth", add = 25 } })
		expect(CardValidator.validate(skin)).toEqual({})
	end)

	it("shows +25 max HP, and +12.5 on a 3rd copy", function()
		expect(CardText.effectLine(card())).toBe("+25 max HP")
		expect(CardText.effectLine(card(), 3)).toBe("+12.5 max HP")
		expect(CardText.isHalfValue(card(), 3)).toBe(true)
	end)

	it("adds max HP through the modifier stack", function()
		expect(CardBuild.stat(CardBuild.new({ card() }), "MaxHealth", 100)).toBe(125)
		expect(CardBuild.stat(CardBuild.new({ card(), card(), card() }), "MaxHealth", 100)).toBe(162.5)
	end)
end)

return nil
