--!strict
-- Banana Drop (#14, plan card 7): Mid Upgrade. Dodging leaves a banana peel; enemies who step on it spin for 1 s.
-- A 2nd copy adds nothing (the longest spin wins), so the draft never offers one.
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local CardText = require(ReplicatedStorage.Shared.Cards.CardText)
local CardValidator = require(ReplicatedStorage.Shared.Cards.CardValidator)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Stacking = require(ReplicatedStorage.Shared.Cards.Stacking)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function card(): Cards.Card
	local found = Cards.get("BananaDrop")
	assert(found, "BananaDrop is missing from the catalog")
	return found
end

describe("Banana Drop", function()
	it("loads from the catalog as the plan states it, and is valid", function()
		local banana = card()
		expect(banana.name).toBe("Banana Drop")
		expect(banana.rarity).toBe("Mid")
		expect(banana.type).toBe("Upgrade")
		expect(banana.target).toBe("Self")
		expect(banana.flavour).toBe("Leave a little gift on your way out.")
		expect(banana.effects).toEqual({ { kind = "onDodge", drop = "BananaPeel", spinSeconds = 1 } })
		expect(CardValidator.validate(banana)).toEqual({})
	end)

	it("shows the 1 s spin, and says a 2nd copy adds nothing", function()
		expect(CardText.effectLine(card())).toBe("1 s spin for enemies who step on your dodge's banana peel")
		expect(CardText.effectLine(card(), 2)).toBe("No extra effect from another copy")
		expect(CardText.isHalfValue(card(), 3)).toBe(false)
	end)

	it("drops one banana peel per dodge, and the draft skips a 2nd copy", function()
		expect(CardBuild.dodgeDrops(CardBuild.new({ card() }))).toEqual({ { drop = "BananaPeel", spinSeconds = 1 } })
		expect(CardBuild.dodgeDrops(CardBuild.new({ card(), card() }))).toEqual({
			{ drop = "BananaPeel", spinSeconds = 1 },
		})
		expect(Stacking.wouldAddNothing(card(), 0)).toBe(false)
		expect(Stacking.wouldAddNothing(card(), 1)).toBe(true)
	end)
end)

return nil
