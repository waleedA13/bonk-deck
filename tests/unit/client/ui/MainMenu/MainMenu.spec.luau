--!strict
-- The main menu's instances (#52): pages, locked buttons and sizes, with motion off so every goal lands at once.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Client = StarterPlayer.StarterPlayerScripts.Client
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

	beforeEach(function()
		MenuMotion.reduced = true
		played = {}
		parent = Instance.new("Folder")
		menu = MainMenu.new(parent, MenuModel.MODES, {
			play = function(modeId)
				table.insert(played, modeId)
			end,
			skins = function() end,
			settings = function() end,
			sound = nil,
		})
		MainMenu.applyScale(menu, Vector2.new(844, 390))
	end)

	afterEach(function()
		MainMenu.destroy(menu)
		parent:Destroy()
		MenuMotion.reduced = false
	end)

	it("keeps tappable things in the safe-area gui and the dim in the full-screen one", function()
		expect(menu.gui.ScreenInsets).toBe(Enum.ScreenInsets.CoreUISafeInsets)
		expect(menu.edgeGui.ScreenInsets).toBe(Enum.ScreenInsets.None)
		expect(menu.edgeGui:FindFirstChildWhichIsA("GuiButton", true)).toBeNil()
		expect(menu.gui.ResetOnSpawn).toBe(false)
	end)

	it("draws the lunch counter whatever map is in the world, clear on home and dimmed on the inner pages", function()
		expect(menu.edgeGui:FindFirstChild("Stage")).never.toBeNil()
		local dim = menu.edgeGui:FindFirstChild("Dim") :: Frame
		expect(dim.BackgroundTransparency).toBe(1)
		MainMenu.showPage(menu, "Store")
		expect(dim.BackgroundTransparency).toBeCloseTo(MenuModel.DIM_PAGE)
		MainMenu.showHome(menu)
		expect(dim.BackgroundTransparency).toBe(1)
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
		local words: { [string]: string } = { Play = "PLAY", Deck = "DECK", Skins = "CHARACTERS", Store = "STORE" }
		for name, word in words do
			local slab = menu.slabs[name]
			expect(slab.holder.Parent).toBe(menu.stage)
			expect((slab.holder:FindFirstChild("Word", true) :: TextLabel).Text).toBe(word)
			expect(slab.button.Interactable).toBe(true)
		end
		expect(menu.slabs.Settings.holder.Parent).toBe(menu.home)
	end)

	it("hangs a sign per mode that can't be pressed, with SOON on the locked ones", function()
		for _, mode in MenuModel.MODES do
			local sign = menu.slabs[mode.id]
			expect(sign.holder.Parent).toBe(menu.stage)
			expect((sign.holder:FindFirstChild("Word", true) :: TextLabel).Text).toBe(mode.name)
			expect(sign.holder:FindFirstChildWhichIsA("GuiButton", true)).toBeNil()
			expect((sign.button :: GuiObject).Selectable).toBe(false) -- a gamepad skips it
			expect(sign.soon == nil).toBe(mode.enabled)
		end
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

	it("says PLAY on every mode that is open and SOON on every one that is locked, here and on home", function()
		local locked = MainMenu.new(parent, MenuModel.withLocked(MenuModel.MODES, { PracticeRange = true }), {
			play = function() end,
			skins = function() end,
			settings = function() end,
			sound = nil,
		})
		for _, m in { menu, locked } do
			for _, card in m.cards do
				local open = card.mode.enabled
				expect(card.play ~= nil and card.play.holder.Visible).toBe(open)
				expect(card.button.Interactable).toBe(open)
				expect(card.button:FindFirstChild("Soon") == nil).toBe(open)
				expect(m.slabs[card.mode.id].soon == nil).toBe(open)
			end
		end
		expect(locked.slabs.PracticeRange.soon).never.toBeNil()
		MainMenu.destroy(locked)
	end)

	it("shows each mode's own icon in its art window, not placeholder text", function()
		local seen = {}
		for _, card in menu.cards do
			local window = card.button:FindFirstChild("ArtWindow") :: Frame
			local icon = window:FindFirstChild("Icon") :: ImageLabel
			expect(icon:IsA("ImageLabel")).toBe(true)
			expect(icon.Image).never.toBe("")
			expect(window:FindFirstChild("Art")).toBeNil()
			local key = tostring(icon.ImageRectOffset)
			expect(seen[key]).toBeNil()
			seen[key] = true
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
			for _, name in { "Skins", "Store" } do
				expect(menu.sideBacks[name].holder.Position).toEqual(back.Position)
				expect(menu.sideBacks[name].holder.Size).toEqual(back.Size)
				expect(menu.sideBacks[name].holder.AnchorPoint).toEqual(back.AnchorPoint)
			end
			for _, name in { "Modes", "Store" } do
				local title = menu.pages[name]:FindFirstChild("Title") :: TextLabel
				expect(title.TextXAlignment).toBe(Enum.TextXAlignment.Left)
				expect(title.Position.X.Offset + title.Size.X.Offset <= tabsLeft).toBe(true)
				expect(title.Position.X.Offset >= back.Position.X.Offset + back.Size.X.Offset + 8).toBe(true)
			end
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
		for _, size in { Vector2.new(568, 320), Vector2.new(705, 280), Vector2.new(705, 338) } do
			MainMenu.applyScale(menu, size)
			for _, card in menu.cards do
				if card.play then
					local height = card.holder.Size.Y.Offset * card.play.holder.Size.Y.Scale * menu.scale.Scale
					expect(height).toBeGreaterThanOrEqual(UiStyle.MinTouch)
				end
			end
		end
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
			local tag = card.button:FindFirstChild("Soon") :: Frame?
			if tag then
				expect(most(tag:FindFirstChild("Word") :: TextLabel)).toBeGreaterThanOrEqual(tag.Size.Y.Offset * s)
			end
		end
	end)

	it("grows a mode card's words with the card, but never so far that its line breaks in two", function()
		local function words(size: Vector2): { [string]: number }
			MainMenu.applyScale(menu, size)
			local card = menu.cards[1]
			local detail = card.button:FindFirstChild("Detail") :: TextLabel
			local resting = menu.cards[3].holder.Size.X.Offset * menu.scale.Scale
			return {
				detail = most(detail),
				play = most((card.play :: any).button),
				room = resting * detail.Size.X.Scale,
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
		local phone = words(Vector2.new(705, 338))
		expect(phone.detail).toBe(24)
		expect(phone.play).toBe(40)
	end)

	-- Text that can't shrink enough breaks inside a word or loses its second row. Widths are in text sizes, measured with
	-- GetTextBoundsAsync at 9 px, where the letters come out widest; a row is one text size high.
	it("lets every word on the signs and mode cards fit whole on the smallest phones", function()
		local function least(word: Instance): number
			return (word:FindFirstChildOfClass("UITextSizeConstraint") :: UITextSizeConstraint).MinTextSize
		end
		for _, size in { Vector2.new(568, 240), Vector2.new(568, 320), Vector2.new(705, 280) } do
			MainMenu.applyScale(menu, size)
			local unit = MenuModel.stage(size)
			local sign = least(menu.scene.buttons.CafeteriaClash.label)
			expect(sign * 5.22).toBeLessThanOrEqual(2.12 * unit) -- "CAFETERIA"
			expect(sign * 2).toBeLessThanOrEqual(0.95 * unit)
			local longest = { CafeteriaClash = 8.56, WarmUp = 4.67, PracticeRange = 8 } :: { [string]: number }
			for _, card in menu.cards do
				local name = card.button:FindFirstChild("Name") :: TextLabel
				local detail = card.button:FindFirstChild("Detail") :: TextLabel
				local px = card.holder.Size
				local wide, tall = px.X.Offset * menu.scale.Scale, px.Y.Offset * menu.scale.Scale
				expect(least(name) * longest[card.mode.id]).toBeLessThanOrEqual(name.Size.X.Scale * wide)
				expect(least(detail) * 2).toBeLessThanOrEqual(detail.Size.Y.Scale * tall)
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
		MainMenu.applyScale(menu, Vector2.new(1024, 768))
		local small = menu.cards[1].holder.Size.X.Offset
		MainMenu.applyScale(menu, Vector2.new(1366, 768))
		expect(menu.cards[1].holder.Size.X.Offset).toBeGreaterThan(small)
	end)

	it("keeps a button's icon left of its word, on the narrowest phone button too", function()
		local buttons = { menu.back.button, menu.slabs.Settings.button }
		for _, shelf in menu.store.buttons do
			table.insert(buttons, shelf)
		end
		for _, button in buttons do
			local icon = button:FindFirstChild("Icon") :: ImageLabel
			expect(icon.Position.X.Scale + icon.Size.X.Scale / 2 <= 0).toBe(true) -- 0 is where the word's box starts
		end
	end)

	it("opens Deck, Characters and Store from home and comes back", function()
		for _, name in { "Deck", "Skins", "Store" } do
			MainMenu.showPage(menu, name :: any)
			expect(menu.page).toBe(name)
			expect(menu.pages[name].Visible).toBe(true)
			expect(MainMenu.firstButton(menu):IsDescendantOf(menu.pages[name])).toBe(true)
			MainMenu.showHome(menu)
			expect(menu.pages[name].Visible).toBe(false)
		end
	end)

	it("shows the Store as a showcase: one shelf at a time, every item marked SOON, nothing to buy", function()
		local store = menu.store
		local first = MenuModel.SHELVES[1]
		for _, shelf in MenuModel.SHELVES do
			expect(store.shelves[shelf.id].Visible).toBe(shelf.id == first.id)
			for _, item in shelf.items do
				local card = store.shelves[shelf.id]:FindFirstChild(item.id) :: Frame
				expect(card:FindFirstChild("Soon")).never.toBeNil()
				expect((card:FindFirstChild("Face") :: TextButton).Interactable).toBe(false)
				expect((card:FindFirstChild("Name", true) :: TextLabel).Text).toBe(item.name)
			end
		end
		store.open("Weapons")
		expect(store.shelves.Weapons.Visible).toBe(true)
		expect(store.shelves[first.id].Visible).toBe(false)
		expect(store.buttons.Weapons.BackgroundColor3).toEqual(UiStyle.Colors.Action)
		expect(store.buttons[first.id].BackgroundColor3).never.toEqual(UiStyle.Colors.Action)
		for _, item in menu.pages.Store:GetDescendants() do
			if item:IsA("TextLabel") or item:IsA("TextButton") then
				local text: string = (item :: any).Text -- the type checker can't read through the two-class union
				expect((string.find(string.upper(text), "ROBUX"))).toBeNil()
				expect((string.find(text, "%d"))).toBeNil() -- no prices
			end
		end
		store.open(first.id)
	end)

	it("leans the Store's cards, with every SOON tag clear of the phone's shelf row", function()
		local body = menu.pages.Store:FindFirstChild("Body") :: Frame
		local shelves = body:FindFirstChild("Shelves") :: Frame
		for _, screen in { Vector2.new(705, 280), Vector2.new(844, 390), Vector2.new(1100, 499) } do
			MainMenu.applyScale(menu, screen)
			for _, row in menu.store.shelves do
				for _, card in row:GetChildren() do
					local holder = card :: Frame
					local tag = holder:FindFirstChild("Soon") :: Frame
					expect(math.abs(holder.Rotation)).toBeGreaterThan(1)
					local tall = body.Size.Y.Offset + row.Size.Y.Offset
					local wide = math.min(tall * 0.8, body.Size.X.Offset * holder.Size.X.Scale)
					-- how far the tag's top corner stands over the row: its own offset, the card's lean and its own
					local over = -tag.Position.Y.Offset
						+ wide / 2 * math.sin(math.rad(math.abs(holder.Rotation)))
						+ tag.Size.X.Offset / 2 * math.sin(math.rad(tag.Rotation))
					expect(row.Position.Y.Offset - shelves.Size.Y.Offset).toBeGreaterThan(over)
				end
			end
		end
	end)

	it("keeps leaning Store cards and their SOON tags off the card beside them", function()
		local body = menu.pages.Store:FindFirstChild("Body") :: Frame
		for _, screen in
			{ Vector2.new(705, 338), Vector2.new(844, 390), Vector2.new(1024, 710), Vector2.new(1920, 1080) }
		do
			MainMenu.applyScale(menu, screen)
			for _, shelf in MenuModel.SHELVES do
				local row = menu.store.shelves[shelf.id]
				local across = body.Size.X.Offset * row.Size.X.Scale
				local tall = body.Size.Y.Offset * row.Size.Y.Scale + row.Size.Y.Offset
				for i = 2, #shelf.items do
					local left = row:FindFirstChild(shelf.items[i - 1].id) :: Frame
					local right = row:FindFirstChild(shelf.items[i].id) :: Frame
					local wide = math.min(tall * 0.8, across * left.Size.X.Scale)
					local gap = across * (right.Position.X.Scale - left.Position.X.Scale)
						- wide
						- 2 * UiStyle.Outline.CardFrame
					-- what leaning adds between the tops, and takes from between the bottoms
					local fan = wide
						/ 0.8
						/ 2
						* (math.sin(math.rad(right.Rotation)) - math.sin(math.rad(left.Rotation)))
					local tag = left:FindFirstChild("Soon") :: Frame
					expect(gap + fan - tag.Position.X.Offset).toBeGreaterThan(0)
					expect(gap - fan).toBeGreaterThan(0)
				end
			end
		end
	end)

	it("puts pictures and page tabs on the kit's cream, never on bare white", function()
		local wells: { GuiObject } = {}
		MainMenu.showPage(menu, "Store")
		for page, face in menu.tabFaces do
			if page ~= "Store" then -- the open page's tab is gold
				table.insert(wells, face)
			end
		end
		for _, page in { menu.modes, menu.pages.Store, menu.pages.Skins } do
			for _, object in page:GetDescendants() do
				if object:IsA("Frame") and (object.Name == "Art" or object.Name == "ArtWindow") then
					table.insert(wells, object)
				end
			end
		end
		expect(#wells).toBeGreaterThan(12)
		for _, well in wells do
			expect(well.BackgroundColor3).toEqual(UiStyle.World.CreamFloor)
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
		local early = menu.slabs.Play.holder.Visible
		menu.loaded = true
		skip()
		MenuMotion.reduced = true
		expect(early).toBe(false)
		expect(menu.slabs.Play.holder.Visible).toBe(true)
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
