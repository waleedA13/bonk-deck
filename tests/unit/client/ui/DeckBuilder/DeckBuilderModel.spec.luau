--!strict
-- The deck builder's rules (#110): the cards a player can pick from, adding and taking out copies, the counters
-- (cards, Aura, Brainrot), Auto Build and the words shown for each of the server's refusals.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local DeckRules = require(ReplicatedStorage.Shared.Decks.DeckRules)
local DeckBuilderModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.DeckBuilder.DeckBuilderModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function starterOwned(): { [string]: { level: number, dupes: number } }
	local owned = {}
	for _, id in Config.Deck.StarterCards do
		owned[id] = { level = 1, dupes = 0 }
	end
	return owned
end

local function builder(cards: { string }?): DeckBuilderModel.Builder
	return DeckBuilderModel.new({ ownedCards = starterOwned(), decks = if cards then { { cards = cards } } else {} })
end

local function addMany(b: DeckBuilderModel.Builder, id: string, n: number)
	for _ = 1, n do
		DeckBuilderModel.add(b, id)
	end
end

-- A catalog with a Brainrot and a character card, for the rules the launch cards can't show.
local FAKE: { [string]: DeckRules.CardInfo } = {
	Cheap = { rarity = "Mid" },
	Rot = { rarity = "Brainrot" },
	Rot2 = { rarity = "Brainrot" },
	Hero = { rarity = "Mid", character = "SirYapsalot" },
}
local function fakeLookup(id: string): DeckRules.CardInfo?
	return FAKE[id]
end
local function fakeOwned(): { [string]: { level: number, dupes: number } }
	return {
		Cheap = { level = 1, dupes = 0 },
		Rot = { level = 1, dupes = 0 },
		Rot2 = { level = 1, dupes = 0 },
		Hero = { level = 1, dupes = 0 },
	}
end

