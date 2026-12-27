--!strict
-- Melon Head (#106): Based Curse, a head 2x as big for 8 s. That the bigger head is easier to hit, on the server too:
-- CombatService.spec.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardText = require(ReplicatedStorage.Shared.Cards.CardText)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local WHO = if Config.Hands.Enabled then "the target" else "the Leader"

local function card(): Cards.Card
	local found = Cards.get("MelonHead")
	assert(found, "MelonHead is missing from the catalog")
	return found
end

describe("Melon Head", function()
	it("is in the catalog with the issue's values", function()
		expect(card()).toEqual({
			id = "MelonHead",
			name = "Melon Head",
			rarity = "Based",
			type = "Curse",
			target = "Leader",
			image = "rbxassetid://132135126963744",
			effects = { { kind = "curse", headScale = 2, seconds = 8 } },
		})
	end)

	it("shows its effect line, the same on every copy", function()
		expect(CardText.effectLine(card())).toBe(`8 s: {WHO}'s head is 2x as big`)
		expect(CardText.effectLine(card(), 3)).toBe(`8 s: {WHO}'s head is 2x as big`)
	end)
end)

return nil
