--!strict
-- The deck rules (#104): what a legal deck is. Pure: no services, no yields, never changes its inputs. Numbers live
-- in Config.Deck. The server checks every SaveDeck with `check`, and checks a saved deck again before a match uses
-- it (rules or cards may have changed since it was saved). The deck builder (#110) can call it too, to show the same
-- answer before the player saves; only the server's answer counts.
-- Design: vault Ideas/Bonk Deck Hands, Decks and Character Cards.md. Spec: tests/unit/shared/Decks/DeckRules.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)

-- What the rules need to know about a card. `character` is set on a character card (#105 adds the field to the
-- card format); such cards are dealt free each round and never go in a deck.
export type CardInfo = { rarity: CardTypes.Rarity, character: string? }
export type Lookup = (cardId: string) -> CardInfo?

-- The player's owned cards as saved: only the keys are read here.
export type Owned = { [string]: Types.OwnedCard }

local DeckRules = {}

-- The catalog, as the rules see it.
function DeckRules.lookup(cardId: string): CardInfo?
	local card = Cards.get(cardId)
	if card == nil then
		return nil
	end
	return { rarity = card.rarity, character = (card :: any).character }
end

-- A rarity's Aura cost, nil for an unknown rarity.
function DeckRules.cost(rarity: string): number?
	return (Config.Deck.AuraCost :: any)[rarity]
end

-- A deck's total Aura. Cards the catalog doesn't know count 0 (`check` refuses them anyway).
function DeckRules.aura(cards: { string }, lookup: Lookup?): number
	local find: Lookup = lookup or DeckRules.lookup
	local total = 0
	for _, id in cards do
		local info = if type(id) == "string" then find(id) else nil
		total += (if info then DeckRules.cost(info.rarity) else nil) or 0
	end
	return total
end

-- True when `cards` is a legal deck for a player who owns `owned`. Otherwise false, the reason and, when one card is
-- to blame, its id. Card problems (unknown, character, not owned) come first, in deck order; then copies and
-- Brainrot; then the deck's size and Aura.
function DeckRules.check(cards: { string }, owned: Owned, lookup: Lookup?): (boolean, Types.DeckRefusal?, string?)
	local find: Lookup = lookup or DeckRules.lookup
	local rules = Config.Deck
	local copies: { [string]: number } = {}
	local aura, brainrot = 0, 0
	for _, id in cards do
		if type(id) ~= "string" then
			return false, "UnknownCard", nil
		end
		local info = find(id)
		local cost = if info then DeckRules.cost(info.rarity) else nil
		if info == nil or cost == nil then
			return false, "UnknownCard", id
		end
		if info.character ~= nil then
			return false, "CharacterCard", id
		end
		if owned[id] == nil then
			return false, "NotOwned", id
		end
		copies[id] = (copies[id] or 0) + 1
		if copies[id] > rules.MaxCopies then
			return false, "TooManyCopies", id
		end
		if info.rarity == "Brainrot" then
			brainrot += 1
			if brainrot > rules.MaxBrainrot then
				return false, "TooManyBrainrot", id
			end
		end
		aura += cost
	end
	if #cards < rules.MinCards then
		return false, "TooFewCards", nil
	end
	if aura > rules.MaxAura then
		return false, "OverAuraCap", nil
	end
	return true, nil, nil
end

return table.freeze(DeckRules)
