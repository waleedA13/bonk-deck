--!strict
-- The draft screen's rules (#17). Pure: no instances, and TextService only measures, so every rule has a spec and
-- DraftScreen only draws what these return. The server stays the judge: a pick here only decides what the screen
-- shows and what it asks for with PickCard; #16 checks the card is the player's own offer, the draft is open and
-- picks are left.
-- Spec: tests/unit/client/ui/Draft/DraftModel.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Cards = require(ReplicatedStorage.Shared.Cards)
local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local Stacking = require(ReplicatedStorage.Shared.Cards.Stacking)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local HudModel = require(script.Parent.Parent.HudModel)

local DraftModel = {}

DraftModel.MAX_OFFERS = 4 -- the plan's most (the first 3 knocked out get 4)
DraftModel.CARD_ASPECT = 0.7 -- width / height, the comic card's shape
DraftModel.ROW_WIDTH = 0.96 -- share of the screen width the card row may use
DraftModel.CARD_HEIGHT = 0.7 -- share of the screen height a card may use
DraftModel.MAX_CARD_WIDTH = 170 -- px; small enough on PC to see the match past the picks, big enough to read
DraftModel.GAP = 0.06 -- gap between cards, as a share of a card's width
-- Your hand, fanned in the bottom-left corner while you pick (option A, 2026-12-15, after Friends vs Friends).
DraftModel.HAND_WIDTH = 0.34 -- share of the screen width the fan may use
DraftModel.HAND_HEIGHT = 0.22 -- share of the screen height a hand card may use
DraftModel.HAND_OVERLAP = 0.6 -- each card steps right by this share of a card's width, less when the fan is full
DraftModel.FAN_ANGLE = 14 -- degrees, the outermost cards' tilt

-- All player-facing words in one place for translation.
local WORDS = table.freeze({
	total = "total",
})
DraftModel.WORDS = WORDS

export type Draft = {
	offers: { string },
	picks: number, -- how many the player may take
	picked: { [number]: boolean }, -- offer slots already taken
	endsAt: number,
}

