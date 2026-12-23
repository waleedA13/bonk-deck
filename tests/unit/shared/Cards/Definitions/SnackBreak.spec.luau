--!strict
-- Snack Break (#205): 3 HP a second after 3 s without shooting. Only packs give it.
-- When it heals in a fight, the `Healing` signal and the pause outside the Storm circle:
-- tests/integration/HealOverTime.spec.luau.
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
	local found = Cards.get("SnackBreak")
	assert(found, "SnackBreak is missing from the catalog")
	return found
end

describe("Snack Break", function()
	it("is in the catalog with the owner's values", function()
		expect(card()).toEqual({
			id = "SnackBreak",
			name = "Snack Break",
			rarity = "Mid",
			type = "Upgrade",
			target = "Self",
			image = "rbxassetid://124492056313552",
			effects = { { kind = "heal", perSecond = 3, waitSeconds = 3, restartsOn = "Shooting" } },
		})
	end)

	it("starts its line with the number", function()
		expect(CardText.effectLine(card())).toBe("+3 HP per second after 3 s without shooting")
	end)

	it("heals once the player has held fire for 3 s, however they move meanwhile", function()
		local build = CardBuild.new({ card() })
		expect(CardBuild.healTick(build, 60, 2.9, 0.5)).toBe(0)
		expect(CardBuild.healTick(build, 0, 3.5, 0.5)).toBeCloseTo(1.5, 6)
	end)
end)

return nil
