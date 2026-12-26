--!strict
-- The deck page's sounds (#181): each edit and each answer from the server plays its own sound, once.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local Client = StarterPlayer.StarterPlayerScripts.Client
local DeckBuilderController = require(Client.ui.DeckBuilder.DeckBuilderController)
local DeckBuilderScreen = require(Client.ui.DeckBuilder.DeckBuilderScreen)
local Sfx = require(Client.sfx.Sfx)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local CARD = Config.Deck.StarterCards[1]

-- The page itself is not under test: the stub hands over the buttons' actions, and nothing is really played.
local played: { string } = {}
local actions: any = nil
local stubbed: { [any]: { [string]: any } } = {
	[Sfx] = {
		play = function(name: string)
			table.insert(played, name)
		end,
		cut = function(name: string)
			table.insert(played, `cut {name}`)
		end,
	},
	[DeckBuilderScreen] = {
		new = function(_body: any, _parts: any, given: any)
			actions = given
			return {}
		end,
		draw = function() end,
		loading = function() end,
		destroy = function() end,
	},
}

local function swap()
	for module, stubs in stubbed do
		for name, stub in stubs do
			stubs[name], module[name] = module[name], stub
		end
	end
end

local function deckState(cards: { string }): any
	local owned = {}
	for _, id in Config.Deck.StarterCards do
		owned[id] = { level = 1, dupes = 0 }
	end
	return { ownedCards = owned, decks = { { slot = 1, cards = cards } } }
end

describe("DeckBuilderController sounds", function()
	beforeEach(function()
		table.clear(played)
		swap()
		DeckBuilderController.start(nil :: any, nil :: any)
	end)
	afterEach(function()
		DeckBuilderController.stop()
		swap()
	end)

	it("plays the card going in, and the dull bump once no more copies fit", function()
		DeckBuilderController.onDeckState(deckState({}))
		for _ = 1, Config.Deck.MaxCopies do
			actions.add(CARD)
		end
		expect(played).toEqual(table.create(Config.Deck.MaxCopies, "DeckAdd"))
		table.clear(played)
		actions.add(CARD)
		expect(played).toEqual({ "DeckBlocked" })
	end)

	it("plays the card coming out, and nothing when it is not in the deck", function()
		DeckBuilderController.onDeckState(deckState({ CARD }))
		actions.remove(CARD)
		actions.remove(CARD)
		expect(played).toEqual({ "DeckRemove" })
	end)

	it("plays one riffle for Auto Build, not one per card, and cuts the last one so two never overlap", function()
		DeckBuilderController.onDeckState(deckState({}))
		actions.autoBuild()
		expect(played).toEqual({ "cut DeckAutoBuild", "DeckAutoBuild" })
	end)

	it("plays the dull bump when Auto Build can't make a deck", function()
		DeckBuilderController.onDeckState({ ownedCards = {}, decks = {} })
		actions.autoBuild()
		expect(played).toEqual({ "cut DeckAutoBuild", "DeckBlocked" })
	end)

	it("plays the stamp when the server saved the deck and the knocks when it refused, once each", function()
		DeckBuilderController.onDeckState(deckState({ CARD }))
		DeckBuilderController.onSaveResult({ ok = true } :: any)
		DeckBuilderController.onDeckState(deckState({ CARD })) -- the save's echo makes no second sound
		expect(played).toEqual({ "DeckSaved" })
		DeckBuilderController.onSaveResult({ ok = false, reason = "BadPayload" } :: any)
		expect(played).toEqual({ "DeckSaved", "DeckRefused" })
		DeckBuilderController.onSaveResult({ ok = false, reason = "BadPayload" } :: any) -- late, already shown
		expect(played).toEqual({ "DeckSaved", "DeckRefused" })
	end)

	it("stays silent before the deck has loaded, and when a pack or a join brings a new DeckState", function()
		actions.add(CARD)
		actions.remove(CARD)
		actions.autoBuild()
		DeckBuilderController.onDeckState(deckState({ CARD }))
		expect(played).toEqual({})
	end)
end)
