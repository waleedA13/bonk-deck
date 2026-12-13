--!strict
-- Rocket Noodles (#14, plan card 11): Based Upgrade, projectiles 50% faster.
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
	local found = Cards.get("RocketNoodles")
	assert(found, "RocketNoodles is missing from the catalog")
	return found
end

describe("Rocket Noodles", function()
	it("loads from the catalog as the plan states it, and is valid", function()
		local noodles = card()
		expect(noodles.name).toBe("Rocket Noodles")
		expect(noodles.rarity).toBe("Based")
		expect(noodles.type).toBe("Upgrade")
		expect(noodles.target).toBe("Self")
		expect(noodles.flavour).toBe("Al dente at the speed of sound.")
		expect(noodles.effects).toEqual({ { kind = "stat", stat = "ProjectileSpeed", mul = 1.5 } })
		expect(CardValidator.validate(noodles)).toEqual({})
	end)

	it("shows +50% projectile speed, and +25% on a 3rd copy", function()
		expect(CardText.effectLine(card())).toBe("+50% projectile speed")
		expect(CardText.effectLine(card(), 3)).toBe("+25% projectile speed")
		expect(CardText.isHalfValue(card(), 3)).toBe(true)
	end)

	it("raises projectile speed through the modifier stack", function()
		expect(CardBuild.stat(CardBuild.new({ card() }), "ProjectileSpeed", 100)).toBeCloseTo(150, 6)
		local three = CardBuild.new({ card(), card(), card() })
		expect(CardBuild.stat(three, "ProjectileSpeed", 100)).toBeCloseTo(100 * 1.5 * 1.5 * 1.25, 6)
	end)
end)

return nil
