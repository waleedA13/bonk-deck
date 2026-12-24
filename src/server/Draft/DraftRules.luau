--!strict
-- Who gets how many offers and picks in a draft, and from which cards (#16), from the plan's "Match format" (vault Ideas/Bonk Deck Merged
-- Plan.md). Pure: the caller passes the round loop's standing and a Random (unseeded in a match, seeded in specs).
-- Spec: tests/unit/server/Draft/DraftRules.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local Config = require(ReplicatedStorage.Shared.Config)

-- From #13's phase snapshot, plus kills this match. `knockoutOrder` is this round's, first out first, and can hold
-- ids of players who left.
export type Standing = {
	participants: { number },
	wins: { [number]: number },
	knockoutOrder: { number },
	kills: { [number]: number },
}

local DraftRules = {}

-- The cards the draft may offer (#205): the starter cards everyone owns, in the catalog's order. A card that only
-- packs give would otherwise be offered to players who don't own it.
function DraftRules.starterPool(catalog: { CardTypes.Card }): { CardTypes.Card }
	local pool = {}
	for _, card in catalog do
		if table.find(Config.Deck.StarterCards, card.id) then
			table.insert(pool, card)
		end
	end
	return pool
end

-- The ids in `ids` with the lowest `count[id]` (missing counts as 0), in the order given.
local function fewest(ids: { number }, count: { [number]: number }): { number }
	local low, result = math.huge, {}
	for _, id in ids do
		local value = count[id] or 0
		if value < low then
			low, result = value, { id }
		elseif value == low then
			table.insert(result, id)
		end
	end
	return result
end

-- FirstKnockedOutOffers for the first FirstKnockedOutCount players knocked out this round who are still in the
-- match, Offers for everyone else.
function DraftRules.offerCount(standing: Standing, id: number): number
	local counted = 0
	for _, knocked in standing.knockoutOrder do
		if counted == Config.Draft.FirstKnockedOutCount then
			break
		end
		if table.find(standing.participants, knocked) then
			counted += 1
			if knocked == id then
				return Config.Draft.FirstKnockedOutOffers
			end
		end
	end
	return Config.Draft.Offers
end

-- Fewest round wins; ties go to whoever was knocked out first this round, then fewest kills this match, then `rng`.
-- Nil with fewer than 2 participants. Can be the Leader (everyone tied on wins and the Leader went out first).
function DraftRules.lastPlace(standing: Standing, rng: Random): number?
	if #standing.participants < 2 then
		return nil
	end
	local tied = fewest(standing.participants, standing.wins)
	if #tied == 1 then
		return tied[1]
	end
	for _, knocked in standing.knockoutOrder do
		if table.find(tied, knocked) then
			return knocked
		end
	end
	tied = fewest(tied, standing.kills)
	table.sort(tied) -- so one seed gives one answer whatever order the caller listed participants in
	return tied[rng:NextInteger(1, #tied)]
end

-- LastPlacePicks for last place, Picks for everyone else, never more than the offers dealt.
function DraftRules.pickCount(id: number, lastPlace: number?, offers: number): number
	local picks = if id == lastPlace then Config.Draft.LastPlacePicks else Config.Draft.Picks
	return math.min(picks, offers)
end

return table.freeze(DraftRules)