describe("DeckBuilderModel.new", function()
	it("starts from the saved deck in slot 1", function()
		local b = builder({ "Zoomies", "Zoomies", "FastHands" })
		expect(DeckBuilderModel.copies(b, "Zoomies")).toBe(2)
		expect(DeckBuilderModel.copies(b, "FastHands")).toBe(1)
		expect(DeckBuilderModel.totals(b)).toEqual({ cards = 3, aura = 4, brainrot = 0 })
		expect(DeckBuilderModel.isSaved(b)).toBe(true)
	end)

	it("starts empty with no saved deck", function()
		local b = builder(nil)
		expect(DeckBuilderModel.totals(b)).toEqual({ cards = 0, aura = 0, brainrot = 0 })
		expect(DeckBuilderModel.isSaved(b)).toBe(false)
	end)

	it("never changes the payload it was given", function()
		local saved = { "Zoomies" }
		local state = { ownedCards = starterOwned(), decks = { { cards = saved } } }
		local b = DeckBuilderModel.new(state)
		DeckBuilderModel.add(b, "Zoomies")
		expect(#saved).toBe(1)
	end)
end)

describe("DeckBuilderModel.pool", function()
	it("lists every owned card once, cheapest first, then by id", function()
		local pool = DeckBuilderModel.pool(builder(nil))
		expect(#pool).toBe(#Config.Deck.StarterCards)
		for i = 2, #pool do
			local a = assert(DeckRules.cost(assert(DeckRules.lookup(pool[i - 1])).rarity))
			local c = assert(DeckRules.cost(assert(DeckRules.lookup(pool[i])).rarity))
			expect(a < c or (a == c and pool[i - 1] < pool[i])).toBe(true)
		end
	end)

	it("leaves out character cards and cards the catalog doesn't know", function()
		local owned = fakeOwned()
		owned.Gone = { level = 1, dupes = 0 }
		local b = DeckBuilderModel.new({ ownedCards = owned, decks = {} }, fakeLookup)
		expect(DeckBuilderModel.pool(b)).toEqual({ "Cheap", "Rot", "Rot2" })
	end)

	it("keeps a saved card the player no longer owns, so it can be taken out", function()
		local b = DeckBuilderModel.new({ ownedCards = {}, decks = { { cards = { "Cheap" } } } }, fakeLookup)
		expect(DeckBuilderModel.pool(b)).toEqual({ "Cheap" })
	end)
end)

describe("DeckBuilderModel.add and remove", function()
	it("adds up to 3 copies of a card", function()
		local b = builder(nil)
		addMany(b, "Zoomies", Config.Deck.MaxCopies)
		expect(DeckBuilderModel.canAdd(b, "Zoomies")).toBe(false)
		expect(DeckBuilderModel.add(b, "Zoomies")).toBe(false)
		expect(DeckBuilderModel.copies(b, "Zoomies")).toBe(Config.Deck.MaxCopies)
	end)

	it("never adds a card the player doesn't own or the catalog doesn't know", function()
		local b = builder(nil)
		expect(DeckBuilderModel.add(b, "NotACard")).toBe(false)
		local fake = DeckBuilderModel.new({ ownedCards = {}, decks = {} }, fakeLookup)
		expect(DeckBuilderModel.add(fake, "Cheap")).toBe(false)
		expect(DeckBuilderModel.add(DeckBuilderModel.new({ ownedCards = fakeOwned(), decks = {} }, fakeLookup), "Hero")).toBe(
			false
		)
	end)

	it("allows only 1 Brainrot card in the deck", function()
		local b = DeckBuilderModel.new({ ownedCards = fakeOwned(), decks = {} }, fakeLookup)
		expect(DeckBuilderModel.add(b, "Rot")).toBe(true)
		expect(DeckBuilderModel.canAdd(b, "Rot2")).toBe(false)
		expect(DeckBuilderModel.totals(b).brainrot).toBe(1)
		expect(DeckBuilderModel.totals(b).aura).toBe(Config.Deck.AuraCost.Brainrot)
	end)

	it("lets the deck go over the Aura cap, so the counter can show it", function()
		local b = builder(nil)
		for _, id in { "BubbleWrapArmor", "MewingStreak", "FastHands", "TripleJump", "VampireFangs", "RocketNoodles" } do
			addMany(b, id, 3)
		end
		for _, id in { "SauceTrail", "ButterFingers" } do
			addMany(b, id, 3)
		end
		expect(DeckBuilderModel.totals(b).aura > Config.Deck.MaxAura).toBe(true)
	end)

	it("stops at the payload cap", function()
		local owned = {}
		for i = 1, 20 do
			owned[`C{i}`] = { level = 1, dupes = 0 }
		end
		local b = DeckBuilderModel.new({ ownedCards = owned, decks = {} }, function()
			return { rarity = "Mid" }
		end)
		for i = 1, 20 do
			addMany(b, `C{i}`, 3)
		end
		expect(DeckBuilderModel.totals(b).cards).toBe(Config.Deck.MaxCards)
	end)

	it("takes out one copy, and nothing when there is none", function()
		local b = builder({ "Zoomies", "Zoomies" })
		expect(DeckBuilderModel.remove(b, "Zoomies")).toBe(true)
		expect(DeckBuilderModel.copies(b, "Zoomies")).toBe(1)
		expect(DeckBuilderModel.isSaved(b)).toBe(false)
		expect(DeckBuilderModel.remove(b, "FastHands")).toBe(false)
	end)
end)

describe("DeckBuilderModel.cards", function()
	it("is the deck to send: one id per copy, sorted", function()
		local b = builder(nil)
		DeckBuilderModel.add(b, "Zoomies")
		DeckBuilderModel.add(b, "BiggerMag")
		DeckBuilderModel.add(b, "Zoomies")
		expect(DeckBuilderModel.cards(b)).toEqual({ "BiggerMag", "Zoomies", "Zoomies" })
	end)
end)

describe("DeckBuilderModel.check", function()
	it("gives the server's own answer for the deck", function()
		local b = builder(nil)
		local ok, reason = DeckBuilderModel.check(b)
		expect(ok).toBe(false)
		expect(reason).toBe("TooFewCards")
	end)
end)

describe("DeckBuilderModel.merge", function()
	it(
		"keeps the deck on the page when a new DeckState arrives, and takes the server's deck when there is none",
		function()
			local edits = builder(nil)
			DeckBuilderModel.autoBuild(edits, Random.new(1))
			local merged = DeckBuilderModel.merge(edits, builder(nil))
			expect(DeckBuilderModel.totals(merged).cards).toBe(Config.Deck.MinCards)
			expect(DeckBuilderModel.totals(DeckBuilderModel.merge(nil, builder({ "Zoomies" }))).cards).toBe(1)
			expect(DeckBuilderModel.totals(DeckBuilderModel.merge(builder(nil), builder({ "Zoomies" }))).cards).toBe(1)
		end
	)

	it("keeps a card taken out again while its save was on the way", function()
		local page = builder({ "Zoomies" }) -- { Zoomies, ThiccSkin } was sent, then ThiccSkin came out: as saved before
		local merged = DeckBuilderModel.merge(page, builder({ "ThiccSkin", "Zoomies" }))
		expect(DeckBuilderModel.cards(merged)).toEqual({ "Zoomies" })
		expect(DeckBuilderModel.isSaved(merged)).toBe(false) -- so SAVE is there for it
	end)

	it("keeps a deck the player emptied", function()
		local edits = builder(nil)
		DeckBuilderModel.autoBuild(edits, Random.new(1))
		local server = DeckBuilderModel.cards(edits)
		local emptied = builder(server)
		table.clear(emptied.counts)
		expect(DeckBuilderModel.totals(DeckBuilderModel.merge(emptied, builder(server))).cards).toBe(0)
	end)
end)

describe("DeckBuilderModel.new with a card that left the game", function()
	it("leaves the card out, so the deck can be fixed and saved again", function()
		local b = DeckBuilderModel.new(
			{ ownedCards = fakeOwned(), decks = { { cards = { "Cheap", "Gone", "Hero" } } } },
			fakeLookup
		)
		expect(DeckBuilderModel.totals(b).cards).toBe(1) -- Gone is unknown, Hero became a character card
		expect(DeckBuilderModel.isSaved(b)).toBe(false)
		expect(DeckBuilderModel.status(b, false, nil, true).text).toBe("ADD 24 MORE CARDS")
	end)
end)

describe("DeckBuilderModel.nearest", function()
	it("gives the next card in the deck list, or the one before when the last one left", function()
		local b = builder({ "BananaDrop", "FastHands", "Zoomies" })
		local inDeck = {}
		for _, id in DeckBuilderModel.pool(b) do
			if DeckBuilderModel.copies(b, id) > 0 then
				table.insert(inDeck, id)
			end
		end
		expect(#inDeck).toBe(3)
		DeckBuilderModel.remove(b, inDeck[1])
		expect(DeckBuilderModel.nearest(b, inDeck[1])).toBe(inDeck[2])
		DeckBuilderModel.remove(b, inDeck[3])
		expect(DeckBuilderModel.nearest(b, inDeck[3])).toBe(inDeck[2])
		DeckBuilderModel.remove(b, inDeck[2])
		expect(DeckBuilderModel.nearest(b, inDeck[2])).toBeNil() -- an empty deck has no bars
	end)
end)

describe("DeckBuilderModel.status", function()
	local function legal(): DeckBuilderModel.Builder
		local b = builder(nil)
		DeckBuilderModel.autoBuild(b, Random.new(1))
		return b
	end

	it("says the deck can be saved, is being saved, then is saved", function()
		local b = legal()
		expect(DeckBuilderModel.status(b, false, nil, true)).toEqual({
			text = "READY TO SAVE",
			kind = "Ready",
			canSave = true,
		})
		expect(DeckBuilderModel.status(b, true, nil, true)).toEqual({
			text = "SAVING...",
			kind = "Saving",
			canSave = false,
		})
		b.saved = DeckBuilderModel.cards(b)
		expect(DeckBuilderModel.status(b, false, nil, true)).toEqual({
			text = "DECK SAVED",
			kind = "Saved",
			canSave = false,
		})
	end)

	it("shows the server's refusal, and lets the player try again", function()
		local short = legal()
		DeckBuilderModel.remove(short, DeckBuilderModel.cards(short)[1])
		-- a card taken out while the save was on its way: the rule to fix, not "try again"
		local broken = DeckBuilderModel.status(short, false, { ok = false, reason = "BadPayload" }, true)
		expect(broken.text).toBe("ADD 1 MORE CARD")
		expect(broken.canSave).toBe(false)
		local status = DeckBuilderModel.status(legal(), false, { ok = false, reason = "NotLoaded" }, true)
		expect(status).toEqual({ text = "STILL LOADING: TRY AGAIN", kind = "Problem", canSave = true })
	end)

	it("names the broken rule of a saved deck that is no longer legal", function()
		local b = builder({ "Zoomies" }) -- saved, then the rules changed: 25 cards at least
		expect(DeckBuilderModel.isSaved(b)).toBe(true)
		expect(DeckBuilderModel.status(b, false, nil, true)).toEqual({
			text = "ADD 24 MORE CARDS",
			kind = "Problem",
			canSave = false,
		})
	end)
end)

describe("DeckBuilderModel.autoBuild", function()
	it("fills a legal deck that isn't saved yet", function()
		local b = builder(nil)
		expect(DeckBuilderModel.autoBuild(b, Random.new(1))).toBe(true)
		expect((DeckBuilderModel.check(b))).toBe(true)
		expect(DeckBuilderModel.totals(b).cards).toBe(Config.Deck.MinCards)
		expect(DeckBuilderModel.isSaved(b)).toBe(false)
	end)

	it("leaves the deck alone when the owned cards can't make one", function()
		local b = DeckBuilderModel.new({ ownedCards = {}, decks = { { cards = { "Zoomies" } } } })
		expect(DeckBuilderModel.autoBuild(b, Random.new(1))).toBe(false)
		expect(DeckBuilderModel.copies(b, "Zoomies")).toBe(1)
	end)
end)

describe("DeckBuilderModel.message", function()
	it("says how many cards to add", function()
		expect(DeckBuilderModel.message("TooFewCards", nil, { cards = 22, aura = 30, brainrot = 0 })).toBe(
			"ADD 3 MORE CARDS"
		)
		expect(DeckBuilderModel.message("TooFewCards", nil, { cards = 24, aura = 30, brainrot = 0 })).toBe(
			"ADD 1 MORE CARD"
		)
	end)

	it("says how far over the Aura cap the deck is", function()
		expect(DeckBuilderModel.message("OverAuraCap", nil, { cards = 25, aura = 53, brainrot = 0 })).toBe(
			"3 AURA OVER 50"
		)
	end)

	it("names the card to blame", function()
		local totals = { cards = 25, aura = 40, brainrot = 0 }
		expect(DeckBuilderModel.message("TooManyCopies", "Zoomies", totals)).toBe("MAX 3 ZOOMIES")
		expect(DeckBuilderModel.message("NotOwned", "FastHands", totals)).toBe("NOT OWNED: FAST HANDS")
		expect(DeckBuilderModel.message("CharacterCard", "Ghost", totals)).toBe("CAN'T USE: GHOST")
		expect(DeckBuilderModel.message("TooManyBrainrot", "Zoomies", totals)).toBe("MAX 1 BRAINROT")
		expect(DeckBuilderModel.message("TooManyBrainrot", "Zoomies", totals, false)).toBe("MAX 1 MYTHIC") -- Meme Mode off
	end)

	it("asks to try again when the save itself failed", function()
		local totals = { cards = 25, aura = 40, brainrot = 0 }
		expect(DeckBuilderModel.message("NotLoaded", nil, totals)).toBe("STILL LOADING: TRY AGAIN")
		expect(DeckBuilderModel.message("BadPayload", nil, totals)).toBe("NOT SAVED: TRY AGAIN")
		expect(DeckBuilderModel.message("Something" :: any, nil, totals)).toBe("NOT SAVED: TRY AGAIN")
	end)
end)
