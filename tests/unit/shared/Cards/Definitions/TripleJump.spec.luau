--!strict
-- Triple Jump (#14, plan card 8): Based Upgrade, +1 air jump. Air jumps stack like stats and round down
-- (HANDOFF §7): copies 1 and 2 add a jump each, the 3rd adds half (nothing yet), the 4th completes the next jump.
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local CardText = require(ReplicatedStorage.Shared.Cards.CardText)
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
	it("is in the catalog with the plan's values", function()
		expect(card()).toEqual({
			id = "TripleJump",
			name = "Triple Jump",
			rarity = "Based",
			type = "Upgrade",
			target = "Self",
			image = "rbxassetid://134240813696396",
			effects = { { kind = "jump", airJumps = 1 } },
		})
	end)

	it("shows +1 air jump, and nothing for a 3rd copy", function()
		expect(CardText.effectLine(card())).toBe("+1 air jump")
		expect(CardText.effectLine(card(), 2)).toBe("+1 air jump")
		expect(CardText.effectLine(card(), 3)).toBe("No extra effect from another copy")
		expect(CardText.effectLine(card(), 4)).toBe("+1 air jump")
	end)

	it("gives whole air jumps through the jump handler", function()
		expect(CardBuild.airJumps(CardBuild.new({}))).toBe(0)
		expect(CardBuild.airJumps(CardBuild.new({ card() }))).toBe(1)
		expect(CardBuild.airJumps(CardBuild.new({ card(), card() }))).toBe(2)
		expect(CardBuild.airJumps(CardBuild.new({ card(), card(), card() }))).toBe(2)
		expect(CardBuild.airJumps(CardBuild.new({ card(), card(), card(), card() }))).toBe(3)
	end)

	it("is not offered when the next copy would add nothing (the 3rd)", function()
		expect(Stacking.wouldAddNothing(card(), 1)).toBe(false)
		expect(Stacking.wouldAddNothing(card(), 2)).toBe(true)
		expect(Stacking.wouldAddNothing(card(), 3)).toBe(false)
	end)
end)

return nil
