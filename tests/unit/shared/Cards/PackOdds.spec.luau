--!strict
-- Pack odds (#107): the chance of each rarity tier for one pack slot, from Config.Packs.RarityOdds and the cards that
-- can drop. The server rolls with these tiers and the pack screen shows the same numbers.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local PackOdds = require(ReplicatedStorage.Shared.Cards.PackOdds)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function card(id: string, rarity: string, character: string?): any
	return { id = id, rarity = rarity, character = character }
end

-- One card of every rarity, two Mid.
local FULL = {
	card("MidA", "Mid"),
	card("MidB", "Mid"),
	card("BasedA", "Based"),
	card("GoatedA", "Goated"),
	card("FarmerA", "AuraFarmer"),
	card("RotA", "Brainrot"),
}

local function chances(tiers: { PackOdds.Tier }): { [string]: number }
	local byRarity = {}
	for _, tier in tiers do
		byRarity[tier.rarity] = tier.chance
	end
	return byRarity
end

local function total(tiers: { PackOdds.Tier }): number
	local sum = 0
	for _, tier in tiers do
		sum += tier.chance
	end
	return sum
end

describe("PackOdds.tiers", function()
	it("uses Config.Packs.RarityOdds when every rarity has a card, a tier's cards splitting its share", function()
		local tiers = PackOdds.tiers(FULL)
		local byRarity = chances(tiers)
		for rarity, odds in Config.Packs.RarityOdds :: any do
			expect(byRarity[rarity]).toBeCloseTo(odds / 100, 9)
		end
		expect(#tiers).toBe(5)
		expect(tiers[1].rarity).toBe("Mid")
		expect(#tiers[1].cards).toBe(2)
		expect(tiers[5].rarity).toBe("Brainrot")
	end)

	it("shares a rarity's odds out over the tiers that have cards (today's catalog: Mid, Based, Goated)", function()
		local tiers = PackOdds.tiers(Cards.all())
		local odds = Config.Packs.RarityOdds
		local live = odds.Mid + odds.Based + odds.Goated
		local byRarity = chances(tiers)
		expect(#tiers).toBe(3)
		expect(byRarity.Mid).toBeCloseTo(odds.Mid / live, 9)
		expect(byRarity.Based).toBeCloseTo(odds.Based / live, 9)
		expect(byRarity.Goated).toBeCloseTo(odds.Goated / live, 9)
		expect(total(tiers)).toBeCloseTo(1, 9)
		local droppable = 0
		for _, c in Cards.all() do
			droppable += if c.character == nil then 1 else 0
		end
		expect(#tiers[1].cards + #tiers[2].cards + #tiers[3].cards).toBe(droppable)
	end)

	it("leaves out cards the filter refuses, and a tier with none left", function()
		local tiers = PackOdds.tiers(FULL, function(c)
			return c.rarity ~= "Mid" and c.id ~= "RotA"
		end)
		local byRarity = chances(tiers)
		expect(byRarity.Mid).toBe(nil)
		expect(byRarity.Brainrot).toBe(nil)
		expect(byRarity.Goated).toBeCloseTo(11 / 39.5, 9)
		expect(total(tiers)).toBeCloseTo(1, 9)
	end)

	it("never puts a character card in a pack: each is dealt free every round", function()
		local tiers = PackOdds.tiers({ card("MidA", "Mid"), card("Plate", "Mid", "SirYapsalot") })
		expect(#tiers).toBe(1)
		expect(#tiers[1].cards).toBe(1)
		expect(tiers[1].cards[1].id).toBe("MidA")
	end)

	it("returns no tiers when no card can drop", function()
		expect(PackOdds.tiers({})).toEqual({})
		expect(PackOdds.tiers(FULL, function()
			return false
		end)).toEqual({})
	end)
end)

return nil
