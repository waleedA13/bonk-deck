--!strict
-- Pack odds (#107): the chance of each rarity tier for one pack slot. One source for the roll and for the odds the
-- pack screen shows: the server's PackRoller picks a tier with these chances, then a card of that tier evenly; the
-- client calls `tiers(Cards.all())` to show them. Packs are earned only, never sold, and still show their odds.
-- A tier's share is its Config.Packs.RarityOdds weight over the weights of the tiers that have a card that can drop,
-- so a rarity with no card yet (Aura Farmer, Brainrot today) shares its odds out over the others. Character cards
-- never drop: each is dealt free every round (#105).
-- Pure. Spec: tests/unit/shared/Cards/PackOdds.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardTypes = require(script.Parent.CardTypes)
local Config = require(ReplicatedStorage.Shared.Config)

-- What the odds need to know about a card. `character` is set on a character card (#105 adds it to the format).
export type PoolCard = { id: string, rarity: CardTypes.Rarity, character: string? }

-- One rarity tier: its chance for a slot (0 to 1; all tiers add up to 1) and its cards in the order given.
export type Tier = { rarity: CardTypes.Rarity, chance: number, cards: { PoolCard } }

local PackOdds = {}

-- The tiers that can drop from `cards`, in rarity order, leaving out character cards and any card `allow` refuses.
-- Empty when no card can drop.
function PackOdds.tiers(cards: { any }, allow: ((card: PoolCard) -> boolean)?): { Tier }
	local byRarity: { [string]: { PoolCard } } = {}
	for _, card in cards do
		local c = card :: PoolCard
		if c.character == nil and (allow == nil or allow(c)) then
			local list = byRarity[c.rarity] or {}
			table.insert(list, c)
			byRarity[c.rarity] = list
		end
	end
	local tiers: { Tier } = {}
	local weight = 0
	for _, rarity in CardTypes.Rarities do
		local odds = (Config.Packs.RarityOdds :: any)[rarity] or 0
		if byRarity[rarity] and odds > 0 then
			table.insert(tiers, { rarity = rarity :: CardTypes.Rarity, chance = odds, cards = byRarity[rarity] })
			weight += odds
		end
	end
	for _, tier in tiers do
		tier.chance /= weight
	end
	return tiers
end

return table.freeze(PackOdds)
