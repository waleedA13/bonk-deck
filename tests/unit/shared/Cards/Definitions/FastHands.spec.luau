--!strict
-- Fast Hands (#14, plan card 9): Based Upgrade, reload 50% faster (40% until the balance pass, #26). A faster reload is a
-- shorter reload time: ReloadTime x0.5 (time-stat decision, HANDOFF §7), shown as "-50% reload time".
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
	local found = Cards.get("FastHands")
	assert(found, "FastHands is missing from the catalog")
	return found
end

describe("Fast Hands", function()
	it("is in the catalog with the balance pass values (#26)", function()
		expect(card()).toEqual({
			id = "FastHands",
			name = "Fast Hands",
			rarity = "Based",
			type = "Upgrade",
			target = "Self",
			image = "rbxassetid://130754543171498",
			effects = { { kind = "stat", stat = "ReloadTime", mul = 0.5 } },
		})
	end)

	it("shows -50% reload time, and half that on a 3rd copy", function()
		expect(CardText.effectLine(card())).toBe("-50% reload time")
		expect(CardText.effectLine(card(), 3)).toBe("-25% reload time")
		expect(CardText.isHalfValue(card(), 3)).toBe(true)
	end)

	it("shortens reload time through the modifier stack, the 3rd copy at half value", function()
		expect(CardBuild.stat(CardBuild.new({ card() }), "ReloadTime", 2)).toBeCloseTo(1, 6)
		expect(CardBuild.stat(CardBuild.new({ card(), card() }), "ReloadTime", 2)).toBeCloseTo(0.5, 6)
		local three = CardBuild.new({ card(), card(), card() })
		expect(CardBuild.stat(three, "ReloadTime", 2)).toBeCloseTo(2 * 0.5 * 0.5 * 0.75, 6)
	end)
end)

return nil
