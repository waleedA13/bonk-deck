--!strict
-- Spam Clicker (#14, plan card 5): Mid Upgrade, +25% fire rate and +15% reload time (an upside and a drawback; was -10% damage until the balance pass, #26).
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
	local found = Cards.get("SpamClicker")
	assert(found, "SpamClicker is missing from the catalog")
	return found
end

describe("Spam Clicker", function()
	it("is in the catalog with the balance pass values (#26)", function()
		expect(card()).toEqual({
			id = "SpamClicker",
			name = "Spam Clicker",
			rarity = "Mid",
			type = "Upgrade",
			target = "Self",
			image = "rbxassetid://138873287680007",
			effects = {
				{ kind = "stat", stat = "FireRate", mul = 1.25 },
				{ kind = "stat", stat = "ReloadTime", mul = 1.15 },
			},
		})
	end)

	it("shows the upside and the drawback, both halved on a 3rd copy", function()
		expect(CardText.effectLine(card())).toBe("+25% fire rate, +15% reload time")
		expect(CardText.effectLine(card(), 3)).toBe("+12.5% fire rate, +7.5% reload time")
		expect(CardText.isHalfValue(card(), 3)).toBe(true)
	end)

	it("raises fire rate and reload time through the modifier stack", function()
		local one = CardBuild.new({ card() })
		expect(CardBuild.stat(one, "FireRate", 4)).toBeCloseTo(5, 6)
		expect(CardBuild.stat(one, "ReloadTime", 2)).toBeCloseTo(2.3, 6)
		expect(CardBuild.stat(one, "Damage", 20)).toBe(20)
		local three = CardBuild.new({ card(), card(), card() })
		expect(CardBuild.stat(three, "FireRate", 4)).toBeCloseTo(4 * 1.25 * 1.25 * 1.125, 6)
		expect(CardBuild.stat(three, "ReloadTime", 2)).toBeCloseTo(2 * 1.15 * 1.15 * 1.075, 6)
	end)
end)

return nil
