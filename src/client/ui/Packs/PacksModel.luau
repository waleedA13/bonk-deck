--!strict
-- The pack screen's rules (#111). Pure: no services, no instances, so every rule has a spec and PacksScreen only
-- draws what these return. The server stays the judge (#107): it rolls, saves and answers; this only reads its
-- answers and decides how to show them. Packs are earned only and never sold, and the odds are always shown.
-- Spec: tests/unit/client/ui/Packs/PacksModel.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cards = require(ReplicatedStorage.Shared.Cards)
local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local Config = require(ReplicatedStorage.Shared.Config)
local HudModel = require(script.Parent.Parent.HudModel)
local PackOdds = require(ReplicatedStorage.Shared.Cards.PackOdds)
local PacksTimeline = require(script.Parent.PacksTimeline)
local PacksTiming = require(script.Parent.PacksTiming)
local Types = require(ReplicatedStorage.Shared.Types)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)

local PacksModel = {}

-- All player-facing words in one place for translation.
local WORDS = table.freeze({
	pity = "Every %d packs: %s or better,\nnew if you're missing one.",
	earned = "Earned by playing. Never sold.",
	title = "WHAT'S INSIDE",
	topper = "PACKS",
	vend = "VEND",
	done = "DONE",
	again = "VEND AGAIN",
	vote = "VOTE",
	NoPacks = "No packs yet. Level up to earn one!",
	BadPayload = "That didn't work. Try again.",
	NotLoaded = "Still loading your cards...",
	Late = "Taking a while. Your cards are safe.",
	New = "NEW!",
	LevelUp = "LEVEL %d!",
	Max = "+%d CELLS",
})
PacksModel.WORDS = WORDS
PacksModel.LEAN = table.freeze({ -4, 2, 5 }) -- degrees each back lies at once it fell; PacksTiming's Spread rows end there

-- The card config's rarity (#5) as the style sheet's tier (same map as HudModel).
local TIER_OF_RARITY: { [string]: string } = table.freeze({
	Mid = "Common",
	Based = "Rare",
	Goated = "Epic",
	AuraFarmer = "Legendary",
	Brainrot = "Mythic",
})

local REFUSALS = { "NoPacks", "BadPayload", "NotLoaded" }

export type OddsRow = { tier: string, name: string, pips: number, percent: string }

export type Pity = { every: number, tier: string }

export type Result = { ok: boolean, reason: Types.PackRefusal?, cards: { Types.PackCard }, packs: number? }

export type Sticker = "New" | "LevelUp" | "Max"

export type Shown = {
	cardId: string,
	name: string,
	tier: string,
	effect: string?, -- the card's effect line, as the draft and the hand show it
	level: number,
	fromLevel: number,
	brainCells: number,
	sticker: Sticker,
}

-- A chance (0 to 1) as the panel shows it: one decimal, and a chance that exists never reads as 0%.
function PacksModel.percent(chance: number): string
	if chance > 0 and chance < 0.001 then
		return "<0.1%"
	end
	return string.format("%.1f%%", chance * 100)
end

-- One row per tier that can drop, in the order PackOdds gives (rarity order).
function PacksModel.oddsRows(tiers: { PackOdds.Tier }): { OddsRow }
	local rows: { OddsRow } = {}
	for _, t in tiers do
		local tier = TIER_OF_RARITY[t.rarity] or "Common"
		local style = UiStyle.rarity(tier)
		table.insert(
			rows,
			{ tier = tier, name = style.name, pips = style.pips, percent = PacksModel.percent(t.chance) }
		)
	end
	return rows
end

-- The pity promise, from the same Config the server rolls with: every Nth pack, a card of this tier or better.
function PacksModel.pity(): Pity
	return { every = Config.Packs.PityEvery, tier = TIER_OF_RARITY[Config.Packs.PityMinRarity] or "Epic" }
end

-- The same promise in words, exact to PackRoller: once the player owns every such card, it is a duplicate.
function PacksModel.pityLine(tierName: string): string
	return string.format(WORDS.pity, Config.Packs.PityEvery, tierName)
end

local function count(value: unknown): number?
	if type(value) == "number" and value >= 0 and value == math.floor(value) and value < math.huge then
		return value
	end
	return nil
end

