--!strict
-- Bigger Mag (#14, plan card 6): Mid Upgrade, +50% ammo. Its "reload 10% slower" drawback came off in the balance pass (#26):
-- a fight rarely lasts past one magazine, so the drawback cost more than the extra ammo gave.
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
	local found = Cards.get("BiggerMag")
	assert(found, "BiggerMag is missing from the catalog")
	return found
end

describe("Bigger Mag", function()
	it("is in the catalog with the balance pass values (#26)", function()
		expect(card()).toEqual({
			id = "BiggerMag",
			name = "Bigger Mag",
			rarity = "Mid",
			type = "Upgrade",
			target = "Self",
			image = "rbxassetid://70731100791372",
			effects = {
				{ kind = "stat", stat = "MagSize", mul = 1.5 },
			},
		})
	end)

	it("shows +50% ammo, halved on a 3rd copy", function()
		expect(CardText.effectLine(card())).toBe("+50% ammo")
		expect(CardText.effectLine(card(), 3)).toBe("+25% ammo")
		expect(CardText.isHalfValue(card(), 3)).toBe(true)
	end)

	it("raises magazine size, and only that, through the modifier stack", function()
		local one = CardBuild.new({ card() })
		expect(CardBuild.stat(one, "MagSize", 10)).toBeCloseTo(15, 6)
		expect(CardBuild.stat(one, "ReloadTime", 2)).toBe(2)
		local three = CardBuild.new({ card(), card(), card() })
		expect(CardBuild.stat(three, "MagSize", 10)).toBeCloseTo(10 * 1.5 * 1.5 * 1.25, 6)
		expect(CardBuild.stat(three, "ReloadTime", 2)).toBe(2)
	end)
end)

return nil
