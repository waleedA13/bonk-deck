--!strict
-- The main menu and mode picker (#52). Home is the lunch counter (LunchScene): four trays (DECK, CHARACTERS, PACKS,
-- PLAY) and a hanging sign per open mode, with the logo, the player badge and SETTINGS in the top corners. A sign only
-- plays its show under a pointer. PLAY starts the only open mode; with more it slides to the mode picker: a lunch tray
-- for each, with a picture of its place and its own PLAY; two stand either side of the cook.
-- PACKS (#111) is no page: it opens over the one you are on. Packs are earned, never sold. With the shop switched on
-- (ShopModel.ON_HOME) a SHOP page has its own tray and page icon beside it.
-- Sizes are design px from MenuModel.layout; one UIScale fits them to the screen (HudModel.scale, the HUD's).
-- Two guis: "MainMenu" (safe area, DisplayOrder 21) holds everything tappable; "MainMenuEdge" (full screen,
-- DisplayOrder 20) holds the counter, clear on Home and the mode picker and washed in its own wall colour behind the full
-- pages (WASH). Only the counter runs per frame, and only while the menu shows; the rest is tweens (MenuMotion). A mode that isn't open shows nowhere; a character that isn't in yet carries a "SOON" tag.
-- Specs: tests/unit/client/ui/MainMenu/

local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local HudModel = require(script.Parent.Parent.HudModel)
local SkinPickerModel = require(script.Parent.Parent.SkinPicker.SkinPickerModel)
local UiKit = require(script.Parent.Parent.UiKit)
local LunchScene = require(script.Parent.LunchScene)
local MenuIcons = require(script.Parent.MenuIcons)
local MenuModel = require(script.Parent.MenuModel)
local MenuMotion = require(script.Parent.MenuMotion)
local MenuPages = require(script.Parent.MenuPages)
local MenuTitle = require(script.Parent.MenuTitle)

local MainMenu = {}

local Colors = UiStyle.Colors
local Paint = UiStyle.Menu.Paint -- every colour of the menu's buttons and trays

export type Cue = "Hover" | "Press"

export type PageName = "Home" | "Modes" | "Deck" | "Skins" | "Shop"

export type Callbacks = {
	play: (modeId: string) -> (),
	skins: () -> (), -- the Characters page opened
	packs: ((from: GuiButton) -> ())?, -- PACKS pressed: the controller opens the pack screen (#111)
	shop: ((on: boolean) -> ())?, -- the shop page came up, or went
	settings: () -> (), -- SETTINGS pressed: the controller opens the shared Settings window (#18)
	skinPicked: ((id: string) -> ())?,
	sound: ((cue: Cue) -> ())?, -- the sound hook: the controller plays MenuPress and MenuHover (#181)
}

type Slab = { holder: Frame, button: TextButton, scale: UIScale }
type ModeCard = { holder: Frame, button: TextButton, scale: UIScale, play: Slab, mode: MenuModel.Mode }

export type Menu = {
	gui: ScreenGui,
	edgeGui: ScreenGui,
	catcher: Frame,
	root: Frame,
	scale: UIScale,
	home: Frame,
	modes: Frame,
	logo: ImageLabel,
	scene: LunchScene.Scene, -- the lunch counter behind everything
	stage: Frame, -- the scene's own frame again, inside the safe area: the trays and boards sit on it
	hint: Frame,
	gamepad: boolean?, -- a gamepad is driving the menu: selection follows each page
	selected: GuiObject?, -- the button the gamepad was last sent to
	logoScale: UIScale,
	logoSize: Vector2, -- design px, set by applyScale
	slabs: { [string]: Slab }, -- Play, Deck, Skins, Packs, Settings and one per mode board
	packBadge: Frame, -- on the PACKS tray: how many wait to be opened
	packCount: TextLabel,
	badge: Frame,
	face: ImageLabel,
	playerName: TextLabel,
	news: Frame,
	newsTitle: TextLabel,
	newsBody: TextLabel,
	hasNews: boolean,
	loops: { Tween }, -- idle effects, paused while the menu is hidden
	pill: Frame,
	pillText: TextLabel,
	heroCard: Frame,
	cardInfo: UiKit.CardInfo?,
	back: Slab,
	cards: { ModeCard },
	dots: { Frame },
	page: PageName,
	pages: { [string]: Frame },
	sideBacks: { [string]: Slab },
	skinTiles: { MenuPages.SkinTile },
	skinStage: MenuPages.SkinStage,
	skin: string,
	parts: MenuPages.Parts, -- the page builders, for pages drawn outside this module (the deck builder, #110)
	deckBody: Frame, -- the DECK page's body: DeckBuilder draws into it (#110)
	deckSoon: { UIScale }, -- the pop of each SOON tag on DECK; empty once the page can be opened
	deckFirst: (() -> GuiObject?)?, -- where a gamepad starts on the DECK page, set by whoever draws it
	shopBody: Frame?, -- the SHOP page's body, which ShopPage draws into; nil while the shop is switched off
	shopFirst: (() -> GuiObject?)?, -- as deckFirst
	shopSign: ImageLabel?, -- the board its title hangs on
	tabCount: number,
	memeMode: boolean, -- the SettingMemeMode attribute, which names the tier on the hero card
	tabs: Frame, -- the icon tabs across the top of every page but Home
	tabFaces: { [string]: TextButton }, -- by the page each one opens
	compact: boolean?,
	design: Vector2, -- the safe area in design px, set by applyScale
	introRunning: boolean, -- while true the intro owns the logo's position
	loaded: boolean, -- the lunch counter's pictures are in (or took longer than LOAD_WAIT)
	callbacks: Callbacks,
}

local function empty(name: string, parent: Instance): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundTransparency = 1
	frame.Active = false
	frame.Parent = parent
	return frame
end

local function popScale(parent: Instance): UIScale
	local scale = Instance.new("UIScale")
	scale.Name = "Pop"
	scale.Parent = parent
	return scale
end

local function corner(object: GuiObject, radius: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = object
end

local function inkStroke(object: GuiObject, thickness: number)
	local s = Instance.new("UIStroke")
	s.Color = Colors.Ink
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = object
end

-- The red tilted "SOON" tag on anything that can't be used yet; the gold "NEW" one uses the same shape.
local function soonTag(parent: Instance, text: string?): Frame
	local tag = Instance.new("Frame")
	tag.Name = if text then "New" else "Soon"
	tag.BackgroundColor3 = if text then Colors.Action else Colors.Danger
	tag.AnchorPoint = Vector2.new(1, 0)
	tag.Position = UDim2.new(1, 10, 0, -12)
	tag.Size = UDim2.fromOffset(78, 30)
	tag.Rotation = 8
	tag.ZIndex = 3
	tag.Active = false
	corner(tag, UDim.new(0.3, 0))
	inkStroke(tag, UiStyle.Outline.Ui)
	local word = UiKit.label("Word", tag, 100) -- the tag sets the size, on every screen
	word.Size = UDim2.fromScale(1, 1)
	word.Text = text or "SOON"
	word.ZIndex = 3
	tag.Parent = parent
	return tag
end

-- The press effect and sound hook, from the button's centre in root px. A `quiet` button's page plays its own sound.
local function pressed(menu: Menu, button: GuiObject, quiet: boolean?)
	local s = menu.scale.Scale
	local centre = button.AbsolutePosition + button.AbsoluteSize / 2 - menu.root.AbsolutePosition
	MenuMotion.splat(menu.dots, centre / s)
	if menu.callbacks.sound and not quiet then
		menu.callbacks.sound("Press")
	end
end

local BLOCK_RADIUS = UDim.new(0, 10)
local GREY: UiStyle.Paint = { face = Colors.Disabled, lip = Colors.Ink } -- a page icon that can't be used yet

-- Settings and Packs are no pages: their tabs open a screen over the menu.
type Tab = { icon: MenuIcons.Name, page: PageName | "Settings" | "Packs" }
local TABS: { Tab } = {
	{ icon = "Home", page = "Home" },
	{ icon = "Play", page = "Modes" },
	{ icon = "Cards", page = "Deck" },
	{ icon = "Characters", page = "Skins" },
	{ icon = "Settings", page = "Settings" },
	{ icon = "Packs", page = "Packs" },
}
local SHOP_TAB: Tab = { icon = "Store", page = "Shop" } -- the last one, while the shop is on (#451)
local TAB_GAP = 14
local SHOP_TAB_GAP = 11 -- seven have to share the smallest phone's row with BACK and the title
local LOAD_WAIT = 6 -- s at most behind the plain wall while the lunch counter's pictures load
local STAGE_HOVER = 1.05 -- a tray's hover: the usual 1.1 would cover its neighbour

local ICONS: { [string]: MenuIcons.Name } =
	{ PLAY = "Play", DECK = "Cards", CHARACTERS = "Characters", SETTINGS = "Settings", BACK = "Back" }

-- A kit button on a hard ink shadow, in a centred holder whose UIScale carries hover, press and pop.
local function slab(
	menu: Menu,
	name: string,
	parent: Instance,
	text: string,
	kind: UiKit.ButtonKind,
	onPress: () -> (),
	hover: number?,
	quiet: boolean?
): Slab
	local holder = empty(name, parent)
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	local shadow = Instance.new("Frame")
	shadow.Name = "Shadow"
	shadow.BackgroundColor3 = Colors.Ink
	shadow.Position = UDim2.fromOffset(5, 7)
	shadow.Size = UDim2.fromScale(1, 1)
	shadow.Active = false
	corner(shadow, BLOCK_RADIUS)
	shadow.Parent = holder
	local button: TextButton
	button = UiKit.button("Button", holder, text, kind, function()
		pressed(menu, button, quiet)
		onPress()
	end, true)
	button.Size = UDim2.fromScale(1, 1)
	-- Every menu button is the same white block with ink words, a shine along the top (it shows on the coloured ones)
	-- and an ice blue lip along the bottom. Yellow marks only what is chosen or open, and a page's main action.
	UiKit.paint(button, Paint.White)
	button.TextColor3 = Colors.Ink
	local round = button:FindFirstChildOfClass("UICorner")
	if round then
		round.CornerRadius = BLOCK_RADIUS
	end
	local shine = Instance.new("Frame")
	shine.Name = "Shine"
	shine.BackgroundColor3 = Colors.Text
	shine.BackgroundTransparency = 0.4
	shine.BorderSizePixel = 0
	shine.AnchorPoint = Vector2.new(0.5, 0)
	shine.Position = UDim2.fromScale(0.5, 0)
	shine.Size = UDim2.new(1, -14, 0, 5)
	shine.Active = false
	shine.Parent = button
	local iconName = ICONS[text]
	if iconName then
		-- The icon takes the left quarter of the button, inside its edge, and the word the 70 % right of it.
		local padding = button:FindFirstChildOfClass("UIPadding")
		if padding then
			padding.PaddingLeft, padding.PaddingRight = UDim.new(0.26, 0), UDim.new(0.04, 0)
		end
		-- The shine still spans the whole block, not just the padded part.
		shine.Position = UDim2.fromScale(0.24 / 0.7, 0)
		shine.Size = UDim2.new(1 / 0.7, -14, 0, 5)
		local icon = MenuIcons.add(button, iconName :: MenuIcons.Name)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(-0.12 / 0.7, 0.5) -- 14 % of the button: the padding took the first 26
		icon.SizeConstraint = Enum.SizeConstraint.RelativeXY -- on a narrow phone button the width caps it, clear of the word
		icon.Size = UDim2.fromScale(0.2 / 0.7, 1.1)
		icon.Rotation = -6
		icon.ZIndex = 2
	end
	local scale = popScale(holder)
	MenuMotion.bind(button, scale, function()
		if menu.callbacks.sound then
			menu.callbacks.sound("Hover")
		end
	end, hover)
	return { holder = holder, button = button, scale = scale }
end

-- A mode as a lunch tray, like the home screen's: the coloured tray with its darker front edge and handle, the name on
-- its rim, and in it a white panel with a picture of the place, one line and a green PLAY. layoutCards sizes the parts.
local function buildModeCard(menu: Menu, index: number, mode: MenuModel.Mode): ModeCard
	local paint = Paint[mode.color]
	local holder = empty(mode.id, menu.modes)
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Rotation = if index % 2 == 1 then -MenuModel.CARD_LEAN else MenuModel.CARD_LEAN
	local radius = UDim.new(0, 22)
	local function block(name: string, color: Color3): Frame
		local frame = Instance.new("Frame")
		frame.Name = name
		frame.BackgroundColor3 = color
		frame.BorderSizePixel = 0
		frame.Active = false
		frame.Parent = holder
		return frame
	end
	local shadow = block("Shadow", Colors.Ink)
	shadow.Position = UDim2.fromOffset(6, 8)
	shadow.Size = UDim2.fromScale(1, 1)
	corner(shadow, radius)
	local handle = block("Handle", paint.lip)
	handle.AnchorPoint = Vector2.new(0.5, 0)
	handle.Position = UDim2.new(0.5, 0, 1, -8)
	handle.Size = UDim2.new(0.34, 0, 0, 14)
	corner(handle, UDim.new(0, 7))
	inkStroke(handle, UiStyle.Outline.Ui)
	local lip = block("Lip", paint.lip)
	lip.Size = UDim2.fromScale(1, 1)
	corner(lip, radius)
	inkStroke(lip, UiStyle.Outline.CardFrame)

	local card = Instance.new("TextButton")
	card.Name = "Card"
	card.Text = ""
	card.AutoButtonColor = false
	card.BackgroundColor3 = paint.face
	card.Size = UDim2.new(1, 0, 1, -MenuModel.CARD_LIP)
	corner(card, radius)
	card.Parent = holder

	local name = UiKit.label("Name", card, 48)
	name.Text = mode.name
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.BackgroundColor3 = UiStyle.Menu.Panel
	panel.Active = false
	corner(panel, UDim.new(0, 14))
	inkStroke(panel, UiStyle.Outline.ArtWindow)
	panel.Parent = card
	local art = Instance.new("Frame")
	art.Name = "ArtWindow"
	art.BackgroundColor3 = UiStyle.Menu.Panel
	art.Active = false
	corner(art, UDim.new(0, 10))
	inkStroke(art, UiStyle.Outline.ArtWindow)
	art.Parent = panel
	if mode.picture then
		local picture = Instance.new("ImageLabel")
		picture.Name = "Picture"
		picture.BackgroundTransparency = 1
		picture.Image = mode.picture
		picture.ScaleType = Enum.ScaleType.Crop
		picture.Size = UDim2.fromScale(1, 1)
		picture.Active = false
		corner(picture, UDim.new(0, 10))
		picture.Parent = art
	else
		local icon = MenuIcons.mode(art, mode.id)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.Size = UDim2.fromScale(0.92, 0.92) -- RelativeYY: square, 92 % of the window's height
	end
	local detail = UiKit.label("Detail", panel, 24)
	detail.TextColor3 = Colors.Ink
	detail.Text = mode.detail
	local smear = detail:FindFirstChildOfClass("UIStroke")
	if smear then
		smear:Destroy() -- ink words on a pale panel need no ink stroke
	end

	local scale = popScale(holder)
	local play = slab(menu, "Play", panel, "PLAY", "Primary", function()
		menu.callbacks.play(mode.id)
	end)
	UiKit.paint(play.button, Paint.Green)
	-- As on the home screen's PLAY: the triangle on a white plate, and a white word with the ink stroke.
	play.button.Text = ""
	local icon = play.button:FindFirstChild("Icon") :: ImageLabel
	local plate = Instance.new("Frame")
	plate.Name = "Plate"
	plate.BackgroundColor3 = Colors.Text
	plate.AnchorPoint = Vector2.new(0.5, 0.5)
	plate.Position = UDim2.fromScale(0.02, 0.5)
	plate.Size = UDim2.fromScale(0.96, 0.96)
	plate.SizeConstraint = Enum.SizeConstraint.RelativeYY
	plate.Active = false
	corner(plate, UDim.new(0.5, 0))
	inkStroke(plate, UiStyle.Outline.Ui)
	plate.Parent = play.button
	icon.SizeConstraint = Enum.SizeConstraint.RelativeYY
	icon.Position = UDim2.fromScale(0.54, 0.5) -- a triangle's middle sits left of its box's
	icon.Size = UDim2.fromScale(0.78, 0.78)
	icon.Rotation = 0
	icon.Parent = plate
	local word = UiKit.label("Word", play.button, 40)
	word.Position = UDim2.fromScale(0.12, 0)
	word.Size = UDim2.fromScale(0.7, 1)
	word.Text = "PLAY"
	if mode.newUntil then
		soonTag(card, "NEW").Visible = false -- the controller shows it from the Player attribute
	end
	MenuMotion.bind(card, scale, nil, MenuModel.CARD_HOVER)
	card.Activated:Connect(function()
		pressed(menu, card)
		menu.callbacks.play(mode.id)
	end)
	return { holder = holder, button = card, scale = scale, play = play, mode = mode }
end

-- `modes` are the open ones (MenuModel.openModes). `deckSoon`: matches don't use the deck yet, so DECK is shut.
-- `shop`: SHOP has a tray and a page icon of its own.
function MainMenu.new(
	parent: Instance,
	modes: { MenuModel.Mode },
	callbacks: Callbacks,
	deckSoon: boolean?,
	shop: boolean?
): Menu
	local edgeGui = Instance.new("ScreenGui")
	edgeGui.Name = "MainMenuEdge"
	edgeGui.ResetOnSpawn = false
	edgeGui.ScreenInsets = Enum.ScreenInsets.None
	edgeGui.IgnoreGuiInset = true
	edgeGui.DisplayOrder = 20
	edgeGui.Parent = parent
	local scene = LunchScene.new(edgeGui)
	local catcher = empty("TapCatcher", edgeGui)
	catcher.Size = UDim2.fromScale(1, 1)
	catcher.BackgroundColor3 = LunchScene.WALL
	catcher.Active = true -- taps on the menu's empty space never reach the world behind it
	local gui = Instance.new("ScreenGui")
	gui.Name = "MainMenu"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 21
	gui.ClipToDeviceSafeArea = not shop -- the shop's room runs under the notch and to the screen's edges
	if shop then
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling -- its layers go by their parent: the room lies under BACK and the names
	end
	gui.Parent = parent
	-- Counter-sized by 1 / scale in applyScale so it stays exactly the safe area (same as the HUD's root).
	local root = empty("Root", gui)
	root.Size = UDim2.fromScale(1, 1)
	local scale = Instance.new("UIScale")
	scale.Parent = root

	local home = empty("Home", root)
	home.Size = UDim2.fromScale(1, 1)
	local stage = empty("Stage", home)
	stage.AnchorPoint = Vector2.new(0.5, 0.5)
	local modesPage = empty("Modes", root)
	modesPage.Size = UDim2.fromScale(1, 1)
	modesPage.Visible = false

	local heroCard = empty("HeroCard", home)
	heroCard.AnchorPoint = Vector2.new(0.5, 0.5)
	heroCard.Rotation = 9

	local logo = MenuTitle.logo(home)
	local logoScale = popScale(logo)
	local hint = MenuTitle.hint(home)

	-- The player badge, top-right: who you are and what you have. Headshot and name come from setPlayer.
	local badge = UiKit.panel("Badge", home)
	badge.AnchorPoint = Vector2.new(1, 0)
	badge.BackgroundTransparency = 0
	badge.BackgroundColor3 = Paint.White.face -- the menu's white block, with ink words
	inkStroke(badge, UiStyle.Outline.Ui)
	local badgeCorner = badge:FindFirstChildOfClass("UICorner")
	if badgeCorner then
		badgeCorner.CornerRadius = BLOCK_RADIUS -- the same block as SETTINGS under it
	end
	local face = Instance.new("ImageLabel")
	face.Name = "Face"
	face.BackgroundColor3 = UiStyle.World.SkyTable
	face.AnchorPoint = Vector2.new(1, 0.5)
	face.Position = UDim2.new(1, -8, 0.5, 0)
	face.Size = UDim2.fromScale(0.8, 0.8)
	face.SizeConstraint = Enum.SizeConstraint.RelativeYY
	face.Active = false
	corner(face, UDim.new(0.25, 0))
	inkStroke(face, UiStyle.Outline.Ui)
	face.Parent = badge
	local playerName = UiKit.label("Name", badge, 48)
	playerName.TextXAlignment = Enum.TextXAlignment.Right
	playerName.TextColor3 = Colors.Ink
	playerName.TextTruncate = Enum.TextTruncate.AtEnd -- a long name on the smallest phone
	playerName.Position = UDim2.fromScale(0.04, 0.29) -- the middle, until a count needs the row under it
	local wordsSize = UDim2.new(0.96, -83, 0.42, 0) -- up to the portrait, however narrow the badge gets
	playerName.Size = wordsSize
	local pill = empty("BrainCells", badge)
	pill.Position = UDim2.fromScale(0.04, 0.52)
	pill.Size = wordsSize
	pill.Visible = false -- shown once a real count arrives (setBrainCells): never a local guess
	local pillName = UiKit.label("Name", pill, 18)
	pillName.TextXAlignment = Enum.TextXAlignment.Right
	pillName.Size = UDim2.fromScale(0.64, 1)
	pillName.TextWrapped = false
	pillName.Text = "BRAIN CELLS"
	pillName.TextColor3 = Colors.Ink
	local pillText = UiKit.label("Count", pill, 28)
	pillText.TextColor3 = Colors.Ink -- gold would vanish on white
	for _, word in { playerName, pillName, pillText } do
		-- No ink outline on ink letters: it fills the gaps and smears them into blobs.
		local line = word:FindFirstChildOfClass("UIStroke")
		if line then
			line.Enabled = false
		end
	end
	pillText.TextXAlignment = Enum.TextXAlignment.Right
	pillText.Position = UDim2.fromScale(0.66, 0)
	pillText.Size = UDim2.fromScale(0.34, 1)

	-- "What's new": a tilted sky panel with a yellow tab. Hidden until setNews gives it something to say.
	local news = Instance.new("Frame")
	news.Name = "News"
	news.BackgroundColor3 = UiStyle.World.SkyTable
	news.AnchorPoint = Vector2.new(1, 1)
	news.Position = UDim2.new(1, -24, 1, -24)
	news.Rotation = 2
	news.Visible = false
	news.Active = false
	corner(news, UiKit.CARD_RADIUS)
	inkStroke(news, UiStyle.Outline.CardFrame)
	news.Parent = home
	local tab = Instance.new("Frame")
	tab.Name = "Tab"
	tab.BackgroundColor3 = Colors.Action
	tab.Position = UDim2.new(0.05, 0, 0, -16)
	tab.Size = UDim2.fromScale(0.62, 0.24)
	tab.Rotation = -3
	tab.Active = false
	corner(tab, UDim.new(0.3, 0))
	inkStroke(tab, UiStyle.Outline.Ui)
	tab.Parent = news
	local tabText = UiKit.label("Word", tab, 26)
	tabText.Size = UDim2.fromScale(1, 1)
	tabText.Text = "WHAT'S NEW"
	local newsTitle = UiKit.label("Title", news, 30)
	newsTitle.Position = UDim2.fromScale(0.06, 0.22)
	newsTitle.Size = UDim2.fromScale(0.88, 0.26)
	local newsBody = UiKit.label("Body", news, 22)
	newsBody.Position = UDim2.fromScale(0.06, 0.5)
	newsBody.Size = UDim2.fromScale(0.88, 0.42)

	local splatLayer = empty("Splat", root)
	splatLayer.Size = UDim2.fromScale(1, 1)
	splatLayer.ZIndex = 10
	local dots = {}
	for i = 1, 7 do
		local dot = Instance.new("Frame")
		dot.Name = `Dot{i}`
		dot.BackgroundColor3 = if i % 2 == 0 then Colors.Text else Colors.Action
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Visible = false
		dot.Active = false
		dot.ZIndex = 10
		corner(dot, UDim.new(0.5, 0))
		inkStroke(dot, 2)
		dot.Parent = splatLayer
		dots[i] = dot
	end

	local title = UiKit.label("Title", modesPage, 54)
	title.TextColor3 = Colors.Action
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.Text = "PICK A MODE"
	title.Rotation = -2

	local menu: Menu = {
		gui = gui,
		edgeGui = edgeGui,
		catcher = catcher,
		root = root,
		scale = scale,
		home = home,
		modes = modesPage,
		logo = logo,
		scene = scene,
		stage = stage,
		hint = hint,
		logoScale = logoScale,
		logoSize = Vector2.zero,
		slabs = {} :: any,
		packBadge = nil :: any, -- set below, with its tray
		packCount = nil :: any,
		badge = badge,
		face = face,
		playerName = playerName,
		news = news,
		newsTitle = newsTitle,
		newsBody = newsBody,
		hasNews = false,
		loops = {},
		pill = pill,
		pillText = pillText,
		heroCard = heroCard,
		cardInfo = nil,
		back = nil :: any,
		cards = {},
		dots = dots,
		page = "Home",
		pages = { Home = home, Modes = modesPage },
		sideBacks = {},
		skinTiles = {},
		skinStage = nil :: any, -- set below, once the pages are built
		skin = "",
		parts = nil :: any,
		deckBody = nil :: any,
		deckSoon = {},
		deckFirst = nil,
		shopBody = nil,
		shopFirst = nil,
		shopSign = nil,
		tabCount = #TABS,
		memeMode = true,
		tabs = nil :: any, -- set below, once the pages are built
		tabFaces = {},
		compact = nil,
		design = Vector2.new(1280, 720),
		introRunning = false,
		loaded = false,
		callbacks = callbacks,
	}

	local function onStage(name: string, entry: LunchScene.Button, onPress: () -> ())
		local pop = popScale(entry.body) -- the picture, never the tap area
		MenuMotion.bind(entry.button, pop, function()
			if callbacks.sound then
				callbacks.sound("Hover")
			end
		end, STAGE_HOVER)
		entry.button.Activated:Connect(function()
			pressed(menu, entry.button)
			onPress()
		end)
		menu.slabs[name] = { holder = entry.holder, button = entry.button, scale = pop }
	end
	local signs = MenuModel.signs(modes)
	for _, mode in modes do
		local board = LunchScene.board(scene, stage, mode.id, mode.name, signs[mode.id])
		menu.slabs[mode.id] = { holder = board.holder, button = board.button, scale = popScale(board.body) }
	end
	-- PLAY first, so its starburst stays behind the other trays.
	onStage("Play", LunchScene.tray(scene, stage, "Play", "PLAY"), function()
		MainMenu.play(menu)
	end)
	local deck = LunchScene.tray(scene, stage, "Deck", "DECK", deckSoon)
	onStage("Deck", deck, function()
		MainMenu.showPage(menu, "Deck")
	end)
	if deckSoon then
		local tag = soonTag(deck.body)
		tag.AnchorPoint = Vector2.new(0.5, 0.5)
		tag.Position = UDim2.fromScale(0.8, 0.12) -- the tray's top right corner, like the count on PACKS
		tag.Size = UDim2.fromScale(0.39, 0.25) -- it grows with the tray; the word still fits at 568 x 240
		table.insert(menu.deckSoon, popScale(tag))
	end
	onStage("Skins", LunchScene.tray(scene, stage, "Skins", "CHARACTERS"), function()
		MainMenu.showPage(menu, "Skins")
		callbacks.skins()
	end)
	local packs = LunchScene.tray(scene, stage, "Packs", "PACKS")
	onStage("Packs", packs, function()
		MainMenu.openPacks(menu, packs.button)
	end)
	if shop then
		onStage("Shop", LunchScene.tray(scene, stage, "Shop", "SHOP"), function()
			MainMenu.showPage(menu, "Shop")
		end)
	end
	local countFace, packBadge = UiKit.sticker("Count", packs.body, Colors.Danger, UDim.new(0.5, 0))
	packBadge.AnchorPoint = Vector2.new(0.5, 0.5)
	packBadge.Position = UDim2.fromScale(0.882, 0.103) -- round, on the tray's top right corner
	packBadge.Size = UDim2.fromScale(0.233, 0.31)
	menu.packBadge, menu.packCount = packBadge, UiKit.label("Number", countFace, 100) -- the badge sets the size
	menu.packCount.Size = UDim2.fromScale(1, 1)
	MainMenu.setPacks(menu, nil)
	menu.slabs.Settings = slab(menu, "Settings", home, "SETTINGS", "Secondary", function()
		callbacks.settings()
	end, 1.05)
	local settingsButton = menu.slabs.Settings.button
	settingsButton.TextXAlignment = Enum.TextXAlignment.Right -- off the gear
	LunchScene.step(scene, scene.started)
	-- Until every picture is in, the scene stays behind the plain wall and counter: never half a kitchen.
	scene.wall.ZIndex, scene.counter.ZIndex = 2, 2
	task.spawn(function()
		local done = false
		task.spawn(function()
			ContentProvider:PreloadAsync(scene.images)
			done = true
		end)
		local giveUp = os.clock() + LOAD_WAIT -- PreloadAsync may never return
		while not done and os.clock() < giveUp do
			task.wait()
		end
		scene.wall.ZIndex, scene.counter.ZIndex = 1, 1
		menu.loaded = true
		-- Next the mode cards' pictures, so they are in before the page is opened.
		local pictures: { any } = {}
		for _, mode in modes do
			table.insert(pictures, mode.picture)
		end
		ContentProvider:PreloadAsync(pictures)
	end)
	menu.back = slab(menu, "Back", modesPage, "BACK", "Secondary", function()
		MainMenu.showHome(menu)
	end)
	for i, mode in modes do
		menu.cards[i] = buildModeCard(menu, i, mode)
	end

	local parts: MenuPages.Parts = {
		slab = function(
			name: string,
			holderParent: Instance,
			text: string,
			kind: UiKit.ButtonKind,
			onPress: () -> (),
			hover: number?,
			quiet: boolean?
		): any
			return slab(menu, name, holderParent, text, kind, onPress, hover, quiet)
		end,
		corner = corner,
		inkStroke = inkStroke,
		soonTag = soonTag,
		bind = function(button: GuiButton, holder: Instance, quiet: boolean?)
			MenuMotion.bind(button, popScale(holder))
			button.Activated:Connect(function()
				pressed(menu, button, quiet)
			end)
		end,
	}
	-- A side page: its title, its own BACK and a body box as big as the page.
	local function sidePage(name: string, heading: string): Frame
		local page = empty(name, root)
		page.Size = UDim2.fromScale(1, 1)
		page.Visible = false
		menu.pages[name] = page
		local heading_ = UiKit.label("Title", page, 54)
		heading_.AnchorPoint = Vector2.new(0.5, 0)
		heading_.TextColor3 = Colors.Action
		heading_.Text = heading
		heading_.Rotation = -2
		local back = slab(menu, "Back", page, "BACK", "Secondary", function()
			MainMenu.showPage(menu, "Home")
		end)
		back.holder.AnchorPoint = Vector2.new(0, 1)
		menu.sideBacks[name] = back
		local body = empty("Body", page)
		body.AnchorPoint = Vector2.new(0.5, 0)
		return body
	end
	-- shortcut: skins are read once, when the menu is built. If they ever stream in later, rebuild the page then.
	local function findSkin(id: string): Model?
		local folder = ReplicatedStorage:FindFirstChild("Skins")
		local model = folder and folder:FindFirstChild(id)
		return if model and model:IsA("Model") then model else nil
	end
	menu.skinTiles, menu.skinStage = MenuPages.skins(
		parts,
		sidePage("Skins", "CHARACTERS"),
		SkinPickerModel.SKINS,
		findSkin,
		function(id)
			MainMenu.setSkin(menu, id)
			if callbacks.skinPicked then
				callbacks.skinPicked(id)
			end
		end
	)
	MainMenu.setSkin(menu, nil)
	menu.parts = parts
	menu.deckBody = sidePage("Deck", "DECK")
	if shop then
		local body = sidePage("Shop", "SHOP")
		body.ZIndex = 0 -- a whole room: BACK and the title stand before it
		menu.shopBody = body
		menu.shopSign = LunchScene.sign(menu.pages.Shop)
		local heading = menu.pages.Shop:FindFirstChild("Title") :: TextLabel
		heading.AnchorPoint = Vector2.new(0.5, 0.5)
		heading.TextColor3 = Colors.Text -- as on the modes' boards
		heading.Rotation = 0
	end

	-- The entry bar: one icon per page, built last so it draws over the pages. The page you are on is the gold,
	-- bigger entry, so colour is not the only sign.
	local tabs = empty("Tabs", root)
	tabs.AnchorPoint = Vector2.new(1, 0)
	tabs.Visible = false
	menu.tabs = tabs
	local entries = table.clone(TABS)
	if shop then
		table.insert(entries, SHOP_TAB)
	end
	menu.tabCount = #entries
	for i, entry in entries do
		local holder = empty(entry.icon, tabs)
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.Position = UDim2.fromScale((i - 0.5) / #entries, 0.5)
		holder.Size = UDim2.fromScale(1, 1)
		holder.SizeConstraint = Enum.SizeConstraint.RelativeYY
		local shadow = Instance.new("Frame")
		shadow.Name = "Shadow"
		shadow.BackgroundColor3 = Colors.Ink
		shadow.Position = UDim2.fromOffset(3, 5)
		shadow.Size = UDim2.fromScale(1, 1)
		shadow.Active = false
		corner(shadow, BLOCK_RADIUS)
		shadow.Parent = holder
		local tabFace = Instance.new("TextButton")
		tabFace.Name = "Button"
		tabFace.Text = ""
		tabFace.AutoButtonColor = false
		UiKit.paint(tabFace, Paint.White)
		tabFace.Size = UDim2.fromScale(1, 1)
		corner(tabFace, BLOCK_RADIUS)
		inkStroke(tabFace, UiStyle.Outline.Ui)
		tabFace.Parent = holder
		local icon = MenuIcons.add(tabFace, entry.icon)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.45) -- off the lip
		icon.Size = UDim2.fromScale(0.78, 0.78)
		parts.bind(tabFace, holder)
		tabFace.Activated:Connect(function()
			if entry.page == "Settings" then
				callbacks.settings()
				return
			elseif entry.page == "Packs" then
				MainMenu.openPacks(menu, tabFace)
				return
			elseif entry.page == "Modes" then
				MainMenu.play(menu)
				return
			end
			MainMenu.showPage(menu, entry.page :: PageName)
			if entry.page == "Skins" then
				callbacks.skins()
			end
		end)
		menu.tabFaces[entry.page] = tabFace
		if deckSoon and entry.page == "Deck" then
			icon.ImageColor3 = Colors.DisabledText
			local tag = soonTag(holder)
			tag.AnchorPoint = Vector2.new(0.5, 1)
			tag.Position = UDim2.fromScale(0.5, 1.06) -- on the bottom edge, as on a character that is SOON
			tag.Rotation = -4
			tag.Size = UDim2.fromOffset(62, 26) -- clear of the open page's bigger icon beside it
			table.insert(menu.deckSoon, popScale(tag))
		end
	end
	return menu
end

-- Marks `id`'s tile as picked, by the picker's own rule (#30): no pick yet, or a saved one that has no tile
-- ("Avatar", the old YOUR AVATAR), shows as the default skin (what #30's server half spawns them in).
function MainMenu.setSkin(menu: Menu, id: string?)
	local folder = ReplicatedStorage:FindFirstChild("Skins")
	local default = folder and folder:GetAttribute("DefaultSkin")
	local index = SkinPickerModel.chosen(id, if type(default) == "string" then default else nil, function(skin)
		for i, entry in SkinPickerModel.SKINS do
			if entry.id == skin then
				return menu.skinTiles[i].button.Interactable
			end
		end
		return false
	end, nil)
	local chosen = SkinPickerModel.SKINS[index].id
	if menu.skin == chosen then
		return -- shown already: don't pull the stage off the character being looked at
	end
	menu.skin = chosen
	for i, tile in menu.skinTiles do
		tile.picked.Visible = i == index and tile.button.Interactable
	end
	menu.skinStage.setPicked(index)
	-- The badge wears the picked character's face; the Roblox headshot shows only while no skin is in the game.
	menu.face.ImageTransparency = if menu.skinStage.setBadge(menu.face, index) then 1 else 0
end

-- Meme Mode renames the tier on the card the character holds.
function MainMenu.setMemeMode(menu: Menu, on: boolean)
	menu.memeMode = on
	MainMenu.setCard(menu, menu.cardInfo)
end

-- Shows or hides a mode card's NEW tag.
function MainMenu.setModeNew(menu: Menu, id: string, on: boolean)
	for _, card in menu.cards do
		local tag = if card.mode.id == id then card.button:FindFirstChild("New") else nil
		if tag and tag:IsA("GuiObject") then
			tag.Visible = on
		end
	end
end

-- A word's largest text: `least`, or this part of its box's width in real px, which is what the limit counts. Small
-- enough that no line breaks in two on an iPad or a monitor.
local function limitWord(word: Instance?, least: number, width: number, part: number)
	local limit = word and word:FindFirstChildOfClass("UITextSizeConstraint")
	if limit then
		limit.MaxTextSize = math.max(least, width * part)
	end
end

-- Places the mode cards and the parts in them for the page's size.
function MainMenu.layoutCards(menu: Menu)
	local row = MenuModel.cards(menu.design, MenuModel.layout(menu.compact == true), #menu.cards)
	local spots = MenuModel.card(row.size)
	local function put(object: GuiObject, spot: MenuModel.Rect)
		object.Position = UDim2.fromOffset(spot.position.X, spot.position.Y)
		object.Size = UDim2.fromOffset(spot.size.X, spot.size.Y)
	end
	for i, card in menu.cards do
		card.holder.Size = UDim2.fromOffset(row.size.X, row.size.Y)
		card.holder.Position = UDim2.new(0.5, row.xs[i], 0, row.y)
		local panel = card.button:FindFirstChild("Panel") :: Frame
		local name, detail =
			card.button:FindFirstChild("Name") :: TextLabel, panel:FindFirstChild("Detail") :: TextLabel
		put(name, spots.name)
		put(panel, spots.panel)
		put(panel:FindFirstChild("ArtWindow") :: Frame, spots.art)
		put(detail, spots.detail)
		put(card.play.holder, spots.play)
		card.play.holder.Position += UDim2.fromOffset(spots.play.size.X / 2, spots.play.size.Y / 2) -- its anchor is its middle
		local s = menu.scale.Scale
		limitWord(name, UiStyle.MinText, spots.name.size.X * s, 0.11) -- CAFETERIA CLASH is 8.6 text sizes wide
		limitWord(detail, UiStyle.MinText, spots.detail.size.X * s, 0.1) -- 6 PLAYERS · FIRST TO 3 is 9.6
		limitWord(card.play.button:FindFirstChild("Word"), 40, spots.play.size.X * s, 0.15)
	end
end

local function buildHeroCard(menu: Menu)
	menu.heroCard:ClearAllChildren()
	if menu.cardInfo then
		local card = UiKit.card(
			"Card",
			menu.heroCard,
			menu.cardInfo,
			{ compact = menu.compact == true, memeMode = menu.memeMode }
		)
		card.Size = UDim2.fromScale(1, 1)
	end
end

local DECK_HALF = 90 -- design px: half of the word DECK as a page title, and a little air

local function logoRest(menu: Menu): UDim2
	local margin = MenuModel.layout(menu.compact == true).back.position.X
	return UDim2.fromOffset(margin + menu.logoSize.X / 2, 8 + menu.logoSize.Y / 2)
end

-- Fits the design sizes to the safe area and picks the phone or wide layout.
-- `offset` is where the safe area starts in the full-screen gui.
function MainMenu.applyScale(menu: Menu, safeArea: Vector2, offset: Vector2?)
	local s = HudModel.scale(safeArea)
	menu.scale.Scale = s
	menu.root.Size = UDim2.fromScale(1 / s, 1 / s)
	local compact = MenuModel.compact(safeArea)
	local layout = MenuModel.layout(compact)
	local unit, centre = MenuModel.stage(safeArea)
	LunchScene.fit(menu.scene, centre + (offset or Vector2.zero), unit)
	LunchScene.placeTrays(menu.scene, MenuModel.trays(safeArea, menu.shopBody ~= nil))
	menu.stage.Position = UDim2.fromScale(0.5, 0.5) -- `centre`, without rounding it to a pixel twice
	menu.stage.Size = UDim2.fromOffset(16 * unit / s, 9 * unit / s)
	-- The corners get what the hanging boards leave: the logo on the left, the badge and SETTINGS on the right.
	local margin = layout.back.position.X -- every page keeps this far from the screen's sides
	local room = (centre.X - 3.95 * unit) / s - margin - 12
	local logoWidth = math.min(layout.logo.X, room)
	local logoSize = Vector2.new(logoWidth, logoWidth / 2)
	menu.logo.Size = UDim2.fromOffset(logoSize.X, logoSize.Y)
	menu.logoSize = logoSize
	if not menu.introRunning then
		-- Through the motion module, so a tween still carrying the logo to the old spot is replaced.
		MenuMotion.to(menu.logo, "Hover", { Position = UDim2.fromOffset(margin + logoSize.X / 2, 8 + logoSize.Y / 2) })
	end
	menu.badge.Position = UDim2.new(1, -margin, 0, 12)
	menu.badge.Size = UDim2.fromOffset(math.min(layout.badge.X, room), layout.badge.Y)
	local settings = menu.slabs.Settings.holder
	settings.Size = UDim2.fromOffset(math.min(layout.settings.X, room), layout.settings.Y)
	local settingsLimit = menu.slabs.Settings.button:FindFirstChildOfClass("UITextSizeConstraint")
	if settingsLimit then
		settingsLimit.MaxTextSize = layout.settings.Y * s / 2.4 -- real px, which UIScale doesn't touch: room for the gear
	end
	local settingsY = 12 + layout.badge.Y + 14
	settings.Position = UDim2.new(1, -margin - settings.Size.X.Offset / 2, 0, settingsY + layout.settings.Y / 2)
	menu.hint.Position = UDim2.new(1, -margin, 0, settingsY + layout.settings.Y + 14)
	menu.compact = compact
	menu.design = safeArea / s
	menu.news.Size = UDim2.fromOffset(layout.news.X, layout.news.Y)
	menu.news.Visible = menu.hasNews and layout.news.X > 0
	menu.heroCard.Visible = layout.heroCard.X > 0
	menu.heroCard.Size = UDim2.fromOffset(layout.heroCard.X, layout.heroCard.Y)
	menu.heroCard.Position = UDim2.fromScale(layout.heroX, 0.52)
	buildHeroCard(menu)
	local tabGap = if menu.shopBody then SHOP_TAB_GAP else TAB_GAP
	local tab, tabsWidth = layout.tab, menu.tabCount * layout.tab + (menu.tabCount - 1) * tabGap
	menu.tabs.Size = UDim2.fromOffset(tabsWidth, tab)
	menu.tabs.Position = UDim2.new(1, -margin, 0, layout.tabsY)
	-- BACK top-left on every page, level with the tabs; the deck page (#110) keeps it in its bottom row.
	local backSize = UDim2.fromOffset(layout.back.size.X, layout.back.size.Y)
	for _, back in { menu.back, menu.sideBacks.Skins, menu.sideBacks.Shop } do -- the last is nil without a shop
		back.holder.AnchorPoint = Vector2.zero
		back.holder.Position = UDim2.fromOffset(margin, layout.tabsY + (tab - layout.back.size.Y) / 2)
		back.holder.Size = backSize
	end
	menu.sideBacks.Deck.holder.Position = UDim2.new(0, margin, 1, -layout.back.position.Y)
	menu.sideBacks.Deck.holder.Size = backSize
	-- A page title goes from BACK to the tabs at most.
	local left = margin + layout.back.size.X + 16
	local width = math.clamp(menu.design.X - margin - tabsWidth - 16 - left, 0, layout.title.size.X)
	local modesTitle = menu.modes:FindFirstChild("Title") :: TextLabel
	modesTitle.AnchorPoint = Vector2.zero
	modesTitle.Position = UDim2.fromOffset(left, layout.tabsY + (tab - layout.title.size.Y) / 2)
	modesTitle.Size = UDim2.fromOffset(width, layout.title.size.Y)
	modesTitle.TextXAlignment = Enum.TextXAlignment.Left
	if menu.shopSign then
		local plate = math.min(width, tab * 2.1)
		local at = Vector2.new(left + plate / 2, layout.tabsY + tab / 2)
		LunchScene.hang(menu.shopSign, at, plate)
		local heading = menu.pages.Shop:FindFirstChild("Title") :: TextLabel
		heading.Position = UDim2.fromOffset(at.X, at.Y)
		heading.Size = UDim2.fromOffset(plate * 0.86, plate * 0.4)
	end
	-- The deck page's title stays where #110 has it: the middle on PC, the left edge on a phone and wherever the
	-- tabs leave no room for it, such as an iPad.
	local deckTitle = menu.pages.Deck:FindFirstChild("Title") :: TextLabel
	local deckLeft = compact or menu.design.X / 2 - margin - tabsWidth < DECK_HALF
	local deckX = if deckLeft then UDim.new(0, margin) else UDim.new(0.5, 0)
	deckTitle.AnchorPoint = Vector2.new(deckX.Scale, 0)
	deckTitle.Position = UDim2.new(deckX, UDim.new(0, layout.title.position.Y))
	deckTitle.Size = UDim2.fromOffset(layout.title.size.X, layout.title.size.Y)
	deckTitle.TextXAlignment = if deckLeft then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
	-- Characters uses the whole page: its heading over the grid, the body edge to edge.
	local skinsTitle = menu.pages.Skins:FindFirstChild("Title") :: TextLabel
	local skinsBody = menu.pages.Skins:FindFirstChild("Body") :: Frame
	skinsTitle.AnchorPoint = Vector2.zero
	skinsTitle.TextXAlignment = Enum.TextXAlignment.Left
	skinsTitle.Position = UDim2.fromScale(0.027, 0.21) -- level with the character's name on the right (MenuPages)
	skinsTitle.Size = UDim2.fromScale(0.34, 0.1)
	skinsBody.Position = UDim2.fromScale(0.5, 0)
	skinsBody.Size = UDim2.fromScale(1, 1)
	menu.deckBody.Position = UDim2.fromScale(0.5, 0) -- the deck builder places its own parts on the whole page
	menu.deckBody.Size = UDim2.fromScale(1, 1)
	if menu.shopBody then -- as the deck's: ShopPage places its own parts
		menu.shopBody.Position = UDim2.fromScale(0.5, 0)
		menu.shopBody.Size = UDim2.fromScale(1, 1)
	end
	MainMenu.layoutCards(menu)
end

-- The count comes from the server (#21); nil hides the pill.
function MainMenu.setBrainCells(menu: Menu, count: number?)
	menu.pill.Visible = count ~= nil
	menu.playerName.Position = UDim2.fromScale(0.04, if count then 0.08 else 0.29)
	if count then
		menu.pillText.Text = MenuModel.count(count)
	end
end

-- How many packs wait to be opened, from the server; none and not known yet show no badge.
function MainMenu.setPacks(menu: Menu, packs: number?)
	local count = packs or 0
	menu.packBadge.Visible = count > 0
	menu.packCount.Text = tostring(math.min(count, 99))
end

-- Who is playing: their display name and a headshot image (nil keeps the plain sky tile).
function MainMenu.setPlayer(menu: Menu, name: string, image: string?)
	menu.playerName.Text = name
	menu.face.Image = image or ""
end

-- The "What's new" panel; nil hides it. It never shows on the phone layout, where PLAY owns that corner.
function MainMenu.setNews(menu: Menu, title: string?, body: string?)
	menu.hasNews = title ~= nil
	menu.newsTitle.Text = title or ""
	menu.newsBody.Text = body or ""
	menu.news.Visible = menu.hasNews and MenuModel.layout(menu.compact == true).news.X > 0
end

-- Starts what moves by itself: the lunch counter and the logo's rock. Nothing starts under reduced motion.
function MainMenu.startIdle(menu: Menu)
	if MenuMotion.reduced or #menu.loops > 0 then
		return
	end
	menu.logo.Rotation = -1.5
	table.insert(menu.loops, MenuMotion.loop(menu.logo, 2.8, 0, { Rotation = 1.5 }))
	LunchScene.run(menu.scene, menu.gui.Enabled)
end

-- The "(A) SELECT" prompt: only gamepad players need it.
function MainMenu.setHint(menu: Menu, visible: boolean)
	menu.hint.Visible = visible
	menu.gamepad = visible
end

-- The card shown beside the character (the last one picked); nil shows none.
function MainMenu.setCard(menu: Menu, info: UiKit.CardInfo?)
	menu.cardInfo = info
	buildHeroCard(menu)
end

-- How see-through the wall-coloured layer over the counter is: the cards and characters stand out, the kitchen stays.
local WASH: { [PageName]: number } = { Home = 1, Modes = 1, Deck = 0.25, Skins = 0.25, Shop = 1 }
local OFF_LEFT, OFF_RIGHT, CENTRE = UDim2.fromScale(-1, 0), UDim2.fromScale(1, 0), UDim2.fromScale(0, 0)

local WORD_WAIT = 0.15 -- s into a pop: the picture is past 95 % of its size

-- Hides the words in something that pops in until they fit: text stops shrinking at its smallest size, so on a tiny
-- tray it would show cut off.
local function holdWords(parent: Instance, wait: number)
	local words: { TextLabel | TextButton } = {}
	for _, word in parent:GetDescendants() do
		if word:IsA("TextLabel") and word.Visible then
			word.Visible = false
			table.insert(words, word)
		elseif word:IsA("TextButton") and word.TextTransparency == 0 then
			word.TextTransparency = 1 -- the button itself stays: a gamepad may be on it
			table.insert(words, word)
		end
	end
	task.delay(wait, function()
		for _, word in words do
			if word:IsA("TextLabel") then
				word.Visible = true
			else
				word.TextTransparency = 0
			end
		end
	end)
end

-- Pops `items` in one after another from small.
local function popIn(items: { UIScale }, step: number)
	if MenuMotion.reduced then
		for _, scale in items do
			scale.Scale = 1
		end
		return
	end
	for i, delay in MenuModel.stagger(#items, step) do
		local scale = items[i]
		scale.Scale = 0.3
		holdWords(scale.Parent :: Instance, delay + WORD_WAIT)
		task.delay(delay, function()
			MenuMotion.to(scale, "Pop", { Scale = 1 })
		end)
	end
end

-- A gamepad's selection would stay on the button that just slid away (or was hidden by the intro).
local function followSelection(menu: Menu)
	if not menu.gamepad then
		return
	end
	menu.selected = MainMenu.firstButton(menu)
	local now = GuiService.SelectedObject
	if now and not now:IsDescendantOf(menu.gui) then
		return -- Settings or another screen opened over the menu, for example while the opening still loads
	end
	if menu.gui:FindFirstAncestorOfClass("PlayerGui") then -- the engine refuses a selection outside a PlayerGui
		GuiService.SelectedObject = menu.selected
	end
end

-- Home is leaving the screen: nothing on it stays hovered or held down.
local function letGo(menu: Menu)
	for name in menu.scene.buttons do
		local button = menu.slabs[name].button
		button.Visible = false -- MenuMotion.bind lets go when its button hides
		button.Visible = true
	end
	LunchScene.clearHovers(menu.scene)
end

-- Pages only ever swap with Home: Home leaves to the left as a page comes in from the right, and comes back
-- the same way. A hide only lands if that page is still the one that left (rapid taps end on the last ask).
function MainMenu.showPage(menu: Menu, name: PageName)
	if menu.page == name then
		return
	elseif name == "Deck" and #menu.deckSoon > 0 then
		for _, pop in menu.deckSoon do -- the press lands on SOON: that is why nothing opens
			pop.Scale = 1.35
			MenuMotion.to(pop, "Pop", { Scale = 1 })
		end
		return
	end
	local oldName = menu.page
	local old, new = menu.pages[oldName], menu.pages[name]
	menu.page = name
	new.Visible = true
	if oldName == "Home" then
		letGo(menu)
	end
	menu.skinStage.idle(name == "Skins" and not MenuMotion.reduced)
	menu.tabs.Visible = name ~= "Home"
	menu.badge.Visible = name == "Home" -- it sits where the tabs appear
	for page, face in menu.tabFaces do
		local soon = page == "Deck" and #menu.deckSoon > 0
		UiKit.paint(face, if soon then GREY elseif page == name then Paint.Yellow else Paint.White)
		face.Size = if page == name then UDim2.fromScale(1.12, 1.12) else UDim2.fromScale(1, 1)
		face.Position = if page == name then UDim2.fromScale(-0.06, -0.06) else UDim2.fromScale(0, 0)
	end
	if name ~= "Home" then
		new.Position = OFF_RIGHT
	end
	if oldName == "Shop" then
		LunchScene.run(menu.scene, not MenuMotion.reduced)
	end
	-- Both pages ride one tween, so they stay a screen apart and never draw over each other.
	MenuMotion.to(old, "SlideIn", { Position = if name == "Home" then OFF_RIGHT else OFF_LEFT }, function()
		if menu.page ~= oldName then
			if oldName == "Home" then
				letGo(menu) -- the pointer can meet another tray while they slide past
			end
			old.Visible = false
			if menu.page == "Shop" then
				LunchScene.run(menu.scene, false) -- nobody sees the counter behind the shop's room
			end
		end
	end)
	MenuMotion.to(new, "SlideIn", { Position = CENTRE })
	MenuMotion.to(menu.catcher, "SlideIn", { BackgroundTransparency = WASH[name] })
	if menu.callbacks.shop and (name == "Shop" or oldName == "Shop") then
		menu.callbacks.shop(name == "Shop")
	end
	followSelection(menu)
	if name == "Modes" then
		local scales = {}
		for i, card in menu.cards do
			scales[i] = card.scale
		end
		popIn(scales, 0.06)
	end
end

function MainMenu.showModes(menu: Menu)
	MainMenu.showPage(menu, "Modes")
end

-- PLAY, on the counter and among the page icons: with one mode open there is nothing to pick, so it starts.
function MainMenu.play(menu: Menu)
	if #menu.cards == 1 then
		menu.callbacks.play(menu.cards[1].mode.id)
	else
		MainMenu.showModes(menu)
	end
end

-- PACKS opens over the page you are on; closing it gives a gamepad back to `from`.
function MainMenu.openPacks(menu: Menu, from: GuiButton)
	if menu.page == "Home" then
		letGo(menu) -- or the cards would still fly from the tray when it closes
	end
	if menu.callbacks.packs then
		menu.callbacks.packs(from)
	end
end

function MainMenu.showHome(menu: Menu)
	MainMenu.showPage(menu, "Home")
end

-- The button a gamepad should start on for the page showing.
function MainMenu.firstButton(menu: Menu): GuiObject
	if menu.page == "Modes" then
		local card = menu.cards[1]
		return if card then card.play.button else menu.back.button
	elseif menu.page == "Skins" then
		for _, tile in menu.skinTiles do
			if tile.picked.Visible then
				return tile.button
			end
		end
		return menu.sideBacks.Skins.button -- every tile is still SOON
	elseif menu.page == "Deck" then
		return (menu.deckFirst and menu.deckFirst()) or menu.sideBacks.Deck.button
	elseif menu.page == "Shop" then
		return (menu.shopFirst and menu.shopFirst()) or menu.sideBacks.Shop.button
	end
	return menu.slabs.Play.button
end

local INTRO_HOLD = 1.1 -- s the logo holds centre stage before the buttons arrive, longer while pictures load

-- The opening: the logo pops in big at the centre, then settles into its corner as the buttons pop in.
-- Returns a function that jumps to the end (any tap or key skips, once the pictures are in). Under reduced motion it is
-- already the end.
function MainMenu.intro(menu: Menu): () -> ()
	local others = { menu.slabs.Play, menu.slabs.Deck, menu.slabs.Skins, menu.slabs.Packs, menu.slabs.Settings }
	if menu.slabs.Shop then
		table.insert(others, menu.slabs.Shop)
	end
	for _, card in menu.cards do
		table.insert(others, menu.slabs[card.mode.id])
	end
	local finished = false
	local function finish()
		if finished or menu.gui.Parent == nil then -- nothing left to finish once the menu is destroyed
			return
		end
		finished = true
		menu.introRunning = false
		-- Read the layout now, not when the intro began: the screen size can settle in between.
		local layout = MenuModel.layout(menu.compact == true)
		menu.heroCard.Visible = layout.heroCard.X > 0
		MenuMotion.to(menu.logo, "SlideIn", { Position = logoRest(menu) })
		MenuMotion.to(menu.logoScale, "SlideIn", { Scale = 1 })
		local scales = {}
		for i, s in others do
			s.holder.Visible = true
			scales[i] = s.scale
		end
		popIn(scales, 0.05)
		followSelection(menu)
	end
	if MenuMotion.reduced then
		finish()
		return finish
	end
	menu.introRunning = true
	for _, s in others do
		s.holder.Visible = false
	end
	menu.heroCard.Visible = false
	menu.logo.Position = UDim2.fromScale(0.5, 0.45)
	-- applyScale may still be moving it to its corner: only a newer tween stops that.
	MenuMotion.to(menu.logo, "Hover", { Position = menu.logo.Position })
	menu.logoScale.Scale = 0.3
	MenuMotion.to(menu.logoScale, "Pop", { Scale = 1.9 })
	task.delay(INTRO_HOLD, function()
		while not menu.loaded and menu.gui.Parent do
			task.wait()
		end
		finish()
	end)
	return function()
		if menu.loaded then
			finish()
		end
	end
end

function MainMenu.setVisible(menu: Menu, visible: boolean)
	LunchScene.run(menu.scene, visible and not MenuMotion.reduced and menu.page ~= "Shop")
	if not visible then
		letGo(menu)
	end
	menu.gui.Enabled = visible
	menu.edgeGui.Enabled = visible
	menu.skinStage.idle(visible and menu.page == "Skins" and not MenuMotion.reduced)
	if menu.callbacks.shop and menu.page == "Shop" then
		menu.callbacks.shop(visible)
	end
	for _, tween in menu.loops do
		if visible and not MenuMotion.reduced then
			tween:Play()
		else
			tween:Pause()
		end
	end
end

function MainMenu.destroy(menu: Menu)
	LunchScene.run(menu.scene, false)
	menu.gui:Destroy()
	menu.edgeGui:Destroy()
end

return MainMenu
