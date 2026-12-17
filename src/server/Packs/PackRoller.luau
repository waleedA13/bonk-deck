--!strict
-- The pack roller (#107): which cards one earned pack holds. Pure: the caller passes the server's Random, so the same
-- seed gives the same pack, and the player's owned cards and pity count from their save. Never changes its inputs.
-- A pack holds Config.Packs.CardsPerPack different cards (fewer only if fewer can drop). Each slot picks a rarity
-- tier with PackOdds' chances, then one of that tier's cards evenly, leaving out cards already in the pack.
-- Pity: `pity` counts the packs opened since the last pity pack. Every Config.Packs.PityEvery-th pack is a pity pack:
-- its first card is a PityMinRarity-or-better card the player doesn't own. When they own every such card (today
-- every player owns the whole catalog), it is a PityMinRarity-or-better duplicate instead, which levels that card.
-- With no such card in the pool at all, it is a normal pack. The count starts again after every pity pack.
-- Spec: tests/unit/server/Packs/PackRoller.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local PackOdds = require(ReplicatedStorage.Shared.Cards.PackOdds)

local PackRoller = {}

local function rank(rarity: string): number
	return table.find(CardTypes.Rarities, rarity) or 0
end

-- One card id from `tiers` (not empty), with their chances.
local function pick(tiers: { PackOdds.Tier }, rng: Random): string
	local roll = rng:NextNumber()
	local chosen = tiers[#tiers] -- the last tier catches what rounding leaves over
	for _, tier in tiers do
		if roll < tier.chance then
			chosen = tier
			break
		end
		roll -= tier.chance
	end
	return chosen.cards[rng:NextInteger(1, #chosen.cards)].id
end

-- The card ids in one pack and the pity count to save after it. `owned`: the player's owned cards (only the keys are
-- read). `pool`: the cards that can drop, the whole catalog by default.
function PackRoller.roll(owned: { [string]: any }, pity: number, rng: Random, pool: { any }?): ({ string }, number)
	local cards = pool or Cards.all()
	local inPack: { [string]: boolean } = {}
	local ids: { string } = {}
	local isPity = pity + 1 >= Config.Packs.PityEvery

	if isPity then
		local minRank = rank(Config.Packs.PityMinRarity)
		local tiers = PackOdds.tiers(cards, function(c)
			return rank(c.rarity) >= minRank and owned[c.id] == nil
		end)
		if #tiers == 0 then
			tiers = PackOdds.tiers(cards, function(c)
				return rank(c.rarity) >= minRank
			end)
		end
		if #tiers > 0 then
			local id = pick(tiers, rng)
			inPack[id] = true
			table.insert(ids, id)
		end
	end

	while #ids < Config.Packs.CardsPerPack do
		local tiers = PackOdds.tiers(cards, function(c)
			return not inPack[c.id]
		end)
		if #tiers == 0 then
			break
		end
		local id = pick(tiers, rng)
		inPack[id] = true
		table.insert(ids, id)
	end

	return ids, if isPity then 0 else pity + 1
end

return table.freeze(PackRoller)
