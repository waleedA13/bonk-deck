--!strict
-- Hand rules (#105): what a player holds in a match. Pure, seeded with the Random passed in.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local HandRules = require(ServerScriptService.Server.Hands.HandRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local FIRST = Config.Hands.FirstDeal
local LATER = Config.Hands.LaterDeal
local MAX = Config.Hands.MaxCards

-- `size` different cards: C01, C02, ...
local function deckOf(size: number): { string }
	local deck = {}
	for i = 1, size do
		table.insert(deck, string.format("C%02d", i))
	end
	return deck
end

local function sorted(ids: { string }): { string }
	local copy = table.clone(ids)
	table.sort(copy)
	return copy
end

local function count(ids: { string }, id: string): number
	local n = 0
	for _, other in ids do
		n += if other == id then 1 else 0
	end
	return n
end

describe("HandRules.dealSize", function()
	it("deals 6 in round 1 and 3 in every later round", function()
		expect(HandRules.dealSize(1)).toBe(6)
		for round = 2, Config.Hands.MaxRounds do
			expect(HandRules.dealSize(round)).toBe(3)
		end
	end)
end)

describe("HandRules.new", function()
	it("shuffles the whole deck, copies included, and holds nothing yet", function()
		local deck = { "A", "A", "A", "B", "C" }
		local hand = HandRules.new(deck, Random.new(1))
		expect(sorted(hand.pile)).toEqual(deck)
		expect(hand.cards).toEqual({})
		expect(hand.character).toBeNil()
	end)

	it("gives the same order for the same seed and another for another seed", function()
		local function order(seed: number): string
			return table.concat(HandRules.new(deckOf(25), Random.new(seed)).pile, ",")
		end
		expect(order(5)).toBe(order(5))
		expect(order(5) ~= order(6)).toBe(true)
		expect(order(5) ~= table.concat(deckOf(25), ",")).toBe(true)
	end)

	it("puts every card in the first deal equally often", function()
		local dealt: { [string]: number } = {}
		local rng = Random.new(105)
		local trials = 5000
		for _ = 1, trials do
			local hand = HandRules.new(deckOf(25), rng)
			HandRules.startRound(hand, FIRST, nil, rng)
			for _, id in hand.cards do
				dealt[id] = (dealt[id] or 0) + 1
			end
		end
		local chance = FIRST / 25
		for _, id in deckOf(25) do
			-- 5 standard deviations of a binomial share
			local tolerance = 5 * math.sqrt(chance * (1 - chance) / trials)
			expect(`{id} {math.abs((dealt[id] or 0) / trials - chance) <= tolerance}`).toBe(`{id} true`)
		end
	end)

	it("never changes the deck it was given", function()
		local deck = deckOf(8)
		local rng = Random.new(2)
		local hand = HandRules.new(deck, rng)
		HandRules.startRound(hand, FIRST, nil, rng)
		HandRules.startRound(hand, LATER, nil, rng)
		expect(deck).toEqual(deckOf(8))
	end)
end)

describe("HandRules.startRound", function()
	it("draws from the top of the shuffled deck, in order", function()
		local rng = Random.new(3)
		local hand = HandRules.new(deckOf(25), rng)
		local pile = table.clone(hand.pile)
		HandRules.startRound(hand, FIRST, nil, rng)
		for i = 1, FIRST do
			expect(hand.cards[i]).toBe(pile[#pile - i + 1]) -- the top is the pile's end
		end
		expect(#hand.pile).toBe(25 - FIRST)
	end)

	it("keeps unplayed cards, first in the hand, and adds the new ones after them", function()
		local rng = Random.new(4)
		local hand = HandRules.new(deckOf(25), rng)
		HandRules.startRound(hand, FIRST, nil, rng)
		local before = table.clone(hand.cards)
		HandRules.startRound(hand, LATER, nil, rng)
		expect(#hand.cards).toBe(FIRST + LATER)
		for i, id in before do
			expect(hand.cards[i]).toBe(id)
		end
	end)

	it("holds 10 deck cards at most: cards dealt past that are drawn and lost", function()
		local rng = Random.new(5)
		local hand = HandRules.new(deckOf(25), rng)
		HandRules.startRound(hand, FIRST, nil, rng)
		HandRules.startRound(hand, LATER, nil, rng) -- 9 held
		local before = table.clone(hand.cards)
		local top = hand.pile[#hand.pile]
		HandRules.startRound(hand, LATER, nil, rng) -- room for 1 of 3
		expect(#hand.cards).toBe(MAX)
		expect(hand.cards[MAX]).toBe(top)
		expect(table.move(hand.cards, 1, 9, 1, {})).toEqual(before)
		expect(#hand.pile).toBe(25 - FIRST - 2 * LATER)
	end)

	it("returns every card it drew, also the ones a full hand had no room for", function()
		local rng = Random.new(5)
		local hand = HandRules.new(deckOf(25), rng)
		for _, dealt in { FIRST, LATER, LATER } do -- 12 cards: 2 are lost
			local top = table.move(hand.pile, #hand.pile - dealt + 1, #hand.pile, 1, {})
			local drawn = HandRules.startRound(hand, dealt, nil, rng)
			expect(#drawn).toBe(dealt)
			for i, id in drawn do
				expect(id).toBe(top[dealt - i + 1])
			end
		end
		expect(#hand.cards).toBe(MAX)
	end)

	it("puts the character card in the hand on top of a full 10, never in the deck", function()
		local rng = Random.new(6)
		local hand = HandRules.new(deckOf(25), rng)
		for _ = 1, 4 do
			HandRules.startRound(hand, FIRST, "Hero", rng)
		end
		expect(#hand.cards).toBe(MAX)
		expect(hand.character).toBe("Hero")
		expect(count(hand.cards, "Hero") + count(hand.pile, "Hero") + count(hand.deck, "Hero")).toBe(0)
	end)

	it("gives the character card once every round, played or not: never a second copy", function()
		local rng = Random.new(7)
		local hand = HandRules.new(deckOf(25), rng)
		HandRules.startRound(hand, FIRST, "Hero", rng)
		HandRules.startRound(hand, LATER, "Hero", rng) -- not played
		expect(HandRules.play(hand, "Hero")).toBe(true)
		expect(HandRules.play(hand, "Hero")).toBe(false) -- there was only one
		HandRules.startRound(hand, LATER, "Hero", rng)
		expect(HandRules.play(hand, "Hero")).toBe(true) -- a new round brings it back
	end)

	it("works with no character card", function()
		local rng = Random.new(8)
		local hand = HandRules.new(deckOf(25), rng)
		HandRules.startRound(hand, FIRST, nil, rng)
		expect(hand.character).toBeNil()
		expect(#hand.cards).toBe(FIRST)
	end)
end)

describe("HandRules reshuffle", function()
	it("shuffles the deck again when it runs out mid-deal and deals on, played cards included", function()
		local rng = Random.new(9)
		local hand = HandRules.new(deckOf(4), rng)
		HandRules.startRound(hand, 3, nil, rng)
		for _, id in table.clone(hand.cards) do
			HandRules.play(hand, id)
		end
		HandRules.startRound(hand, 3, nil, rng) -- 1 left in the pile, then a new shuffle
		expect(#hand.cards).toBe(3)
	end)

	it("never deals more copies of a card than the deck has", function()
		local deck = { "A", "A", "A", "B", "B", "C", "D" }
		for seed = 1, 100 do
			local rng = Random.new(seed)
			local hand = HandRules.new(deck, rng)
			for _ = 1, 5 do
				HandRules.startRound(hand, LATER, nil, rng)
				HandRules.play(hand, hand.cards[1])
				for _, id in { "A", "B", "C", "D" } do
					local ok = count(hand.cards, id) <= count(deck, id)
					expect(`seed {seed} {id} {ok}`).toBe(`seed {seed} {id} true`)
				end
			end
		end
	end)

	it("stops when every card of the deck is already in the hand, and with an empty deck", function()
		local rng = Random.new(10)
		local hand = HandRules.new(deckOf(4), rng)
		HandRules.startRound(hand, FIRST, nil, rng)
		expect(sorted(hand.cards)).toEqual(deckOf(4))
		local empty = HandRules.new({}, rng)
		HandRules.startRound(empty, FIRST, "Hero", rng)
		expect(empty.cards).toEqual({})
		expect(empty.character).toBe("Hero")
	end)

	it("is never needed in a match: the smallest legal deck covers every deal", function()
		local dealt = FIRST + LATER * (Config.Hands.MaxRounds - 1)
		expect(dealt <= Config.Deck.MinCards).toBe(true)
	end)
end)

describe("HandRules.play", function()
	it("takes one copy of the card out of the hand for good", function()
		local rng = Random.new(11)
		local hand = HandRules.new({ "A", "A", "B" }, rng)
		HandRules.startRound(hand, 3, nil, rng)
		expect(HandRules.play(hand, "A")).toBe(true)
		expect(sorted(hand.cards)).toEqual({ "A", "B" })
		expect(HandRules.play(hand, "A")).toBe(true)
		expect(HandRules.play(hand, "A")).toBe(false)
		expect(hand.cards).toEqual({ "B" })
		expect(hand.pile).toEqual({}) -- a played card doesn't go back
	end)

	it("refuses a card that isn't in the hand and changes nothing", function()
		local rng = Random.new(12)
		local hand = HandRules.new(deckOf(25), rng)
		HandRules.startRound(hand, FIRST, "Hero", rng)
		local before = table.clone(hand.cards)
		expect(HandRules.play(hand, hand.pile[1])).toBe(false) -- in the deck, not dealt
		expect(HandRules.play(hand, "NotACard")).toBe(false)
		expect(hand.cards).toEqual(before)
		expect(hand.character).toBe("Hero")
	end)

	-- A missing id from a client must never count as playing the character card.
	it("refuses a missing card id while a character card is held", function()
		local rng = Random.new(13)
		local hand = HandRules.new(deckOf(25), rng)
		HandRules.startRound(hand, FIRST, "Hero", rng)
		expect(HandRules.play(hand, nil :: any)).toBe(false)
		expect(hand.character).toBe("Hero")
		expect(#hand.cards).toBe(FIRST)
	end)

	it("refuses a missing card id when the player has no character card", function()
		local rng = Random.new(14)
		local hand = HandRules.new(deckOf(25), rng)
		HandRules.startRound(hand, FIRST, nil, rng)
		expect(HandRules.play(hand, nil :: any)).toBe(false)
		expect(#hand.cards).toBe(FIRST)
	end)

	it("refuses a missing card id after the character card was played", function()
		local rng = Random.new(15)
		local hand = HandRules.new(deckOf(25), rng)
		HandRules.startRound(hand, FIRST, "Hero", rng)
		expect(HandRules.play(hand, "Hero")).toBe(true)
		expect(HandRules.play(hand, nil :: any)).toBe(false)
		expect(#hand.cards).toBe(FIRST)
	end)
end)

return nil
