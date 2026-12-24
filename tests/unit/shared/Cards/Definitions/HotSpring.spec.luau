--!strict
-- Hot Spring (#105): Capy Bara-Ba's character card, 5 HP a second after 1 s standing still (design note).
-- When it heals in a fight, and the pause outside the Storm circle: tests/integration/HealOverTime.spec.luau.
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
	local found = Cards.get("HotSpring")
	assert(found, "HotSpring is missing from the catalog")
	return found
end

describe("Hot Spring", function()
	it("is in the catalog as Capy Bara-Ba's card, with the design note's values", function()
		expect(card()).toEqual({
			id = "HotSpring",
			name = "Hot Spring",
			rarity = "Mid",
			type = "Upgrade",
			target = "Self",
			character = "CapyBaraBa",
			image = "rbxassetid://103749799217850",
			effects = { { kind = "heal", perSecond = 5, waitSeconds = 1, restartsOn = "Moving" } },
		})
	end)

	it("starts its line with the number", function()
		expect(CardText.effectLine(card())).toBe("+5 HP per second after 1 s standing still")
	end)

	it("heals once the player has stood still for 1 s, whatever they shoot meanwhile", function()
		local build = CardBuild.new({ card() })
		expect(CardBuild.healTick(build, 0.9, 60, 0.5)).toBe(0)
		expect(CardBuild.healTick(build, 1.5, 0, 0.5)).toBeCloseTo(2.5, 6)
	end)
end)

return nil
