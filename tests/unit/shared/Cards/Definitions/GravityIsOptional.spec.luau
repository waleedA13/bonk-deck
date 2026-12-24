--!strict
-- Gravity Is Optional (#205): a fall takes 4 times as long while jump is held. Only packs give it.
-- The fall itself: tests/unit/shared/Movement/GlideRules.spec.luau.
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
	local found = Cards.get("GravityIsOptional")
	assert(found, "GravityIsOptional is missing from the catalog")
	return found
end

describe("Gravity Is Optional", function()
	it("is in the catalog with the owner's values", function()
		expect(card()).toEqual({
			id = "GravityIsOptional",
			name = "Gravity Is Optional",
			rarity = "Goated",
			type = "Upgrade",
			target = "Self",
			image = "rbxassetid://70972944797677",
			effects = { { kind = "glide", fallSpeedCut = 0.75 } },
		})
	end)

	it("starts its line with the number", function()
		expect(CardText.effectLine(card())).toBe("-75% fall speed while you hold jump")
	end)

	it("counts only the 1st copy", function()
		expect(CardBuild.fallSpeedCut(CardBuild.new({ card(), card(), card() }))).toBe(0.75)
		expect(CardText.effectLine(card(), 2)).toBe("No extra effect from another copy")
	end)
end)

return nil
