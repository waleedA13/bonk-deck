--!strict
-- Pool Noodle Sniper card (#177): a Based weapon card that puts the Pool Noodle Sniper in slot 2. Free for everyone (a starter card).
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
	local found = Cards.get("NoodleSniper")
	assert(found, "NoodleSniper is missing from the catalog")
	return found
end

describe("Pool Noodle Sniper card", function()
	it("is in the catalog as a Based weapon card for the Pool Noodle Sniper", function()
		expect(card()).toEqual({
			id = "NoodleSniper",
			name = "Pool Noodle Sniper",
			rarity = "Based",
			type = "Upgrade",
			target = "Self",
			effects = { { kind = "weapon", weapon = "NoodleSniper" } },
			image = "rbxassetid://140485133128681",
		})
	end)

	it("is a starter card, so every player owns it from the first join", function()
		expect(table.find(Config.Deck.StarterCards, "NoodleSniper") ~= nil).toBe(true)
	end)

	it("shows the weapon and its numbers", function()
		expect(CardText.effectLine(card())).toBe("Weapon: 35 damage, 0.8 shots/s, 4 ammo, last shot x2")
	end)

	it("puts the Pool Noodle Sniper in slot 2, and a 2nd copy is never offered", function()
		expect(CardBuild.weapon(CardBuild.new({ card() }))).toBe("NoodleSniper")
		expect(Stacking.wouldAddNothing(card(), 1)).toBe(true)
	end)
end)

return nil
