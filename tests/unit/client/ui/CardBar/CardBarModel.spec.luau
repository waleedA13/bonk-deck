--!strict
-- Spec for src/client/ui/CardBar/CardBarModel.luau: the hand you hold in a match (#109).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local TextService = game:GetService("TextService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local CardText = require(ReplicatedStorage.Shared.Cards.CardText)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local DraftModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.Draft.DraftModel)
local HudModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.HudModel)
local WeaponBarModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.WeaponBarModel)
local CardBarModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardBar.CardBarModel)
local TouchLayout = require(StarterPlayer.StarterPlayerScripts.Client.Input.TouchLayout)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local PC = Vector2.new(1280, 720)
local PHONE = Vector2.new(844, 390)
-- Safe areas: the smallest phone, the Galaxy A06, two common phones, a tablet and PC windows.
local SCREENS = {
	Vector2.new(568, 262),
	Vector2.new(705, 280),
	Vector2.new(667, 317),
	Vector2.new(748, 332),
	Vector2.new(1024, 710),
	Vector2.new(1280, 662),
	Vector2.new(1920, 1022),
}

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

describe("CardBarModel.arm", function()
	local function armed(): CardBarModel.Hand
		local hand = CardBarModel.new({ "A", "B", "C" })
		CardBarModel.arm(hand)
		return hand
	end

	it("readies the raised card, and nothing in an empty hand", function()
		expect(CardBarModel.new({ "A" }).armed).toBe(false)
		expect(armed().armed).toBe(true)
		local none = CardBarModel.new({})
		CardBarModel.arm(none)
		expect(none.armed).toBe(false)
	end)

	it("ends as you switch or use it; a wheel or D-pad step also puts your only card down", function()
		local ends: { (CardBarModel.Hand) -> () } = {
			function(hand)
				CardBarModel.select(hand, 2)
			end,
			function(hand)
				CardBarModel.scroll(hand, 1)
			end,
			function(hand)
				CardBarModel.use(hand)
			end,
		}
		for _, change in ends do
			local hand = armed()
			change(hand)
			expect(hand.armed).toBe(false)
		end
		local one = CardBarModel.new({ "A" })
		CardBarModel.arm(one)
		CardBarModel.scroll(one, 1)
		expect(one.armed).toBe(false)
	end)

	it("lasts through the server's word on the hand while the same card is up", function()
		local hand = armed()
		CardBarModel.setHand(hand, { "0", "A", "B" })
		expect(hand.ids[hand.selected]).toBe("A")
		expect(hand.armed).toBe(true)
		CardBarModel.setHand(hand, { "B" })
		expect(hand.armed).toBe(false)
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

	it("stays on your copy, not the character card's, when both are the same card", function()
		local hand = CardBarModel.new({ "B", "Hero" }, "Hero")
		CardBarModel.select(hand, 3)
		CardBarModel.setHand(hand, { "A", "B", "Hero" }, "Hero")
		expect(hand.selected).toBe(4)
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

describe("CardBarModel, the character card", function()
	it("always sits in the first place, whatever the deal", function()
		local hand = CardBarModel.new({ "B", "A" }, "Hero")
		expect(hand.ids).toEqual({ "Hero", "B", "A" })
		expect(CardBarModel.isCharacter(hand, 1)).toBe(true)
		expect(CardBarModel.isCharacter(hand, 2)).toBe(false)
		CardBarModel.setHand(hand, { "C" }, "Hero")
		expect(hand.ids).toEqual({ "Hero", "C" })
		expect(CardBarModel.isCharacter(hand, 1)).toBe(true)
	end)

	it("marks no card when the hand has no character card", function()
		local hand = CardBarModel.new({ "A" })
		expect(CardBarModel.isCharacter(hand, 1)).toBe(false)
		CardBarModel.setHand(hand, { "A" }, "Hero")
		CardBarModel.setHand(hand, { "A" })
		expect(hand.ids).toEqual({ "A" })
		expect(CardBarModel.isCharacter(hand, 1)).toBe(false)
	end)

	it("is gone once used, and the next card is not marked in its place", function()
		local hand = CardBarModel.new({ "A" }, "Hero")
		expect(CardBarModel.use(hand)).toBe("Hero")
		expect(hand.ids).toEqual({ "A" })
		expect(CardBarModel.isCharacter(hand, 1)).toBe(false)
	end)

	it("stays marked when another card is used", function()
		local hand = CardBarModel.new({ "A" }, "Hero")
		CardBarModel.select(hand, 2)
		expect(CardBarModel.use(hand)).toBe("A")
		expect(CardBarModel.isCharacter(hand, 1)).toBe(true)
	end)

	it("comes on top of a full hand", function()
		local ids = {}
		for i = 1, CardBarModel.MAX_SHOWN + 2 do
			table.insert(ids, `Card{i}`)
		end
		expect(#CardBarModel.new(ids, "Hero").ids).toBe(CardBarModel.MAX_SHOWN + 1)
	end)
end)

describe("CardBarModel.value", function()
	it("gives the exact number a card's effect line starts with", function()
		expect(CardBarModel.value("+15% damage")).toBe("+15%")
		expect(CardBarModel.value("-50% reload time")).toBe("-50%")
		expect(CardBarModel.value("+1 air jump")).toBe("+1")
		expect(CardBarModel.value("+12.5 max HP")).toBe("+12.5")
		expect(CardBarModel.value("20% of the damage you deal heals you")).toBe("20%")
		expect(CardBarModel.value("1.5 s spin")).toBe("1.5 s")
		expect(CardBarModel.value("8 s: the Leader glows")).toBe("8 s")
	end)

	it("shows each pack card's number on a stacked card (#205, #206)", function()
		local values: { [string]: string } = {
			SnackBreak = "+3",
			MainCharacterEnergy = "+35%",
			UnderdogArc = "+15%",
			GravityIsOptional = "-75%",
			BouncyBullets = "+1",
		}
		for id, value in values do
			local card = Cards.get(id)
			assert(card, `{id} is missing from the catalog`)
			expect(CardBarModel.value(CardText.effectLine(card, 1))).toBe(value)
		end
	end)

	it("gives nothing for a line with no number in front, or no line", function()
		expect(CardBarModel.value("No extra effect from another copy")).toBe("")
		expect(CardBarModel.value(nil)).toBe("")
	end)
end)

describe("CardBarModel.stripValue", function()
	it("shows the whole value on a strip with room for it", function()
		expect(CardBarModel.stripValue("+15%", 66)).toBe("+15%")
		expect(CardBarModel.stripValue("1.5 s", 66)).toBe("1.5 s")
	end)

	it("drops the unit, then the plus, as the strip narrows; a minus stays", function()
		expect(CardBarModel.stripValue("+15%", 33)).toBe("+15")
		expect(CardBarModel.stripValue("+100%", 33)).toBe("100")
		expect(CardBarModel.stripValue("-50%", 33)).toBe("-50")
		expect(CardBarModel.stripValue("8 s", 16)).toBe("8")
		expect(CardBarModel.stripValue("", 16)).toBe("")
		expect(CardBarModel.stripValue("1.5 s", 33)).toBe("1.5")
	end)

	it("shows nothing rather than a number the next card would cut", function()
		expect(CardBarModel.stripValue("-50%", 22)).toBe("")
		expect(CardBarModel.stripValue("+100%", 22)).toBe("")
		expect(CardBarModel.stripValue("+15%", 22)).toBe("15")
	end)

	it("fits every card's value on a full hand's strip, on PC and a phone", function()
		for _, screen in { PC, PHONE } do
			local count = CardBarModel.MAX_SHOWN + 1
			local _, _, _, pile = CardBarModel.layout(count, count, screen)
			for _, card in Cards.all() do
				local value = CardBarModel.value(CardText.effectLine(card, 1))
				local shown = CardBarModel.stripValue(value, pile.strip)
				expect(`{screen.X} {card.id} {(shown == "") == (value == "")}`).toBe(`{screen.X} {card.id} true`)
			end
		end
	end)
end)

describe("CardBarModel.stripValue on the smallest phones", function()
	it("shows the number on every tile of a full hand, whole on a Galaxy A06", function()
		for _, screen in { Vector2.new(568, 262), Vector2.new(705, 280) } do
			local count = CardBarModel.MAX_SHOWN + 1
			local _, _, _, pile = CardBarModel.layout(count, count, screen)
			expect(CardBarModel.stripValue("-50%", pile.strip)).toBe(if screen.X < 600 then "-50" else "-50%")
			expect(CardBarModel.stripValue("+50%", pile.strip)).toBe(if screen.X < 600 then "50" else "+50%")
		end
	end)
end)

describe("CardBarModel.giveBack", function()
	it("goes back to a refused card", function()
		local hand = CardBarModel.new({ "A", "B", "C" })
		CardBarModel.use(hand)
		CardBarModel.setHand(hand, { "A", "B", "C" })
		expect(hand.ids[hand.selected]).toBe("B")
		expect(CardBarModel.giveBack(hand, "A")).toBe(true) -- so the bar says why above this card
		expect(hand.ids[hand.selected]).toBe("A")
	end)

	it("comes back lowered, also when the card after it was readied meanwhile", function()
		local hand = CardBarModel.new({ "Zoomies", "ButterFingers" })
		CardBarModel.use(hand)
		CardBarModel.arm(hand) -- the Curse behind it, before the server answered
		CardBarModel.setHand(hand, { "Zoomies", "ButterFingers" })
		expect(CardBarModel.giveBack(hand, "Zoomies")).toBe(true)
		expect(hand.armed).toBe(false)
	end)

	it("goes back after a second card was used without switching", function()
		local hand = CardBarModel.new({ "A", "B", "C" })
		CardBarModel.use(hand)
		CardBarModel.use(hand)
		CardBarModel.setHand(hand, { "A", "C" })
		CardBarModel.giveBack(hand, "A")
		expect(hand.ids[hand.selected]).toBe("A")
	end)

	it("goes back to the character card", function()
		local hand = CardBarModel.new({ "A", "B" }, "Hero")
		CardBarModel.use(hand)
		CardBarModel.setHand(hand, { "A", "B" }, "Hero")
		CardBarModel.giveBack(hand, "Hero")
		expect(hand.selected).toBe(1)
	end)

	it("stays when you switched since, by wheel or by picking a card", function()
		local switches: { (CardBarModel.Hand) -> () } = {
			function(hand)
				CardBarModel.scroll(hand, 1)
			end,
			function(hand)
				CardBarModel.select(hand, 2)
			end,
		}
		for _, switch in switches do
			local hand = CardBarModel.new({ "A", "B", "C" })
			CardBarModel.use(hand)
			switch(hand)
			CardBarModel.setHand(hand, { "A", "B", "C" })
			expect(CardBarModel.giveBack(hand, "A")).toBe(false) -- the reason isn't about the raised card
			expect(hand.ids[hand.selected]).toBe("C")
		end
	end)

	it("counts the switch from that card's own use", function()
		local hand = CardBarModel.new({ "A", "B", "C" })
		CardBarModel.use(hand)
		CardBarModel.scroll(hand, 1)
		CardBarModel.use(hand) -- C, after the switch
		CardBarModel.setHand(hand, { "A", "B" })
		CardBarModel.giveBack(hand, "A")
		expect(hand.ids[hand.selected]).toBe("B")
	end)

	it("doesn't count a key for the card you are on already", function()
		local hand = CardBarModel.new({ "A", "B" })
		CardBarModel.use(hand)
		CardBarModel.select(hand, 1)
		CardBarModel.scroll(hand, 1) -- one card left: nowhere to go
		CardBarModel.setHand(hand, { "A", "B" })
		CardBarModel.giveBack(hand, "A")
		expect(hand.ids[hand.selected]).toBe("A")
	end)

	it("ignores a card that isn't in the hand or was never used", function()
		local hand = CardBarModel.new({ "A", "B" })
		CardBarModel.use(hand)
		CardBarModel.giveBack(hand, "A")
		expect(hand.ids[hand.selected]).toBe("B")
		CardBarModel.setHand(hand, { "B", "C" })
		CardBarModel.giveBack(hand, "C")
		expect(hand.ids[hand.selected]).toBe("B")
	end)
end)

describe("CardBarModel.tapHint (#28)", function()
	it("shows on touch while a card can be played, until you played your first one", function()
		local hand = CardBarModel.new({ "A", "B" })
		expect(CardBarModel.tapHint(hand, true, false)).toBe(true)
		expect(CardBarModel.tapHint(hand, true, true)).toBe(false) -- the break, or you are out
		expect(CardBarModel.tapHint(hand, false, false)).toBe(false) -- a computer shows its key there
		CardBarModel.arm(hand) -- a Curse you readied waits for a target, not for a tap alone
		expect(CardBarModel.tapHint(hand, true, false)).toBe(false)
		CardBarModel.select(hand, 2)
		expect(CardBarModel.tapHint(hand, true, false)).toBe(true)
		CardBarModel.use(hand)
		CardBarModel.setHand(hand, { "C", "D" }) -- the next round, or the next match
		expect(CardBarModel.tapHint(hand, true, false)).toBe(false)
	end)
end)

describe("CardBarModel.reasonPlace", function()
	it("sits above the raised card, on screen, and on a phone left of the round timer", function()
		local screens = {
			Vector2.new(1920, 1080),
			Vector2.new(1366, 768),
			PHONE,
			Vector2.new(720, 336),
			Vector2.new(705, 280),
			Vector2.new(667, 317),
			Vector2.new(568, 262),
		}
		for _, screen in screens do
			for _, count in { 1, 6, CardBarModel.MAX_SHOWN + 1 } do
				local _, _, lifted = CardBarModel.layout(count, 1, screen)
				local box = CardBarModel.reasonPlace(count, 1, screen)
				local corner = box.position + box.size
				local name = `{screen.X} {count}`
				expect(`{name} {box.position.X >= CardBarModel.MARGIN and box.position.Y >= 0}`).toBe(`{name} true`)
				expect(`{name} {corner.Y <= lifted.position.Y}`).toBe(`{name} true`)
				local timer = screen.X / 2 - HudModel.Sizes.Pill.X * HudModel.scale(screen) / 2
				if screen.Y < HudModel.PHONE_HEIGHT then
					expect(`{name} {corner.X <= timer}`).toBe(`{name} true`)
				else
					local middle = CardBarModel.MARGIN + lifted.position.X + lifted.size.X / 2
					expect(`{name} {math.abs(box.position.X + box.size.X / 2 - middle) < 1}`).toBe(`{name} true`)
				end
				-- how many cards you hold stays readable meanwhile, and the health bar above
				for _, shapeName in { "Open", "Aim" } do
					local shape: CardBarModel.Shape = shapeName :: any
					local _, _, _, pile = CardBarModel.layout(count, 1, screen, false, shape)
					local clear = pile.count == nil
						or corner.Y <= pile.count.Y
						or corner.X <= CardBarModel.MARGIN + pile.count.X
					expect(`{name} {shape} {clear}`).toBe(`{name} {shape} true`)
				end
				if screen.Y < HudModel.PHONE_HEIGHT then
					local health = (HudModel.Sizes.Margin + HudModel.Sizes.Vitals.Y) * HudModel.scale(screen)
					expect(`{name} {box.position.Y >= health}`).toBe(`{name} true`)
				end
				-- two lines at the smallest text size: room for a longer language
				expect(
					`{name} {box.size.X >= (if screen.X < 600 then 170 else 220) and box.size.Y >= 2 * UiStyle.MinText + 4}`
				).toBe(`{name} true`)
			end
		end
	end)
end)

describe("CardBarModel.layout, reading a full hand", function()
	it("lets every card behind peek out by a share of its width on a computer", function()
		local count = CardBarModel.MAX_SHOWN + 1
		local size, places = CardBarModel.layout(count, 1, PC)
		for i = 3, count do -- place 1 is selected: the others sit behind it in hand order
			local step = places[i].position.X - places[i - 1].position.X
			expect(step >= size.X * CardBarModel.PEEK).toBe(true)
		end
	end)

	it("stays clear of the fire, jump and dodge buttons on a phone", function()
		for _, screen in { PHONE, Vector2.new(667, 375) } do
			local buttons = TouchLayout.compute(screen, { left = 0, top = 0, right = 0, bottom = 0 })
			for selected = 1, CardBarModel.MAX_SHOWN + 1 do
				local size, places, lifted = CardBarModel.layout(CardBarModel.MAX_SHOWN + 1, selected, screen)
				local right = lifted.position.X + lifted.size.X
				for _, place in places do
					right = math.max(right, place.position.X + size.X)
				end
				for _, name in { "Fire", "Jump", "Dodge", "Swap" } do
					local button = buttons[name]
					expect(right + CardBarModel.TOUCH_GAP <= button.center.X - button.size / 2).toBe(true)
				end
			end
		end
	end)
end)

describe("CardBarModel.layout beside the HUD (#109)", function()
	it("agrees with the HUD and the draft on what a phone is", function()
		expect(HudModel.PHONE_HEIGHT).toBe(DraftModel.HAND_MIN_HEIGHT)
	end)

	it("starts at the left edge where the health bar isn't: a touch tablet, and while you watch somebody", function()
		for _, screen in { Vector2.new(1024, 710), Vector2.new(1920, 1022) } do
			local _, places, atEdge = CardBarModel.layout(CardBarModel.MAX_SHOWN + 1, 1, screen, true)
			local _, _, beside = CardBarModel.layout(CardBarModel.MAX_SHOWN + 1, 1, screen)
			expect(places[2].position.X).toBe(0)
			expect(atEdge.position.X).toBeLessThan(beside.position.X)
		end
	end)

	it("starts right of the health bar on a computer and under the played cards on a phone", function()
		for _, screen in SCREENS do
			local s = HudModel.scale(screen)
			for count = 1, CardBarModel.MAX_SHOWN + 1 do
				local _, places, lifted = CardBarModel.layout(count, count, screen)
				local name = `{screen.X} {count}`
				if screen.Y < HudModel.PHONE_HEIGHT then
					expect(`{name} {lifted.position.Y >= HudModel.playedBottom(screen)}`).toBe(`{name} true`)
					local _, folded = CardBarModel.layout(count, count, screen, false, "Folded")
					for _, place in folded do
						expect(`{name} {place.position.Y >= HudModel.playedBottom(screen)}`).toBe(`{name} true`)
					end
				else
					local bar = (HudModel.Sizes.Margin + HudModel.vitalsWidth(screen, true)) * s
					for _, place in places do
						expect(`{name} {CardBarModel.MARGIN + place.position.X > bar}`).toBe(`{name} true`)
					end
				end
			end
		end
	end)

	it("keeps the raised card left of the gun on a 16:9 computer, a full hand too", function()
		for _, screen in { Vector2.new(1280, 662), Vector2.new(1366, 710), Vector2.new(1920, 1022) } do
			local _, _, lifted = CardBarModel.layout(CardBarModel.MAX_SHOWN + 1, 1, screen)
			local right = CardBarModel.MARGIN + lifted.position.X + lifted.size.X
			expect(`{screen.X} {right <= screen.X * 0.55}`).toBe(`{screen.X} true`)
		end
	end)
end)

describe("CardBarModel.layout", function()
	it("keeps every card and the lifted card on screen, and a phone's left of the centre", function()
		for _, screen in { PC, PHONE } do
			for count = 1, CardBarModel.MAX_SHOWN + 1 do -- a full hand and the character card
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
					local limit = if screen == PHONE then screen.X / 2 else screen.X * 0.56
					expect(`{screen} {count} {selected} {right < limit}`).toBe(`{screen} {count} {selected} true`)
					expect(low <= screen.Y).toBe(true)
					expect(lifted.position.X >= 0 and lifted.position.Y >= 0).toBe(true)
				end
			end
		end
	end)

	it("holds the selected card in one spot, in front of the pile, whichever card it is", function()
		local _, _, first = CardBarModel.layout(6, 1, PC)
		for selected = 1, 6 do
			local _, places, lifted = CardBarModel.layout(6, selected, PC)
			expect(lifted.position).toEqual(first.position)
			for i, place in places do
				if i ~= selected then
					expect(place.position.X < lifted.position.X).toBe(true)
					expect(place.rotation < 0).toBe(true) -- leaning back, away from the front card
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
end)

-- The playtest of 29 December 2026: the hand was too big on a phone. It rests as a small deck, comes up under a tap and
-- folds again.
describe("CardBarModel, the hand on a phone", function()
	local PHONES = { PHONE, Vector2.new(932, 430) }
	for _, screen in SCREENS do
		if screen.Y < HudModel.PHONE_HEIGHT then
			table.insert(PHONES, screen)
		end
	end
	local SHAPES = { "Folded", "Open", "Aim" }
	local FULL = CardBarModel.MAX_SHOWN + 1
	type Drawn = { left: number, top: number, right: number, bottom: number, front: boolean, tile: boolean }

	-- Every card as it is drawn, the raised one too, on the screen's own px.
	local function drawn(count: number, selected: number, screen: Vector2, shape: CardBarModel.Shape): { Drawn }
		local size, places, lifted = CardBarModel.layout(count, selected, screen, false, shape)
		local cards = {}
		local function add(position: Vector2, card: Vector2, front: boolean, tile: boolean)
			local left = CardBarModel.MARGIN + position.X
			table.insert(cards, {
				left = left,
				top = position.Y,
				right = left + card.X,
				bottom = position.Y + card.Y,
				front = front,
				tile = tile,
			})
		end
		for i, place in places do
			if i ~= selected then
				add(place.position, size, false, shape == "Open")
			elseif shape == "Folded" then
				add(place.position, size, true, false)
			else
				add(lifted.position, lifted.size, true, false)
			end
		end
		return cards
	end

	local function each(check: (name: string, screen: Vector2, shape: CardBarModel.Shape, cards: { Drawn }) -> ())
		for _, screen in PHONES do
			for _, shapeName in SHAPES do
				local shape: CardBarModel.Shape = shapeName :: any
				for count = 1, FULL do
					for _, selected in { 1, count } do
						check(
							`{screen.X} {shape} {count} {selected}`,
							screen,
							shape,
							drawn(count, selected, screen, shape)
						)
					end
				end
			end
		end
	end

	it("rests as a deck a thumb hits at once, on about 5% of a Galaxy A06 at most, however many cards", function()
		for _, screen in PHONES do
			for count = 1, FULL do
				local left, top, right, bottom = math.huge, math.huge, 0, 0
				for _, card in drawn(count, 1, screen, "Folded") do
					left, top = math.min(left, card.left), math.min(top, card.top)
					right, bottom = math.max(right, card.right), math.max(bottom, card.bottom)
				end
				local share = (right - left) * (bottom - top) / (705 * 280)
				expect(`{screen.X} {count} {share <= 0.053}`).toBe(`{screen.X} {count} true`)
				expect(right - left).toBeGreaterThanOrEqual(1.25 * UiStyle.MinTouch)
				expect(bottom - top).toBeGreaterThanOrEqual(1.25 * UiStyle.MinTouch)
			end
		end
	end)

	it("shows which card is up and that there are more: it lies upright on top, the others stick out", function()
		for _, screen in PHONES do
			for selected = 1, 6 do
				local size, places, _, pile = CardBarModel.layout(6, selected, screen, false, "Folded")
				local up = places[selected]
				expect(up.rotation).toBe(0)
				local last = up
				for next = 1, 5 do -- the one that comes up after it sticks out first
					local place = places[(selected + next - 1) % 6 + 1]
					expect(place.order).toBeLessThan(last.order)
					expect(place.position.X - last.position.X).toBeGreaterThanOrEqual(1.1)
					last = place
				end
				-- the number is pinned to the deck's right edge, halfway up
				local number = pile.count :: Vector2
				expect(number.X - (last.position.X + size.X)).toBeCloseTo(-CardBarModel.BADGE_OVER)
				expect(number.Y + CardBarModel.BADGE / 2).toBeCloseTo(up.position.Y + size.Y / 2)
			end
		end
	end)

	it("lets you recognise the next two cards: half the picture and the value, lower than the front one", function()
		for _, screen in PHONES do
			for _, count in { 2, 3, 6, FULL } do
				local size, places = CardBarModel.layout(count, 1, screen, false, "Folded")
				for i = 2, count do
					local place, before = places[i], places[i - 1]
					expect(place.position.Y).toBeGreaterThan(places[1].position.Y)
					expect(place.rotation).toBeGreaterThanOrEqual(before.rotation)
					if i <= 3 then
						expect(place.rotation).toBeGreaterThan(before.rotation)
						expect(place.peek).toBe(place.position.X - before.position.X)
						expect(place.peek :: number).toBeGreaterThanOrEqual(size.X / 2)
						expect(CardBarModel.stripValue("+15", place.peek :: number)).toBe("+15")
					else
						expect(place.peek).toBe(0) -- an edge: no value fits
					end
				end
				expect(places[1].peek).toBeNil()
			end
			for _, place in select(2, CardBarModel.layout(6, 1, screen, false, "Open")) :: any do
				expect(place.peek).toBeNil()
			end
		end
	end)

	it("raises the card where the deck lay, so a second tap in the same place uses it", function()
		for _, screen in PHONES do
			for count = 1, FULL do
				local size, places = CardBarModel.layout(count, count, screen, false, "Folded")
				local _, _, lifted = CardBarModel.layout(count, count, screen, false, "Open")
				local from, to = places[count].position, places[count].position + size
				local corner = lifted.position + lifted.size
				expect(from.X >= lifted.position.X and from.Y >= lifted.position.Y).toBe(true)
				expect(to.X <= corner.X and to.Y <= corner.Y).toBe(true)
			end
		end
	end)

	it("lays the other cards out so none covers another, each wide enough to tap", function()
		each(function(name, screen, shape, cards)
			if shape ~= "Open" then
				return
			end
			for i, card in cards do
				if card.tile then
					local wide = card.right - card.left
					expect(`{name} {wide >= (if screen.X < 600 then 25 else 34)}`).toBe(`{name} true`)
					expect(`{name} {card.bottom - card.top >= 41}`).toBe(`{name} true`)
				end
				for j = i + 1, #cards do
					local other = cards[j]
					local apart = card.right <= other.left
						or other.right <= card.left
						or card.bottom <= other.top
						or other.bottom <= card.top
					expect(`{name} {i} {j} {apart}`).toBe(`{name} {i} {j} true`)
				end
			end
		end)
	end)

	it(
		"lays the tiles 8 px apart, so a thumb hits the right one; closer only when a big hand needs the room",
		function()
			for count, wide in { [6] = 8, [8] = 8, [FULL] = 4 } do
				local cards = drawn(count, 1, Vector2.new(705, 280), "Open") -- a Galaxy A06
				expect(cards[3].left - cards[2].right).toBeGreaterThanOrEqual(wide - 0.01)
			end
		end
	)

	it("never covers the crosshair, the round timer, the reload box or the weapon slots", function()
		each(function(name, screen, _, cards)
			local s = HudModel.scale(screen)
			local timer = {
				left = (screen.X - HudModel.Sizes.Pill.X * s) / 2,
				bottom = (HudModel.Sizes.Margin + HudModel.Sizes.Pill.Y) * s,
			}
			local slots = screen.Y - (HudModel.Sizes.Margin + WeaponBarModel.TOUCH_TAPS) * s
			for _, card in cards do
				expect(`{name} {card.right <= screen.X / 2 - CardBarModel.CROSSHAIR_GAP + 0.01}`).toBe(`{name} true`)
				expect(`{name} {card.right <= timer.left or card.top >= timer.bottom - 0.01}`).toBe(`{name} true`)
				expect(`{name} {card.right < WeaponBarModel.reloadLeft(screen.X, s)}`).toBe(`{name} true`)
				expect(`{name} {card.bottom + 8 <= slots}`).toBe(`{name} true`)
				expect(`{name} {card.left >= 0 and card.top >= 0}`).toBe(`{name} true`)
			end
		end)
	end)

	it(
		"ends above the thumbstick at rest, or stands beside it; the smallest phone's raised card reaches into it",
		function()
			each(function(name, screen, shape, cards)
				-- measured on the Galaxy A06: Roblox's ring is 18 to 92 px above the safe edge and ends 103 px from the left
				local ring = screen.Y - 92
				for _, card in cards do
					local free = card.bottom <= ring or card.left > 103
					local known = screen.X == 568 and card.front and shape ~= "Folded"
					expect(`{name} {free or known}`).toBe(`{name} true`)
				end
			end)
		end
	)

	it("folds the others beside a Curse you ready, clear of the mark at the crosshair, big enough to tap", function()
		for _, screen in PHONES do
			for count = 2, FULL do
				local cards = drawn(count, 1, screen, "Aim")
				local raised = cards[1]
				local right = 0
				for i = 2, count do
					expect(cards[i].left).toBeGreaterThan(raised.right)
					right = math.max(right, cards[i].right)
				end
				expect(right).toBeLessThan(screen.X / 2 - 50 - 17) -- the mark: 34 px wide, 50 px from the crosshair
				expect(cards[2].right - cards[2].left).toBeGreaterThanOrEqual(UiStyle.MinTouch)
			end
		end
	end)

	it("opens for a few seconds after a tap, stays up while a Curse is ready, and folds again", function()
		local hand = CardBarModel.new({ "ButterFingers", "Zoomies" })
		expect(CardBarModel.shape(hand, PHONE, 100)).toBe("Folded")
		expect(CardBarModel.wake(hand, PHONE, 100)).toBe(true) -- it was folded: that tap only opens it
		expect(CardBarModel.shape(hand, PHONE, 100.1)).toBe("Open")
		expect(CardBarModel.wake(hand, PHONE, 102)).toBe(false) -- every tap starts the time again
		expect(CardBarModel.shape(hand, PHONE, 101.9 + CardBarModel.OPEN_SECONDS)).toBe("Open")
		expect(CardBarModel.shape(hand, PHONE, 102 + CardBarModel.OPEN_SECONDS)).toBe("Folded")
		CardBarModel.arm(hand)
		expect(CardBarModel.shape(hand, PHONE, 200)).toBe("Aim")
	end)

	it("uses the raised card for a tap, not for a walking thumb that lands on it", function()
		expect(CardBarModel.isTap(0.1, 4)).toBe(true) -- a thumb always slips a little
		expect(CardBarModel.isTap(0.3, 0)).toBe(true)
		expect(CardBarModel.isTap(0.6, 0)).toBe(false) -- it rests there
		expect(CardBarModel.isTap(0.1, 30)).toBe(false) -- a quick flick to walk
	end)

	it("changes nothing on a computer or a tablet: the card you hold is always up", function()
		for _, screen in { PC, Vector2.new(1024, 710) } do
			local hand = CardBarModel.new({ "ButterFingers", "Zoomies" })
			expect(CardBarModel.shape(hand, screen, 100)).toBe("Open")
			expect(CardBarModel.wake(hand, screen, 100)).toBe(false)
			CardBarModel.arm(hand)
			expect(CardBarModel.shape(hand, screen, 200)).toBe("Open")
		end
	end)
end)

-- Whether every word of `text` is drawn whole in `box` at the smallest text size.
local function fits(text: string, box: Vector2): boolean
	local font, small = Enum.Font.FredokaOne, DraftModel.SMALL_TEXT
	for word in string.gmatch(text, "%S+") do
		if TextService:GetTextSize(word, small, font, Vector2.new(1e4, 1e4)).X > box.X then
			return false
		end
	end
	return TextService:GetTextSize(text, small, font, Vector2.new(box.X, 1e4)).Y <= box.Y
end

-- Lucas plays in Portuguese: words run about a third longer.
local function translated(text: string): string
	return (string.gsub(text, "%a+", function(word)
		return word .. string.rep("e", math.round(#word / 3))
	end))
end

describe("the raised card's text (#109)", function()
	-- What is cut off the raised card, by card id: its name, or its effect with hands on.
	local function cutOff(count: number, screen: Vector2, change: (string) -> string): { string }
		local cut = {}
		local _, _, lifted = CardBarModel.layout(count, 1, screen)
		for _, card in Cards.all() do
			local info = DraftModel.cardInfo(card.id, {})
			local effect = string.gsub(DraftModel.cardText(info), "the Leader", "the target")
			effect = CardBarModel.line(effect, screen)
			local face = CardBarModel.face(info.name, effect, lifted.size, screen)
			if not fits(change(info.name), face.name * lifted.size) then
				table.insert(cut, `{card.id} name`)
			end
			if not fits(change(effect), face.effect * lifted.size) then
				table.insert(cut, `{card.id} effect`)
			end
		end
		return cut
	end

	for _, screen in SCREENS do
		it(`shows every card's whole name and effect at {screen.X} x {screen.Y}`, function()
			for _, count in { 1, 6, CardBarModel.MAX_SHOWN + 1 } do
				expect(cutOff(count, screen, function(text)
					return text
				end)).toEqual({})
			end
		end)

		it(`still does when translated, at {screen.X} x {screen.Y}`, function()
			for _, count in { 1, 6, CardBarModel.MAX_SHOWN + 1 } do
				expect(cutOff(count, screen, translated)).toEqual({})
			end
		end)
	end

	it("never gets lower than a stacked card, also before the window has a size", function()
		for _, screen in { Vector2.zero, Vector2.new(400, 200) } do
			local size, _, lifted = CardBarModel.layout(6, 1, screen)
			expect(lifted.size.Y).toBeGreaterThanOrEqual(size.Y)
		end
	end)

	it("shortens only a weapon's line, keeps its numbers, and only on a phone", function()
		local line = "Weapon: 20 damage, 4 shots/s, 12 ammo, 40% damage past 90 studs"
		expect(CardBarModel.line(line, SCREENS[1])).toBe("20 damage, 4 shots/s, 12 ammo, 40% past 90 studs")
		expect(CardBarModel.line("10 s: the target leaves a sauce trail", SCREENS[1])).toBe(
			"10 s: the target leaves a sauce trail"
		)
		expect(CardBarModel.line(line, PC)).toBe(line)
	end)

	it("still shows a picture on a phone, half the card at most", function()
		for _, screen in SCREENS do
			local _, _, lifted = CardBarModel.layout(6, 1, screen)
			for _, card in Cards.all() do
				local info = DraftModel.cardInfo(card.id, {})
				local effect = CardBarModel.line(DraftModel.cardText(info), screen)
				local art = CardBarModel.face(info.name, effect, lifted.size, screen).artHeight * lifted.size.Y
				local name = `{screen.X} {card.id} {art}`
				expect(`{name} {art >= (if screen.X < 600 then 6 else 15)}`).toBe(`{name} true`)
				expect(art).toBeLessThanOrEqual(lifted.size.Y / 2)
			end
		end
	end)
end)

describe("CardBarModel.layout, a readied Curse", function()
	it("goes up a little, on screen, and never into the round timer", function()
		for _, screen in SCREENS do
			for _, count in { 1, 6, CardBarModel.MAX_SHOWN + 1 } do
				local _, _, lifted = CardBarModel.layout(count, 1, screen)
				local top = lifted.position.Y - lifted.rise
				local name = `{screen.X} {count}`
				expect(`{name} {top >= 0} {lifted.rise > 0}`).toBe(`{name} true true`)
				-- the line that says why stays off it
				local reason = CardBarModel.reasonPlace(count, 1, screen)
				expect(`{name} {reason.position.Y + reason.size.Y <= top}`).toBe(`{name} true`)
			end
		end
	end)
end)

describe("CardBarModel.dealt", function()
	it("finds the places of the cards that are new in the hand, copies too", function()
		expect(CardBarModel.dealt({}, { "A", "B" })).toEqual({ 1, 2 })
		expect(CardBarModel.dealt({ "A", "C" }, { "A", "A", "B", "C" })).toEqual({ 2, 3 })
		expect(CardBarModel.dealt({ "A", "C" }, { "A" })).toEqual({})
	end)

	it("deals any hand in half a second, one card after the other", function()
		for count = 1, CardBarModel.MAX_SHOWN + 1 do
			local last = -1
			for n = 1, count do
				local starts = CardBarModel.dealStart(n, count)
				expect(starts).toBeGreaterThan(last)
				last = starts
			end
			expect(last + CardBarModel.DEAL_SECONDS).toBeLessThanOrEqual(0.5)
		end
		expect(CardBarModel.dealStart(1, 6)).toBe(0)
	end)
end)
