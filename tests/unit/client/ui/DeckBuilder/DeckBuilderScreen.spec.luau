--!strict
-- The deck builder screen (#110): it draws one card per owned card, the counters and the status line,
-- and SAVE is pressable only when the status says so.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Client = StarterPlayer.StarterPlayerScripts.Client
local DeckBuilderModel = require(Client.ui.DeckBuilder.DeckBuilderModel)
local DeckBuilderScreen = require(Client.ui.DeckBuilder.DeckBuilderScreen)
local MenuPages = require(Client.ui.MainMenu.MenuPages)
local UiKit = require(Client.ui.UiKit)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function parts(): MenuPages.Parts
	return {
		slab = function(name: string, parent: Instance, text: string, kind: UiKit.ButtonKind, onPress: () -> ()): any
			local holder = Instance.new("Frame")
			holder.Name = name
			holder.Parent = parent
			local button = UiKit.button("Button", holder, text, kind, onPress)
			return { holder = holder, button = button }
		end,
		corner = function() end,
		inkStroke = function() end,
		soonTag = function(_: Instance): Frame
			return Instance.new("Frame")
		end,
		bind = function() end,
	}
end

local function builder(): DeckBuilderModel.Builder
	local owned = {}
	for _, id in Config.Deck.StarterCards do
		owned[id] = { level = 1, dupes = 0 }
	end
	local b = DeckBuilderModel.new({ ownedCards = owned, decks = {} })
	DeckBuilderModel.autoBuild(b, Random.new(3))
	return b
end

local NO_OP = { add = function() end, remove = function() end, autoBuild = function() end, save = function() end }

describe("DeckBuilderScreen", function()
	it("draws a card per owned card, the deck list, the counters and the status", function()
		local gui = Instance.new("ScreenGui")
		local body = Instance.new("Frame")
		body.Size = UDim2.fromOffset(1280, 720)
		body.Parent = gui
		local screen = DeckBuilderScreen.new(body, parts(), NO_OP)
		local b = builder()
		DeckBuilderScreen.draw(screen, b, { text = "READY TO SAVE", kind = "Ready", canSave = true })
		local count = 0
		for _ in screen.tiles do
			count += 1
		end
		expect(count).toBe(#Config.Deck.StarterCards)
		expect(screen.counters.cards.value.Text).toBe(`{Config.Deck.MinCards}/{Config.Deck.MinCards}`)
		expect(screen.status.Text).toBe("READY TO SAVE")
		expect(screen.save.button.Interactable).toBe(true)
		expect(DeckBuilderScreen.firstButton(screen)).never.toBeNil()
		local rows = 0
		for _, child in screen.deck:GetChildren() do
			rows += if child:IsA("GuiButton") then 1 else 0
		end
		expect(rows > 0).toBe(true)

		DeckBuilderScreen.draw(screen, b, { text = "ADD 3 MORE CARDS", kind = "Problem", canSave = false })
		expect(screen.save.button.Interactable).toBe(false)
		expect(screen.statusFace.BackgroundColor3).toEqual(UiStyle.Colors.Danger)
		gui:Destroy()
	end)
end)
