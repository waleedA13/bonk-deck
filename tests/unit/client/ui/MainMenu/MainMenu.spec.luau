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

	it("draws its own sky only when the map is not in the world to be the backdrop", function()
		expect(menu.edgeGui:FindFirstChild("Sky")).never.toBeNil()
		local map = Instance.new("Folder")
		map.Name = MenuModel.MAP_NAME
		map.Parent = workspace
		local other = MainMenu.new(
			parent,
			MenuModel.MODES,
			{ play = function() end, skins = function() end, settings = function() end }
		)
		local sky = other.edgeGui:FindFirstChild("Sky")
		local dim = other.edgeGui:FindFirstChild("Dim") :: Frame
		local homeDim = dim.BackgroundTransparency
		MainMenu.showPage(other, "Store")
		local pageDim = dim.BackgroundTransparency
		MainMenu.destroy(other)
		map:Destroy()
		expect(sky).toBeNil()
		expect(homeDim).toBeCloseTo(MenuModel.DIM_HOME)
		expect(pageDim).toBeCloseTo(MenuModel.DIM_PAGE)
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

	it("draws the home buttons as cream blocks with ink words, the chosen one (PLAY at first) gold", function()
		for _, name in { "Play", "Deck", "Skins", "Settings", "Store" } do
			local slab = menu.slabs[name]
			expect(slab.button.BackgroundTransparency).toBe(0)
			expect(slab.button.TextColor3).toBe(UiStyle.Colors.Ink)
			expect(slab.holder.Position.X.Scale).toBe(0.5)
			expect(slab.button.BackgroundColor3).toEqual(
				if name == "Play" then UiStyle.Colors.Action else UiStyle.World.CreamFloor
			)
		end
		expect(menu.back.button.BackgroundColor3).toEqual(UiStyle.World.CreamFloor)
	end)

	it("shows a weapon behind the logo when given one, and the select hint only when asked", function()
		expect(menu.logoView:FindFirstChildOfClass("Model")).toBeNil()
		local model = Instance.new("Model")
		local part = Instance.new("Part")
		part.Parent = model
		MainMenu.setLogoModel(menu, model)
		expect(menu.logoView:FindFirstChildOfClass("Model")).never.toBeNil()
		expect(menu.logoView.CurrentCamera).never.toBeNil()
		MainMenu.setLogoModel(menu, nil)
		expect(menu.logoView:FindFirstChildOfClass("Model")).toBeNil()
		expect(menu.hint.Visible).toBe(false)
		MainMenu.setHint(menu, true)
		expect(menu.hint.Visible).toBe(true)
	end)

	it("locks a home button with grey and a SOON tag, and unlocks it", function()
		local skins = menu.slabs.Skins
		MainMenu.setButtonEnabled(menu, "Skins", false)
		expect(skins.button.Interactable).toBe(false)
		expect(skins.holder:FindFirstChild("Soon")).never.toBeNil()
		MainMenu.setButtonEnabled(menu, "Skins", true)
		expect(skins.button.Interactable).toBe(true)
		expect(skins.holder:FindFirstChild("Soon")).toBeNil()
	end)

	it("shows PLAY only on the focused mode card and locks modes that aren't ready", function()
		local shown = 0
		for i, card in menu.cards do
			if card.play and card.play.holder.Visible then
				shown += 1
				expect(i).toBe(menu.focus)
			end
			if not card.mode.enabled then
				expect(card.button.Interactable).toBe(false)
				expect(card.button:FindFirstChild("Soon")).never.toBeNil()
			end
		end
		expect(shown).toBe(1)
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
		expect(menu.hero.Visible).toBe(false)
		expect(menu.newsTitle.Text).toBe("LAUNCH WEEK")
		MainMenu.setNews(menu, nil, nil)
		expect(menu.news.Visible).toBe(false)
	end)

	it("shows the player's name on the badge and starts no idle effects under reduced motion", function()
		MainMenu.setPlayer(menu, "Lazer", nil)
		expect(menu.playerName.Text).toBe("Lazer")
		MainMenu.startIdle(menu)
		expect(#menu.loops).toBe(0)
	end)

	-- Whether a menu built while the server plays this map draws its own sky.
	local function drawsSky(mapId: string, camera: BasePart?): boolean
		local map = Instance.new("Folder")
		map.Name = mapId
		if camera then
			camera.Parent = map
		end
		map.Parent = workspace
		workspace:SetAttribute("MapId", mapId)
		local ok, other = pcall(
			MainMenu.new,
			parent,
			MenuModel.MODES,
			{ play = function() end, skins = function() end, settings = function() end }
		)
		workspace:SetAttribute("MapId", nil) -- cleaned up before asserting, so a failure leaks nothing
		map:Destroy()
		assert(ok, other)
		local sky = other.edgeGui:FindFirstChild("Sky")
		MainMenu.destroy(other)
		return sky ~= nil
	end

	it("uses whatever map the server loaded as the backdrop, not only Cafeteria Clash", function()
		local spot = Instance.new("Part")
		spot.Name = "MenuCamera"
		expect(drawsSky("PoolParty", spot)).toBe(false)
		expect(drawsSky("GrandmasBackyard")).toBe(false)
	end)

	it("keeps its drawn sky on a map the camera has no spot for, instead of a wall or plain grass", function()
		expect(drawsSky("PoolParty")).toBe(true)
	end)

	it("drops its drawn sky for the map when the map arrives after the menu was built", function()
		expect(menu.edgeGui:FindFirstChild("Sky")).never.toBeNil()
		MainMenu.showPage(menu, "Store")
		MainMenu.useMap(menu)
		local dim = menu.edgeGui:FindFirstChild("Dim") :: Frame
		expect(menu.edgeGui:FindFirstChild("Sky")).toBeNil()
		expect(#menu.clouds).toBe(0)
		expect(dim.BackgroundTransparency).toBeCloseTo(MenuModel.DIM_PAGE)
	end)

	it("hides the player badge as soon as home slides away, so it never sits over the tabs", function()
		MainMenu.showPage(menu, "Skins")
		expect(menu.badge.Visible).toBe(false)
		MainMenu.showHome(menu)
		expect(menu.badge.Visible).toBe(true)
	end)

	it("keeps the arrow on every BACK clear of its word on phones, and as it was on a big screen", function()
		MainMenu.applyScale(menu, Vector2.new(1920, 1080))
		expect((menu.back.button:FindFirstChild("Icon") :: ImageLabel).Size.X.Scale).toBeCloseTo(1.3, 4)
		for _, screen in { Vector2.new(568, 320), Vector2.new(844, 390) } do
			MainMenu.applyScale(menu, screen)
			local backs = table.clone(menu.sideBacks) :: { [string]: any }
			backs.Modes = menu.back
			for page, back in backs do
				local width, height = back.holder.Size.X.Offset, back.holder.Size.Y.Offset
				local padding = back.button:FindFirstChildOfClass("UIPadding") :: UIPadding
				local icon = back.button:FindFirstChild("Icon") :: ImageLabel
				local left = padding.PaddingLeft.Scale
				local room = height * (1 - padding.PaddingTop.Scale - padding.PaddingBottom.Scale)
				local iconRight = (left + icon.Position.X.Scale * (1 - left)) * width + icon.Size.X.Scale * room / 2
				if iconRight > left * width then
					error(`{page} at {screen.X} wide: the arrow ends {iconRight - left * width} px into the word`)
				end
			end
		end
	end)

	it("moves page titles to the left where the page icons would cover them, as on an iPad", function()
		local function left(screen: Vector2): boolean
			MainMenu.applyScale(menu, screen)
			return menu.title.AnchorPoint.X == 0
				and (menu.pages.Deck:FindFirstChild("Title") :: TextLabel).AnchorPoint.X == 0
		end
		expect(left(Vector2.new(1920, 1080))).toBe(false)
		expect(left(Vector2.new(1366, 710))).toBe(false) -- a 1366 x 768 laptop, less the top bar
		expect(left(Vector2.new(1680, 992))).toBe(true) -- a 16:10 monitor: PICK A MODE is 184 to each side
		expect(left(Vector2.new(1024, 768))).toBe(true)
		expect(left(Vector2.new(844, 390))).toBe(true)
		expect(left(Vector2.new(1920, 1080))).toBe(false) -- a resized window goes back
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

	it("leaves Settings to the shared window: SETTINGS only asks the controller, with no page of its own", function()
		expect(menu.pages.Settings).toBeNil()
		MainMenu.setMemeMode(menu, false)
		expect(menu.memeMode).toBe(false)
		MainMenu.setMemeMode(menu, true)
	end)

	it("locks the characters with no model yet, and marks none of those as picked", function()
		expect(menu.skinTiles[1].picked.Visible).toBe(false)
		expect(menu.skinTiles[1].button.Interactable).toBe(false)
		expect(menu.skinTiles[1].holder:FindFirstChild("Soon")).never.toBeNil()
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
		expect(withModel.skinStage.name.Text).toBe("SIR YAPSALOT")
		expect(withModel.skinStage.blurb.Text).toBe(SkinPickerModel.SKINS[1].blurb)
		expect(withModel.skinStage.pick.Text).toBe("PICKED")
		-- The badge shows the picked character's face in place of the Roblox headshot.
		local badgeSkin = withModel.face:FindFirstChild("Skin") :: ViewportFrame
		expect(badgeSkin.Visible).toBe(true)
		expect(badgeSkin:FindFirstChild("SirYapsalot", true)).never.toBeNil()
		expect(withModel.face.ImageTransparency).toBe(1)
		-- Looking at another character does not pick it: PICK does.
		withModel.skinStage.show(2)
		expect(withModel.skin).toBe("SirYapsalot")
		expect(withModel.skinStage.pick.Text).toBe("PICK")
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

	it("keeps PLAY centred under the logo on a phone and on a wide screen", function()
		expect(menu.slabs.Play.holder.Position.X.Scale).toBe(0.5)
		MainMenu.applyScale(menu, Vector2.new(1920, 1080))
		expect(menu.slabs.Play.holder.Position.X.Scale).toBe(0.5)
		expect(menu.logo.Position.Y.Offset < menu.slabs.Play.holder.Position.Y.Offset).toBe(true)
	end)

	it("lands the intro on the finished home page when motion is reduced", function()
		MainMenu.intro(menu)
		expect(menu.slabs.Play.holder.Visible).toBe(true)
		expect(menu.slabs.Play.scale.Scale).toBe(1)
		expect(menu.logoScale.Scale).toBe(1)
	end)
end)
