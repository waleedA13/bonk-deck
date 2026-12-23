--!strict
-- One player's draft offers (#16): a draw without replacement, weighted by rarity tier. Pure: the caller passes
-- the pool (DraftService.DefaultPool, sorted by id, so one seed gives one list), the player's copies, the weights and a Random.
-- Spec: tests/unit/server/Draft/Offers.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local Stacking = require(ReplicatedStorage.Shared.Cards.Stacking)

export type Params = {
	pool: { CardTypes.Card },
	owned: { [string]: number }, -- copies this player already has, by card id
	count: number,
	allowCurses: boolean, -- false while there is no Leader, and for the Leader
	weights: { [string]: number }, -- per rarity tier (Config.Draft.RarityWeights)
	maxCurses: number, -- per set (Config.Draft.MaxCursesPerOffer)
}

local Offers = {}

local function usable(weight: number?): boolean
	return typeof(weight) == "number" and weight > 0 and weight < math.huge -- also refuses NaN
end

-- Up to `count` distinct card ids in draw order. Each tier gets its weight's share of every draw, split evenly among
-- its cards still in the pool (the GDD's odds are per tier, whatever the tier's size). Skips dead copies
-- (Stacking.wouldAddNothing), character cards (#105: only hands deal those), cards whose tier has no usable weight,
-- and Curses unless allowed; after `maxCurses` Curses the rest leave the pool. Fewer when the pool runs out.
function Offers.generate(params: Params, rng: Random): { string }
	local weights = params.weights
	local eligible: { CardTypes.Card } = {}
	local left: { [string]: number } = {} -- cards still in the pool, by tier
	local seen: { [string]: boolean } = {}
	for _, card in params.pool do
		local allowed = if card.type == "Curse"
			then params.allowCurses and params.maxCurses > 0
			else not Stacking.wouldAddNothing(card, params.owned[card.id] or 0)
		if allowed and card.character == nil and usable(weights[card.rarity]) and not seen[card.id] then
			seen[card.id] = true
			left[card.rarity] = (left[card.rarity] or 0) + 1
			table.insert(eligible, card)
		end
	end

	local function take(index: number): CardTypes.Card
		local card = table.remove(eligible, index) :: CardTypes.Card
		left[card.rarity] -= 1
		return card
	end

	local offers: { string } = {}
	local curses = 0
	while #offers < params.count and #eligible > 0 do
		local total = 0
		for _, card in eligible do
			total += weights[card.rarity] / left[card.rarity]
		end
		local roll = rng:NextNumber() * total
		local index = #eligible -- guards float error on the last card
		for i, card in eligible do
			roll -= weights[card.rarity] / left[card.rarity]
			if roll < 0 then
				index = i
				break
			end
		end
		local card = take(index)
		table.insert(offers, card.id)
		if card.type == "Curse" then
			curses += 1
			if curses >= params.maxCurses then
				for i = #eligible, 1, -1 do
					if eligible[i].type == "Curse" then
						take(i)
					end
				end
			end
		end
	end
	return offers
end

return table.freeze(Offers)