-- A PackState payload's unopened packs, or nil when it isn't a whole count of 0 or more.
function PacksModel.packs(payload: unknown): number?
	if type(payload) ~= "table" then
		return nil
	end
	return count((payload :: any).packs)
end

local function packCard(value: unknown): Types.PackCard?
	if type(value) ~= "table" then
		return nil
	end
	local c = value :: any
	local level, cells = count(c.level), count(c.brainCells)
	if type(c.cardId) ~= "string" or type(c.new) ~= "boolean" or level == nil or level < 1 or cells == nil then
		return nil
	end
	return { cardId = c.cardId, level = level, new = c.new, brainCells = cells }
end

-- A PackResult payload, checked, or nil when it isn't one (the screen then ignores it).
function PacksModel.result(payload: unknown): Result?
	if type(payload) ~= "table" then
		return nil
	end
	local p = payload :: any
	if type(p.ok) ~= "boolean" then
		return nil
	end
	local cards: { Types.PackCard } = {}
	if p.cards ~= nil then
		if type(p.cards) ~= "table" then
			return nil
		end
		for _, raw in p.cards do
			local card = packCard(raw)
			if card == nil then
				return nil
			end
			table.insert(cards, card)
		end
	end
	-- only a refusal this build knows; anything else reads as a plain failure
	local reason: Types.PackRefusal? = if table.find(REFUSALS, p.reason) then p.reason :: any else nil
	return { ok = p.ok, reason = reason, cards = cards, packs = count(p.packs) }
end

-- A card's place in CardTypes.Rarities (1 = Mid); a card the catalogue doesn't know counts as the lowest.
local function rank(cardId: string): number
	local card = Cards.get(cardId)
	return card and table.find(CardTypes.Rarities, card.rarity) or 1
end

-- The order to flip the cards in, as indexes into `cards`: lowest rarity first so the best lands last; cards of
-- one rarity keep the server's order.
function PacksModel.revealOrder(cards: { Types.PackCard }): { number }
	local order: { number } = {}
	for i in cards do
		table.insert(order, i)
	end
	table.sort(order, function(a, b)
		local ra, rb = rank(cards[a].cardId), rank(cards[b].cardId)
		if ra ~= rb then
			return ra < rb
		end
		return a < b
	end)
	return order
end

-- What one revealed card shows: its name and tier, and the sticker for a new card, a level up or a maxed copy.
function PacksModel.reveal(card: Types.PackCard): Shown
	local info = HudModel.cardInfo(card.cardId, Cards.get(card.cardId), 1)
	local sticker: Sticker = if card.new then "New" elseif card.brainCells > 0 then "Max" else "LevelUp"
	return {
		cardId = card.cardId,
		name = info.name,
		tier = info.tier,
		effect = info.effect,
		level = card.level,
		fromLevel = if sticker == "LevelUp" then card.level - 1 else card.level,
		brainCells = card.brainCells,
		sticker = sticker,
	}
end

-- The sticker's words on a revealed card.
function PacksModel.stickerText(shown: Shown): string
	if shown.sticker == "New" then
		return WORDS.New
	elseif shown.sticker == "Max" then
		return string.format(WORDS.Max, shown.brainCells)
	end
	return string.format(WORDS.LevelUp, shown.level)
end

export type TimingKey = "Mid" | "Based" | "Goated" | "GoatedQuick"

-- Which timeline a tier plays: Mid and Based their own, every higher tier the biggest (Goated) one.
function PacksModel.timingKey(tier: string): TimingKey
	return if tier == "Common" then "Mid" elseif tier == "Rare" then "Based" else "Goated"
end

export type Clock = {
	vend: TimingKey, -- the drop plays at the best card's pace (its hint climbs that far)
	keys: { TimingKey }, -- each flip's timeline, in reveal order
	flips: { number }, -- each flip's start, seconds from the result
	beats: { number }, -- where a tap goes: the pack tears, each card comes and turns, the summary
	summary: number,
}

local function firstOf(rows: { PacksTiming.Row }, layer: string): number
	for _, row in rows do
		if row.layer == layer then
			return row.t0
		end
	end
	return 0
end

