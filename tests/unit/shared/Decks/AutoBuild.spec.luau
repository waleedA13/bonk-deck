--!strict
-- Auto Build (#104): a legal deck from a player's owned cards for a playstyle, the same deck for the same seed.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local AutoBuild = require(ReplicatedStorage.Shared.Decks.AutoBuild)
local Config = require(ReplicatedStorage.Shared.Config)
local DeckRules = require(ReplicatedStorage.Shared.Decks.DeckRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

type Owned = { [string]: { level: number, dupes: number } }

local function ownedOf(ids: { string }): Owned
	local owned = {}
	for _, id in ids do
		owned[id] = { level = 1, dupes = 0 }
	end
	return owned
end

local function copiesOf(cards: { string }): { [string]: number }
	local copies = {}
	for _, id in cards do
		copies[id] = (copies[id] or 0) + 1
	end
	return copies
end

local function makeLookup(catalog: { [string]: DeckRules.CardInfo }): DeckRules.Lookup
	return function(id: string): DeckRules.CardInfo?
		return catalog[id]
	end
end

describe("AutoBuild.build", function()
	it("builds a legal deck of exactly the minimum size from the starter cards, for every seed", function()
		local owned = ownedOf(Config.Deck.StarterCards)
		for seed = 1, 200 do
			local cards = AutoBuild.build(owned, "balanced", Random.new(seed))
			assert(cards, `seed {seed}: no deck`)
			local ok, reason, cardId = DeckRules.check(cards, owned)
			expect(`seed {seed}: {ok} {reason} {cardId}`).toBe(`seed {seed}: true nil nil`)
			expect(#cards).toBe(Config.Deck.MinCards)
		end
	end)

	it("gives the same deck for the same seed", function()
		local owned = ownedOf(Config.Deck.StarterCards)
		for seed = 1, 20 do
			expect(AutoBuild.build(owned, "balanced", Random.new(seed))).toEqual(
				AutoBuild.build(owned, "balanced", Random.new(seed))
			)
		end
	end)

	it("gives different decks for different seeds", function()
		local owned = ownedOf(Config.Deck.StarterCards)
		local first = AutoBuild.build(owned, "balanced", Random.new(1))
		local differs = false
		for seed = 2, 10 do
			if not differs then
				local other = AutoBuild.build(owned, "balanced", Random.new(seed))
				differs = table.concat(other :: { string }, ",") ~= table.concat(first :: { string }, ",")
			end
		end
		expect(differs).toBe(true)
	end)

	it("returns the deck sorted by id", function()
		local cards = AutoBuild.build(ownedOf(Config.Deck.StarterCards), "balanced", Random.new(7)) :: { string }
		local sorted = table.clone(cards)
		table.sort(sorted)
		expect(cards).toEqual(sorted)
	end)

	it("balanced spreads copies: every starter card once or twice", function()
		for seed = 1, 50 do
			local cards = AutoBuild.build(ownedOf(Config.Deck.StarterCards), "balanced", Random.new(seed)) :: { string }
			local copies = copiesOf(cards)
			for _, id in Config.Deck.StarterCards do
				local n = copies[id] or 0
				expect(`seed {seed} {id} x{n} ok={n == 1 or n == 2}`).toBe(`seed {seed} {id} x{n} ok=true`)
			end
		end
	end)

	it("skips character cards, unknown ids and a second Brainrot", function()
		local catalog: { [string]: DeckRules.CardInfo } = {
			Hero = { rarity = "Based", character = "SirYapsalot" },
			Rot1 = { rarity = "Brainrot" },
			Rot2 = { rarity = "Brainrot" },
		}
		local ids = { "Hero", "Rot1", "Rot2", "Gone" }
		for i = 1, 9 do
			catalog[`Mid{i}`] = { rarity = "Mid" }
			table.insert(ids, `Mid{i}`)
		end
		local owned = ownedOf(ids)
		local lookup = makeLookup(catalog)
		for seed = 1, 50 do
			local cards = AutoBuild.build(owned, "balanced", Random.new(seed), lookup) :: { string }
			local copies = copiesOf(cards)
			expect(copies.Hero).toBe(nil)
			expect(copies.Gone).toBe(nil)
			expect((copies.Rot1 or 0) + (copies.Rot2 or 0) <= 1).toBe(true)
			expect((DeckRules.check(cards, owned, lookup))).toBe(true)
		end
	end)

	it("fits the Aura cap when expensive cards would crowd out cheap ones", function()
		local catalog: { [string]: DeckRules.CardInfo } = {}
		local ids = {}
		for i = 1, 7 do
			catalog[`Mid{i}`] = { rarity = "Mid" }
			table.insert(ids, `Mid{i}`)
		end
		for i = 1, 5 do
			catalog[`Goat{i}`] = { rarity = "Goated" }
			table.insert(ids, `Goat{i}`)
		end
		local owned = ownedOf(ids)
		local lookup = makeLookup(catalog)
		for seed = 1, 100 do
			local cards = AutoBuild.build(owned, "balanced", Random.new(seed), lookup)
			assert(cards, `seed {seed}: no deck`)
			expect(`seed {seed}: {DeckRules.check(cards, owned, lookup)}`).toBe(`seed {seed}: true`)
		end
	end)

	it("returns nil when the owned cards can't make a legal deck", function()
		local few = ownedOf({ "Zoomies", "ExtraCrispy" })
		expect(AutoBuild.build(few, "balanced", Random.new(1))).toBe(nil)

		local catalog: { [string]: DeckRules.CardInfo } = {}
		local ids = {}
		for i = 1, 9 do
			catalog[`Goat{i}`] = { rarity = "Goated" } -- 25 Goated cost 75
			table.insert(ids, `Goat{i}`)
		end
		expect(AutoBuild.build(ownedOf(ids), "balanced", Random.new(1), makeLookup(catalog))).toBe(nil)
	end)

	it("never changes the owned cards it was given", function()
		local owned = ownedOf(Config.Deck.StarterCards)
		AutoBuild.build(owned, "balanced", Random.new(3))
		expect(owned).toEqual(ownedOf(Config.Deck.StarterCards))
	end)

	it("knows the balanced style and refuses one it doesn't know", function()
		expect(table.find(AutoBuild.Styles, "balanced")).never.toBe(nil)
		expect(function()
			AutoBuild.build(ownedOf(Config.Deck.StarterCards), "nope" :: any, Random.new(1))
		end).toThrow("unknown style")
	end)
end)

return nil
