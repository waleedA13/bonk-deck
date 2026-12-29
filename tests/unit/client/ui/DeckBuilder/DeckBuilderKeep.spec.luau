--!strict
-- PLAY keeps the deck on the DECK page (#52): changes that are ready but not saved go to the server first. CI has no
-- client, so the remotes and the page's screen are stand-ins.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local jest = JestGlobals.jest
jest.mock(ReplicatedStorage.Shared.Remotes, function()
	local sent = {}
	local never = { OnClientEvent = Instance.new("BindableEvent").Event }
	return {
		sent = sent, -- the spec's own
		SaveDeck = {
			FireServer = function(_, payload: any)
				table.insert(sent, payload)
			end,
		},
		DeckState = never,
		DeckSaveResult = never,
	}
end)

local Client = StarterPlayer.StarterPlayerScripts.Client
local sent = (require(ReplicatedStorage.Shared.Remotes) :: any).sent
local Config = require(ReplicatedStorage.Shared.Config)
local DeckBuilderController = require(Client.ui.DeckBuilder.DeckBuilderController)
local DeckBuilderModel = require(Client.ui.DeckBuilder.DeckBuilderModel)
local DeckBuilderScreen: any = require(Client.ui.DeckBuilder.DeckBuilderScreen)
local Sfx = require(Client.sfx.Sfx)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

describe("DeckBuilderController.keep", function()
	local real = {}
	local actions: any
	local shown: { string } -- the deck on the page

	beforeEach(function()
		table.clear(sent)
		shown = {}
		local screen = {
			new = function(_body: any, _parts: any, given: any)
				actions = given
				return {}
			end,
			draw = function(_screen: any, b: DeckBuilderModel.Builder)
				shown = DeckBuilderModel.cards(b)
			end,
			loading = function() end,
			destroy = function() end,
		}
		for name, stub in screen do
			real[name], DeckBuilderScreen[name] = DeckBuilderScreen[name], stub
		end
		DeckBuilderController.start(nil :: any, nil :: any)
	end)

	afterEach(function()
		DeckBuilderController.stop()
		Sfx.stop() -- the edits play real sounds (#181), and other specs look for their own mixer by name
		for name, original in real do
			DeckBuilderScreen[name] = original
		end
	end)

	local function serverSays(cards: { string })
		local owned = {}
		for _, id in Config.Deck.StarterCards do
			owned[id] = { level = 1, dupes = 0 }
		end
		DeckBuilderController.onDeckState({ ownedCards = owned, decks = { { slot = 1, cards = cards } } } :: any)
	end

	it("sends a deck that is ready but not saved, once", function()
		serverSays({})
		actions.autoBuild()
		DeckBuilderController.keep()
		expect(#shown).toBeGreaterThanOrEqual(Config.Deck.MinCards)
		expect(sent).toEqual({ { slot = 1, cards = shown } })
		DeckBuilderController.keep() -- the answer is still on its way
		expect(#sent).toBe(1)
	end)

	it("sends nothing for a deck nobody changed, nor before the server has sent one", function()
		DeckBuilderController.keep()
		serverSays({})
		actions.autoBuild()
		local saved = shown
		DeckBuilderController.stop()
		DeckBuilderController.start(nil :: any, nil :: any)
		serverSays(saved)
		DeckBuilderController.keep()
		expect(sent).toEqual({})
	end)

	it("leaves a deck that breaks a rule on the page, unsent", function()
		serverSays({})
		actions.add(Config.Deck.StarterCards[1])
		DeckBuilderController.keep()
		expect(sent).toEqual({})
		expect(shown).toEqual({ Config.Deck.StarterCards[1] })
	end)
end)
