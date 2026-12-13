--!strict
-- Bigger Mag (#14, plan card 6): Mid Upgrade, +50% ammo, reload 10% slower (reload time x1.1, README).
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
	local found = Cards.get("BiggerMag")
	assert(found, "BiggerMag is missing from the catalog")
	return found
end

describe("Bigger Mag", function()
	it("loads from the catalog as the plan states it, and is valid", function()
		local mag = card()
		expect(mag.name).toBe("Bigger Mag")
		expect(mag.rarity).toBe("Mid")
		expect(mag.type).toBe("Upgrade")
		expect(mag.target).toBe("Self")
		expect(mag.flavour).toBeNil()
		expect(mag.effects).toEqual({
			{ kind = "stat", stat = "MagSize", mul = 1.5 },
			{ kind = "stat", stat = "ReloadTime", mul = 1.1 },
		})
		expect(CardValidator.validate(mag)).toEqual({})
	end)

	it("shows the upside and the drawback, both halved on a 3rd copy", function()
		expect(CardText.effectLine(card())).toBe("+50% ammo, +10% reload time")
		expect(CardText.effectLine(card(), 3)).toBe("+25% ammo, +5% reload time")
		expect(CardText.isHalfValue(card(), 3)).toBe(true)
	end)

	it("raises magazine size and reload time through the modifier stack", function()
		local one = CardBuild.new({ card() })
		expect(CardBuild.stat(one, "MagSize", 10)).toBeCloseTo(15, 6)
		expect(CardBuild.stat(one, "ReloadTime", 2)).toBeCloseTo(2.2, 6)
		local three = CardBuild.new({ card(), card(), card() })
		expect(CardBuild.stat(three, "MagSize", 10)).toBeCloseTo(10 * 1.5 * 1.5 * 1.25, 6)
		expect(CardBuild.stat(three, "ReloadTime", 2)).toBeCloseTo(2 * 1.1 * 1.1 * 1.05, 6)
	end)
end)

return nil
