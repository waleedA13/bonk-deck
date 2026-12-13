--!strict
-- Triple Jump (#14, plan card 8): Based Upgrade, +1 air jump. Copies after the 2nd count half and air jumps round
-- down, so a 3rd copy adds nothing (the draft skips it) and a 4th adds a jump again.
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
	local found = Cards.get("TripleJump")
	assert(found, "TripleJump is missing from the catalog")
	return found
end

describe("Triple Jump", function()
	it("loads from the catalog as the plan states it, and is valid", function()
		local jump = card()
		expect(jump.name).toBe("Triple Jump")
		expect(jump.rarity).toBe("Based")
		expect(jump.type).toBe("Upgrade")
		expect(jump.target).toBe("Self")
		expect(jump.flavour).toBe("The floor is more of a rumour.")
		expect(jump.effects).toEqual({ { kind = "jump", airJumps = 1 } })
		expect(CardValidator.validate(jump)).toEqual({})
	end)

	it("shows +1 air jump, nothing for a 3rd copy, and +1 again for a 4th", function()
		expect(CardText.effectLine(card())).toBe("+1 air jump")
		expect(CardText.effectLine(card(), 2)).toBe("+1 air jump")
		expect(CardText.effectLine(card(), 3)).toBe("No extra effect from another copy")
		expect(CardText.effectLine(card(), 4)).toBe("+1 air jump")
	end)

	it("adds whole air jumps, and the draft skips a 3rd copy", function()
		expect(CardBuild.airJumps(CardBuild.new({ card() }))).toBe(1)
		expect(CardBuild.airJumps(CardBuild.new({ card(), card() }))).toBe(2)
		expect(CardBuild.airJumps(CardBuild.new({ card(), card(), card() }))).toBe(2)
		expect(Stacking.wouldAddNothing(card(), 1)).toBe(false)
		expect(Stacking.wouldAddNothing(card(), 2)).toBe(true)
	end)
end)

return nil
