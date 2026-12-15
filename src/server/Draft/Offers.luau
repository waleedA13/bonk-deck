--!strict
-- One player's draft offers (#16): a weighted draw without replacement. Pure: the caller passes the catalog
-- (Cards.all(), sorted by id, so one seed gives one list), the player's copies, the weights and a Random.
-- Spec: tests/unit/server/Draft/Offers.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local Stacking = require(ReplicatedStorage.Shared.Cards.Stacking)

export type Params = {
	pool: { CardTypes.Card },
	owned: { [string]: number }, -- copies this player already has, by card id
	count: number,
	allowCurses: boolean, -- false while there is no Leader, and for the Leader
	weights: { [string]: number }, -- per card, by rarity (Config.Draft.RarityWeights)
	maxCurses: number, -- per set (Config.Draft.MaxCursesPerOffer)
}

local Offers = {}

-- Up to `count` distinct card ids in draw order. Skips dead copies (Stacking.wouldAddNothing), cards whose rarity has
-- no weight, and Curses unless allowed; after `maxCurses` Curses the rest leave the pool. Fewer when the pool runs out.
function Offers.generate(params: Params, rng: Random): { string }
	local weights = params.weights
	local eligible: { CardTypes.Card } = {}
	local seen: { [string]: boolean } = {}
	for _, card in params.pool do
		local weight = weights[card.rarity] or 0
		local allowed = if card.type == "Curse"
			then params.allowCurses and params.maxCurses > 0
			else not Stacking.wouldAddNothing(card, params.owned[card.id] or 0)
		if allowed and weight > 0 and not seen[card.id] then
			seen[card.id] = true
			table.insert(eligible, card)
		end
	end

	local offers: { string } = {}
	local curses = 0
	while #offers < params.count and #eligible > 0 do
		local total = 0
		for _, card in eligible do
			total += weights[card.rarity]
		end
		local roll = rng:NextNumber() * total
		local index = #eligible -- guards float error on the last card
		for i, card in eligible do
			roll -= weights[card.rarity]
			if roll < 0 then
				index = i
				break
			end
		end
		local card = table.remove(eligible, index) :: CardTypes.Card
		table.insert(offers, card.id)
		if card.type == "Curse" then
			curses += 1
			if curses >= params.maxCurses then
				for i = #eligible, 1, -1 do
					if eligible[i].type == "Curse" then
						table.remove(eligible, i)
					end
				end
			end
		end
	end
	return offers
end

return table.freeze(Offers)
