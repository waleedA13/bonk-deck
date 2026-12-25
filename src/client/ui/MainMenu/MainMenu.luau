--!strict
-- The main menu and mode picker (#52), built from UiKit pieces in the style sheet's colours. Home: tilted logo,
-- PLAY (the one yellow action), SKINS, SETTINGS, STORE (locked), the Brain Cells count and the player's skin.
-- PLAY slides to the mode picker: one card per MenuModel mode, the focused card grows and carries PLAY.
-- Sizes are design px from MenuModel.layout; one UIScale fits them to the screen (HudModel.scale, the HUD's).
-- Two guis: "MainMenu" (safe area, DisplayOrder 21) holds everything tappable; "MainMenuEdge" (full screen,
-- DisplayOrder 20) holds the dim and halftone dots. Nothing runs per frame: all motion is tweens (MenuMotion).
-- CHARACTERS, SETTINGS and STORE each open a side page (MenuPages). Anything locked is grey with a "SOON" tag,
-- so colour is never the only cue. Spec: tests/unit/client/ui/MainMenu/MainMenu.spec.luau

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local HudModel = require(script.Parent.Parent.HudModel)
local UiKit = require(script.Parent.Parent.UiKit)
local MenuIcons = require(script.Parent.MenuIcons)
local MenuModel = require(script.Parent.MenuModel)
local MenuMotion = require(script.Parent.MenuMotion)
local MenuPages = require(script.Parent.MenuPages)
local MenuTitle = require(script.Parent.MenuTitle)
local SkinPickerModel = require(script.Parent.Parent.SkinPicker.SkinPickerModel)

local MainMenu = {}

local Colors = UiStyle.Colors

export type Cue = "Hover" | "Press"
export type ButtonName = "Play" | "Deck" | "Skins" | "Settings" | "Store"

export type PageName = "Home" | "Modes" | "Deck" | "Skins" | "Store"

export type Callbacks = {
	play: (modeId: string) -> (),
	skins: () -> (), -- the Characters page opened
	settings: () -> (), -- SETTINGS pressed: the controller opens the shared Settings window (#18)
	skinPicked: ((id: string) -> ())?,
	sound: ((cue: Cue) -> ())?, -- the sound hook: silent until #23 adds licensed ids
}

type Slab = { holder: Frame, button: TextButton, scale: UIScale, soon: Frame? }
type ModeCard = { holder: Frame, button: TextButton, scale: UIScale, play: Slab?, mode: MenuModel.Mode }

export type Menu = {
	gui: ScreenGui,
	edgeGui: ScreenGui,
	root: Frame,
	scale: UIScale,
	home: Frame,
	modes: Frame,
	logo: Frame,
	logoView: ViewportFrame,
	clouds: { Frame },
	lit: ButtonName,
	hint: Frame,
	gamepad: boolean?, -- a gamepad is driving the menu: selection follows each page
	selected: GuiObject?, -- the button the gamepad was last sent to
	logoScale: UIScale,
	slabs: { [string]: Slab }, -- Play, Deck, Skins, Settings, Store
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
	hero: ViewportFrame,
	heroCard: Frame,
	cardInfo: UiKit.CardInfo?,
	title: TextLabel,
	back: Slab,
	cards: { ModeCard },
	focus: number,
	dots: { Frame },
	page: PageName,
	pages: { [string]: Frame },
	sideTitles: { TextLabel },
	sideBacks: { [string]: Slab },
	bodies: { Frame },
	skinTiles: { MenuPages.SkinTile },
	skinStage: MenuPages.SkinStage,
	skin: string,
	store: MenuPages.Store,
	parts: MenuPages.Parts, -- the page builders, for pages drawn outside this module (the deck builder, #110)
	deckBody: Frame, -- the DECK page's body: DeckBuilder draws into it (#110)
	deckFirst: (() -> GuiObject?)?, -- where a gamepad starts on the DECK page, set by whoever draws it
	memeMode: boolean, -- the SettingMemeMode attribute, which names the tier on the hero card
	tabs: Frame, -- the icon tabs across the top of every page but Home
	tabFaces: { [string]: TextButton }, -- by the page each one opens
	compact: boolean?,
	titleLeft: boolean?, -- page titles sit top left, clear of the page icons
	introRunning: boolean, -- while true the intro owns the logo's position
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
	local word = UiKit.label("Word", tag, 22)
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

local PIXEL_RADIUS = UDim.new(0, 6)
local PIXEL_FONT = Font.fromEnum(Enum.Font.Arcade)

-- One pixel font for every word the menu draws.
local function pixelText(root: Instance)
	for _, object in root:GetDescendants() do
		if object:IsA("TextLabel") or object:IsA("TextButton") then
			(object :: any).FontFace = PIXEL_FONT -- the type checker can't assign through the two-class union
		end
	end
end

-- Settings is no page: its tab opens the shared Settings window over the menu.
local TABS: { { icon: MenuIcons.Name, page: PageName | "Settings" } } = {
	{ icon = "Home", page = "Home" },
	{ icon = "Play", page = "Modes" },
	{ icon = "Cards", page = "Deck" },
	{ icon = "Characters", page = "Skins" },
	{ icon = "Settings", page = "Settings" },
	{ icon = "Store", page = "Store" },
}
local TAB_GAP = 14

local CREAM = UiStyle.World.CreamFloor -- every menu button's face; gold (Colors.Action) marks the chosen one

local ICONS: { [string]: MenuIcons.Name } =
	{ PLAY = "Play", DECK = "Cards", CHARACTERS = "Characters", SETTINGS = "Settings", STORE = "Store", BACK = "Back" }

-- The icon takes the left `share` of a button and the word the rest, so neither covers the other.
local function placeIcon(button: Instance, share: number, size: number)
	local inner = 1 - share -- what the padding leaves: positions and sizes below are shares of that
	local padding = button:FindFirstChildOfClass("UIPadding")
	if padding then
		padding.PaddingLeft = UDim.new(share, 0)
	end
	-- The shine still spans the whole block, not just the padded part.
	local shine = button:FindFirstChild("Shine") :: Frame
	shine.Position = UDim2.fromScale((0.5 - share) / inner, 0)
	shine.Size = UDim2.new(1 / inner, -14, 0, 5)
	local icon = button:FindFirstChild("Icon") :: ImageLabel
	icon.Position = UDim2.fromScale((0.1 - share) / inner, 0.5) -- a tenth in from the block's left edge
	icon.Size = UDim2.fromScale(size, size)
end

-- A kit button on a hard ink shadow, in a centred holder whose UIScale carries hover, press and pop.
local function slab(
	menu: Menu,
	name: string,
	parent: Instance,
	text: string,
	kind: UiKit.ButtonKind,
	onPress: () -> (),
	word: boolean?,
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
	corner(shadow, PIXEL_RADIUS)
	shadow.Parent = holder
	local button: TextButton
	button = UiKit.button("Button", holder, text, kind, function()
		pressed(menu, button, quiet)
		onPress()
	end)
	button.Size = UDim2.fromScale(1, 1)
	-- The arcade look: every menu button is the same square cream block with ink pixel words, a pale shine
	-- along the top and the kit's darker lip along the bottom. Gold marks only what is chosen or open.
	button.BackgroundColor3 = CREAM
	button.TextColor3 = Colors.Ink
	button.FontFace = PIXEL_FONT
	local round = button:FindFirstChildOfClass("UICorner")
	if round then
		round.CornerRadius = PIXEL_RADIUS
	end
	local shine = Instance.new("Frame")
	shine.Name = "Shine"
	shine.BackgroundColor3 = UiStyle.World.RubberYellow
	shine.BorderSizePixel = 0
	shine.AnchorPoint = Vector2.new(0.5, 0)
	shine.Position = UDim2.fromScale(0.5, 0)
	shine.Size = UDim2.new(1, -14, 0, 5)
	shine.Active = false
	shine.Parent = button
	if word then
		-- A home screen button: the chosen one (hovered or focused, PLAY at first) turns gold.
		local function lit()
			local old = menu.slabs[menu.lit]
			if old and old.button ~= button then
				old.button.BackgroundColor3 = CREAM
			end
			menu.lit = name :: ButtonName
			button.BackgroundColor3 = Colors.Action
		end
		button.MouseEnter:Connect(lit)
		button.SelectionGained:Connect(lit)
		if name == "Play" then
			button.BackgroundColor3 = Colors.Action
		end
	end
	local iconName = ICONS[text]
	if iconName then
		local icon = MenuIcons.add(button, iconName :: MenuIcons.Name)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		placeIcon(button, 0.2, 1.3)
		icon.Rotation = -6
		icon.ZIndex = 2
	end
	local scale = popScale(holder)
	MenuMotion.bind(button, scale, function()
		if menu.callbacks.sound then
			menu.callbacks.sound("Hover")
		end
	end, hover)
	return { holder = holder, button = button, scale = scale, soon = nil }
end

local function buildModeCard(menu: Menu, index: number, mode: MenuModel.Mode): ModeCard
	local holder = empty(mode.id, menu.modes)
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Rotation = if index % 2 == 1 then -2 else 2
	local shadow = Instance.new("Frame")
	shadow.Name = "Shadow"
	shadow.BackgroundColor3 = Colors.Ink
	shadow.Position = UDim2.fromOffset(6, 8)
	shadow.Size = UDim2.fromScale(1, 1)
	shadow.Active = false
	corner(shadow, UiKit.CARD_RADIUS)
	shadow.Parent = holder

	local card = Instance.new("TextButton")
	card.Name = "Card"
	card.Text = ""
	card.AutoButtonColor = false
	card.BackgroundColor3 = if mode.enabled then (UiStyle.World :: any)[mode.color] else Colors.Disabled
	card.Size = UDim2.fromScale(1, 1)
	card.Interactable = mode.enabled
	corner(card, UiKit.CARD_RADIUS)
	inkStroke(card, UiStyle.Outline.CardFrame)
	card.Parent = holder

	local name = UiKit.label("Name", card, 30)
	name.AnchorPoint = Vector2.new(0.5, 0)
	name.Position = UDim2.fromScale(0.5, 0.03)
	name.Size = UDim2.fromScale(0.92, 0.14)
	name.Text = mode.name

	local art = Instance.new("Frame")
	art.Name = "ArtWindow"
	art.BackgroundColor3 = Color3.new(1, 1, 1)
	art.AnchorPoint = Vector2.new(0.5, 0)
	art.Position = UDim2.fromScale(0.5, 0.19)
	art.Size = UDim2.fromScale(0.8, 0.36)
	art.Active = false
	corner(art, UDim.new(0, 4))
	inkStroke(art, UiStyle.Outline.ArtWindow)
	art.Parent = card
	local picture = MenuIcons.mode(art, mode.id)
	picture.AnchorPoint = Vector2.new(0.5, 0.5)
	picture.Position = UDim2.fromScale(0.5, 0.5)
	picture.Size = UDim2.fromScale(0.92, 0.92) -- RelativeYY: square, 92 % of the window's height

	local detail = UiKit.label("Detail", card, 20)
	detail.AnchorPoint = Vector2.new(0.5, 0)
	detail.Position = UDim2.fromScale(0.5, 0.56)
	detail.Size = UDim2.fromScale(0.92, 0.16)
	detail.TextWrapped = true -- the phone card is too narrow for the line: it takes two rows there
	detail.Text = mode.detail

	local scale = popScale(holder)
	local entry: ModeCard = { holder = holder, button = card, scale = scale, play = nil, mode = mode }
	if mode.enabled then
		local play = slab(menu, "Play", card, "PLAY", "Primary", function()
			menu.callbacks.play(mode.id)
		end)
		play.holder.Position = UDim2.fromScale(0.5, 0.84)
		play.holder.Size = UDim2.fromScale(0.84, 0.22)
		entry.play = play
		if mode.newUntil then
			soonTag(card, "NEW").Visible = false -- the controller shows it from the Player attribute
		end
		MenuMotion.bind(card, scale, nil)
		card.Activated:Connect(function()
			if menu.focus == index then
				pressed(menu, card)
				menu.callbacks.play(mode.id)
			else
				MainMenu.focusMode(menu, index)
			end
		end)
	else
		-- Where PLAY would be, so it never covers the mode's name.
		local tag = soonTag(card)
		tag.AnchorPoint = Vector2.new(0.5, 0.5)
		tag.Position = UDim2.fromScale(0.5, 0.84)
	end
	return entry
end

function MainMenu.new(parent: Instance, modes: { MenuModel.Mode }, callbacks: Callbacks): Menu
	local edgeGui = Instance.new("ScreenGui")
	edgeGui.Name = "MainMenuEdge"
	edgeGui.ResetOnSpawn = false
	edgeGui.ScreenInsets = Enum.ScreenInsets.None
	edgeGui.IgnoreGuiInset = true
	edgeGui.DisplayOrder = 20
	edgeGui.Parent = parent
	local onMap = MenuModel.shot(Workspace:FindFirstChild(MenuModel.mapName())) ~= nil
	local clouds = if onMap then {} else MenuTitle.backdrop(edgeGui)
	local dim = Instance.new("Frame")
	dim.Name = "Dim"
	dim.BackgroundColor3 = Colors.Ink
	dim.BorderSizePixel = 0
	dim.BackgroundTransparency = if onMap then MenuModel.DIM_HOME else 1
	dim.Size = UDim2.fromScale(1, 1)
	dim.Active = true -- taps on the menu's empty space never reach the world behind it
	dim.Parent = edgeGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "MainMenu"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 21
	gui.Parent = parent
	-- Counter-sized by 1 / scale in applyScale so it stays exactly the safe area (same as the HUD's root).
	local root = empty("Root", gui)
	root.Size = UDim2.fromScale(1, 1)
	local scale = Instance.new("UIScale")
	scale.Parent = root

	local home = empty("Home", root)
	home.Size = UDim2.fromScale(1, 1)
	local modesPage = empty("Modes", root)
	modesPage.Size = UDim2.fromScale(1, 1)
	modesPage.Visible = false

	local hero = Instance.new("ViewportFrame")
	hero.Name = "Hero"
	hero.BackgroundTransparency = 1
	hero.AnchorPoint = Vector2.new(0.5, 1)
	hero.Ambient = Color3.new(1, 1, 1)
	hero.LightColor = Color3.new(1, 1, 1)
	hero.Active = false
	hero.Parent = home
	local heroCard = empty("HeroCard", home)
	heroCard.AnchorPoint = Vector2.new(0.5, 0.5)
	heroCard.Rotation = 9

	local logo, logoView = MenuTitle.logo(home)
	local logoScale = popScale(logo)
	local hint = MenuTitle.hint(home)

	-- The player badge, top-right: who you are and what you have. Headshot and name come from setPlayer.
	local badge = UiKit.panel("Badge", home)
	badge.AnchorPoint = Vector2.new(1, 0)
	badge.Position = UDim2.new(1, -16, 0, 12)
	badge.BackgroundTransparency = 0
	badge.BackgroundColor3 = CREAM -- the menu's cream block, with ink words
	inkStroke(badge, UiStyle.Outline.Ui)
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
	local playerName = UiKit.label("Name", badge, 26)
	playerName.TextXAlignment = Enum.TextXAlignment.Right
	playerName.TextColor3 = Colors.Ink
	playerName.Position = UDim2.fromScale(0.04, 0.08)
	playerName.Size = UDim2.fromScale(0.64, 0.42)
	local pill = empty("BrainCells", badge)
	pill.Position = UDim2.fromScale(0.04, 0.52)
	pill.Size = UDim2.fromScale(0.64, 0.42)
	pill.Visible = false -- shown once a real count arrives (setBrainCells): never a local guess
	local pillName = UiKit.label("Name", pill, 18)
	pillName.TextXAlignment = Enum.TextXAlignment.Right
	pillName.Size = UDim2.fromScale(0.64, 1)
	pillName.TextWrapped = false
	pillName.Text = "BRAIN CELLS"
	pillName.TextColor3 = Colors.Ink
	local pillText = UiKit.label("Count", pill, 28)
	pillText.TextColor3 = Colors.Ink -- gold would vanish on cream
	for _, word in { playerName, pillName, pillText } do
		-- No ink outline on ink pixel letters: it fills the gaps and smears them into blobs.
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

	local menu: Menu = {
		gui = gui,
		edgeGui = edgeGui,
		root = root,
		scale = scale,
		home = home,
		modes = modesPage,
		logo = logo,
		logoView = logoView,
		clouds = clouds,
		lit = "Play",
		hint = hint,
		logoScale = logoScale,
		slabs = {} :: any,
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
		hero = hero,
		heroCard = heroCard,
		cardInfo = nil,
		title = title,
		back = nil :: any,
		cards = {},
		focus = MenuModel.defaultMode(modes),
		dots = dots,
		page = "Home",
		pages = { Home = home, Modes = modesPage },
		sideTitles = {},
		sideBacks = {},
		bodies = {},
		skinTiles = {},
		skinStage = nil :: any, -- set below, once the pages are built
		skin = "",
		store = nil :: any, -- set below, once the pages are built
		parts = nil :: any,
		deckBody = nil :: any,
		deckFirst = nil,
		memeMode = true,
		tabs = nil :: any, -- set below, once the pages are built
		tabFaces = {},
		compact = nil,
		introRunning = false,
		callbacks = callbacks,
	}

	menu.slabs.Play = slab(menu, "Play", home, "PLAY", "Primary", function()
		MainMenu.showModes(menu)
	end, true)
	menu.slabs.Deck = slab(menu, "Deck", home, "DECK", "Secondary", function()
		MainMenu.showPage(menu, "Deck")
	end, true)
	menu.slabs.Skins = slab(menu, "Skins", home, "CHARACTERS", "Secondary", function()
		MainMenu.showPage(menu, "Skins")
		callbacks.skins()
	end, true)
	menu.slabs.Settings = slab(menu, "Settings", home, "SETTINGS", "Secondary", function()
		callbacks.settings()
	end, true)
	menu.slabs.Store = slab(menu, "Store", home, "STORE", "Secondary", function()
		MainMenu.showPage(menu, "Store")
	end, true)
	menu.back = slab(menu, "Back", modesPage, "BACK", "Secondary", function()
		MainMenu.showHome(menu)
	end)
	menu.back.holder.AnchorPoint = Vector2.new(0, 1)
	for i, mode in modes do
		menu.cards[i] = buildModeCard(menu, i, mode)
	end
	MainMenu.focusMode(menu, menu.focus)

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
			return slab(menu, name, holderParent, text, kind, onPress, nil, hover, quiet)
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
	-- A side page: its title, its own BACK and a body box that applyScale sizes for PC or phone.
	local function sidePage(name: string, heading: string): Frame
		local page = empty(name, root)
		page.Size = UDim2.fromScale(1, 1)
		page.Visible = false
		menu.pages[name] = page
		local heading_ = UiKit.label("Title", page, 54)
		heading_.AnchorPoint = Vector2.new(0.5, 0)
		heading_.TextColor3 = Colors.Action
		heading_.Text = heading
		table.insert(menu.sideTitles, heading_)
		local back = slab(menu, "Back", page, "BACK", "Secondary", function()
			MainMenu.showPage(menu, "Home")
		end)
		back.holder.AnchorPoint = Vector2.new(0, 1)
		menu.sideBacks[name] = back
		local body = empty("Body", page)
		body.AnchorPoint = Vector2.new(0.5, 0)
		table.insert(menu.bodies, body)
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
	menu.store = MenuPages.store(parts, sidePage("Store", "STORE"), MenuModel.SHELVES)
	menu.parts = parts
	menu.deckBody = sidePage("Deck", "DECK")

	-- The entry bar: one icon per page, built last so it draws over the pages. The page you are on is the gold,
	-- bigger entry, so colour is not the only sign.
	local tabs = empty("Tabs", root)
	tabs.AnchorPoint = Vector2.new(1, 0)
	tabs.Visible = false
	menu.tabs = tabs
	for i, entry in TABS do
		local holder = empty(entry.icon, tabs)
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.Position = UDim2.fromScale((i - 0.5) / #TABS, 0.5)
		holder.Size = UDim2.fromScale(1, 1)
		holder.SizeConstraint = Enum.SizeConstraint.RelativeYY
		local shadow = Instance.new("Frame")
		shadow.Name = "Shadow"
		shadow.BackgroundColor3 = Colors.Ink
		shadow.Position = UDim2.fromOffset(3, 5)
		shadow.Size = UDim2.fromScale(1, 1)
		shadow.Active = false
		corner(shadow, PIXEL_RADIUS)
		shadow.Parent = holder
		local tabFace = Instance.new("TextButton")
		tabFace.Name = "Button"
		tabFace.Text = ""
		tabFace.AutoButtonColor = false
		tabFace.BackgroundColor3 = Colors.Text
		tabFace.Size = UDim2.fromScale(1, 1)
		corner(tabFace, PIXEL_RADIUS)
		inkStroke(tabFace, UiStyle.Outline.Ui)
		tabFace.Parent = holder
		local icon = MenuIcons.add(tabFace, entry.icon)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.Size = UDim2.fromScale(0.82, 0.82)
		parts.bind(tabFace, holder)
		tabFace.Activated:Connect(function()
			if entry.page == "Settings" then
				callbacks.settings()
				return
			end
			MainMenu.showPage(menu, entry.page :: PageName)
			if entry.page == "Skins" then
				callbacks.skins()
			end
		end)
		menu.tabFaces[entry.page] = tabFace
	end
	pixelText(gui)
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

-- Greys a home button out with a "SOON" tag, or opens it again.
function MainMenu.setButtonEnabled(menu: Menu, name: ButtonName, enabled: boolean)
	local s = menu.slabs[name]
	UiKit.setEnabled(s.button, enabled)
	if enabled and s.soon then
		s.soon:Destroy()
		s.soon = nil
	elseif not enabled and not s.soon then
		s.soon = soonTag(s.holder)
	end
end

-- The focused card grows and shows its PLAY; the others shrink back.
-- Shows or hides a mode card's NEW tag.
function MainMenu.setModeNew(menu: Menu, id: string, on: boolean)
	for _, card in menu.cards do
		local tag = if card.mode.id == id then card.button:FindFirstChild("New") else nil
		if tag and tag:IsA("GuiObject") then
			tag.Visible = on
		end
	end
end

function MainMenu.focusMode(menu: Menu, index: number)
	menu.focus = index
	for i, card in menu.cards do
		local focused = i == index
		if card.play then
			card.play.holder.Visible = focused
		end
		card.holder.ZIndex = if focused then 2 else 1
	end
	MainMenu.layoutCards(menu)
end

-- Card sizes follow focus through Size, not the pop UIScale, so hover and press still spring on top of it.
function MainMenu.layoutCards(menu: Menu)
	local layout = MenuModel.layout(menu.compact == true)
	local count = #menu.cards
	for i, card in menu.cards do
		local s = if i == menu.focus then MenuModel.FOCUS_SCALE else MenuModel.REST_SCALE
		local size = layout.card * s
		local goal = {
			Size = UDim2.fromOffset(size.X, size.Y),
			Position = UDim2.new(
				0.5,
				layout.rowShift + (i - (count + 1) / 2) * layout.cardGap,
				0,
				layout.cardTop + layout.card.Y * MenuModel.FOCUS_SCALE / 2
			),
		}
		if menu.page == "Modes" then
			MenuMotion.to(card.holder, "Hover", goal)
		else
			card.holder.Size, card.holder.Position = goal.Size, goal.Position
		end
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
		pixelText(card)
	end
end

local function logoRest(layout: MenuModel.Layout): UDim2
	local logo = layout.logo
	return UDim2.new(0.5, logo.position.X, 0, logo.position.Y + logo.size.Y / 2)
end

-- Fits the design sizes to the safe area and picks the phone or wide layout.
function MainMenu.applyScale(menu: Menu, safeArea: Vector2)
	local s = HudModel.scale(safeArea)
	menu.scale.Scale = s
	menu.root.Size = UDim2.fromScale(1 / s, 1 / s)
	local compact = MenuModel.compact(safeArea)
	local layout = MenuModel.layout(compact)
	-- The layout packs the word list right under the logo for the shortest screen. On a taller one the list
	-- drops most of the spare height, so it sits in the lower middle with open sky around the logo.
	local store = layout.buttons.Store
	local drop = math.max(0, safeArea.Y / s - (store.position.Y + store.size.Y) - 24) * 0.7
	for name, rect in layout.buttons :: { [string]: MenuModel.Rect } do
		local holder = menu.slabs[name :: ButtonName].holder
		holder.Size = UDim2.fromOffset(rect.size.X, rect.size.Y)
		holder.Position = UDim2.new(0.5, rect.position.X, 0, rect.position.Y + rect.size.Y / 2 + drop)
	end
	-- The page icons take the top right, so page titles move to the top left where a centred one would run into them:
	-- on phones, and on squarer screens such as an iPad.
	local tab = if compact then 60 else 64 -- 60 design px is 45 px on the smallest phone
	local tabsWidth = #TABS * tab + (#TABS - 1) * TAB_GAP
	local besideTabs = safeArea.X / s / 2 - layout.back.position.X - tabsWidth
	local titleLeft = compact or besideTabs < MenuModel.TITLE_HALF
	if compact == menu.compact and titleLeft == menu.titleLeft then
		return
	end
	menu.compact, menu.titleLeft = compact, titleLeft
	menu.logo.Size = UDim2.fromOffset(layout.logo.size.X, layout.logo.size.Y)
	if not menu.introRunning then
		-- Through the motion module, so a tween still carrying the logo to the old spot is replaced.
		MenuMotion.to(menu.logo, "Hover", { Position = logoRest(layout) })
	end
	menu.badge.Size = UDim2.fromOffset(layout.badge.X, layout.badge.Y)
	menu.news.Size = UDim2.fromOffset(layout.news.X, layout.news.Y)
	menu.news.Visible = menu.hasNews and layout.news.X > 0
	menu.hero.Visible, menu.heroCard.Visible = layout.hero.X > 0, layout.hero.X > 0
	menu.hero.Size = UDim2.fromOffset(layout.hero.X, layout.hero.Y)
	menu.hero.Position = UDim2.fromScale(layout.heroX, 1)
	menu.heroCard.Size = UDim2.fromOffset(layout.heroCard.X, layout.heroCard.Y)
	menu.heroCard.Position = UDim2.new(layout.heroX, layout.hero.X * 0.42, 0.52, 0)
	buildHeroCard(menu)
	local function placeTitle(heading: TextLabel)
		heading.AnchorPoint = Vector2.new(if titleLeft then 0 else 0.5, 0)
		heading.Position = UDim2.new(
			if titleLeft then 0 else 0.5,
			if titleLeft then layout.back.position.X else 0,
			0,
			layout.title.position.Y
		)
		heading.Size = UDim2.fromOffset(layout.title.size.X, layout.title.size.Y)
		heading.TextXAlignment = if titleLeft then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
	end
	placeTitle(menu.title)
	menu.tabs.Size = UDim2.fromOffset(tabsWidth, tab)
	menu.tabs.Position = UDim2.new(1, -layout.back.position.X, 0, if compact then 2 else layout.back.position.Y)
	menu.back.holder.Size = UDim2.fromOffset(layout.back.size.X, layout.back.size.Y)
	menu.back.holder.Position = UDim2.new(0, layout.back.position.X, 1, -layout.back.position.Y)
	for _, heading in menu.sideTitles do
		placeTitle(heading)
	end
	-- BACK is a short button on a phone: a smaller arrow with more room, or it covers the B.
	local iconShare, iconSize = if compact then 0.3 else 0.2, if compact then 1 else 1.3
	placeIcon(menu.back.button, iconShare, iconSize)
	for _, back in menu.sideBacks do
		back.holder.Size = menu.back.holder.Size
		back.holder.Position = menu.back.holder.Position
		placeIcon(back.button, iconShare, iconSize)
	end
	for _, body in menu.bodies do
		body.Size = UDim2.fromOffset(layout.body.X, layout.body.Y)
		body.Position = UDim2.new(0.5, 0, 0, layout.bodyTop)
	end
	-- Characters uses the whole page: BACK top-left, its heading over the grid, the body edge to edge.
	local skinsBack, skinsTitle, skinsBody = menu.sideBacks.Skins.holder, menu.sideTitles[1], menu.bodies[1]
	skinsBack.AnchorPoint = Vector2.zero
	skinsBack.Position = UDim2.fromOffset(layout.back.position.X, layout.back.position.Y)
	skinsTitle.AnchorPoint = Vector2.zero
	skinsTitle.Position = UDim2.fromScale(0.035, 0.215)
	skinsTitle.Size = UDim2.fromScale(0.34, 0.1)
	skinsTitle.TextXAlignment = Enum.TextXAlignment.Left
	skinsBody.Position = UDim2.fromScale(0.5, 0)
	skinsBody.Size = UDim2.fromScale(1, 1)
	menu.deckBody.Position = UDim2.fromScale(0.5, 0) -- the deck builder places its own parts on the whole page
	menu.deckBody.Size = UDim2.fromScale(1, 1)
	menu.sideBacks.Store.holder.AnchorPoint = Vector2.new(0, 1) -- the PC corner, unless the phone moves it below
	-- On a phone the Store's BACK moves top-left (as on Characters), with STORE beside it, and the body takes
	-- the height down to the bottom, so its cards stay big enough to read.
	if compact then
		local storeBack = menu.sideBacks.Store.holder
		storeBack.AnchorPoint = Vector2.zero
		storeBack.Position = UDim2.fromOffset(layout.back.position.X, layout.back.position.Y)
		local storeTitle = menu.pages.Store:FindFirstChild("Title") :: TextLabel
		storeTitle.Position =
			UDim2.fromOffset(layout.back.position.X + layout.back.size.X + 16, layout.title.position.Y)
		local storeBody = menu.pages.Store:FindFirstChild("Body") :: Frame
		local room = safeArea.Y / s - layout.bodyTop - 12
		storeBody.Size = UDim2.fromOffset(layout.body.X, math.max(layout.body.Y, room))
	end
	menu.store.fit(compact)
	MainMenu.layoutCards(menu)
end

-- The count comes from the server (#21); nil hides the pill.
function MainMenu.setBrainCells(menu: Menu, count: number?)
	menu.pill.Visible = count ~= nil
	if count then
		menu.pillText.Text = MenuModel.count(count)
	end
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

-- Starts the idle effect: the held card bobs. It is an
-- engine-run tween (no per-frame Luau). Nothing starts under reduced motion.
-- shortcut: turning reduced motion on mid-session leaves running loops playing, restart them on that signal
-- if players report it.
function MainMenu.startIdle(menu: Menu)
	if MenuMotion.reduced or #menu.loops > 0 then
		return
	end
	-- The logo rocks a little and the clouds drift a little, each at its own pace.
	menu.logo.Rotation = -1.5
	table.insert(menu.loops, MenuMotion.loop(menu.logo, 2.8, 0, { Rotation = 1.5 }))
	for i, cloud in menu.clouds do
		local to = cloud.Position + UDim2.fromScale(0.05, 0)
		table.insert(menu.loops, MenuMotion.loop(cloud, 9 + i * 2, 0, { Position = to }))
	end
end

-- The map arrived after the menu was built (a late load, or streamed in): drop the drawn sky and dim the map instead.
function MainMenu.useMap(menu: Menu)
	local sky = menu.edgeGui:FindFirstChild("Sky")
	if not sky then
		return
	end
	sky:Destroy()
	for _, cloud in menu.clouds do
		cloud:Destroy()
	end
	menu.clouds = {}
	local dim = menu.edgeGui:FindFirstChild("Dim") :: Frame
	dim.BackgroundTransparency = if menu.page == "Home" then MenuModel.DIM_HOME else MenuModel.DIM_PAGE
end

-- Puts a weapon model behind the logo's words (nil: none). The controller finds the model in the place.
function MainMenu.setLogoModel(menu: Menu, model: Model?)
	MenuTitle.setModel(menu.logoView, model)
end

-- The bottom-right "(A) SELECT" prompt: only gamepad players need it.
function MainMenu.setHint(menu: Menu, visible: boolean)
	menu.hint.Visible = visible
	menu.gamepad = visible
end

-- The card shown beside the character (the last one picked); nil shows none.
function MainMenu.setCard(menu: Menu, info: UiKit.CardInfo?)
	menu.cardInfo = info
	buildHeroCard(menu)
end

-- Shows a still copy of the player's character. A ViewportFrame with nothing moving in it draws once.
function MainMenu.setHero(menu: Menu, character: Model?)
	menu.hero:ClearAllChildren()
	if not character then
		return
	end
	local archivable = character.Archivable
	character.Archivable = true
	local copy = character:Clone()
	character.Archivable = archivable
	if not copy then
		return
	end
	for _, item in copy:GetDescendants() do
		if item:IsA("LuaSourceContainer") or item:IsA("ForceField") then
			item:Destroy()
		end
	end
	copy:PivotTo(CFrame.new()) -- frozen in the pose it was copied in: nothing simulates in a ViewportFrame
	copy.Parent = menu.hero
	-- Cameras don't replicate into PlayerGui, so the menu makes its own. Characters face -Z: look from the front.
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.CFrame = CFrame.lookAt(Vector3.new(-3.6, 1.4, -13.5), Vector3.new(0, -0.1, 0))
	camera.Parent = menu.hero
	menu.hero.CurrentCamera = camera
end

local OFF_LEFT, OFF_RIGHT, CENTRE = UDim2.fromScale(-1, 0), UDim2.fromScale(1, 0), UDim2.fromScale(0, 0)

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
	if menu.gui:FindFirstAncestorOfClass("PlayerGui") then -- the engine refuses a selection outside a PlayerGui
		GuiService.SelectedObject = menu.selected
	end
end

-- Pages only ever swap with Home: Home leaves to the left as a page comes in from the right, and comes back
-- the same way. A hide only lands if that page is still the one that left (rapid taps end on the last ask).
function MainMenu.showPage(menu: Menu, name: PageName)
	if menu.page == name then
		return
	end
	local oldName = menu.page
	local old, new = menu.pages[oldName], menu.pages[name]
	menu.page = name
	new.Visible = true
	menu.skinStage.idle(name == "Skins" and not MenuMotion.reduced)
	menu.tabs.Visible = name ~= "Home"
	menu.badge.Visible = name == "Home" -- it sits where the tabs appear
	local dim = menu.edgeGui:FindFirstChild("Dim") :: Frame
	if dim.BackgroundTransparency < 1 then -- the map is the backdrop
		local goal = if name == "Home" then MenuModel.DIM_HOME else MenuModel.DIM_PAGE
		MenuMotion.to(dim, "SlideIn", { BackgroundTransparency = goal })
	end
	for page, face in menu.tabFaces do
		face.BackgroundColor3 = if page == name then Colors.Action else Colors.Text
		face.Size = if page == name then UDim2.fromScale(1.12, 1.12) else UDim2.fromScale(1, 1)
		face.Position = if page == name then UDim2.fromScale(-0.06, -0.06) else UDim2.fromScale(0, 0)
	end
	if name ~= "Home" then
		new.Position = OFF_RIGHT
	end
	-- Both pages ride one tween, so they stay a screen apart and never draw over each other.
	MenuMotion.to(old, "SlideIn", { Position = if name == "Home" then OFF_RIGHT else OFF_LEFT }, function()
		if menu.page ~= oldName then
			old.Visible = false
		end
	end)
	MenuMotion.to(new, "SlideIn", { Position = CENTRE })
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

function MainMenu.showHome(menu: Menu)
	MainMenu.showPage(menu, "Home")
end

-- The button a gamepad should start on for the page showing.
function MainMenu.firstButton(menu: Menu): GuiObject
	if menu.page == "Modes" then
		local card = menu.cards[menu.focus]
		return if card and card.play then card.play.button else menu.back.button
	elseif menu.page == "Skins" then
		for _, tile in menu.skinTiles do
			if tile.picked.Visible then
				return tile.button
			end
		end
		return menu.sideBacks.Skins.button -- every tile is still SOON
	elseif menu.page == "Store" then
		return menu.sideBacks.Store.button
	elseif menu.page == "Deck" then
		return (menu.deckFirst and menu.deckFirst()) or menu.sideBacks.Deck.button
	end
	return menu.slabs.Play.button
end

local INTRO_HOLD = 1.1 -- s the logo holds centre stage before the buttons arrive

-- The opening: the logo pops in big at the centre, then settles into its corner as the buttons pop in.
-- Returns a function that jumps to the end (any tap or key skips). Under reduced motion it is already the end.
function MainMenu.intro(menu: Menu): () -> ()
	local others = { menu.slabs.Play, menu.slabs.Deck, menu.slabs.Skins, menu.slabs.Settings, menu.slabs.Store }
	local finished = false
	local function finish()
		if finished then
			return
		end
		finished = true
		menu.introRunning = false
		-- Read the layout now, not when the intro began: the screen size can settle in between.
		local layout = MenuModel.layout(menu.compact == true)
		local rest = logoRest(layout)
		menu.hero.Visible, menu.heroCard.Visible = layout.hero.X > 0, layout.hero.X > 0
		MenuMotion.to(menu.logo, "SlideIn", { Position = rest })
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
	menu.hero.Visible, menu.heroCard.Visible = false, false
	menu.logo.Position = UDim2.fromScale(0.5, 0.45)
	menu.logoScale.Scale = 0.3
	MenuMotion.to(menu.logoScale, "Pop", { Scale = 1.9 })
	task.delay(INTRO_HOLD, finish)
	return finish
end

function MainMenu.setVisible(menu: Menu, visible: boolean)
	menu.gui.Enabled = visible
	menu.edgeGui.Enabled = visible
	menu.skinStage.idle(visible and menu.page == "Skins" and not MenuMotion.reduced)
	for _, tween in menu.loops do
		if visible then
			tween:Play()
		else
			tween:Pause()
		end
	end
end

function MainMenu.destroy(menu: Menu)
	menu.gui:Destroy()
	menu.edgeGui:Destroy()
end

return MainMenu
