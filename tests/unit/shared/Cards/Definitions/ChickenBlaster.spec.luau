--!strict
-- Rubber Chicken Blaster card (#177): a Based weapon card that puts the Rubber Chicken Blaster in slot 2. Free for everyone (a starter card).
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local CardText = require(ReplicatedStorage.Shared.Cards.CardText)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local Stacking = require(ReplicatedStorage.Shared.Cards.Stacking)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function card(): Cards.Card
	local found = Cards.get("ChickenBlaster")
	assert(found, "ChickenBlaster is missing from the catalog")
	return found
end

describe("Rubber Chicken Blaster card", function()
	it("is in the catalog as a Based weapon card for the Rubber Chicken Blaster", function()
		expect(card()).toEqual({
			id = "ChickenBlaster",
			name = "Rubber Chicken Blaster",
			rarity = "Based",
			type = "Upgrade",
			target = "Self",
			effects = { { kind = "weapon", weapon = "ChickenBlaster" } },
			image = "rbxassetid://88473924311751",
		})
	end)

	it("is a starter card, so every player owns it from the first join", function()
		expect(table.find(Config.Deck.StarterCards, "ChickenBlaster") ~= nil).toBe(true)
	end)

	it("shows the weapon and its numbers", function()
		expect(CardText.effectLine(card())).toBe("Weapon: 20 damage, 4 shots/s, 12 ammo, 40% damage past 90 studs")
	end)

	it("puts the Rubber Chicken Blaster in slot 2, and a 2nd copy is never offered", function()
		expect(CardBuild.weapon(CardBuild.new({ card() }))).toBe("ChickenBlaster")
		expect(Stacking.wouldAddNothing(card(), 1)).toBe(true)
	end)
end)

return nil
