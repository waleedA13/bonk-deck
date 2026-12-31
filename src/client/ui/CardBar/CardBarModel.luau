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
-- px, a phone's raised card: every name and effect fits at the smallest text, also a third longer
CardBarModel.PHONE_CARD = Vector2.new(88, 102)
CardBarModel.PHONE_DECK = Vector2.new(56, 80) -- its cards at rest: a thumb hits them at once in a fight
CardBarModel.OPEN_SECONDS = 4 -- after your last tap a phone's hand folds into its deck again: time to read one effect
CardBarModel.MAX_LEAN = 12 -- degrees, the most a card at the back of the pile leans
CardBarModel.PEEK = 0.2 -- share of its width each card behind shows, so a full hand reads without switching through it
CardBarModel.MARGIN = DraftModel.MARGIN / 2 -- px CardBar draws the whole hand in from the screen's left edge
CardBarModel.CROSSHAIR_GAP = 24 -- px a phone's open hand keeps free left of the screen's centre
CardBarModel.RELOAD_GAP = 4 -- px between that hand and the reload box (#347)
CardBarModel.TILE_GAP, CardBarModel.TILE_WIDE = 4, 8 -- px between the cards of that hand: the least, and with room
-- A phone's deck: each card behind sticks out this many px and leans this many degrees more, all of them no further
-- than DECK_WIDE. At rest the next PEEKS cards stick out PEEK_WIDE px, so you recognise them (Friends vs Friends), lean
-- PEEK_LEAN degrees and lie PEEK_DROP px lower each; the rest are edges, EDGES_WIDE px together. The number of cards is a
-- round BADGE there, BADGE_OVER px over its right edge.
CardBarModel.DECK_EDGE, CardBarModel.DECK_LEAN, CardBarModel.DECK_WIDE = 3, 1.5, 18
CardBarModel.PEEKS, CardBarModel.PEEK_WIDE, CardBarModel.PEEK_LEAN, CardBarModel.PEEK_DROP = 2, 29, 3, 2
CardBarModel.EDGES_WIDE = 9
CardBarModel.BADGE, CardBarModel.BADGE_OVER = 24, 5
CardBarModel.TOUCH_GAP = 24 -- px kept between the stack and the fire, jump and dodge buttons
CardBarModel.PHONE_GAP = 8 -- px between a phone's raised card and the HUD's played cards above it
CardBarModel.RISE, CardBarModel.PHONE_RISE = 12, 6 -- px a Curse goes up when you ready it to throw
CardBarModel.COUNT_UP = 34 -- px from a computer's pile to the top of the number that says how many you hold
CardBarModel.COUNT_HEIGHT = 30 -- px, that number's box
CardBarModel.DEAL_SECONDS = 0.22 -- one dealt card's way into the hand
CardBarModel.BAR_GAP = 12 -- px between the health bar and the hand beside it on a computer
-- Share of the width where a computer's full hand ends, so it stays off the gun: on 16:9. On a narrower window PEEK
-- wins, and it ends further right.
CardBarModel.PC_RIGHT = 0.54

-- selected: a place in ids, 0 with no cards. character: ids[1] is your character card (#105 deals one a round); it
-- always sits first, so it is found without looking.
-- switches: how often you moved to another card. used: that count when you used each card (giveBack).
-- armed: the selected card is a Curse you readied, and the next use throws it (CurseAim).
-- usedAt: when you last used a card, or the round opened the deck, s; nil once you switched or it came back
-- (CurseAim.press).
-- openUntil: when a phone's hand folds again, s (wake).
-- played: whether you used a card since you joined (tapHint).
export type Hand = {
	ids: { string },
	selected: number,
	character: boolean,
	switches: number,
	used: { [string]: number },
	armed: boolean,
	usedAt: number?,
	openUntil: number,
	played: boolean,
}
-- How the hand lies. A computer's is always Open: the selected card stands up in front of the pile. A phone's rests
-- Folded, a small deck with that card on top; Open raises it and lays the others out to tap; Aim, while a Curse is
-- ready to throw, folds the others beside it.
export type Shape = "Open" | "Folded" | "Aim"
-- position: top-left, from the screen's top-left. order: the higher one lies on top. peek: px of its right side that a
-- resting deck shows, 0 for a mere edge, nil for a card you see whole or by its left side.
export type Place = { position: Vector2, rotation: number, order: number, peek: number? }
-- strip: px each card behind shows. count: where the number of cards goes, nil while you see them all.
export type Pile = { strip: number, count: Vector2? }
export type Box = { position: Vector2, size: Vector2 }
export type Lifted = { position: Vector2, size: Vector2, rise: number } -- rise: px it goes up while it is readied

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
		openUntil = 0,
		played = false,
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
	hand.played = true
	hand.armed = false
	clamp(hand)
	return id
end

-- Whether the raised card says Tap to play: on touch, while cards can be played, until you played your first one (#28).
-- Not over a Curse you readied: that one waits for a target.
-- shortcut: once per visit, upgrade to once per player when the save keeps a flag for it.
function CardBarModel.tapHint(hand: Hand, touch: boolean, blocked: boolean): boolean
	return touch and not blocked and not hand.armed and not hand.played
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

function CardBarModel.isPhone(screen: Vector2): boolean
	return screen.Y < DraftModel.HAND_MIN_HEIGHT
end

function CardBarModel.shape(hand: Hand, screen: Vector2, now: number): Shape
	if not CardBarModel.isPhone(screen) then
		return "Open"
	elseif hand.armed then
		return "Aim"
	end
	return if now < hand.openUntil then "Open" else "Folded"
end

-- Every press on the hand opens a phone's for a while. True when it lay folded: then the press did just that, no more.
function CardBarModel.wake(hand: Hand, screen: Vector2, now: number): boolean
	local folded = CardBarModel.shape(hand, screen, now) == "Folded"
	hand.openUntil = now + CardBarModel.OPEN_SECONDS
	return folded
end

-- Whether a finger that was on the raised card for `held` seconds and slid `slid` px meant it. The card comes up where a
-- walking thumb can land, and a used card is gone.
function CardBarModel.isTap(held: number, slid: number): boolean
	return held <= 0.4 and slid <= 10 -- the slip of ReloadBox, tried on a real phone
end

-- A phone's hand, under the HUD's played cards at the left edge. The raised card comes up where the deck lay, always in
-- the same spot. The others lie right of it: open as tiles, in one row or two, under the round timer and off the
-- crosshair and the reload box; else as a deck.
local function phoneLayout(
	count: number,
	selected: number,
	screen: Vector2,
	shape: Shape
): (Vector2, { Place }, Lifted, Pile)
	local folded = shape == "Folded"
	local size = if folded
		then CardBarModel.PHONE_DECK
		else Vector2.new(UiStyle.MinTouch, UiStyle.MinTouch / DraftModel.CARD_ASPECT)
	local big, gap = CardBarModel.PHONE_CARD, CardBarModel.TILE_GAP
	local top = HudModel.playedBottom(screen) + CardBarModel.PHONE_GAP
	local bottom, left = top + big.Y, big.X + gap
	local behind = count - 1
	local columns, rows, step = 1, 1, 0
	if shape == "Open" and behind > 0 then
		local s = HudModel.scale(screen)
		local box = WeaponBarModel.reloadLeft(screen.X, s) - CardBarModel.RELOAD_GAP
		local room = math.min(screen.X / 2 - CardBarModel.CROSSHAIR_GAP, box) - CardBarModel.MARGIN - left
		rows = if behind * (size.X + gap) - gap <= room then 1 else 2
		columns = math.ceil(behind / rows)
		local timer = (HudModel.Sizes.Margin + HudModel.Sizes.Pill.Y) * s
		local tile = Vector2.new((room + gap) / columns - gap, (bottom - timer + gap) / rows - gap)
		size = size:Min(tile):Max(Vector2.one) -- a window has no size at first
		step = math.min(size.X + CardBarModel.TILE_WIDE, (room + gap) / columns)
	end
	local deck = if folded then Vector2.new(0, top) else Vector2.new(left, bottom - size.Y)
	local peeks = if folded then math.min(CardBarModel.PEEKS, behind) else 0
	local wide = if folded then CardBarModel.EDGES_WIDE else CardBarModel.DECK_WIDE
	local edge = math.min(CardBarModel.DECK_EDGE, wide / math.max(behind - peeks, 1))
	local reach = peeks * CardBarModel.PEEK_WIDE + (behind - peeks) * edge
	local places: { Place } = {}
	local slot = 0
	for i = 1, count do
		if i == selected then -- on top of the deck, else hidden under its big copy
			places[i] = { position = Vector2.new(0, top), rotation = 0, order = count }
			continue
		elseif shape == "Open" then
			local across, down = slot % columns, rows - 1 - slot // columns
			local position = Vector2.new(left + across * step, bottom - size.Y - down * (size.Y + gap))
			places[i] = { position = position, rotation = 0, order = slot }
		else
			local at = if folded then (i - selected) % count else slot -- at rest the card that comes up next lies next
			local out = math.min(at, peeks)
			local lean = out * CardBarModel.PEEK_LEAN + (at - out) * CardBarModel.DECK_LEAN
			local offset = Vector2.new(out * CardBarModel.PEEK_WIDE + (at - out) * edge, out * CardBarModel.PEEK_DROP)
			places[i] = {
				position = deck + offset,
				rotation = math.min(CardBarModel.MAX_LEAN, lean),
				order = count - at,
				peek = if not folded then nil elseif at == out then CardBarModel.PEEK_WIDE else 0,
			}
		end
		slot += 1
	end
	local lifted: Lifted = { position = Vector2.new(0, top), size = big, rise = CardBarModel.PHONE_RISE }
	local beside = Vector2.new(size.X + reach - CardBarModel.BADGE_OVER, (size.Y - CardBarModel.BADGE) / 2)
	return size, places, lifted, { strip = size.X, count = if shape == "Open" then nil else deck + beside }
end

-- Stack card size (px), where each of `count` cards sits, the selected card's bigger copy, and what the pile shows.
-- A computer's is a held pile, as in Friends vs Friends: the selected card stands big and upright at the pile's right
-- end, always in the same spot, and the other cards sit behind it as leaning strips in hand order. Spacing comes from
-- the draft's hand fan (DraftModel.fan). It starts right of the health bar. `edge`: no health bar in that corner, so it
-- starts at the left edge (a touch tablet, or while you watch somebody, when the spectating bar is in the middle).
-- `shape`: how a phone's lies, open without it.
function CardBarModel.layout(
	count: number,
	selected: number,
	screen: Vector2,
	edge: boolean?,
	shape: Shape?
): (Vector2, { Place }, Lifted, Pile)
	if CardBarModel.isPhone(screen) then
		return phoneLayout(count, selected, screen, shape or "Open")
	end
	local size, fan = DraftModel.fan(count, screen)
	if size.X < UiStyle.MinTouch then
		size = Vector2.new(UiStyle.MinTouch, UiStyle.MinTouch / DraftModel.CARD_ASPECT)
	end
	local behind = count - 1
	local big = size * CardBarModel.LIFT_SCALE
	local left = 0
	if not edge then
		local bar = (HudModel.Sizes.Margin + HudModel.vitalsWidth(screen, true)) * HudModel.scale(screen)
		left = bar + CardBarModel.BAR_GAP - CardBarModel.MARGIN
	end
	local step = 0
	if count > 1 then
		step = fan[2].position.X
		if not edge then
			local right = screen.X * CardBarModel.PC_RIGHT - CardBarModel.MARGIN
			step = math.min(step, math.max(size.X * CardBarModel.PEEK, (right - left - big.X) / behind))
		end
	end
	local places: { Place } = {}
	local top = screen.Y - size.Y
	local slot = 0
	for i = 1, count do
		if i == selected then -- hidden under its big copy
			places[i] = { position = Vector2.new(left + behind * step, top), rotation = 0, order = i }
		else
			local lean = -math.min(CardBarModel.MAX_LEAN, 3 + 1.5 * (behind - 1 - slot))
			places[i] = { position = Vector2.new(left + slot * step, top), rotation = lean, order = i }
			slot += 1
		end
	end
	local lifted: Lifted = {
		position = Vector2.new(left + behind * step, math.max(0, screen.Y - big.Y)),
		size = big,
		rise = CardBarModel.RISE,
	}
	local strip = if count > 1 then math.min(size.X, step) else size.X
	return size, places, lifted, { strip = strip, count = Vector2.new(left, top - CardBarModel.COUNT_UP) }
end

-- The raised card's effect line. A phone's says a weapon's numbers in fewer words: they are the longest lines there are.
function CardBarModel.line(effect: string, screen: Vector2): string
	if not CardBarModel.isPhone(screen) then
		return effect
	end
	return (string.gsub(string.gsub(effect, "^Weapon: ", ""), " damage past ", " past "))
end

-- Where the raised card's parts sit, `size` being Lifted's.
function CardBarModel.face(name: string, effect: string, size: Vector2, screen: Vector2): DraftModel.Face
	if CardBarModel.isPhone(screen) then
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
	local _, _, lifted = CardBarModel.layout(count, selected, screen, edge)
	local right = screen.X
	if CardBarModel.isPhone(screen) then
		right = math.floor(screen.X / 2 - HudModel.Sizes.Pill.X * HudModel.scale(screen) / 2)
	end
	local size = Vector2.new(math.min(CardBarModel.REASON.X, right - CardBarModel.MARGIN), CardBarModel.REASON.Y)
	local left = CardBarModel.MARGIN + lifted.position.X + (lifted.size.X - size.X) / 2 -- centred on the card
	local over = lifted.position.Y - lifted.rise - CardBarModel.REASON_GAP
	return {
		position = Vector2.new(
			math.max(CardBarModel.MARGIN, math.min(left, right - size.X)),
			math.max(0, over - size.Y)
		),
		size = size,
	}
end

return CardBarModel
