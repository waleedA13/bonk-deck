--!strict
-- Card pictures come from one sheet (11 Blender renders, 256 px cells): CardArt says where each card's picture is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect

local Cards = require(ReplicatedStorage.Shared.Cards)
local CardArt = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardIcons.CardArt)

describe("CardArt.rect", function()
	it("has a picture for every card in the catalog that is not a Curse", function()
		for _, card in Cards.all() do
			if card.type ~= "Curse" then
				expect(`{card.id}: {CardArt.rect(card.id) ~= nil}`).toBe(`{card.id}: true`) -- names the card on failure
			end
		end
	end)

	it("gives each card its own cell inside the sheet", function()
		local seen = {}
		for _, id in CardArt.ORDER do
			local offset = assert(CardArt.rect(id))
			local key = `{offset.X},{offset.Y}`
			expect(seen[key]).toBeNil()
			seen[key] = true
			expect(offset.X % CardArt.CELL).toBe(0)
			expect(offset.Y % CardArt.CELL).toBe(0)
			expect(offset.X + CardArt.CELL <= CardArt.SHEET_SIZE.X).toBe(true)
			expect(offset.Y + CardArt.CELL <= CardArt.SHEET_SIZE.Y).toBe(true)
		end
	end)

	it("has none for a card it does not know", function()
		expect(CardArt.rect("NotACard")).toBeNil()
	end)

	it("names only real cards", function()
		for _, id in CardArt.ORDER do
			expect(`{id}: {Cards.has(id)}`).toBe(`{id}: true`)
		end
	end)
end)
