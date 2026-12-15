--!strict
-- The draft screen's rules (#17). Pure: no services, no instances, so every rule has a spec and DraftScreen only
-- draws what these return. The server stays the judge: a pick here only decides what the screen shows and what it
-- asks for with PickCard; #16 checks the card is the player's own offer, the draft is open and picks are left.
-- Spec: tests/unit/client/ui/Draft/DraftModel.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cards = require(ReplicatedStorage.Shared.Cards)
local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local Config = require(ReplicatedStorage.Shared.Config)
local Stacking = require(ReplicatedStorage.Shared.Cards.Stacking)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local HudModel = require(script.Parent.Parent.HudModel)

local DraftModel = {}

DraftModel.MAX_OFFERS = 4 -- the plan's most (the first 3 knocked out get 4)
DraftModel.CARD_ASPECT = 0.7 -- width / height, the comic card's shape
DraftModel.ROW_WIDTH = 0.96 -- share of the screen width the card row may use
DraftModel.CARD_HEIGHT = 0.7 -- share of the screen height a card may use
DraftModel.MAX_CARD_WIDTH = 250 -- px; a PC screen shows cards, not walls (the effect text still reads at 24 px)
DraftModel.GAP = 0.06 -- gap between cards, as a share of a card's width
-- The draft card's effect box, as shares of the card: a smaller art window than the fan's card leaves room for up
-- to five lines at 14 px, so long and translated lines still fit on a small phone (spec).
DraftModel.TEXT_WIDTH = 0.9
DraftModel.EFFECT_HEIGHT = 0.32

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

function DraftModel.secondsLeft(draft: Draft, now: number): number
	return math.max(0, draft.endsAt - now)
end

-- The timer bar's fill, 1 to 0 over the draft's length.
function DraftModel.fraction(draft: Draft, now: number): number
	return math.clamp(DraftModel.secondsLeft(draft, now) / Config.Draft.Seconds, 0, 1)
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
