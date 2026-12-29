--!strict
-- The rules of the hand you hold in a match (#109, after Friends vs Friends; owner's call 2026-12-17: the cards
-- stack in the corner, you switch to one and then use it, instead of the issue's "keys 3 to 7 play at once").
-- Pure: no services, no instances. The server stays the judge of every play (#105); this only decides what the
-- bar shows and which card id it asks to play.
-- Spec: tests/unit/client/ui/CardBar/CardBarModel.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local DraftModel = require(script.Parent.Parent.Draft.DraftModel)
local HudModel = require(script.Parent.Parent.HudModel)
local WeaponBarModel = require(script.Parent.Parent.WeaponBarModel)

local CardBarModel = {}

CardBarModel.MAX_SHOWN = 10 -- #105's hand cap
CardBarModel.LIFT_SCALE = 1.6 -- the selected card, against a stack card: wide enough to read its text on PC
CardBarModel.PHONE_LIFT_SCALE = 1.45
-- px, a phone's raised card at least: every name and effect fits at the smallest text, also a third longer
CardBarModel.PHONE_CARD = Vector2.new(88, 102)
CardBarModel.MAX_LEAN = 12 -- degrees, the most a card at the back of the pile leans
CardBarModel.PEEK = 0.2 -- share of its width each card behind shows, so a full hand reads without switching through it
CardBarModel.MARGIN = DraftModel.MARGIN / 2 -- px CardBar draws the whole hand in from the screen's left edge
CardBarModel.CROSSHAIR_GAP = 24 -- px a phone's full hand keeps free left of the screen's centre
CardBarModel.RELOAD_GAP = 4 -- px between that hand and the reload box (#347)
CardBarModel.TOUCH_GAP = 24 -- px kept between the stack and the fire, jump and dodge buttons
CardBarModel.PHONE_GAP = 8 -- px between a phone's raised card and the HUD's played cards above it
CardBarModel.RISE, CardBarModel.PHONE_RISE = 12, 6 -- px a Curse goes up when you ready it to throw
CardBarModel.AIM_ROOM = 51 -- px a phone keeps free left of its middle then, for the mark there (CurseAim.places)
CardBarModel.COUNT_UP = 34 -- px from the pile's top to the top of the number that says how many you hold
CardBarModel.DEAL_SECONDS = 0.22 -- one dealt card's way into the hand
CardBarModel.BAR_GAP = 12 -- px between the health bar and the hand beside it on a computer
-- Share of the width where a computer's full hand ends, so it stays off the gun: on 16:9. On a narrower window PEEK
-- wins, and it ends further right.
CardBarModel.PC_RIGHT = 0.54

-- selected: a place in ids, 0 with no cards. character: ids[1] is your character card (#105 deals one a round); it
-- always sits first, so it is found without looking.
-- switches: how often you moved to another card. used: that count when you used each card (giveBack).
-- armed: the selected card is a Curse you readied, and the next use throws it (CurseAim).
-- usedAt: when you last used a card, s, or nil once you switched or it came back (CurseAim.press).
export type Hand = {
	ids: { string },
	selected: number,
	character: boolean,
	switches: number,
	used: { [string]: number },
	armed: boolean,
	usedAt: number?,
}
export type Place = { position: Vector2, rotation: number } -- position: top-left, from the screen's top-left
export type Box = { position: Vector2, size: Vector2 }
-- While it is readied it goes `rise` px up and, on a phone where it would cover a mark beside the crosshair, `aside` px
-- to the left.
export type Lifted = { position: Vector2, size: Vector2, rise: number, aside: number }

-- At most MAX_SHOWN cards: the bar draws no more, so the hand holds no more.
local function capped(ids: { string }, character: string?): { string }
	local held = if character then { character } else {}
	return table.move(ids, 1, math.min(#ids, CardBarModel.MAX_SHOWN), #held + 1, held)
end

local function clamp(hand: Hand)
	hand.selected = if #hand.ids == 0 then 0 else math.clamp(hand.selected, 1, #hand.ids)
end

function CardBarModel.new(ids: { string }, character: string?): Hand
	local hand: Hand = {
		ids = capped(ids, character),
		selected = 1,
		character = character ~= nil,
		switches = 0,
		used = {},
		armed = false,
	}
	clamp(hand)
	return hand
end

-- A new deal, or the server's word on what you hold. The selection stays on the same card when a new card
-- shifts it along (hands arrive sorted), else on the same place.
function CardBarModel.setHand(hand: Hand, ids: { string }, character: string?)
	local id = hand.ids[hand.selected]
	hand.ids = capped(ids, character)
	hand.character = character ~= nil
	hand.selected = math.max(hand.selected, 1)
	clamp(hand)
	if id and hand.ids[hand.selected] ~= id then
		-- a new card shifts yours along, so look from where it was first: an earlier copy is a different card
		hand.selected = table.find(hand.ids, id, math.max(hand.selected, 1))
			or table.find(hand.ids, id)
			or hand.selected
	end
	hand.armed = hand.armed and hand.ids[hand.selected] == id
end

-- The places in `after` of the cards that `before` didn't have, left to right: the ones just dealt.
function CardBarModel.dealt(before: { string }, after: { string }): { number }
	local had: { [string]: number } = {}
	for _, id in before do
		had[id] = (had[id] or 0) + 1
	end
	local places = {}
	for place, id in after do
		local left = had[id] or 0
		if left > 0 then
			had[id] = left - 1
		else
			table.insert(places, place)
		end
	end
	return places
end

-- When the `n`th of `count` dealt cards starts, s: closer together in a big deal, so all are in within half a second.
function CardBarModel.dealStart(n: number, count: number): number
	return (n - 1) * math.min(0.06, 0.27 / math.max(count - 1, 1))
end

local function switchTo(hand: Hand, place: number)
	if place ~= hand.selected then
		hand.selected = place
		hand.switches += 1
		hand.armed = false
		hand.usedAt = nil
	end
end

-- Step to the next (+) or previous (-) card, wrapping round. With one card it only puts a readied Curse down.
function CardBarModel.scroll(hand: Hand, steps: number)
	hand.armed = false
	if #hand.ids > 0 then
		switchTo(hand, (hand.selected - 1 + steps) % #hand.ids + 1)
	end
end

function CardBarModel.select(hand: Hand, place: number): boolean
	if place % 1 ~= 0 or hand.ids[place] == nil then
		return false
	end
	switchTo(hand, place)
	return true
end

function CardBarModel.isCharacter(hand: Hand, place: number): boolean
	return hand.character and place == 1
end

-- The exact number a stack card shows under its picture: the amount its effect line starts with ("+15%").
-- shortcut: read from the English-ordered effect line, upgrade when CardText gives the amount on its own.
function CardBarModel.value(effect: string?): string
	if effect == nil then
		return ""
	end
	return string.match(effect, "^[+-]?%d[%d%.]* s%f[%A]") or string.match(effect, "^[+-]?%d[%d%.]*%%?") or ""
end

CardBarModel.VALUE_CHAR = 9 -- px one character of a value needs at the smallest text size (UiStyle.MinText)
CardBarModel.NUMBER_CHAR = 7.6 -- the same for a bare number: Studio fitted "100" and "-50" in 23 px
CardBarModel.VALUE_PAD = 2 -- px kept free on a strip beside its value
CardBarModel.MIN_STRIP = 4 * CardBarModel.VALUE_CHAR + CardBarModel.VALUE_PAD -- px, room for "+15%"

-- What a card behind the selected one shows on the `strip` px of it that peek out: its value, or with less room
-- the bare number ("+15"), then without the plus ("100"; a minus always stays), then nothing: a cut number would
-- read as a wrong one. The selected card always shows the full line (owner, #148, 2026-12-19).
function CardBarModel.stripValue(value: string, strip: number): string
	local room = strip - CardBarModel.VALUE_PAD
	local number = string.match(value, "^[+-]?%d[%d%.]*") or value
	local bare = (string.gsub(number, "^%+", ""))
	for _, text in { value, number } do
		if #text * CardBarModel.VALUE_CHAR <= room then
			return text
		end
	end
	return if #bare * CardBarModel.NUMBER_CHAR <= room then bare else ""
end

-- Take the selected card out of the hand; returns its id for the play request.
function CardBarModel.use(hand: Hand): string?
	if hand.selected == 0 then
		return nil
	end
	if CardBarModel.isCharacter(hand, hand.selected) then
		hand.character = false
	end
	local id = table.remove(hand.ids, hand.selected) :: string
	hand.used[id] = hand.switches
	hand.armed = false
	clamp(hand)
	return id
end

-- Readies the selected card to be thrown.
function CardBarModel.arm(hand: Hand)
	hand.armed = hand.selected > 0
end

-- After the server refused `id`: back to that card, unless you switched since you used it.
-- Without it the selection stays on the next card, and a second press spends that one. True when it went back.
function CardBarModel.giveBack(hand: Hand, id: string): boolean
	local place = table.find(hand.ids, id)
	if place and hand.used[id] == hand.switches then
		hand.selected = place
		hand.armed = false -- a Curse readied since is put down
		hand.usedAt = nil
		return true
	end
	return false
end

-- Stack card size (px), where each of `count` cards sits, and the selected card's bigger copy above its place.
-- A held pile, as in Friends vs Friends: the selected card stands big and upright at the pile's right end, always
-- in the same spot, and the other cards sit behind it as leaning strips in hand order. Spacing comes from the
-- draft's hand fan (DraftModel.fan). On a computer the pile starts right of the health bar; on a phone it hangs under
-- the HUD's played cards. `edge`: no health bar in that corner, so it starts at the left edge (a touch tablet, or
-- while you watch somebody, when the spectating bar is in the middle).
function CardBarModel.layout(
	count: number,
	selected: number,
	screen: Vector2,
	edge: boolean?
): (Vector2, { Place }, Lifted)
	local size, places = DraftModel.fan(count, screen)
	local phone = screen.Y < DraftModel.HAND_MIN_HEIGHT
	if size.X < UiStyle.MinTouch then
		size = Vector2.new(UiStyle.MinTouch, UiStyle.MinTouch / DraftModel.CARD_ASPECT)
	end
	local behind = count - 1
	local big = size * (if phone then CardBarModel.PHONE_LIFT_SCALE else CardBarModel.LIFT_SCALE)
	local s = HudModel.scale(screen)
	local pill = (HudModel.Sizes.Margin + HudModel.Sizes.Pill.Y) * s -- the round timer's lower edge
	if phone then
		big = big:Max(CardBarModel.PHONE_CARD)
		-- on the smallest phone it is lower, to end above the weapon slots
		local slots = screen.Y - (HudModel.Sizes.Margin + WeaponBarModel.TOUCH_TAPS) * s
		big = Vector2.new(big.X, math.max(size.Y, math.min(big.Y, math.floor(slots - CardBarModel.PHONE_GAP - pill))))
	end
	local bottom = if phone then HudModel.playedBottom(screen) + CardBarModel.PHONE_GAP + big.Y else screen.Y
	local left = 0
	if not phone and not edge then
		local bar = (HudModel.Sizes.Margin + HudModel.vitalsWidth(screen, true)) * s
		left = bar + CardBarModel.BAR_GAP - CardBarModel.MARGIN
	end
	local step = 0
	if count > 1 then
		step = places[2].position.X
		if phone then
			-- a full hand spreads up to the crosshair so each strip has room for its value, but not into the reload box
			local box = WeaponBarModel.reloadLeft(screen.X, s) - CardBarModel.RELOAD_GAP
			local right = math.min(screen.X / 2 - CardBarModel.CROSSHAIR_GAP, box) - CardBarModel.MARGIN
			step = math.max(step, math.min(CardBarModel.MIN_STRIP, (right - big.X) / behind))
		elseif not edge then
			local right = screen.X * CardBarModel.PC_RIGHT - CardBarModel.MARGIN
			step = math.min(step, math.max(size.X * CardBarModel.PEEK, (right - left - big.X) / behind))
		end
	end
	local slot = 0
	for i, place in places do
		if i == selected then -- hidden under its big copy
			place.position = Vector2.new(left + behind * step, bottom - size.Y)
			place.rotation = 0
		else
			place.position = Vector2.new(left + slot * step, bottom - size.Y)
			place.rotation = -math.min(CardBarModel.MAX_LEAN, 3 + 1.5 * (behind - 1 - slot))
			slot += 1
		end
	end
	local lifted: Lifted = {
		position = Vector2.new(left + behind * step, math.max(0, bottom - big.Y)),
		size = big,
		rise = if phone then CardBarModel.PHONE_RISE else CardBarModel.RISE,
		aside = if phone
			then math.max(
				CardBarModel.MARGIN + left + behind * step + big.X - (screen.X / 2 - CardBarModel.AIM_ROOM),
				0
			)
			else 0,
	}
	if phone and CardBarModel.MARGIN + lifted.position.X + big.X > (screen.X - HudModel.Sizes.Pill.X * s) / 2 then
		-- it reaches under the round timer and its faces row, so it starts below them
		lifted.position = Vector2.new(lifted.position.X, pill)
		lifted.rise = 0
	end
	return size, places, lifted
end

-- The raised card's effect line. A phone's leaves out the word in front of a weapon's numbers: its picture is the gun,
-- and Chicken Blaster's line is the longest there is.
function CardBarModel.line(effect: string, screen: Vector2): string
	return if screen.Y < DraftModel.HAND_MIN_HEIGHT then (string.gsub(effect, "^Weapon: ", "")) else effect
end

-- Where the raised card's parts sit, `size` being Lifted's.
function CardBarModel.face(name: string, effect: string, size: Vector2, screen: Vector2): DraftModel.Face
	if screen.Y < DraftModel.HAND_MIN_HEIGHT then
		return DraftModel.handFace(name, effect, size)
	end
	return DraftModel.face(name, size)
end

-- px, the line that says why a card can't be played: two lines of the smallest text, for a longer language
CardBarModel.REASON = Vector2.new(224, 34)
CardBarModel.REASON_GAP = 6 -- px between it and the raised card, a readied one too

-- Where that line goes: above the raised card. On a phone that is over the played cards, for the moment it shows, and
-- left of the HUD's round timer, which hangs at the same height.
function CardBarModel.reasonPlace(count: number, selected: number, screen: Vector2, edge: boolean?): Box
	local _, places, lifted = CardBarModel.layout(count, selected, screen, edge)
	local right = screen.X
	if screen.Y < DraftModel.HAND_MIN_HEIGHT then
		right = math.floor(screen.X / 2 - HudModel.Sizes.Pill.X * HudModel.scale(screen) / 2)
	end
	local size = Vector2.new(math.min(CardBarModel.REASON.X, right - CardBarModel.MARGIN), CardBarModel.REASON.Y)
	local left = CardBarModel.MARGIN + lifted.position.X + (lifted.size.X - size.X) / 2 -- centred on the card
	local over = lifted.position.Y - lifted.rise - CardBarModel.REASON_GAP
	return {
		position = Vector2.new(
			math.max(CardBarModel.MARGIN, math.min(left, right - size.X)),
			math.max(0, math.min(over, places[1].position.Y - CardBarModel.COUNT_UP) - size.Y) -- clear of the count too
		),
		size = size,
	}
end

return CardBarModel
