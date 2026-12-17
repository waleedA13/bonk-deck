--!strict
-- Deck rules (#104): at least 25 cards, at most 50 Aura, at most 3 copies, at most 1 Brainrot, owned cards only, no
-- character cards. Every refusal names its reason, and the card when one card is to blame.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local DeckRules = require(ReplicatedStorage.Shared.Decks.DeckRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- `n` copies of each id in `counts`, in the order given.
local function deck(counts: { { any } }): { string }
	local cards = {}
	for _, pair in counts do
		for _ = 1, pair[2] do
			table.insert(cards, pair[1])
		end
	end
	return cards
end

local function starterOwned(): { [string]: { level: number, dupes: number } }
	local owned = {}
	for _, id in Config.Deck.StarterCards do
		owned[id] = { level = 1, dupes = 0 }
	end
	return owned
end

-- The cheapest legal deck from the launch cards: every Mid three times (21 cards, 21 Aura) and 4 Based (8 Aura).
local CHEAPEST = deck({
	{ "Zoomies", 3 },
	{ "ExtraCrispy", 3 },
	{ "MoonShoes", 3 },
	{ "ThiccSkin", 3 },
	{ "SpamClicker", 3 },
	{ "BiggerMag", 3 },
	{ "BananaDrop", 3 },
	{ "FastHands", 2 },
	{ "VampireFangs", 2 },
})

-- 25 cards, exactly 50 Aura: 6 Goated (18), 13 Based (26), 6 Mid (6).
local AT_CAP = deck({
	{ "BubbleWrapArmor", 3 },
	{ "MewingStreak", 3 },
	{ "TripleJump", 3 },
	{ "FastHands", 3 },
	{ "VampireFangs", 3 },
	{ "RocketNoodles", 3 },
	{ "SauceTrail", 1 },
	{ "Zoomies", 3 },
	{ "ExtraCrispy", 3 },
})

-- 25 cards, 51 Aura: one Mid swapped for a Based.
local OVER_CAP = deck({
	{ "BubbleWrapArmor", 3 },
	{ "MewingStreak", 3 },
	{ "TripleJump", 3 },
	{ "FastHands", 3 },
	{ "VampireFangs", 3 },
	{ "RocketNoodles", 3 },
	{ "SauceTrail", 2 },
	{ "Zoomies", 3 },
	{ "ExtraCrispy", 2 },
})

-- A made-up catalog for rules the launch cards can't show (Brainrot, character cards).
local FAKE: { [string]: DeckRules.CardInfo } = {
	Mid1 = { rarity = "Mid" },
	Mid2 = { rarity = "Mid" },
	Mid3 = { rarity = "Mid" },
	Mid4 = { rarity = "Mid" },
	Mid5 = { rarity = "Mid" },
	Mid6 = { rarity = "Mid" },
	Mid7 = { rarity = "Mid" },
	Mid8 = { rarity = "Mid" },
	Rot1 = { rarity = "Brainrot" },
	Rot2 = { rarity = "Brainrot" },
	Hero = { rarity = "Based", character = "SirYapsalot" },
}
local function fakeLookup(id: string): DeckRules.CardInfo?
	return FAKE[id]
end
local function fakeOwned(): { [string]: { level: number, dupes: number } }
	local owned = {}
	for id in FAKE do
		owned[id] = { level = 1, dupes = 0 }
	end
	return owned
end
-- 24 Mid cards from the fake catalog, 24 Aura; callers add the last card(s).
local function fakeMids(): { string }
	return deck({
		{ "Mid1", 3 },
		{ "Mid2", 3 },
		{ "Mid3", 3 },
		{ "Mid4", 3 },
		{ "Mid5", 3 },
		{ "Mid6", 3 },
		{ "Mid7", 3 },
		{ "Mid8", 3 },
	})
end

describe("DeckRules.cost", function()
	it("prices each rarity from Config.Deck.AuraCost", function()
		expect(DeckRules.cost("Mid")).toBe(1)
		expect(DeckRules.cost("Based")).toBe(2)
		expect(DeckRules.cost("Goated")).toBe(3)
		expect(DeckRules.cost("AuraFarmer")).toBe(5)
		expect(DeckRules.cost("Brainrot")).toBe(7)
		expect(DeckRules.cost("Legendary")).toBe(nil)
	end)
end)

describe("DeckRules.aura", function()
	it("adds up a deck's Aura from the catalog", function()
		expect(DeckRules.aura(CHEAPEST)).toBe(29)
		expect(DeckRules.aura(AT_CAP)).toBe(50)
		expect(DeckRules.aura(OVER_CAP)).toBe(51)
	end)
end)

describe("DeckRules.check", function()
	it("accepts the cheapest 25-card deck of launch cards (29 Aura)", function()
		expect(#CHEAPEST).toBe(25)
		local ok, reason, cardId = DeckRules.check(CHEAPEST, starterOwned())
		expect(ok).toBe(true)
		expect(reason).toBe(nil)
		expect(cardId).toBe(nil)
	end)

	it("accepts a deck at exactly 50 Aura", function()
		expect(#AT_CAP).toBe(25)
		expect((DeckRules.check(AT_CAP, starterOwned()))).toBe(true)
	end)

	it("accepts more than 25 cards while the Aura fits", function()
		local cards = table.clone(CHEAPEST)
		table.insert(cards, "FastHands")
		expect((DeckRules.check(cards, starterOwned()))).toBe(true)
	end)

	it("refuses 24 cards with TooFewCards", function()
		local cards = table.clone(CHEAPEST)
		table.remove(cards)
		local ok, reason, cardId = DeckRules.check(cards, starterOwned())
		expect(ok).toBe(false)
		expect(reason).toBe("TooFewCards")
		expect(cardId).toBe(nil)
	end)

	it("refuses 51 Aura with OverAuraCap", function()
		expect(#OVER_CAP).toBe(25)
		local ok, reason, cardId = DeckRules.check(OVER_CAP, starterOwned())
		expect(ok).toBe(false)
		expect(reason).toBe("OverAuraCap")
		expect(cardId).toBe(nil)
	end)

	it("refuses a 4th copy with TooManyCopies and names the card", function()
		local cards = table.clone(CHEAPEST)
		table.insert(cards, "Zoomies")
		local ok, reason, cardId = DeckRules.check(cards, starterOwned())
		expect(ok).toBe(false)
		expect(reason).toBe("TooManyCopies")
		expect(cardId).toBe("Zoomies")
	end)

	it("refuses a card the player doesn't own with NotOwned", function()
		local owned = starterOwned()
		local ownedAny: any = owned
		ownedAny.Zoomies = nil
		local ok, reason, cardId = DeckRules.check(CHEAPEST, owned)
		expect(ok).toBe(false)
		expect(reason).toBe("NotOwned")
		expect(cardId).toBe("Zoomies")
	end)

	it("refuses an id the catalog doesn't know with UnknownCard, even if the save lists it as owned", function()
		local owned = starterOwned()
		owned.NotACard = { level = 1, dupes = 0 }
		local cards = table.clone(CHEAPEST)
		cards[5] = "NotACard"
		local ok, reason, cardId = DeckRules.check(cards, owned)
		expect(ok).toBe(false)
		expect(reason).toBe("UnknownCard")
		expect(cardId).toBe("NotACard")
	end)

	it("refuses a second Brainrot with TooManyBrainrot", function()
		local one = fakeMids()
		table.insert(one, "Rot1")
		expect((DeckRules.check(one, fakeOwned(), fakeLookup))).toBe(true)

		local two = fakeMids()
		table.insert(two, "Rot1")
		table.insert(two, "Rot2")
		local ok, reason, cardId = DeckRules.check(two, fakeOwned(), fakeLookup)
		expect(ok).toBe(false)
		expect(reason).toBe("TooManyBrainrot")
		expect(cardId).toBe("Rot2")
	end)

	it("refuses a character card with CharacterCard", function()
		local cards = fakeMids()
		table.insert(cards, "Hero")
		local ok, reason, cardId = DeckRules.check(cards, fakeOwned(), fakeLookup)
		expect(ok).toBe(false)
		expect(reason).toBe("CharacterCard")
		expect(cardId).toBe("Hero")
	end)

	it("names a card problem before a count problem", function()
		local owned = starterOwned()
		local ownedAny: any = owned
		ownedAny.BananaDrop = nil
		local ok, reason = DeckRules.check({ "Zoomies", "BananaDrop" }, owned)
		expect(ok).toBe(false)
		expect(reason).toBe("NotOwned")
	end)

	it("refuses an entry that isn't a string with UnknownCard", function()
		local cards: { any } = table.clone(CHEAPEST)
		cards[1] = 5
		local ok, reason = DeckRules.check(cards :: any, starterOwned())
		expect(ok).toBe(false)
		expect(reason).toBe("UnknownCard")
	end)

	it("never changes the deck or the owned cards it was given", function()
		local cards = table.clone(OVER_CAP)
		local owned = starterOwned()
		DeckRules.check(cards, owned)
		expect(cards).toEqual(OVER_CAP)
		expect(owned).toEqual(starterOwned())
	end)
end)

return nil