export type CardInfo = {
	name: string,
	tier: string,
	effect: string?,
	total: string?, -- the stat totals after this copy, only when the player already holds the card
}

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- A DraftOffers payload as a draft, or nil when it isn't one (the screen then shows nothing).
function DraftModel.new(payload: any): Draft?
	if type(payload) ~= "table" or type(payload.offers) ~= "table" or not finite(payload.picks) then
		return nil
	end
	if not finite(payload.endsAt) then
		return nil
	end
	local list: { string } = {}
	for _, id in payload.offers do
		if type(id) ~= "string" then
			return nil
		end
		if #list < DraftModel.MAX_OFFERS then
			table.insert(list, id)
		end
	end
	if #list == 0 then
		return nil
	end
	return {
		offers = list,
		picks = math.clamp(math.floor(payload.picks), 1, #list),
		picked = {},
		endsAt = payload.endsAt,
	}
end

function DraftModel.picksLeft(draft: Draft): number
	local used = 0
	for _ in draft.picked do
		used += 1
	end
	return draft.picks - used
end

function DraftModel.isPicked(draft: Draft, slot: number): boolean
	return draft.picked[slot] == true
end

function DraftModel.done(draft: Draft): boolean
	return DraftModel.picksLeft(draft) <= 0
end

-- The sign over the picks: how many are left.
function DraftModel.signText(draft: Draft): string
	return `PICK {DraftModel.picksLeft(draft)}`
end

DraftModel.TAP_GUARD = 0.5 -- seconds; taps don't count this long after the cards show (owner's call, 2026-12-25)
DraftModel.COUNT_FROM = 3 -- seconds left when the sign starts to count (owner's call, 2026-12-25)

-- Whether a tap on a card counts: `pressedAt` is when its press began on that card, nil if it never did (a thumb that
-- was down before the cards came, or slid on).
function DraftModel.tapCounts(shownAt: number, pressedAt: number?): boolean
	return pressedAt ~= nil and pressedAt - shownAt >= DraftModel.TAP_GUARD
end

-- 3, 2, 1 before the server picks for you; nil when there is nothing to count.
function DraftModel.countdown(draft: Draft, now: number): number?
	local left = draft.endsAt - now
	if DraftModel.done(draft) or left <= 0 or left > DraftModel.COUNT_FROM then
		return nil
	end
	return math.ceil(left)
end

-- Take the card in `slot`; returns its id to send with PickCard, or nil when the tap doesn't count.
function DraftModel.pick(draft: Draft, slot: number, now: number): string?
	local id = draft.offers[slot]
	if id == nil or draft.picked[slot] or DraftModel.done(draft) or now >= draft.endsAt then
		return nil
	end
	draft.picked[slot] = true
	return id
end

-- Card size (px) and the gap between cards for `count` cards on a `screen`-sized safe area.
function DraftModel.layout(count: number, screen: Vector2): (Vector2, number)
	local byWidth = screen.X * DraftModel.ROW_WIDTH / (count + DraftModel.GAP * (count - 1))
	local byHeight = screen.Y * DraftModel.CARD_HEIGHT * DraftModel.CARD_ASPECT
	local width = math.max(UiStyle.MinTouch, math.min(byWidth, byHeight, DraftModel.MAX_CARD_WIDTH))
	return Vector2.new(width, width / DraftModel.CARD_ASPECT), width * DraftModel.GAP
end

-- One id per copy you hold, sorted, so the fan doesn't reshuffle when a card is added.
function DraftModel.handIds(owned: { [string]: number }): { string }
	local ids = {}
	for id, copies in owned do
		for _ = 1, copies do
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	return ids
end

export type FanPlace = { position: Vector2, rotation: number } -- position: the card's top-left, from the screen's top-left

-- Hand card size (px) and where each of `count` cards sits, fanned left to right in the bottom-left corner.
function DraftModel.fan(count: number, screen: Vector2): (Vector2, { FanPlace })
	local height = screen.Y * DraftModel.HAND_HEIGHT
	local width = height * DraftModel.CARD_ASPECT
	local room = screen.X * DraftModel.HAND_WIDTH - width
	local step = if count > 1 then math.min(width * DraftModel.HAND_OVERLAP, room / (count - 1)) else 0
	local places = {}
	for i = 1, count do
		local t = if count > 1 then (i - 1) / (count - 1) * 2 - 1 else 0
		table.insert(places, {
			position = Vector2.new((i - 1) * step, screen.Y - height),
			rotation = t * DraftModel.FAN_ANGLE,
		})
	end
	return Vector2.new(width, height), places
end

DraftModel.CHIP_ROOM = 70 -- px above the card row for the PICK chip
DraftModel.HAND_GAP = 48 -- px between the card row and your hand under it

DraftModel.MARGIN = 24 -- px from the safe area's left edge to the first pick card
DraftModel.CENTRE_GAP = 40 -- px the picks stay clear of the screen's centre, so the crosshair stays in view
DraftModel.HAND_MIN_HEIGHT = 480 -- px; shorter is a phone, where the bottom-left corner is the thumbstick's
DraftModel.MIN_CARD_WIDTH = 140 -- px; a pick card is never shrunk below this to make room for the hand
-- A phone's cards (#256) use the height the hand leaves free, so every name and effect fits at SMALL_TEXT.
DraftModel.SMALL_TEXT = 10 -- px, under MinText on a phone's narrow cards (owner's call, 2026-12-15)
DraftModel.PHONE_TOP = 60 -- px, under the PICK sign's plate
DraftModel.PHONE_MARGIN = 8 -- px from the safe area's left and bottom edges
DraftModel.PHONE_CENTRE_GAP = 36 -- px clear of the centre; a round's callout starts at 34 (CalloutRules)
DraftModel.PHONE_TALLEST = 3.4 -- height / width

-- A phone's row: as wide as the half left of the crosshair allows, and as tall as fits, up to the biggest PC card.
local function placePhone(count: number, screen: Vector2): (Vector2, number, number, boolean, number)
	local spread = count + DraftModel.GAP * (count - 1)
	local leftHalf = (screen.X / 2 - DraftModel.PHONE_CENTRE_GAP - DraftModel.PHONE_MARGIN) / spread
	local width = math.max(UiStyle.MinTouch, math.min(leftHalf, DraftModel.MAX_CARD_WIDTH))
	local room = screen.Y - DraftModel.PHONE_TOP - DraftModel.PHONE_MARGIN
	local tallest = math.min(width * DraftModel.PHONE_TALLEST, DraftModel.MAX_CARD_WIDTH / DraftModel.CARD_ASPECT)
	local height = math.max(UiStyle.MinTouch, math.min(room, tallest))
	local top = DraftModel.PHONE_TOP + math.max(0, (room - height) / 2)
	return Vector2.new(width, height), width * DraftModel.GAP, top, false, DraftModel.PHONE_MARGIN
end

