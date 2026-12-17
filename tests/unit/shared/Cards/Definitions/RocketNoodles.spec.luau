--!strict
-- Rocket Noodles (#14, plan card 11): Based Upgrade, projectiles 50% faster (ProjectileSpeed x1.5).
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
	local found = Cards.get("RocketNoodles")
	assert(found, "RocketNoodles is missing from the catalog")
	return found
end

describe("Rocket Noodles", function()
	it("is in the catalog with the plan's values", function()
		expect(card()).toEqual({
			id = "RocketNoodles",
			name = "Rocket Noodles",
			rarity = "Based",
			type = "Upgrade",
			target = "Self",
			image = "rbxassetid://95551545236466",
			effects = { { kind = "stat", stat = "ProjectileSpeed", mul = 1.5 } },
		})
	end)

	it("shows +50% projectile speed, and half that on a 3rd copy", function()
		expect(CardText.effectLine(card())).toBe("+50% projectile speed")
		expect(CardText.effectLine(card(), 3)).toBe("+25% projectile speed")
		expect(CardText.isHalfValue(card(), 3)).toBe(true)
	end)

	it("raises projectile speed through the modifier stack, the 3rd copy at half value", function()
		expect(CardBuild.stat(CardBuild.new({ card() }), "ProjectileSpeed", 100)).toBeCloseTo(150, 6)
		local three = CardBuild.new({ card(), card(), card() })
		expect(CardBuild.stat(three, "ProjectileSpeed", 100)).toBeCloseTo(100 * 1.5 * 1.5 * 1.25, 6)
	end)
end)

return nil
