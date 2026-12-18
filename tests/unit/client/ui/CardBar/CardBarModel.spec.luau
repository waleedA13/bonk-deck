--!strict
-- Spec for src/client/ui/CardBar/CardBarModel.luau: the hand you hold in a match (#109).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local CardBarModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardBar.CardBarModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local PC = Vector2.new(1280, 720)
local PHONE = Vector2.new(844, 390)

describe("CardBarModel selection", function()
	it("starts on the first card, or on none when the hand is empty", function()
		expect(CardBarModel.new({ "A", "B" }).selected).toBe(1)
		expect(CardBarModel.new({}).selected).toBe(0)
	end)

	it("scrolls to the next and previous card and wraps at both ends", function()
		local hand = CardBarModel.new({ "A", "B", "C" })
		CardBarModel.scroll(hand, 1)
		expect(hand.selected).toBe(2)
		CardBarModel.scroll(hand, 2)
		expect(hand.selected).toBe(1)
		CardBarModel.scroll(hand, -1)
		expect(hand.selected).toBe(3)
	end)

	it("ignores a scroll or a use with no cards", function()
		local hand = CardBarModel.new({})
		CardBarModel.scroll(hand, 1)
		expect(hand.selected).toBe(0)
		expect(CardBarModel.use(hand)).toBeNil()
	end)

	it("jumps to a card by its place and refuses a place with no card", function()
		local hand = CardBarModel.new({ "A", "B", "C" })
		expect(CardBarModel.select(hand, 3)).toBe(true)
		expect(hand.selected).toBe(3)
		expect(CardBarModel.select(hand, 4)).toBe(false)
		expect(CardBarModel.select(hand, 0)).toBe(false)
		expect(CardBarModel.select(hand, 1.5)).toBe(false)
		expect(hand.selected).toBe(3)
	end)
end)

describe("CardBarModel.use", function()
	it("takes the selected card out of the hand and returns its id", function()
		local hand = CardBarModel.new({ "A", "B", "C" })
		CardBarModel.select(hand, 2)
		expect(CardBarModel.use(hand)).toBe("B")
		expect(hand.ids).toEqual({ "A", "C" })
		expect(hand.selected).toBe(2) -- the card that slid into its place
	end)

	it("steps back when the last card in the row is used, and to none when the hand empties", function()
		local hand = CardBarModel.new({ "A", "B" })
		CardBarModel.select(hand, 2)
		CardBarModel.use(hand)
		expect(hand.selected).toBe(1)
		CardBarModel.use(hand)
		expect(hand.selected).toBe(0)
		expect(hand.ids).toEqual({})
	end)

	it("takes only one copy of a card held twice", function()
		local hand = CardBarModel.new({ "A", "A" })
		CardBarModel.use(hand)
		expect(hand.ids).toEqual({ "A" })
	end)
end)

describe("CardBarModel.tap", function()
	it("switches to another card on the first tap and uses it on the second", function()
		local hand = CardBarModel.new({ "A", "B" })
		expect(CardBarModel.tap(hand, 2)).toBeNil()
		expect(hand.selected).toBe(2)
		expect(CardBarModel.tap(hand, 2)).toBe("B")
		expect(hand.ids).toEqual({ "A" })
	end)
end)

describe("CardBarModel.setHand", function()
	it("keeps the selected place when cards are dealt, and clamps it when the hand shrinks", function()
		local hand = CardBarModel.new({ "A", "B", "C" })
		CardBarModel.select(hand, 3)
		CardBarModel.setHand(hand, { "A", "B", "C", "D" })
		expect(hand.selected).toBe(3)
		CardBarModel.setHand(hand, { "A" })
		expect(hand.selected).toBe(1)
		CardBarModel.setHand(hand, {})
		expect(hand.selected).toBe(0)
		CardBarModel.setHand(hand, { "Z" })
		expect(hand.selected).toBe(1)
	end)
end)

describe("CardBarModel.setHand, a card dealt in front", function()
	it("stays on the card you had selected when a new card shifts it along", function()
		local hand = CardBarModel.new({ "B", "C" })
		CardBarModel.select(hand, 2)
		CardBarModel.setHand(hand, { "A", "B", "C" })
		expect(hand.ids[hand.selected]).toBe("C")
	end)

	it("holds no more cards than the bar shows", function()
		local ids = {}
		for i = 1, CardBarModel.MAX_SHOWN + 3 do
			table.insert(ids, `Card{i}`)
		end
		local hand = CardBarModel.new(ids)
		expect(#hand.ids).toBe(CardBarModel.MAX_SHOWN)
		CardBarModel.setHand(hand, ids)
		expect(#hand.ids).toBe(CardBarModel.MAX_SHOWN)
	end)
end)

describe("CardBarModel.layout", function()
	it("keeps every card and the lifted card on screen and left of the centre", function()
		for _, screen in { PC, PHONE } do
			for count = 1, CardBarModel.MAX_SHOWN do
				for selected = 1, count do
					local size, places, lifted = CardBarModel.layout(count, selected, screen)
					expect(#places).toBe(count)
					local right = lifted.position.X + lifted.size.X
					local low = lifted.position.Y + lifted.size.Y
					for _, place in places do
						right = math.max(right, place.position.X + size.X)
						low = math.max(low, place.position.Y + size.Y)
						expect(place.position.X >= 0).toBe(true)
					end
					expect(`{screen} {count} {selected} {right < screen.X / 2}`).toBe(
						`{screen} {count} {selected} true`
					)
					expect(low <= screen.Y).toBe(true)
					expect(lifted.position.X >= 0 and lifted.position.Y >= 0).toBe(true)
				end
			end
		end
	end)

	it("lifts the selected card bigger than the stack, and big enough to tap", function()
		for _, screen in { PC, PHONE } do
			local size, _, lifted = CardBarModel.layout(5, 3, screen)
			expect(lifted.size.X > size.X).toBe(true)
			expect(size.X >= UiStyle.MinTouch).toBe(true)
		end
	end)

	it("keeps the stack off the thumbstick on a phone: nothing in the bottom half", function()
		local size, places, lifted = CardBarModel.layout(5, 1, PHONE)
		for _, place in places do
			expect(place.position.Y + size.Y <= PHONE.Y * CardBarModel.PHONE_BOTTOM).toBe(true)
		end
		expect(lifted.position.Y + lifted.size.Y <= PHONE.Y * CardBarModel.PHONE_BOTTOM).toBe(true)
	end)
end)
