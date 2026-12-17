--!strict
-- Bubble Wrap Armor (#15, plan card 12): Goated Upgrade, a 30 HP shield at round start.
-- Checks the catalog's config against the engine's shield handler (CardBuild) and generated line (CardText).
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
	local found = Cards.get("BubbleWrapArmor")
	assert(found, "BubbleWrapArmor is not in the catalog")
	return found
end

describe("Bubble Wrap Armor config", function()
	it("loads from the catalog as the plan's card", function()
		expect(card()).toEqual({
			id = "BubbleWrapArmor",
			name = "Bubble Wrap Armor",
			rarity = "Goated",
			type = "Upgrade",
			target = "Self",
			flavour = "Every hit pops a bubble before it pops you.",
			image = "rbxassetid://104433717445932",
			effects = { { kind = "shield", amount = 30 } },
		})
	end)

	it("shows the generated line, full for copy 1 and half from copy 3", function()
		expect(CardText.effectLine(card(), 1)).toBe("+30 shield HP at round start")
		expect(CardText.effectLine(card(), 2)).toBe("+30 shield HP at round start")
		expect(CardText.effectLine(card(), 3)).toBe("+15 shield HP at round start")
		expect(CardText.isHalfValue(card(), 3)).toBe(true)
	end)
end)

describe("Bubble Wrap Armor through the shield handler", function()
	it("gives 30 shield HP at round start, 75 with 3 copies", function()
		expect(CardBuild.roundStartShield(CardBuild.new({ card() }))).toBe(30)
		expect(CardBuild.roundStartShield(CardBuild.new({ card(), card(), card() }))).toBe(75)
	end)

	it("absorbs the first 30 damage before health", function()
		local shield = CardBuild.roundStartShield(CardBuild.new({ card() }))
		local toHealth, shieldLeft, dealt = CardBuild.absorb(shield, 30)
		expect(toHealth).toBe(0)
		expect(shieldLeft).toBe(0)
		expect(dealt).toBe(30)

		toHealth, shieldLeft, dealt = CardBuild.absorb(shield, 45)
		expect(toHealth).toBe(15)
		expect(shieldLeft).toBe(0)
		expect(dealt).toBe(45)
	end)

	it("keeps what a small hit leaves for the next hit", function()
		local shield = CardBuild.roundStartShield(CardBuild.new({ card() }))
		local toHealth, shieldLeft = CardBuild.absorb(shield, 20)
		expect(toHealth).toBe(0)
		expect(shieldLeft).toBe(10)
		toHealth, shieldLeft = CardBuild.absorb(shieldLeft, 20)
		expect(toHealth).toBe(10)
		expect(shieldLeft).toBe(0)
	end)
end)

return nil