-- Card size, gap, the row's top edge (px), whether your hand fans under it, and the row's left edge (px). The row
-- sits above the hand, shrunk if it must be; a screen too short for that (a phone) hides the hand and gives its room
-- to the cards, because the picks matter more than a look at your own cards.
function DraftModel.place(count: number, screen: Vector2): (Vector2, number, number, boolean, number)
	if screen.Y < DraftModel.HAND_MIN_HEIGHT then
		return placePhone(count, screen)
	end
	local full = DraftModel.layout(count, screen)
	-- The whole row stays left of the centre (owner's call, 2026-12-15: a phone shoots through the middle).
	local spread = count + DraftModel.GAP * (count - 1)
	local leftHalf = (screen.X / 2 - DraftModel.CENTRE_GAP - DraftModel.MARGIN) / spread
	local width = math.max(UiStyle.MinTouch, math.min(full.X, leftHalf))
	local size = Vector2.new(width, width / DraftModel.CARD_ASPECT)
	local centred = (screen.Y - size.Y) / 2
	local handTop = screen.Y - screen.Y * DraftModel.HAND_HEIGHT
	local room = handTop - DraftModel.HAND_GAP - DraftModel.CHIP_ROOM
	if room >= size.Y then
		local top = math.min(centred, handTop - DraftModel.HAND_GAP - size.Y)
		return size, width * DraftModel.GAP, top, true, DraftModel.MARGIN
	end
	local shrunk = room * DraftModel.CARD_ASPECT
	if shrunk >= DraftModel.MIN_CARD_WIDTH then
		return Vector2.new(shrunk, room), shrunk * DraftModel.GAP, DraftModel.CHIP_ROOM, true, DraftModel.MARGIN
	end
	return size, width * DraftModel.GAP, centred, false, DraftModel.MARGIN
end

-- The left edge (px) of the match clock with its ROUND tag, which hangs at the top centre (Hud's RoundPill).
function DraftModel.clockLeft(screen: Vector2): number
	return (screen.X - HudModel.Sizes.Pill.X * HudModel.scale(screen)) / 2
end

local SIGN_LEAST = 0.7 -- of the sign's full size

-- How wide a phone's PICK sign is, `full` at most: it fits between the clock and two cards you own, which the HUD fans
-- out at the top left.
function DraftModel.signWidth(screen: Vector2, full: number): number
	local sizes = HudModel.Sizes
	local ownedEnd = (sizes.Margin + HudModel.fan(2)[2].x + sizes.FanCard.X) * HudModel.scale(screen)
	return math.clamp(DraftModel.clockLeft(screen) - ownedEnd, full * SIGN_LEAST, full)
end

-- Where a picked card flies, from the screen's top-left: your hand in the bottom-left corner, or without it (a phone)
-- the HUD's owned cards at the top left.
function DraftModel.flyTo(screen: Vector2, cardHeight: number, showHand: boolean): Vector2
	if showHand then
		return Vector2.new(DraftModel.MARGIN, screen.Y - cardHeight / 2)
	end
	return Vector2.new(DraftModel.PHONE_MARGIN, DraftModel.PHONE_MARGIN)
end

-- How far a tall card moves as it snaps up to `scale`, so it grows upwards: under it is only PHONE_MARGIN before the
-- safe area cuts it off.
function DraftModel.snapShift(size: Vector2, scale: number): Vector2
	return Vector2.new(-size.X / 2, -size.Y) * (scale - 1)
end

-- Where a full card's parts sit, as shares of the card.
export type Face = {
	tall: boolean, -- a phone's stretched card: its drawn frame and banner keep their corners
	lift: number, -- scale while pointed at; it grows down, and a tall card has only PHONE_MARGIN under it
	artTop: number,
	artWidth: number,
	artHeight: number,
	bannerWidth: number,
	bannerMiddle: number,
	bannerHeight: number,
	name: Vector2, -- the name's box, inside the banner
	effectTop: number,
	effect: Vector2, -- the effect's box, inside the drawn rim
	effectMost: number, -- px, the effect's biggest text
	badge: number, -- the tier badge in the corner, a share of the card's width
}

local BADGE = 0.36

local LONG_NAME = 16 -- characters a name may have on one line of the PC card
local NAME_WIDTH = 1.06 * 0.86

-- How a phone's row shares its cards' height (DraftModel.fitRow).
export type Fit = {
	split: number, -- where the banner starts under the picture, a share of the card's height; one for the whole row
	width: number, -- the effect's box, a share of the card's width
	most: number, -- px, the effect's biggest text
}

local PICTURE_MOST = 0.5 -- share of a phone card's height for its picture, when the effects leave it that much
local EFFECT_UNDER = 0.235 -- from the split to the effect: the banner and a little air
local EFFECT_WIDTH = 0.86 -- reaches the drawn rim
local RIM = 0.064 -- the drawn rim, a share of the card's width
local EFFECT_AIR = 4 -- px between the rim and the effect, where that costs no text size
local EFFECT_SPARE = 4 -- px left over by the row's longest effect
local TRANSLATED_TEXT = 13 -- px; an effect drawn smaller has no room to spare, so a translation may need all of it

-- The effect's room under the split, down to the rim; a share of the card's height.
local function effectRoom(split: number, aspect: number): number
	return 1 - split - EFFECT_UNDER - 0.09 * aspect
end

-- The picture is square, so a narrow card can't use more height than this for a big one.
local function smallSplit(aspect: number): number
	return math.min(0.32, 0.8 * aspect + 0.01)
end

-- How tall `text` is drawn, or math.huge when one of its words is too wide.
local function textHeight(text: string, textSize: number, width: number): number
	for word in string.gmatch(text, "%S+") do
		if TextService:GetTextSize(word, textSize, Enum.Font.FredokaOne, Vector2.new(1e4, 1e4)).X > width then
			return math.huge
		end
	end
	return TextService:GetTextSize(text, textSize, Enum.Font.FredokaOne, Vector2.new(width, 1e4)).Y
end

-- The biggest text that fits, SMALL_TEXT when none does.
local function biggest(text: string, width: number, height: number, most: number): number
	for textSize = most, DraftModel.SMALL_TEXT + 1, -1 do
		if textHeight(text, textSize, width) <= height then
			return textSize
		end
	end
	return DraftModel.SMALL_TEXT
end

local function isTall(size: Vector2): boolean
	return size.X / size.Y < DraftModel.CARD_ASPECT - 0.01
end

-- Short effects leave their room to the picture: the row's longest effect sets the split for every card, so the
-- banners stay level. Empty for the PC card, whose shape is fixed.
function DraftModel.fitRow(effects: { string }, size: Vector2): { Fit }
	local fits: { Fit } = {}
	if not isTall(size) then
		return fits
	end
	local aspect = size.X / size.Y
	local small = smallSplit(aspect)
	local height = effectRoom(small, aspect) * size.Y
	-- what a phone's card drew before the row was shared
	local most = math.max(DraftModel.SMALL_TEXT, math.floor(0.07 * size.Y))
	local top = math.max(UiStyle.MinText, most)
	local roomy = 1 - 2 * (RIM + EFFECT_AIR / size.X)
	local longest = 0
	for _, text in effects do
		local width = roomy
		local textSize = biggest(text, roomy * size.X, height, top)
		-- A long effect on a narrow card needs the whole width: smaller text would cost more than the air gives. So
		-- does small text whose longest word only just fits beside the air, which its translation wouldn't.
		local edge = biggest(text, EFFECT_WIDTH * size.X, height, top)
		local tight = textSize < UiStyle.MinText and textHeight(text, textSize + 1, roomy * size.X) == math.huge
		if tight or textSize < math.max(math.min(edge, most), TRANSLATED_TEXT) then
			width, textSize = EFFECT_WIDTH, edge
		end
		local drawn = if textSize < TRANSLATED_TEXT then height else textHeight(text, textSize, width * size.X)
		longest = math.max(longest, drawn)
		table.insert(fits, { split = small, width = width, most = textSize })
	end
	local split = math.clamp(small + (height - longest - EFFECT_SPARE) / size.Y, small, PICTURE_MOST)
	for _, fit in fits do
		fit.split = split
	end
	return fits
end

-- `fit`: the card's part of its row (DraftModel.fitRow); without one a phone's card keeps the most room for text.
function DraftModel.face(name: string, size: Vector2, fit: Fit?): Face
	if isTall(size) then
		local aspect = size.X / size.Y
		local split = if fit then fit.split else smallSplit(aspect)
		local banner = 0.2
		return {
			tall = true,
			lift = 1.03,
			artTop = 0.02,
			artWidth = 0.9,
			-- tucks a little under the banner, so its size costs no text
			artHeight = math.max(math.min(0.34, 0.9 * aspect), split + 0.02),
			bannerWidth = 1, -- no wider than the card, so the row's banners don't join into one strip
			bannerMiddle = split + 0.125,
			bannerHeight = banner,
			name = Vector2.new(NAME_WIDTH, banner * 0.88), -- up to three lines
			effectTop = split + EFFECT_UNDER,
			effect = Vector2.new(if fit then fit.width else EFFECT_WIDTH, effectRoom(split, aspect)),
			-- a short effect isn't drawn much bigger than a long one beside it
			effectMost = if fit then fit.most else math.max(DraftModel.SMALL_TEXT, math.floor(0.07 * size.Y)),
			badge = BADGE,
		}
	end
	local long = #name > LONG_NAME -- two lines in a taller band
	local banner = if long then 0.2 else 0.148
	return {
		tall = false,
		lift = 1.12,
		artTop = 0.07,
		artWidth = 0.8,
		artHeight = 0.4,
		bannerWidth = 1.06,
		bannerMiddle = if long then 0.51 else 0.53,
		bannerHeight = banner,
		name = Vector2.new(NAME_WIDTH, banner * 0.74),
		effectTop = 0.61,
		-- room for up to five lines at 14 px, so long and translated lines still fit
		effect = Vector2.new(0.79, 0.3),
		effectMost = 24,
		badge = BADGE,
	}
end

local HAND_NAME = 0.97 -- a hand card's name, a share of its width
local HAND_BANNER = 0.17 -- least, so a short name is drawn bigger
local HAND_PICTURE = 0.42 -- most, so a short effect is drawn bigger
local LONGER = 1 / 3 -- how much longer another language's words are

-- A phone's raised hand card (CardBar, #109) stands alone, so its own text sets the split: the name and the effect get
-- the room they need at the smallest text size, also in another language, and the picture takes the rest.
function DraftModel.handFace(name: string, effect: string, size: Vector2): Face
	local function needed(text: string, width: number): number
		local long = string.gsub(text, "%a+", function(word)
			return word .. string.rep("e", math.round(#word * LONGER))
		end)
		local box = Vector2.new(width * size.X, 1e4)
		return (TextService:GetTextSize(long, DraftModel.SMALL_TEXT, Enum.Font.FredokaOne, box).Y + 1) / size.Y
	end
	local rim = 0.09 * size.X / size.Y
	local banner = math.max(HAND_BANNER, needed(name, HAND_NAME))
	local under = math.max(needed(effect, EFFECT_WIDTH), 1 - rim - banner - HAND_PICTURE)
	local split = 1 - rim - under - banner
	return {
		tall = true,
		lift = 1,
		artTop = 0.02,
		artWidth = 0.9,
		artHeight = math.max(split, 0), -- tucks as far under the banner as it starts under the rim
		bannerWidth = 1.06, -- sticks out as on the PC card
		bannerMiddle = split + banner / 2,
		bannerHeight = banner,
		name = Vector2.new(HAND_NAME, banner),
		effectTop = split + banner,
		effect = Vector2.new(EFFECT_WIDTH, under),
		effectMost = UiStyle.MinText,
		badge = 0.25, -- off the name also under a low picture
	}
end

local function number(value: number): string
	local rounded = math.round(value * 10) / 10
	return if rounded % 1 == 0 then string.format("%d", rounded) else string.format("%.1f", rounded)
end

-- "total +44%": every stat effect summed over `copies` copies the way the server's ModifierStack does it (adds
-- sum, muls multiply, later copies at half value), so Vee sees the real number. Numbers only, in the effect line's
-- order just above it, so a two-stat card still fits a small phone card when translated.
local function totalLine(card: CardTypes.Card, copies: number): string?
	local parts = {}
	for _, effect in card.effects do
		if effect.kind == "stat" then
			local isMul = effect.mul ~= nil
			local value = if isMul then 1 else 0
			for copy = 1, copies do
				local gain = Stacking.gain(effect, copy)
				value = if isMul then value * (1 + gain) else value + gain
			end
			local change = if isMul then (value - 1) * 100 else value
			local sign = if change >= 0 then "+" else ""
			table.insert(parts, `{sign}{number(change)}{if isMul then "%" else ""}`)
		end
	end
	return if #parts > 0 then `{WORDS.total} {table.concat(parts, ", ")}` else nil
end

-- What a draft card shows for `cardId`, given how many copies of each card the player holds.
function DraftModel.cardInfo(cardId: string, owned: { [string]: number }): CardInfo
	local card = Cards.get(cardId)
	local copies = (owned[cardId] or 0) + 1
	local info = HudModel.cardInfo(cardId, card, copies) :: CardInfo
	if card and copies > 1 then
		info.total = totalLine(card, copies)
	end
	return info
end

-- The effect box's text: the effect line, with the total under it when there is one.
function DraftModel.cardText(info: CardInfo): string
	local effect = info.effect or ""
	return if info.total then `{effect}\n{info.total}` else effect
end

return table.freeze(DraftModel)
