--!strict
-- The deck builder's rules (#110): which cards a player picks from, adding and taking out copies, the counters
-- and the words for each refusal. Pure, so the screen only draws what these return. The rules themselves are
-- #104's DeckRules and AutoBuild, used as they are; only the server's answer to SaveDeck counts.
-- Spec: tests/unit/client/ui/DeckBuilder/DeckBuilderModel.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AutoBuild = require(ReplicatedStorage.Shared.Decks.AutoBuild)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local DeckRules = require(ReplicatedStorage.Shared.Decks.DeckRules)
local Types = require(ReplicatedStorage.Shared.Types)

local DeckBuilderModel = {}

export type Builder = {
	owned: DeckRules.Owned,
	counts: { [string]: number }, -- copies of each card in the deck being built
	saved: { string }, -- the server's saved deck, sorted, to tell whether there is anything to save
	lookup: DeckRules.Lookup,
}

export type Totals = { cards: number, aura: number, brainrot: number }

-- The builder for a DeckState payload: the deck in slot 1 (the only slot, Config.Deck.MaxSavedDecks). Copies
-- what it keeps, so the payload is never changed. `lookup` is for specs; the catalog by default.
function DeckBuilderModel.new(state: Types.DeckStatePayload, lookup: DeckRules.Lookup?): Builder
	local deck = state.decks[1]
	local saved: { string } = {}
	for _, id in (if deck then deck.cards else {}) :: { string } do
		table.insert(saved, id)
	end
	table.sort(saved)
	local counts = {}
	for _, id in saved do
		counts[id] = (counts[id] or 0) + 1
	end
	return { owned = state.ownedCards, counts = counts, saved = saved, lookup = lookup or DeckRules.lookup }
end

local function cost(b: Builder, id: string): number?
	local info = b.lookup(id)
	return if info and info.character == nil then DeckRules.cost(info.rarity) else nil
end

-- Every card the player can put in a deck, once each, cheapest first, then by id. A card already in the deck is
-- listed even if it is no longer owned, so it can be taken out.
function DeckBuilderModel.pool(b: Builder): { string }
	local ids = {}
	local function consider(id: string)
		if cost(b, id) ~= nil and not table.find(ids, id) then
			table.insert(ids, id)
		end
	end
	for id in b.owned do
		consider(id)
	end
	for id in b.counts do
		consider(id)
	end
	table.sort(ids, function(x, y)
		local cx, cy = cost(b, x) :: number, cost(b, y) :: number
		return if cx == cy then x < y else cx < cy
	end)
	return ids
end

function DeckBuilderModel.copies(b: Builder, id: string): number
	return b.counts[id] or 0
end

function DeckBuilderModel.totals(b: Builder): Totals
	local totals = { cards = 0, aura = 0, brainrot = 0 }
	for id, n in b.counts do
		local info = b.lookup(id)
		totals.cards += n
		totals.aura += n * ((if info then DeckRules.cost(info.rarity) else nil) or 0)
		if info and info.rarity == "Brainrot" then
			totals.brainrot += n
		end
	end
	return totals
end

-- Whether one more copy may go in: an owned deck card, under the copy, Brainrot and payload caps. The Aura cap and
-- the card count are not checked here: the counters show those, and Save refuses with the reason.
function DeckBuilderModel.canAdd(b: Builder, id: string): boolean
	local info = b.lookup(id)
	if cost(b, id) == nil or b.owned[id] == nil or info == nil then
		return false
	end
	local totals = DeckBuilderModel.totals(b)
	return DeckBuilderModel.copies(b, id) < Config.Deck.MaxCopies
		and totals.cards < Config.Deck.MaxCards
		and not (info.rarity == "Brainrot" and totals.brainrot >= Config.Deck.MaxBrainrot)
end

function DeckBuilderModel.add(b: Builder, id: string): boolean
	if not DeckBuilderModel.canAdd(b, id) then
		return false
	end
	b.counts[id] = DeckBuilderModel.copies(b, id) + 1
	return true
end

function DeckBuilderModel.remove(b: Builder, id: string): boolean
	local n = DeckBuilderModel.copies(b, id)
	if n == 0 then
		return false
	end
	if n == 1 then
		b.counts[id] = nil
	else
		b.counts[id] = n - 1
	end
	return true
end

-- The deck as SaveDeck sends it: one id per copy, sorted.
function DeckBuilderModel.cards(b: Builder): { string }
	local cards = {}
	for id, n in b.counts do
		for _ = 1, n do
			table.insert(cards, id)
		end
	end
	table.sort(cards)
	return cards
end

-- The same answer the server will give (DeckRules.check): ok, else the reason and the card to blame.
function DeckBuilderModel.check(b: Builder): (boolean, Types.DeckRefusal?, string?)
	return DeckRules.check(DeckBuilderModel.cards(b), b.owned, b.lookup)
end

-- A new DeckState while a deck is half built (a pack opened, say) keeps the player's unsaved edits.
function DeckBuilderModel.merge(old: Builder?, fresh: Builder): Builder
	if old and next(old.counts) ~= nil and not DeckBuilderModel.isSaved(old) then
		fresh.counts = old.counts
	end
	return fresh
end

-- True when the deck being built is the one the server has saved.
function DeckBuilderModel.isSaved(b: Builder): boolean
	local cards = DeckBuilderModel.cards(b)
	if #cards == 0 or #cards ~= #b.saved then
		return false
	end
	for i, id in cards do
		if b.saved[i] ~= id then
			return false
		end
	end
	return true
end

-- Replaces the deck with an Auto Build deck from the owned cards. False, deck untouched, if they can't make one.
function DeckBuilderModel.autoBuild(b: Builder, rng: Random): boolean
	local cards = AutoBuild.build(b.owned, "balanced", rng, b.lookup)
	if cards == nil then
		return false
	end
	table.clear(b.counts)
	for _, id in cards do
		b.counts[id] = (b.counts[id] or 0) + 1
	end
	return true
end

local function cardName(id: string): string
	local card = Cards.get(id)
	return string.upper(if card then card.name else id)
end

-- The words shown for a refusal: short, in capitals like every menu word, with the number or card that fixes it.
function DeckBuilderModel.message(reason: Types.DeckRefusal, cardId: string?, totals: Totals): string
	local rules = Config.Deck
	if reason == "TooFewCards" then
		local need = rules.MinCards - totals.cards
		return `ADD {need} MORE CARD{if need == 1 then "" else "S"}`
	elseif reason == "OverAuraCap" then
		return `{totals.aura - rules.MaxAura} AURA OVER {rules.MaxAura}`
	elseif reason == "TooManyCopies" then
		return `MAX {rules.MaxCopies} {cardName(cardId or "?")}`
	elseif reason == "TooManyBrainrot" then
		return `MAX {rules.MaxBrainrot} BRAINROT`
	elseif reason == "NotOwned" then
		return `NOT OWNED: {cardName(cardId or "?")}`
	elseif reason == "UnknownCard" or reason == "CharacterCard" then
		return `CAN'T USE: {cardName(cardId or "?")}`
	elseif reason == "NotLoaded" then
		return "STILL LOADING: TRY AGAIN"
	end
	return "NOT SAVED: TRY AGAIN"
end

return table.freeze(DeckBuilderModel)
