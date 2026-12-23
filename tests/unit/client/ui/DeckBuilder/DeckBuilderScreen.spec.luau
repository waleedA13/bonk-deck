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
	it("centres the words of AUTO BUILD and SAVE DECK: as much room above as below", function()
		local body = Instance.new("Frame")
		body.Size = UDim2.fromOffset(1280, 720)
		local screen = DeckBuilderScreen.new(body, parts(), NO_OP)
		for _, slab in { screen.autoBuild, screen.save } do
			local padding = slab.button:FindFirstChildOfClass("UIPadding") :: UIPadding
			expect(padding.PaddingTop).toEqual(padding.PaddingBottom)
		end
		DeckBuilderScreen.destroy(screen)
		body:Destroy()
	end)

	it("says it is loading, with SAVE off, before the first deck arrives", function()
		local gui = Instance.new("ScreenGui")
		local body = Instance.new("Frame")
		body.Size = UDim2.fromOffset(1280, 720)
		body.Parent = gui
		local screen = DeckBuilderScreen.new(body, parts(), NO_OP)
		DeckBuilderScreen.loading(screen)
		expect(screen.status.Text).toBe("LOADING DECK...")
		expect(screen.save.button.Interactable).toBe(false)
		DeckBuilderScreen.destroy(screen)
		expect(screen.content.Parent).toBeNil()
		gui:Destroy()
	end)

	it("switches to the phone wording and taller deck names when a drawn deck becomes phone sized", function()
		local gui = Instance.new("ScreenGui")
		local body = Instance.new("Frame")
		body.Size = UDim2.fromOffset(1280, 720)
		body.Parent = gui
		local screen = DeckBuilderScreen.new(body, parts(), NO_OP)
		DeckBuilderScreen.draw(screen, builder(), { text = "READY TO SAVE", kind = "Ready", canSave = true })
		local _, row = next(screen.rows)
		local before = (row :: any).name.Size.Y.Scale
		body.Size = UDim2.fromOffset(844, 390)
		DeckBuilderScreen.fit(screen)
		for _, tile in screen.tiles do
			expect(string.find(tile.strip.Text, "ADD") == nil).toBe(true) -- the word pushed the count off the strip
		end
		expect((row :: any).name.Size.Y.Scale > before).toBe(true) -- room for two lines
		local long, short = screen.tiles.VampireFangs, screen.tiles.BananaDrop
		expect(long.name.Size.Y.Scale > short.name.Size.Y.Scale).toBe(true) -- three words, three lines
		DeckBuilderScreen.destroy(screen)
		gui:Destroy()
	end)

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
		local tick = screen.counters.cards.box:FindFirstChild("Icon") :: ImageLabel
		expect(screen.counters.cards.value.Text).toBe(tostring(Config.Deck.MinCards)) -- enough cards: no "/25"
		expect(tick.Visible).toBe(true)
		expect(screen.counters.aura.value.Text).toBe(`{DeckBuilderModel.totals(b).aura}/{Config.Deck.MaxAura}`)
		expect(screen.status.Text).toBe("READY TO SAVE")
		expect(screen.statusFace:FindFirstChildOfClass("UIStroke")).toBeNil() -- a message, not a button
		expect(screen.save.button.Interactable).toBe(true)
		expect(DeckBuilderScreen.firstButton(screen)).never.toBeNil()
		local rows = 0
		for _, child in screen.deck:GetChildren() do
			rows += if child:IsA("GuiButton") then 1 else 0
		end
		expect(rows > 0).toBe(true)

		-- a PC page holds 8 of the 17 starter cards (15 launch cards and 2 weapon cards, #177): pages of 8, 8 and 1;
		-- the arrows wrap past either end; a rarity chip filters
		expect(#screen.shown).toBe(8)
		screen.page = 3
		DeckBuilderScreen.showPage(screen)
		expect(#screen.shown).toBe(#Config.Deck.StarterCards - 16)
		screen.page = 4
		DeckBuilderScreen.showPage(screen)
		expect(screen.page).toBe(1)
		screen.page = 0
		DeckBuilderScreen.showPage(screen)
		expect(screen.page).toBe(3)
		screen.tier = "Epic"
		DeckBuilderScreen.showPage(screen)
		expect(#screen.shown).toBe(2) -- the two Goated launch cards
		for _, id in screen.shown do
			expect(screen.tiles[id].cell.Visible).toBe(true)
		end
		expect(#screen.chips).toBe(4) -- ALL and the three rarities the launch cards have

		-- every control can be tapped: no ancestor (a kit sticker or panel, say) switches input off
		local controls: { GuiObject } =
			{ screen.tiles[screen.shown[1]].button, screen.chips[1].button, screen.prev, screen.next }
		for _, child in screen.deck:GetChildren() do
			if child:IsA("GuiButton") then
				table.insert(controls, child)
				break
			end
		end
		for _, control in controls do
			local at: Instance? = control
			while at and at:IsA("GuiObject") do
				expect(at.Interactable).toBe(true)
				at = at.Parent
			end
		end

		-- a deck bar lives on between draws (a gamepad's selection sits on it) and goes with its last copy
		local id = next(screen.rows) :: string
		local bar = screen.rows[id].button
		DeckBuilderScreen.draw(screen, b, { text = "READY TO SAVE", kind = "Ready", canSave = true })
		expect(screen.rows[id].button).toBe(bar)
		for _ = 1, Config.Deck.MaxCopies do
			DeckBuilderModel.remove(b, id)
		end
		DeckBuilderScreen.draw(screen, b, { text = "ADD 3 MORE CARDS", kind = "Problem", canSave = false })
		expect(screen.rows[id]).toBeNil()
		expect(bar.Parent).toBeNil()
		local left = DeckBuilderModel.totals(b).cards
		expect(screen.counters.cards.value.Text).toBe(`{left}/{Config.Deck.MinCards}`) -- too few: how many it needs
		expect(tick.Visible).toBe(false)
		expect(screen.counters.cards.value.Size).toEqual(screen.counters.aura.value.Size) -- the full box again
		expect(screen.counters.cards.value.TextXAlignment).toBe(Enum.TextXAlignment.Center)
		expect(screen.counters.aura.box:FindFirstChild("Icon")).toBeNil() -- a maximum never gets a tick
		expect(screen.save.button.Interactable).toBe(false)
		expect(screen.statusFace.BackgroundColor3).toEqual(UiStyle.Colors.Danger)
		gui:Destroy()
	end)
end)
