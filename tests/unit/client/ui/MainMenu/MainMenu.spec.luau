--!strict
-- The main menu's instances (#52): pages, locked buttons and sizes, with motion off so every goal lands at once.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Client = StarterPlayer.StarterPlayerScripts.Client
local LunchScene = require(Client.ui.MainMenu.LunchScene)
local MainMenu = require(Client.ui.MainMenu.MainMenu)
local MenuModel = require(Client.ui.MainMenu.MenuModel)
local SkinPickerModel = require(Client.ui.SkinPicker.SkinPickerModel)
local MenuMotion = require(Client.ui.MainMenu.MenuMotion)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

describe("MainMenu", function()
	local parent: Folder
	local menu: MainMenu.Menu
	local played: { string }
	local opened: { GuiButton } -- what PACKS was opened from

	local function build(modes: { MenuModel.Mode }, deckSoon: boolean?): MainMenu.Menu
		return MainMenu.new(parent, modes, {
			play = function(modeId)
				table.insert(played, modeId)
			end,
			skins = function() end,
			packs = function(from)
				table.insert(opened, from)
			end,
			settings = function() end,
			sound = nil,
		}, deckSoon)
	end

	-- The menu on the day all three modes are open: the most signs and the smallest cards.
	local function buildFull(): MainMenu.Menu
		local modes = {}
		for i, mode in MenuModel.MODES do
			modes[i] = table.clone(mode)
			modes[i].enabled = true
		end
		return build(MenuModel.openModes(modes, {}))
	end

	beforeEach(function()
		MenuMotion.reduced = true
		played, opened = {}, {}
		parent = Instance.new("Folder")
		menu = build(MenuModel.openModes(MenuModel.MODES, {}))
		MainMenu.applyScale(menu, Vector2.new(844, 390))
	end)

	afterEach(function()
		MainMenu.destroy(menu)
		parent:Destroy()
		MenuMotion.reduced = false
	end)

	it("keeps tappable things in the safe-area gui and the counter in the full-screen one", function()
		expect(menu.gui.ScreenInsets).toBe(Enum.ScreenInsets.CoreUISafeInsets)
		expect(menu.edgeGui.ScreenInsets).toBe(Enum.ScreenInsets.None)
		expect(menu.edgeGui:FindFirstChildWhichIsA("GuiButton", true)).toBeNil()
		expect(menu.gui.ResetOnSpawn).toBe(false)
	end)

	it("draws the lunch counter in any map, washed in wall colour behind the deck and characters only", function()
		expect(menu.edgeGui:FindFirstChild("Stage")).never.toBeNil()
		local catch = menu.edgeGui:FindFirstChild("TapCatcher") :: Frame
		expect(catch.Active).toBe(true) -- taps on empty space still never reach the world behind the menu
		expect(catch.BackgroundColor3).toEqual(LunchScene.WALL)
		for page, see in { Modes = 1, Skins = 0.25, Deck = 0.25 } do
			MainMenu.showPage(menu, page :: any)
			expect(catch.BackgroundTransparency).toBe(see)
			MainMenu.showHome(menu)
			expect(catch.BackgroundTransparency).toBe(1)
		end
	end)

	it("writes every page in the game's one font", function()
		for _, object in menu.gui:GetDescendants() do
			if (object:IsA("TextLabel") or object:IsA("TextButton")) and object.Text ~= "" then
				expect({ object.Text, (object :: any).FontFace.Family }).toEqual({ object.Text, UiStyle.Font.Family })
			end
		end
	end)

	it("opens on home and moves between home and the mode picker", function()
		expect(menu.page).toBe("Home")
		expect(menu.modes.Visible).toBe(false)
		MainMenu.showModes(menu)
		expect(menu.modes.Visible).toBe(true)
		expect(menu.home.Visible).toBe(false)
		MainMenu.showHome(menu)
		expect(menu.home.Visible).toBe(true)
		expect(menu.modes.Visible).toBe(false)
	end)

	it("moves gamepad selection onto the page that slides in, and only for a gamepad", function()
		MainMenu.setHint(menu, true)
		MainMenu.showModes(menu)
		expect(menu.selected).toBe(MainMenu.firstButton(menu))
		MainMenu.showHome(menu)
		expect(menu.selected).toBe(menu.slabs.Play.button)
		MainMenu.setHint(menu, false)
		menu.selected = nil
		MainMenu.showModes(menu)
		expect(menu.selected).toBeNil()
	end)

	it("ends on the last page asked for however fast it is toggled", function()
		for _ = 1, 5 do
			MainMenu.showModes(menu)
			MainMenu.showHome(menu)
		end
		MainMenu.showModes(menu)
		expect(menu.page).toBe("Modes")
		expect(menu.modes.Visible).toBe(true)
		expect(menu.home.Visible).toBe(false)
	end)

	it("puts every home button on the counter, over its art, with its word", function()
		local words: { [string]: string } = { Play = "PLAY", Deck = "DECK", Skins = "CHARACTERS", Packs = "PACKS" }
		for name, word in words do
			local slab = menu.slabs[name]
			expect(slab.holder.Parent).toBe(menu.stage)
			expect((slab.holder:FindFirstChild("Word", true) :: TextLabel).Text).toBe(word)
			expect(slab.button.Interactable).toBe(true)
		end
		expect(menu.slabs.Settings.holder.Parent).toBe(menu.home)
	end)

	it("hangs a sign and lays a card for each open mode, and shows no closed one anywhere", function()
		local modes = MenuModel.openModes(MenuModel.MODES, {})
		expect(#menu.cards).toBe(#modes)
		for i, mode in modes do
			local sign = menu.slabs[mode.id]
			expect(sign.holder.Parent).toBe(menu.stage)
			expect((sign.holder:FindFirstChild("Word", true) :: TextLabel).Text).toBe(mode.name)
			expect(sign.holder:FindFirstChildWhichIsA("GuiButton", true)).toBeNil() -- a sign, not a button
			expect((sign.button :: GuiObject).Selectable).toBe(false) -- a gamepad skips it
			expect(menu.cards[i].mode.id).toBe(mode.id)
			expect(menu.cards[i].play.holder.Visible).toBe(true)
		end
		expect(menu.slabs.WarmUp).toBeNil()
		for _, page in { menu.stage, menu.modes } do
			expect(page:FindFirstChild("Soon", true)).toBeNil()
		end
	end)

	it("starts the match from PLAY with one mode open, and asks which one with more or none", function()
		local function pressPlay(modes: { MenuModel.Mode }): string
			local m = build(modes)
			MainMenu.applyScale(m, Vector2.new(844, 390)) -- also with no card to lay out
			MainMenu.play(m)
			local page = m.page
			MainMenu.destroy(m)
			return page
		end
		expect(pressPlay(MenuModel.openModes(MenuModel.MODES, { PracticeRange = true }))).toBe("Home")
		expect(played).toEqual({ "CafeteriaClash" })
		expect(pressPlay(MenuModel.openModes(MenuModel.MODES, {}))).toBe("Modes")
		expect(pressPlay({})).toBe("Modes") -- every mode closed by mistake: an empty page with BACK, no error
		expect(played).toEqual({ "CafeteriaClash" })
	end)

	it("puts the number of packs on the PACKS tray, and nothing when there are none", function()
		local badge = menu.slabs.Packs.holder:FindFirstChild("Count", true) :: Frame
		local word = badge:FindFirstChild("Number", true) :: TextLabel
		expect(badge.Visible).toBe(false) -- the server hasn't sent a count yet
		MainMenu.setPacks(menu, 2)
		expect({ badge.Visible, word.Text } :: { any }).toEqual({ true, "2" } :: { any })
		MainMenu.setPacks(menu, 120)
		expect(word.Text).toBe("99")
		MainMenu.setPacks(menu, 0)
		expect(badge.Visible).toBe(false)
		MainMenu.setPacks(menu, 1)
		MainMenu.setPacks(menu, nil)
		expect(badge.Visible).toBe(false)
	end)

	it("opens PACKS over the page you are on, and hands on the button it came from", function()
		menu.scene.hovers.Packs.on = true
		MainMenu.openPacks(menu, menu.slabs.Packs.button)
		expect(menu.page).toBe("Home")
		expect(menu.scene.hovers.Packs.on).toBe(false) -- or the cards would still fly when it closes
		MainMenu.showPage(menu, "Deck")
		MainMenu.openPacks(menu, menu.tabFaces.Packs)
		expect(menu.page).toBe("Deck")
		expect(opened).toEqual({ menu.slabs.Packs.button, menu.tabFaces.Packs } :: { any })
		expect(menu.tabFaces.Store).toBeNil()
		expect(menu.pages.Store).toBeNil()
	end)

	it("lines the buttons up with the counter drawn behind them, notch or not", function()
		MainMenu.applyScale(menu, Vector2.new(748, 332), Vector2.new(48, 58))
		local s = menu.scale.Scale
		local edge = menu.scene.stage
		expect(menu.stage.Size.X.Offset * s).toBeCloseTo(edge.Size.X.Offset, 0)
		expect(menu.stage.Position).toEqual(UDim2.fromScale(0.5, 0.5))
		expect(edge.Position).toEqual(UDim2.fromOffset(748 / 2 + 48, 332 / 2 + 58))
	end)

	it("lets go of a hovered tray when home leaves or the menu closes", function()
		menu.scene.hovers.Deck = { on = true, at = -1e3, from = 0, since = -1e3 }
		menu.scene.hovered = "Deck"
		MainMenu.showPage(menu, "Deck")
		expect(menu.scene.hovers.Deck.on).toBe(false)
		menu.scene.hovers.Play.on = true
		menu.scene.hovered = "Play"
		MainMenu.setVisible(menu, false)
		expect(menu.scene.hovers.Play.on).toBe(false)
		expect(menu.scene.hovered).toBeNil()
	end)

	it("shows the select hint only when asked", function()
		expect(menu.hint.Visible).toBe(false)
		MainMenu.setHint(menu, true)
		expect(menu.hint.Visible).toBe(true)
	end)

	it("shows each open mode's own place in its art window, or its icon while there is no picture", function()
		expect(#menu.cards).toBe(2)
		for _, card in menu.cards do
			local window = card.button:FindFirstChild("ArtWindow", true) :: Frame
			local picture = window:FindFirstChild("Picture") :: ImageLabel?
			if picture then
				expect(picture.Image).toBe(card.mode.picture)
				expect(picture.ScaleType).toBe(Enum.ScaleType.Crop)
			else
				expect(card.mode.picture).toBeNil()
				expect((window:FindFirstChild("Icon") :: ImageLabel).Image).never.toBe("")
			end
		end
		expect(menu.cards[1].mode.picture).never.toBeNil()
	end)

	it("starts a mode from its card and from the PLAY on it, with one tap", function()
		-- One place decides it: the card and its PLAY are both buttons a gamepad and a thumb can reach.
		for _, card in menu.cards do
			expect(card.button:IsA("TextButton")).toBe(true)
			expect(card.play.button:IsDescendantOf(card.button)).toBe(true)
			expect(card.play.button.BackgroundColor3).toEqual(UiStyle.Menu.Paint.Green.face)
		end
	end)

	it("tags a new mode NEW until it has been seen", function()
		local range
		for _, card in menu.cards do
			if card.mode.id == "PracticeRange" then
				range = card
			end
		end
		local tag = range.button:FindFirstChild("New") :: Frame
		expect(tag.Visible).toBe(false)
		MainMenu.setModeNew(menu, "PracticeRange", true)
		expect(tag.Visible).toBe(true)
		MainMenu.setModeNew(menu, "PracticeRange", false)
		expect(tag.Visible).toBe(false)
	end)

	it("hides Brain Cells until a real count arrives", function()
		expect(menu.pill.Visible).toBe(false)
		MainMenu.setBrainCells(menu, 1250)
		expect(menu.pill.Visible).toBe(true)
		expect(menu.pillText.Text).toBe("1,250")
		MainMenu.setBrainCells(menu, nil)
		expect(menu.pill.Visible).toBe(false)
	end)

	it("keeps What's New and the character off the title screen on every layout", function()
		MainMenu.setNews(menu, "LAUNCH WEEK", "Cafeteria Clash is open.")
		expect(menu.news.Visible).toBe(false)
		MainMenu.applyScale(menu, Vector2.new(1920, 1080))
		expect(menu.news.Visible).toBe(false)
		expect(menu.newsTitle.Text).toBe("LAUNCH WEEK")
		MainMenu.setNews(menu, nil, nil)
		expect(menu.news.Visible).toBe(false)
	end)

	it("shows the player's name on the badge and starts no idle effects under reduced motion", function()
		MainMenu.setPlayer(menu, "Lazer", nil)
		expect(menu.playerName.Text).toBe("Lazer")
		local name = menu.playerName
		expect(name.Position.Y.Scale + name.Size.Y.Scale / 2).toBeCloseTo(0.5) -- the middle of the badge
		MainMenu.setBrainCells(menu, 5)
		expect(name.Position.Y.Scale + name.Size.Y.Scale).toBeLessThan(menu.pill.Position.Y.Scale)
		MainMenu.startIdle(menu)
		expect(#menu.loops).toBe(0)
	end)

	it("hides the player badge as soon as home slides away, so it never sits over the tabs", function()
		MainMenu.showPage(menu, "Skins")
		expect(menu.badge.Visible).toBe(false)
		MainMenu.showHome(menu)
		expect(menu.badge.Visible).toBe(true)
	end)

	it("keeps the burst clear of the fourth slot and the CHARACTERS title at its widest", function()
		local body = menu.pages.Skins:FindFirstChild("Body") :: Frame
		local grid = body:FindFirstChild("Grid") :: Frame
		local stage = body:FindFirstChild("Stage") :: Frame
		local burst = stage:FindFirstChild("Burst") :: Frame
		local title = menu.pages.Skins:FindFirstChild("Title") :: TextLabel
		local reach = 1.084 -- the loop's widest frame: BurstIdle turns and grows the spikes 4.2% past each side
		local left = stage.Position.X.Scale - stage.Size.X.Scale * burst.Size.X.Scale * reach / 2
		expect(burst:FindFirstChildOfClass("UIAspectRatioConstraint")).never.toBeNil() -- so height never widens it
		expect(left).toBeGreaterThanOrEqual(grid.Position.X.Scale + grid.Size.X.Scale - 0.001)
		expect(left).toBeGreaterThanOrEqual(title.Position.X.Scale + title.Size.X.Scale - 0.001)
	end)

	it("keeps BACK in one place on every page but the deck's, its title between it and the tabs", function()
		for _, size in { Vector2.new(568, 320), Vector2.new(705, 338), Vector2.new(1257, 741) } do
			MainMenu.applyScale(menu, size)
			local design = size / menu.scale.Scale
			local tabsLeft = design.X + menu.tabs.Position.X.Offset - menu.tabs.Size.X.Offset
			local back = menu.back.holder
			local margin = -menu.tabs.Position.X.Offset
			expect(back.AnchorPoint).toEqual(Vector2.zero)
			expect(back.Position.X).toEqual(UDim.new(0, margin)) -- as far from the left edge as the tabs from the right
			local barEnd = menu.tabs.Position.Y.Offset + menu.tabs.Size.Y.Offset
			expect(back.Position.Y.Offset + back.Size.Y.Offset <= barEnd).toBe(true)
			local skins = menu.sideBacks.Skins.holder
			expect(skins.Position).toEqual(back.Position)
			expect(skins.Size).toEqual(back.Size)
			expect(skins.AnchorPoint).toEqual(back.AnchorPoint)
			local title = menu.pages.Modes:FindFirstChild("Title") :: TextLabel
			expect(title.TextXAlignment).toBe(Enum.TextXAlignment.Left)
			expect(title.Position.X.Offset + title.Size.X.Offset <= tabsLeft).toBe(true)
			expect(title.Position.X.Offset >= back.Position.X.Offset + back.Size.X.Offset + 8).toBe(true)
		end
	end)

	it("leaves the deck page's BACK and title where #110 has them", function()
		local title = menu.pages.Deck:FindFirstChild("Title") :: TextLabel
		local back = menu.sideBacks.Deck.holder
		MainMenu.applyScale(menu, Vector2.new(1257, 741))
		expect(back.AnchorPoint).toEqual(Vector2.new(0, 1))
		expect(back.Position).toEqual(UDim2.new(0, 40, 1, -28))
		expect(title.AnchorPoint).toEqual(Vector2.new(0.5, 0))
		expect(title.Position).toEqual(UDim2.new(0.5, 0, 0, 36))
		MainMenu.applyScale(menu, Vector2.new(1024, 710)) -- an iPad: in the middle it would run under the tabs
		expect(title.AnchorPoint).toEqual(Vector2.zero)
		expect(title.Position).toEqual(UDim2.fromOffset(40, 36))
		MainMenu.applyScale(menu, Vector2.new(705, 338))
		expect(back.Position).toEqual(UDim2.new(0, 20, 1, -16))
		expect(title.AnchorPoint).toEqual(Vector2.zero)
		expect(title.Position).toEqual(UDim2.fromOffset(20, 16))
	end)

	it("keeps PLAY big enough to tap on every open card, on the shortest phone too", function()
		for _, size in { Vector2.new(568, 262), Vector2.new(705, 280), Vector2.new(705, 338) } do
			MainMenu.applyScale(menu, size)
			for _, card in menu.cards do
				local height = card.play.holder.Size.Y.Offset * menu.scale.Scale
				expect(height).toBeGreaterThanOrEqual(UiStyle.MinTouch)
			end
		end
	end)

	it("keeps every character big enough to tap and clear of the next one, on the smallest phone too", function()
		local gui, area = Instance.new("ScreenGui"), Instance.new("Frame")
		area.Parent = gui
		menu.root.Parent = area -- a screen of our own size
		menu.pages.Skins.Visible = true
		for _, size in { Vector2.new(568, 262), Vector2.new(705, 280), Vector2.new(1280, 720) } do
			area.Size = UDim2.fromOffset(size.X, size.Y)
			MainMenu.applyScale(menu, size)
			local first, second = menu.skinTiles[1].button, menu.skinTiles[2].button
			local box = first.AbsoluteSize
			local gap = second.AbsolutePosition.X - first.AbsolutePosition.X - box.X
			local fits = box.X >= UiStyle.MinTouch and box.Y >= UiStyle.MinTouch and gap >= 3
			expect(`{size}: {fits}, {box}, gap {gap}`).toMatch("true")
		end
		gui:Destroy()
	end)

	local function most(word: Instance): number
		return (word:FindFirstChildOfClass("UITextSizeConstraint") :: UITextSizeConstraint).MaxTextSize
	end

	it("lets a tag or the badge set the size of its word on a big screen, not a limit made for phones", function()
		MainMenu.applyScale(menu, Vector2.new(1920, 1080))
		local s = menu.scale.Scale
		expect(most(menu.playerName)).toBeGreaterThanOrEqual(
			menu.badge.Size.Y.Offset * menu.playerName.Size.Y.Scale * s
		)
		for _, card in menu.cards do
			local tag = card.button:FindFirstChild("New") :: Frame?
			if tag then
				expect(most(tag:FindFirstChild("Word") :: TextLabel)).toBeGreaterThanOrEqual(tag.Size.Y.Offset * s)
			end
		end
	end)

	it("grows a mode card's words with the card, but never so far that its line breaks in two", function()
		MainMenu.destroy(menu)
		menu = buildFull()
		local function words(size: Vector2): { [string]: number }
			MainMenu.applyScale(menu, size)
			local card = menu.cards[1]
			local detail = card.button:FindFirstChild("Detail", true) :: TextLabel
			return {
				detail = most(detail),
				play = most(card.play.button:FindFirstChild("Word") :: TextLabel),
				room = detail.Size.X.Offset * menu.scale.Scale,
			}
		end
		local ipad = words(Vector2.new(1080, 810))
		for _, size in { Vector2.new(1080, 810), Vector2.new(1366, 768), Vector2.new(1920, 1080) } do
			local at = words(size)
			expect(at.detail * 9.6).toBeLessThanOrEqual(at.room) -- "6 PLAYERS · FIRST TO 3" is that much wider than its text size
		end
		local pc = words(Vector2.new(1920, 1080))
		expect(pc.detail).toBeGreaterThan(ipad.detail * 1.4)
		expect(pc.play).toBeGreaterThan(ipad.play * 1.4)
	end)

	-- Text that can't shrink enough breaks inside a word or loses its second row. Widths are in text sizes, measured with
	-- GetTextBoundsAsync at 9 px, where the letters come out widest; a row is one text size high.
	it("lets every word on the signs and mode cards fit whole on the smallest phones", function()
		MainMenu.destroy(menu)
		menu = buildFull()
		local function least(word: Instance): number
			return (word:FindFirstChildOfClass("UITextSizeConstraint") :: UITextSizeConstraint).MinTextSize
		end
		for _, size in { Vector2.new(568, 240), Vector2.new(568, 320), Vector2.new(705, 280) } do
			MainMenu.applyScale(menu, size)
			local unit = MenuModel.stage(size)
			local sign = least(menu.scene.buttons.CafeteriaClash.label)
			expect(sign * 5.22).toBeLessThanOrEqual(2.12 * unit) -- "CAFETERIA"
			expect(sign * 2).toBeLessThanOrEqual(0.95 * unit)
			-- The cards' words keep the phone minimum, each on one line.
			local longest = { CafeteriaClash = 8.56, WarmUp = 4.67, PracticeRange = 8 } :: { [string]: number }
			for _, card in menu.cards do
				local name = card.button:FindFirstChild("Name") :: TextLabel
				local detail = card.button:FindFirstChild("Detail", true) :: TextLabel
				for word, sizes in { [name] = longest[card.mode.id], [detail] = 9.6 } :: { [TextLabel]: number } do
					expect(least(word)).toBe(UiStyle.MinText)
					expect(UiStyle.MinText * sizes).toBeLessThanOrEqual(word.Size.X.Offset * menu.scale.Scale)
					expect(UiStyle.MinText * 1.2).toBeLessThanOrEqual(word.Size.Y.Offset * menu.scale.Scale)
				end
			end
		end
	end)

	it("puts the bigger trays on a phone's stage, tap area and picture alike, and back on a PC", function()
		local deck = menu.slabs.Deck.holder
		MainMenu.applyScale(menu, Vector2.new(1920, 1080))
		local size, x = deck.Size, deck.Position.X.Scale
		MainMenu.applyScale(menu, Vector2.new(705, 280))
		expect(deck.Size.X.Scale / size.X.Scale).toBeCloseTo(1.12)
		expect(deck.Size.Y.Scale / size.Y.Scale).toBeCloseTo(1.12)
		expect(deck.Position.X.Scale).toBeLessThan(x)
		MainMenu.applyScale(menu, Vector2.new(1920, 1080))
		expect(deck.Size).toEqual(size)
	end)

	it("resizes the mode cards with the window, not only between phone and PC", function()
		MainMenu.destroy(menu)
		menu = buildFull()
		MainMenu.applyScale(menu, Vector2.new(1024, 768))
		local small = menu.cards[1].holder.Size.X.Offset
		MainMenu.applyScale(menu, Vector2.new(1366, 768))
		expect(menu.cards[1].holder.Size.X.Offset).toBeGreaterThan(small)
	end)

	it("keeps a button's icon left of its word, on the narrowest phone button too", function()
		for _, button in { menu.back.button, menu.slabs.Settings.button } do
			local icon = button:FindFirstChild("Icon") :: ImageLabel
			expect(icon.Position.X.Scale + icon.Size.X.Scale / 2 <= 0).toBe(true) -- 0 is where the word's box starts
		end
	end)

	it("opens Deck and Characters from home and comes back", function()
		for _, name in { "Deck", "Skins" } do
			MainMenu.showPage(menu, name :: any)
			expect(menu.page).toBe(name)
			expect(menu.pages[name].Visible).toBe(true)
			expect(MainMenu.firstButton(menu):IsDescendantOf(menu.pages[name])).toBe(true)
			MainMenu.showHome(menu)
			expect(menu.pages[name].Visible).toBe(false)
		end
	end)

	it("keeps DECK grey, marked SOON and shut until matches use the deck, and as it was from then on", function()
		local shut = build(MenuModel.openModes(MenuModel.MODES, {}), true)
		MainMenu.applyScale(shut, Vector2.new(568, 320))
		for _, from in { "Home", "Modes", "Skins" } do
			MainMenu.showPage(shut, from :: any)
			MainMenu.showPage(shut, "Deck") -- what the tray and the page icon call, by tap, click or gamepad
			expect(shut.page).toBe(from)
			expect(shut.pages.Deck.Visible).toBe(false)
			expect(shut.pages[from].Visible).toBe(true)
		end
		for m, soon in { [menu] = false, [shut] = true } :: { [MainMenu.Menu]: boolean } do
			MainMenu.showPage(m, "Skins")
			local ways: { [string]: boolean } = { Deck = soon, Skins = false, Packs = false }
			for name, tagged in ways do
				expect(m.slabs[name].holder:FindFirstChild("Soon", true) ~= nil).toBe(tagged)
				expect((m.tabFaces[name].Parent :: Instance):FindFirstChild("Soon", true) ~= nil).toBe(tagged)
				expect(m.slabs[name].button.Interactable and m.tabFaces[name].Interactable).toBe(true) -- never a dead press
			end
			local grey = UiStyle.Colors.Disabled
			expect(m.tabFaces.Deck.BackgroundColor3).toEqual(if soon then grey else UiStyle.Menu.Paint.White.face)
			expect(m.scene.buttons.Deck.label.TextColor3 == UiStyle.Colors.DisabledText).toBe(soon)
			expect(m.scene.buttons.Deck.body:FindFirstChild("Grey") ~= nil).toBe(soon)
			expect(#m.scene.buttons.Deck.extras).toBe(if soon then 0 else 5) -- no cards fan out of a shut tray
		end
		-- A press makes both tags jump, so it says why nothing opens.
		MenuMotion.reduced = false
		MainMenu.showPage(shut, "Deck")
		for _, pop in shut.deckSoon do
			expect(pop.Scale).toBeGreaterThan(1)
		end
		expect(#shut.deckSoon).toBe(2)
		expect(#menu.deckSoon).toBe(0)
		MenuMotion.reduced = true
		MainMenu.destroy(shut)
	end)

	it("paints every page's buttons and picture wells in the menu's own clear colours, never cream", function()
		local wells: { GuiObject } = {}
		local world = UiStyle.World
		local old = {}
		for _, object in menu.gui:GetDescendants() do
			if object:IsA("GuiObject") and object.BackgroundTransparency < 1 then
				local color = object.BackgroundColor3
				if color == world.CreamFloor or color == world.RubberYellow or color == world.ButterWall then
					table.insert(old, object:GetFullName())
				end
			end
		end
		expect(old).toEqual({})
		MainMenu.showPage(menu, "Skins")
		for page, face in menu.tabFaces do
			local paint = if page == "Skins" then UiStyle.Menu.Paint.Yellow else UiStyle.Menu.Paint.White
			expect(face.BackgroundColor3).toEqual(paint.face)
		end
		for _, page in { menu.modes, menu.pages.Skins } do
			for _, object in page:GetDescendants() do
				if object:IsA("Frame") and (object.Name == "Art" or object.Name == "ArtWindow") then
					table.insert(wells, object)
				end
			end
		end
		expect(#wells).toBe(#menu.cards + #menu.skinTiles)
		for _, well in wells do
			expect(well.BackgroundColor3).toEqual(UiStyle.Menu.Panel)
		end
	end)

	it("leaves Settings to the shared window: SETTINGS only asks the controller, with no page of its own", function()
		expect(menu.pages.Settings).toBeNil()
		MainMenu.setMemeMode(menu, false)
		expect(menu.memeMode).toBe(false)
		MainMenu.setMemeMode(menu, true)
	end)

	it("marks the picked character and locks the ones with no model yet", function()
		expect(menu.skin).toBe("SirYapsalot")
		expect(menu.skinTiles[1].picked.Visible).toBe(false) -- never PICKED and SOON on one tile
		expect(menu.skinTiles[1].button.Interactable).toBe(false)
		local soon = menu.skinTiles[1].holder:FindFirstChild("Soon") :: Frame
		expect(soon.AnchorPoint.Y).toBe(1) -- at the bottom, so it never covers PICKED on the row above
		expect((menu.skinStage.pick.Parent :: GuiObject).Visible).toBe(false) -- nothing to pick yet
	end)

	it("stands the whole character on the stage, feet and hat included", function()
		-- A deep, tall body (a cape, a plume): the near corners come out bigger than the middle.
		local skins = Instance.new("Folder")
		skins.Name = "Skins"
		local model = Instance.new("Model")
		model.Name = "SirYapsalot"
		local body = Instance.new("Part")
		body.Name = "Head"
		body.Size = Vector3.new(3, 6, 4)
		body.Position = Vector3.new(0, 3, 0)
		body.Parent = model
		model.Parent = skins
		skins.Parent = ReplicatedStorage
		local framed = MainMenu.new(Instance.new("Folder"), MenuModel.MODES, {
			play = function() end,
			skins = function() end,
			settings = function() end,
			sound = nil,
		})
		framed.skinStage.show(1)
		local view = framed.skinStage.view
		local camera = view.CurrentCamera :: Camera
		local copy = view:FindFirstChild("SirYapsalot", true) :: Model
		local size = view.AbsoluteSize
		local aspect = if size.Y > 0 then size.X / size.Y else 1
		local tanV = math.tan(math.rad(camera.FieldOfView / 2))
		local centre, extents = copy:GetBoundingBox()
		for _, x in { -1, 1 } do
			for _, y in { -1, 1 } do
				for _, z in { -1, 1 } do
					local corner = camera.CFrame:PointToObjectSpace(centre * (extents / 2 * Vector3.new(x, y, z)))
					local depth = -corner.Z
					expect(math.abs(corner.Y / depth / tanV)).toBeLessThan(1) -- inside top and bottom
					expect(math.abs(corner.X / depth / (tanV * aspect))).toBeLessThan(1) -- inside both sides
				end
			end
		end
		MainMenu.destroy(framed)
		skins:Destroy()
	end)

	it("opens a character whose model is in the game and stands it on the stage", function()
		local skins = Instance.new("Folder")
		skins.Name = "Skins"
		local model = Instance.new("Model")
		model.Name = "SirYapsalot"
		local head = Instance.new("Part")
		head.Name = "Head"
		head.Parent = model
		model.Parent = skins
		skins.Parent = ReplicatedStorage
		local other = Instance.new("Folder")
		local withModel = MainMenu.new(other, MenuModel.MODES, {
			play = function() end,
			skins = function() end,
			settings = function() end,
			sound = nil,
		})
		skins:Destroy()
		expect(withModel.skinTiles[1].button.Interactable).toBe(true)
		expect(withModel.skinTiles[1].holder:FindFirstChild("Soon")).toBeNil()
		MainMenu.setSkin(withModel, "SirYapsalot")
		expect(withModel.skinStage.view:FindFirstChild("SirYapsalot")).never.toBeNil()
		expect(withModel.skinStage.view:FindFirstChild("Rim")).never.toBeNil() -- a dark look still has an edge
		expect(withModel.skinStage.view:FindFirstChild("Shadow")).never.toBeNil()
		expect(withModel.skinStage.name.Text).toBe("SIR YAPSALOT")
		expect(withModel.skinStage.blurb.Text).toBe(SkinPickerModel.SKINS[1].blurb)
		expect(withModel.skinStage.pick.Text).toBe("PICKED")
		expect(withModel.skinStage.pick.Interactable).toBe(false) -- nothing left to press
		-- The badge shows the picked character's face in place of the Roblox headshot.
		local badgeSkin = withModel.face:FindFirstChild("Skin") :: ViewportFrame
		expect(badgeSkin.Visible).toBe(true)
		expect(badgeSkin:FindFirstChild("SirYapsalot", true)).never.toBeNil()
		expect(withModel.face.ImageTransparency).toBe(1)
		-- Looking at another character does not pick it: PICK does.
		withModel.skinStage.show(2)
		expect(withModel.skin).toBe("SirYapsalot")
		expect(withModel.skinStage.pick.Text).toBe("PICK")
		expect(withModel.skinStage.pick.Interactable).toBe(true)
		MainMenu.destroy(withModel)
		other:Destroy()
	end)

	it("shows the default skin as picked for a player with no pick, or an old YOUR AVATAR one", function()
		local skins = Instance.new("Folder")
		skins.Name = "Skins"
		skins:SetAttribute("DefaultSkin", "CapyBaraBa")
		for _, id in { "SirYapsalot", "CapyBaraBa", "Gilt" } do
			local model = Instance.new("Model")
			model.Name = id
			local head = Instance.new("Part")
			head.Name = "Head"
			head.Parent = model
			model.Parent = skins
		end
		skins.Parent = ReplicatedStorage
		local folder = Instance.new("Folder")
		local fresh = MainMenu.new(folder, MenuModel.MODES, {
			play = function() end,
			skins = function() end,
			settings = function() end,
			sound = nil,
		})
		for _, tile in fresh.skinTiles do
			expect(tile.holder.Name).never.toBe("Avatar")
		end
		expect(fresh.skin).toBe("CapyBaraBa") -- picked nothing yet
		MainMenu.setSkin(fresh, "Gilt")
		expect(fresh.skin).toBe("Gilt")
		MainMenu.setSkin(fresh, "Avatar") -- saved before the tile was removed
		expect(fresh.skin).toBe("CapyBaraBa")
		expect(fresh.skinTiles[2].picked.Visible).toBe(true)
		expect(fresh.skinTiles[4].picked.Visible).toBe(false)
		MainMenu.showPage(fresh, "Skins")
		expect(MainMenu.firstButton(fresh)).toBe(fresh.skinTiles[2].button) -- a gamepad starts on it
		-- The server saying what the page already shows leaves the character you are looking at alone.
		fresh.skinStage.show(1)
		MainMenu.setSkin(fresh, "Avatar")
		expect(fresh.skinStage.name.Text).toBe("SIR YAPSALOT")
		MainMenu.destroy(fresh)
		folder:Destroy()
		skins:Destroy()
	end)

	it("shows no shop until it is switched on, and then beside PACKS, which stays what it was", function()
		expect(menu.shopBody).toBeNil()
		expect(menu.tabFaces.Shop).toBeNil()
		expect(menu.pages.Shop).toBeNil()
		local open = MainMenu.new(parent, MenuModel.openModes(MenuModel.MODES, {}), menu.callbacks, false, true)
		expect(open.tabFaces.Packs).never.toBeNil()
		expect(open.tabFaces.Shop).never.toBeNil()
		expect(open.scene.buttons.Packs.label.Text).toBe("PACKS")
		expect(open.scene.buttons.Shop.label.Text).toBe("SHOP")
		expect(menu.scene.buttons.Shop).toBeNil()
		expect(menu.gui.ClipToDeviceSafeArea).toBe(true) -- only the shop's room may run under the notch
		expect(open.gui.ClipToDeviceSafeArea).toBe(false)
		expect(open.gui.ZIndexBehavior).toBe(Enum.ZIndexBehavior.Sibling) -- the room lies under BACK and the names
		open.scene.runner = open.gui.Changed:Connect(function() end)
		MainMenu.showPage(open, "Shop")
		expect(open.scene.runner).toBeNil() -- the lunch counter rests behind the room
		MainMenu.showHome(open)
		for _, size in { Vector2.new(568, 240), Vector2.new(705, 280), Vector2.new(1920, 1022) } do
			MainMenu.applyScale(open, size)
			MainMenu.showPage(open, "Shop")
			expect(open.pages.Shop.Visible).toBe(true)
			expect(MainMenu.firstButton(open)).toBe(open.sideBacks.Shop.button)
			-- BACK, the SHOP board and the page icons share the row without touching.
			local title = open.pages.Shop:FindFirstChild("Title") :: TextLabel
			local back = open.sideBacks.Shop.holder
			local left = title.Position.X.Offset - title.Size.X.Offset / 2
			expect(left).toBeGreaterThanOrEqual(back.Position.X.Offset + back.Size.X.Offset)
			expect(title.Position.X.Offset + title.Size.X.Offset / 2).toBeLessThanOrEqual(
				open.design.X + open.tabs.Position.X.Offset - open.tabs.Size.X.Offset
			)
			expect(title.Size.X.Offset * open.scale.Scale).toBeGreaterThanOrEqual(UiStyle.MinText * 3) -- SHOP at 14 px
			MainMenu.showHome(open)
			expect(open.pages.Shop.Visible).toBe(false)
		end
		MenuMotion.reduced = false
		MainMenu.intro(open)
		MenuMotion.reduced = true
		expect((open.slabs.Shop :: any).holder.Visible).toBe(false) -- the opening is the logo's alone
		expect(opened).toEqual({})
		MainMenu.destroy(open)
	end)

	it("keeps the logo, badge and SETTINGS clear of the hanging boards on every screen", function()
		for _, size in { Vector2.new(705, 280), Vector2.new(844, 390), Vector2.new(1024, 710), Vector2.new(1920, 1022) } do
			MainMenu.applyScale(menu, size)
			local s = menu.scale.Scale
			local unit, centre = MenuModel.stage(size)
			local boards = 3.95 * unit
			expect((menu.logo.Position.X.Offset + menu.logo.Size.X.Offset / 2) * s <= centre.X - boards).toBe(true)
			local margin = -menu.badge.Position.X.Offset
			expect((menu.badge.Size.X.Offset + margin) * s <= centre.X - boards).toBe(true)
			local settings = menu.slabs.Settings.holder
			expect((settings.Size.X.Offset + margin) * s <= centre.X - boards).toBe(true)
			local playTop = centre.Y + (MenuModel.TRAYS.Play.y - MenuModel.TRAYS.Play.hitH / 2) * unit
			expect((settings.Position.Y.Offset + settings.Size.Y.Offset / 2) * s + 8 <= playTop).toBe(true)
		end
	end)

	it("holds the intro on the logo until the counter's pictures are in, also when a tap skips it", function()
		MenuMotion.reduced = false
		menu.loaded = false
		local skip = MainMenu.intro(menu)
		skip()
		local function shown(): { [string]: boolean }
			local seen = {}
			for name, slab in menu.slabs do
				seen[name] = slab.holder.Visible
			end
			return seen
		end
		local early = shown()
		menu.loaded = true
		skip()
		MenuMotion.reduced = true
		for name, late in shown() do
			expect({ name, early[name], late } :: { any }).toEqual({ name, false, true } :: { any })
		end
	end)

	it("keeps the opening logo in the middle, also when the menu was fitted to the screen just before", function()
		MenuMotion.reduced = false
		MainMenu.applyScale(menu, Vector2.new(844, 390)) -- starts moving the logo to its corner
		MainMenu.intro(menu)
		task.wait(0.4)
		local x = menu.logo.Position.X
		MenuMotion.reduced = true
		expect(x).toEqual(UDim.new(0.5, 0))
	end)

	it("hides the words while the trays are still too small for them, so none shows cut off", function()
		MenuMotion.reduced = false
		menu.loaded = true
		MainMenu.intro(menu)()
		local word = (menu.slabs.Deck.holder:FindFirstChild("Body") :: Frame):FindFirstChild("Word") :: TextLabel
		local early = word.Visible
		task.wait(0.8)
		MenuMotion.reduced = true
		expect(early).toBe(false)
		expect(word.Visible).toBe(true)
	end)

	it("ends the opening quietly when the menu went away in the middle of it", function()
		MenuMotion.reduced = false
		menu.loaded = true
		local finish = MainMenu.intro(menu)
		MainMenu.destroy(menu)
		expect(finish).never.toThrow() -- the opening's own timer ends it the same way
	end)

	it("lands the intro on the finished home page when motion is reduced", function()
		MainMenu.intro(menu)
		expect(menu.slabs.Play.holder.Visible).toBe(true)
		expect(menu.slabs.Play.scale.Scale).toBe(1)
		expect(menu.logoScale.Scale).toBe(1)
	end)
end)
