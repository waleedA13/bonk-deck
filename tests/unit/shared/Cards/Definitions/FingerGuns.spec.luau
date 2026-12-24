--!strict
-- Finger Guns (#105): Lil Rizzler's character card, +30% fire rate and -15% damage (design note).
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
	local found = Cards.get("FingerGuns")
	assert(found, "FingerGuns is missing from the catalog")
	return found
end

describe("Finger Guns", function()
	it("is in the catalog as Lil Rizzler's card, with the design note's values", function()
		expect(card()).toEqual({
			id = "FingerGuns",
			name = "Finger Guns",
			rarity = "Mid",
			type = "Upgrade",
			target = "Self",
			character = "LilRizzler",
			image = "rbxassetid://87393732679995",
			effects = {
				{ kind = "stat", stat = "FireRate", mul = 1.3 },
				{ kind = "stat", stat = "Damage", mul = 0.85 },
			},
		})
	end)

	it("shows the upside and the drawback", function()
		expect(CardText.effectLine(card())).toBe("+30% fire rate, -15% damage")
	end)

	it("raises fire rate and lowers damage through the modifier stack", function()
		local build = CardBuild.new({ card() })
		expect(CardBuild.stat(build, "FireRate", 4)).toBeCloseTo(5.2, 6)
		expect(CardBuild.stat(build, "Damage", 20)).toBeCloseTo(17, 6)
	end)
end)

return nil
