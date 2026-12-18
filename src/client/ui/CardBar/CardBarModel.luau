--!strict
-- The rules of the hand you hold in a match (#109, after Friends vs Friends; owner's call 2026-12-17: the cards
-- stack in the corner, you switch to one and then use it, instead of the issue's "keys 3 to 7 play at once").
-- Pure: no services, no instances. The server stays the judge of every play (#105); this only decides what the
-- bar shows and which card id it asks to play.
-- Spec: tests/unit/client/ui/CardBar/CardBarModel.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local DraftModel = require(script.Parent.Parent.Draft.DraftModel)

local CardBarModel = {}

CardBarModel.MAX_SHOWN = 10 -- #105's hand cap
CardBarModel.LIFT_SCALE = 1.6 -- the selected card, against a stack card: wide enough to read its text on PC
CardBarModel.PHONE_LIFT_SCALE = 1.45
CardBarModel.LIFT = 0.3 -- share of a stack card's height the selected card rises above the stack's bottom
CardBarModel.PHONE_BOTTOM = 0.5 -- on a phone the stack ends here (share of the height): the thumbstick is below

export type Hand = { ids: { string }, selected: number } -- selected: a place in ids, 0 with no cards
export type Place = { position: Vector2, rotation: number } -- position: top-left, from the screen's top-left
export type Lifted = { position: Vector2, size: Vector2 }

-- At most MAX_SHOWN cards: the bar draws no more, so the hand holds no more.
local function capped(ids: { string }): { string }
	return table.move(ids, 1, math.min(#ids, CardBarModel.MAX_SHOWN), 1, {})
end

local function clamp(hand: Hand)
	hand.selected = if #hand.ids == 0 then 0 else math.clamp(hand.selected, 1, #hand.ids)
end

function CardBarModel.new(ids: { string }): Hand
	local hand = { ids = capped(ids), selected = 1 }
	clamp(hand)
	return hand
end

-- A new deal, or the server's word on what you hold. The selection stays on the same card when a new card
-- shifts it along (hands arrive sorted), else on the same place.
function CardBarModel.setHand(hand: Hand, ids: { string })
	local id = hand.ids[hand.selected]
	hand.ids = capped(ids)
	hand.selected = math.max(hand.selected, 1)
	clamp(hand)
	if id and hand.ids[hand.selected] ~= id then
		hand.selected = table.find(hand.ids, id) or hand.selected
	end
end

-- Step to the next (+) or previous (-) card, wrapping round.
function CardBarModel.scroll(hand: Hand, steps: number)
	if #hand.ids > 0 then
		hand.selected = (hand.selected - 1 + steps) % #hand.ids + 1
	end
end

function CardBarModel.select(hand: Hand, place: number): boolean
	if place % 1 ~= 0 or hand.ids[place] == nil then
		return false
	end
	hand.selected = place
	return true
end

-- Take the selected card out of the hand; returns its id for the play request.
function CardBarModel.use(hand: Hand): string?
	if hand.selected == 0 then
		return nil
	end
	local id = table.remove(hand.ids, hand.selected)
	clamp(hand)
	return id
end

-- A tap or click on a card: the first switches to it, the second uses it.
function CardBarModel.tap(hand: Hand, place: number): string?
	if place == hand.selected then
		return CardBarModel.use(hand)
	end
	CardBarModel.select(hand, place)
	return nil
end

-- Stack card size (px), where each of `count` cards sits, and the selected card's bigger copy above its place.
-- The stack is the draft's hand fan (DraftModel.fan), so a card you pick lands where it will sit.
function CardBarModel.layout(count: number, selected: number, screen: Vector2): (Vector2, { Place }, Lifted)
	local size, places = DraftModel.fan(count, screen)
	local phone = screen.Y < DraftModel.HAND_MIN_HEIGHT
	if size.X < UiStyle.MinTouch then
		size = Vector2.new(UiStyle.MinTouch, UiStyle.MinTouch / DraftModel.CARD_ASPECT)
	end
	local bottom = if phone then screen.Y * CardBarModel.PHONE_BOTTOM else screen.Y
	for _, place in places do
		place.position = Vector2.new(place.position.X, bottom - size.Y)
	end
	local big = size * (if phone then CardBarModel.PHONE_LIFT_SCALE else CardBarModel.LIFT_SCALE)
	local home = places[selected]
	local centre = if home then home.position.X + size.X / 2 else size.X / 2
	local lifted = {
		position = Vector2.new(
			math.max(0, centre - big.X / 2),
			math.max(0, bottom - size.Y * CardBarModel.LIFT - big.Y)
		),
		size = big,
	}
	return size, places, lifted
end

return CardBarModel
