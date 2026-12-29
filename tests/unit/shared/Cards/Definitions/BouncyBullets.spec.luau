--!strict
-- Bouncy Bullets (#206): your shots turn off 1 wall. Only packs give it.
-- The turns themselves: tests/unit/server/Combat/ProjectileSim.spec.luau; drawn: tests/unit/client/Weapons/ShotVisuals.spec.luau.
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
	local found = Cards.get("BouncyBullets")
	assert(found, "BouncyBullets is missing from the catalog")
	return found
end

describe("Bouncy Bullets", function()
	it("is in the catalog with the owner's values", function()
		expect(card()).toEqual({
			id = "BouncyBullets",
			name = "Bouncy Bullets",
			rarity = "Based",
			type = "Upgrade",
			target = "Self",
			image = "rbxassetid://133328929641375",
			effects = { { kind = "bounce", wallBounces = 1 } },
		})
	end)

	it("starts its line with the number, and says when another copy adds nothing", function()
		expect(CardText.effectLine(card())).toBe("+1 wall bounce for your shots")
		expect(CardText.effectLine(card(), 2)).toBe("+1 wall bounce for your shots")
		expect(CardText.effectLine(card(), 3)).toBe("No extra effect from another copy")
	end)

	it("turns a shot off 1 wall, 2 with two copies, and never more, at any level", function()
		expect(CardBuild.wallBounces(CardBuild.new({ card() }, { BouncyBullets = 5 }))).toBe(1)
		expect(CardBuild.wallBounces(CardBuild.new({ card(), card() }))).toBe(2)
		expect(CardBuild.wallBounces(CardBuild.new({ card(), card(), card() }))).toBe(2)
	end)
end)

return nil
