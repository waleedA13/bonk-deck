--!strict
-- The pack roller (#107): which cards one earned pack holds. Pure, with the server's Random passed in, so a seed
-- gives the same pack. Odds come from PackOdds (Config.Packs.RarityOdds); every Config.Packs.PityEvery-th pack holds
-- a Goated or better card the player doesn't own, or, when they own every such card, a Goated or better duplicate.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local PackOdds = require(ReplicatedStorage.Shared.Cards.PackOdds)
local PackRoller = require(ServerScriptService.Server.Packs.PackRoller)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local PER_PACK = Config.Packs.CardsPerPack
local LAST_BEFORE_PITY = Config.Packs.PityEvery - 1 -- packs opened since the last pity pack, before the pity pack

local function card(id: string, rarity: string, character: string?): any
	return { id = id, rarity = rarity, character = character }
end

-- Every launch card owned at level 1, as a player with a full collection has.
local function allOwned(): { [string]: { level: number, dupes: number } }
	local owned = {}
	for _, c in Cards.all() do
		owned[c.id] = { level = 1, dupes = 0 }
	end
	return owned
end

local RANK: { [string]: number } = { Mid = 1, Based = 2, Goated = 3, AuraFarmer = 4, Brainrot = 5 }

local function rarityOf(pool: { any }, id: string): string
	for _, c in pool do
		if c.id == id then
			return c.rarity
		end
	end
	error(`{id} is not in the pool`)
end

local function hasRepeat(ids: { string }): boolean
	local seen = {}
	for _, id in ids do
		if seen[id] then
			return true
		end
		seen[id] = true
	end
	return false
end

describe("PackRoller.roll", function()
	it("gives the same pack for the same seed", function()
		local a = PackRoller.roll(allOwned(), 0, Random.new(7))
		local b = PackRoller.roll(allOwned(), 0, Random.new(7))
		expect(a).toEqual(b)
		local differs = false
		for seed = 1, 20 do
			local other = PackRoller.roll(allOwned(), 0, Random.new(seed))
			differs = differs or table.concat(other, ",") ~= table.concat(a, ",")
		end
		expect(differs).toBe(true)
	end)

	it("holds Config.Packs.CardsPerPack catalog cards, never the same card twice", function()
		for seed = 1, 500 do
			local cards = PackRoller.roll(allOwned(), seed % Config.Packs.PityEvery, Random.new(seed))
			expect(#cards).toBe(PER_PACK)
			expect(`seed {seed} repeat={hasRepeat(cards)}`).toBe(`seed {seed} repeat=false`)
			for _, id in cards do
				expect(`{id} known={Cards.has(id)}`).toBe(`{id} known=true`)
			end
		end
	end)

	it("rolls each rarity at its shown odds", function()
		local pool = Cards.all()
		local expected: { [string]: number } = {}
		for _, tier in PackOdds.tiers(pool) do
			expected[tier.rarity] = tier.chance
		end
		local counts: { [string]: number } = { Mid = 0, Based = 0, Goated = 0 }
		local rng = Random.new(107)
		local packs = 4000
		for _ = 1, packs do
			local first = PackRoller.roll({}, 0, rng)[1] -- the first slot rolls from the full pool
			local rarity = rarityOf(pool, first)
			counts[rarity] += 1
		end
		for rarity, chance in expected do
			-- 4 standard deviations of a binomial share: fails by chance far less than once in 10,000 runs
			local tolerance = 4 * math.sqrt(chance * (1 - chance) / packs)
			expect(math.abs(counts[rarity] / packs - chance) <= tolerance).toBe(true)
		end
	end)

	it("counts packs toward the pity pack: before it, the count goes up by one", function()
		for pity = 0, LAST_BEFORE_PITY - 1 do
			local _, nextPity = PackRoller.roll(allOwned(), pity, Random.new(pity))
			expect(nextPity).toBe(pity + 1)
		end
	end)

	it("puts a Goated or better card the player doesn't own in every 10th pack, then starts counting again", function()
		local pool = {
			card("MidA", "Mid"),
			card("MidB", "Mid"),
			card("MidC", "Mid"),
			card("BasedA", "Based"),
			card("GoatedOwned", "Goated"),
			card("GoatedNew", "Goated"),
			card("FarmerNew", "AuraFarmer"),
		}
		local owned = { MidA = { level = 1, dupes = 0 }, GoatedOwned = { level = 1, dupes = 0 } }
		for seed = 1, 300 do
			local cards, nextPity = PackRoller.roll(owned, LAST_BEFORE_PITY, Random.new(seed), pool)
			expect(nextPity).toBe(0)
			expect(hasRepeat(cards)).toBe(false)
			local found = false
			for _, id in cards do
				if RANK[rarityOf(pool, id)] >= RANK.Goated and owned[id] == nil then
					found = true
				end
			end
			expect(`seed {seed} unowned Goated+={found}`).toBe(`seed {seed} unowned Goated+=true`)
		end
	end)

	it("falls back to a Goated or better duplicate when the player owns every such card", function()
		local pool = Cards.all()
		for seed = 1, 300 do
			local cards, nextPity = PackRoller.roll(allOwned(), LAST_BEFORE_PITY, Random.new(seed))
			expect(nextPity).toBe(0)
			expect(#cards).toBe(PER_PACK)
			local found = false
			for _, id in cards do
				if RANK[rarityOf(pool, id)] >= RANK.Goated then
					found = true
				end
			end
			expect(`seed {seed} Goated+={found}`).toBe(`seed {seed} Goated+=true`)
		end
	end)

	it("can give each pack card (#205, #206), and the first pity pack a Goated one the player doesn't own", function()
		local starters = {}
		for _, id in Config.Deck.StarterCards do
			starters[id] = { level = 1, dupes = 0 }
		end
		local rng = Random.new(205)
		local seen: { [string]: boolean } = {}
		for _ = 1, 2000 do
			for _, id in PackRoller.roll(starters, 0, rng) do
				seen[id] = true
			end
		end
		for _, id in { "SnackBreak", "MainCharacterEnergy", "UnderdogArc", "GravityIsOptional", "BouncyBullets" } do
			expect(`{id} {seen[id]}`).toBe(`{id} true`)
		end
		local first: { [string]: boolean } = {}
		for _ = 1, 50 do
			first[PackRoller.roll(starters, LAST_BEFORE_PITY, rng)[1]] = true
		end
		-- the two Goated pack cards so far; Perfect Dodge (#205) adds an Aura Farmer
		expect(first).toEqual({ UnderdogArc = true, GravityIsOptional = true })
	end)

	it("treats a count past the pity pack as the pity pack (Config.Packs.PityEvery lowered later)", function()
		local _, nextPity = PackRoller.roll(allOwned(), Config.Packs.PityEvery + 5, Random.new(1))
		expect(nextPity).toBe(0)
	end)

	it("still opens a pity pack with no Goated or better card in the pool, as a normal pack", function()
		local pool = { card("MidA", "Mid"), card("MidB", "Mid"), card("MidC", "Mid"), card("BasedA", "Based") }
		local cards, nextPity = PackRoller.roll({}, LAST_BEFORE_PITY, Random.new(3), pool)
		expect(#cards).toBe(PER_PACK)
		expect(hasRepeat(cards)).toBe(false)
		expect(nextPity).toBe(0)
	end)

	it("gives a smaller pack when the pool has fewer cards than a pack holds, and never a character card", function()
		local pool = { card("MidA", "Mid"), card("Plate", "Mid", "SirYapsalot"), card("BasedA", "Based") }
		local cards = PackRoller.roll({}, 0, Random.new(9), pool)
		table.sort(cards)
		expect(cards).toEqual({ "BasedA", "MidA" })
	end)
end)

return nil
