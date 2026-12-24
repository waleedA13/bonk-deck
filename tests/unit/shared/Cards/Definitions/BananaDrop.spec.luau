--!strict
-- Banana Drop (#14, plan card 7): Mid Upgrade. Each dodge leaves a banana peel; an enemy who steps on it spins for
-- 1 s. The spin takes the longest copy (HANDOFF §7), so a 2nd copy adds nothing and the draft never offers one.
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
	local found = Cards.get("BananaDrop")
	assert(found, "BananaDrop is missing from the catalog")
	return found
end

describe("Banana Drop", function()
	it("is in the catalog with the plan's values", function()
		expect(card()).toEqual({
			id = "BananaDrop",
			name = "Banana Drop",
			rarity = "Mid",
			type = "Upgrade",
			target = "Self",
			image = "rbxassetid://121228142647150",
			effects = { { kind = "onDodge", drop = "BananaPeel", spinSeconds = 1 } },
		})
	end)

	it("shows the 1 s spin, and that a 2nd copy adds nothing", function()
		expect(CardText.effectLine(card())).toBe("1 s spin for enemies who step on your dodge's banana peel")
		expect(CardText.effectLine(card(), 2)).toBe("No extra effect from another copy")
		expect(CardText.isHalfValue(card(), 3)).toBe(false)
	end)

	it("leaves one banana peel per dodge through the onDodge handler, never a longer spin", function()
		local peel = { { drop = "BananaPeel", spinSeconds = 1 } }
		expect(CardBuild.dodgeDrops(CardBuild.new({}))).toEqual({})
		expect(CardBuild.dodgeDrops(CardBuild.new({ card() }))).toEqual(peel)
		expect(CardBuild.dodgeDrops(CardBuild.new({ card(), card(), card() }))).toEqual(peel)
	end)

	it("is offered once: the draft skips a 2nd copy", function()
		expect(Stacking.wouldAddNothing(card(), 0)).toBe(false)
		expect(Stacking.wouldAddNothing(card(), 1)).toBe(true)
	end)
end)

return nil