-- When each part of the open starts, for cards already in reveal order. Lengths come from the timeline itself.
function PacksModel.clock(cards: { Types.PackCard }): Clock
	local keys: { TimingKey } = {}
	local best: TimingKey = "Mid"
	for i, card in cards do
		local key = PacksModel.timingKey(PacksModel.reveal(card).tier)
		-- only the pack's last card gets the long build
		table.insert(keys, if key == "Goated" and i < #cards then "GoatedQuick" else key)
		if key == "Goated" or (key == "Based" and best == "Mid") then
			best = key
		end
	end
	local rows: { PacksTiming.Row } = (PacksTiming :: any)[`Vend{best}`]
	local beats = { firstOf(rows, "WhiteFlash") }
	local t = PacksTimeline.length(rows)
	local flips: { number } = {}
	for _, key in keys do
		local flip = (PacksTiming :: any)[`Flip{key}`]
		table.insert(flips, t)
		table.insert(beats, t)
		table.insert(beats, t + firstOf(flip, "Edge"))
		t += PacksTimeline.length(flip)
	end
	table.insert(beats, t)
	return { vend = best, keys = keys, flips = flips, beats = beats, summary = t }
end

local LOOK_SECONDS = 2 -- for the server's answer, and a look at the cards
local LONGEST = PacksTimeline.length(PacksTiming.VendGoated)
	+ (Config.Packs.CardsPerPack - 1) * PacksTimeline.length(PacksTiming.FlipGoatedQuick)
	+ PacksTimeline.length(PacksTiming.FlipGoated)

-- Whether a pack opened `left` seconds before the fight is surely over by then.
function PacksModel.fits(left: number): boolean
	return left >= LONGEST + LOOK_SECONDS
end

-- Seconds from `now` until round 1 starts (0 outside the break between two matches). `phase` and `endsAt` are the
-- server's (its RoundPhase and PhaseEndsAt); an `endsAt` of 0 means the lobby waits for players:
-- its countdown starts as soon as one joins.
function PacksModel.untilFight(phase: unknown, endsAt: unknown, now: number): number
	if type(endsAt) ~= "number" then
		return 0
	elseif phase == "MatchEnd" then
		return endsAt - now + Config.Round.IntermissionSeconds
	elseif phase == "Intermission" then
		return if endsAt == 0 then Config.Round.IntermissionSeconds else endsAt - now
	end
	return 0
end

-- What to do with the server's answer. `opened`: it holds cards; `waiting`: a press still waits for it; `ready`: the
-- machine is idle. An answer past the timeout still opened its pack, so it is shown now or after the current one.
function PacksModel.answer(opened: boolean, waiting: boolean, ready: boolean): "Reveal" | "Later" | "Refuse" | "Ignore"
	if opened then
		return if waiting or ready then "Reveal" else "Later"
	end
	return if waiting then "Refuse" else "Ignore"
end

local GOATED = "#A24CFF" -- the timeline's top tint, shown as the card's own tier colour so later tiers fit

-- A timeline tint as a colour. `best` is the active card's tier colour, or the pack's best card's while it vends: it
-- may only show where the timeline has climbed to it.
function PacksModel.tint(name: string?, best: Color3): Color3
	if name == nil or name == "palette" then
		return Color3.new(1, 1, 1)
	end
	return if name == "rarity" or name == GOATED then best else Color3.fromHex(name)
end

-- How solid the straight slab behind a card with a shaped background is at `yaw` degrees (90 is edge-on). Sooner than
-- this it sticks out beside the face as a pale sheet.
function PacksModel.slab(yaw: number): number
	return math.clamp((math.abs(math.sin(math.rad(yaw))) - 0.95) / 0.04, 0, 1)
end

local SHINE_INSET = 0.06 -- of the card: inside its outline, which isn't straight on every tier

-- The part of the shine's picture that lies on the card: its left and right edge on the card, then on the picture, as
-- fractions. `at` is the picture's middle from the card's, `wide` its width, in card widths. Cut here because Roblox
-- stops clipping children while a card is tilted.
function PacksModel.shine(at: number, wide: number): (number, number, number, number)
	local start = 0.5 + at - wide / 2
	local left = math.clamp(start, SHINE_INSET, 1 - SHINE_INSET)
	local right = math.clamp(start + wide, SHINE_INSET, 1 - SHINE_INSET)
	return left, right, (left - start) / wide, (right - start) / wide
end

-- The line shown when the server didn't open a pack.
function PacksModel.refusal(reason: Types.PackRefusal): string
	return (WORDS :: any)[reason] or WORDS.BadPayload
end

return table.freeze(PacksModel)
