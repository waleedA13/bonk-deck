--!strict
-- The pack screen (#111): a vending machine that drops one earned pack, the odds beside it before every open, and
-- a card-by-card reveal where rarity sets how big each reveal is. Draws only: rules come from PacksModel, remotes
-- from PacksController, motion from PacksTiming, the 3D machine and pack from PacksMachine. Each frame is a function of the time since the result
-- (PacksTimeline.sample), so a skip only moves the clock. One RenderStepped hook, only while the screen is open.
-- The stage is 1920 x 1080 design px scaled to the safe area; a phone draws it at about 0.26 to 0.36, so each line of
-- words gets a box that still holds it at MinText there.

local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local CardArt = require(script.Parent.Parent.CardIcons.CardArt)
local UiKit = require(script.Parent.Parent.UiKit)
local PacksArt = require(script.Parent.PacksArt)
local PacksMachine = require(script.Parent.PacksMachine)
local PacksModel = require(script.Parent.PacksModel)
local PacksTimeline = require(script.Parent.PacksTimeline)
local PacksTiming = require(script.Parent.PacksTiming)
local SettingsController = require(script.Parent.Parent.Settings.SettingsController)

local PacksScreen = {}

local Colors = UiStyle.Colors
local World = UiStyle.World
local WHITE = Color3.new(1, 1, 1)

local STAGE = Vector2.new(1920, 1080)
local CENTER = Vector2.new(960, 549) -- where a card is revealed
local CARD = Vector2.new(512, 720)
local PAPER = Vector2.new(640, 848) -- the torn paper, whose middle is the card's size
local SLOT_GAP = 552 -- between resting cards
local REST = 0.82 -- a resting card's scale
local HALO = Vector2.new(990, 1060)
local CARD_SCALE = 2.4 -- UiKit.card is built at 1 / this, so its words and outlines grow with it
local SUMMARY_HOLD = 0.6 -- the summary waits here for the player; after it the timeline closes
local SLOTS = 3 -- shortcut: the timeline spreads exactly three cards, retime it if Config.Packs.CardsPerPack changes
local TAP_GUARD = 0.4 -- seconds a new button ignores presses, so a double tap on VEND can't skip the show or open another
local CELLS = Config.Packs.MaxCardLevel
local CELL_STEP = 58

-- The odds panel and its picture's inside, in stage px.
local PANEL = { x = 1330, y = 435, w = 1060, h = 874 }
local ROWS = { top = 222, bottom = 590 } -- however many tiers can drop share this height
local VEND = { x = 1300, y = 962, w = 700, h = 246 }

-- Cells of the Plates and Emblems pictures.
local GOLD, NAVY = 0, 2 -- each is followed by its pressed cell
local PACK_ICON = 5
local EMBLEM: { [string]: number } = { Common = 0, Rare = 1, Epic = 2, Legendary = 3, Mythic = 4 }
local FOOD, STARS = 9, 3 -- cells of Bits

-- Layers drawn as one image: centre and size at scale 1.
type LayerDef = { art: string, x: number, y: number, w: number, h: number, z: number, pivotY: number? }
local TRAY = PacksMachine.TRAY
local LAYERS: { [string]: LayerDef } = {
	TrayHalo = { art = PacksArt.Glow, x = TRAY.X, y = TRAY.Y, w = 620, h = 300, z = 4 },
	TrayLight = { art = PacksArt.TrayLight, x = TRAY.X, y = TRAY.Y - 120, w = 560, h = 340, z = 4, pivotY = 0.852 },
	Rays = { art = PacksArt.Rays, x = 960, y = 549, w = 2400, h = 2400, z = 9 },
	Shafts = { art = PacksArt.Rays, x = 960, y = 380, w = 1500, h = 1500, z = 9 }, -- light out of the pack's seam
	Leak = { art = PacksArt.Glow, x = 960, y = 302, w = 700, h = 190, z = 15 },
	LeakCore = { art = PacksArt.Glow, x = 960, y = 302, w = 560, h = 46, z = 16 },
	FocusGlow = { art = PacksArt.Glow, x = 960, y = 549, w = HALO.X, h = HALO.Y, z = 10 },
	Burst = { art = PacksArt.Burst, x = 960, y = 549, w = 1500, h = 1500, z = 11 },
	Ring = { art = PacksArt.Ring, x = 960, y = 549, w = 1670, h = 1670, z = 12 },
	Streaks = { art = PacksArt.Streaks, x = 960, y = 540, w = 2600, h = 1300, z = 13 },
}

-- The shared particle pool: at most 26 + 10 specks, reused by every flip (phone budget 40).
local POOLS: { [string]: number } = { Bits = 26, Stars = 10 }

export type Callbacks = {
	vend: () -> (),
	idle: () -> (), -- the machine is ready again
	-- Sounds for the part of a phase between two local times (PacksSounds); never the only signal.
	cue: ((rows: string, from: number, to: number, levelUp: boolean) -> ())?,
}

type Plate = { button: ImageButton, word: TextLabel, cell: number }

type Slot = {
	back: ImageLabel,
	paper: ImageLabel, -- the torn paper behind a revealed card
	halo: ImageLabel,
	face: Frame?,
	shine: ImageLabel?,
	tag: ImageLabel, -- the summary's sticker under the card
	tagWord: TextLabel,
	shown: PacksModel.Shown?,
}

type Phase = "Idle" | "Waiting" | "Open" | "Closing"

export type Screen = {
	gui: ScreenGui,
	scale: UIScale,
	stage: Frame,
	backdrop: ImageLabel,
	reach: number, -- how much bigger the speed lines are on a wide phone, so they end past its edges
	under: Frame, -- pictures drawn once behind the backdrop, so none is blank when it first shows
	machine: PacksMachine.Machine,
	sign: TextLabel,
	odds: CanvasGroup,
	note: TextLabel, -- where packs come from, or why the last press was refused
	layers: { [string]: ImageLabel },
	flood: Frame,
	flash: Frame,
	pools: { [string]: { ImageLabel } },
	slots: { Slot },
	sticker: ImageLabel,
	stickerWord: TextLabel,
	track: Frame,
	cells: { Frame },
	count: TextLabel,
	stock: ImageLabel, -- the pack icon the count sits on
	vend: Plate,
	skipButton: TextButton,
	closeButton: TextButton,
	done: Plate,
	again: Plate,
	menuBadge: Frame?,
	menuCount: TextLabel?,
	menuButton: TextButton?,
	rename: () -> (),
	packs: number?,
	phase: Phase,
	startedAt: number,
	last: { rows: string, t: number },
	clock: PacksModel.Clock?,
	reducedMotion: boolean,
	callbacks: Callbacks,
	connections: { RBXScriptConnection },
}

--------------------------------------------------------------------------------------------------------------
-- Building

local function box(name: string, parent: Instance, z: number, color: Color3?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color or Colors.Ink
	f.BackgroundTransparency = if color then 0 else 1
	f.Active = false
	f.ZIndex = z
	f.Parent = parent
	return f
end

local function picture(name: string, parent: Instance, art: string, z: number): ImageLabel
	local image = Instance.new("ImageLabel")
	image.Name = name
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.BackgroundTransparency = 1
	image.Image = art
	image.Active = false
	image.ZIndex = z
	image.Visible = false
	image.Parent = parent
	return image
end

-- Draws a picture once behind the backdrop. Downloaded is not enough: a picture is blank for a moment the first time it
-- is drawn, and here that would be the moment a card lands.
local function warm(under: Instance, image: ImageLabel, name: string)
	local old = under:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local copy = image:Clone()
	copy:ClearAllChildren()
	copy.Name = name
	copy.ImageTransparency = 0
	copy.Position = UDim2.fromScale(0.5, 0.5)
	copy.Size = UDim2.fromOffset(300, 300)
	copy.ZIndex = 1
	copy.Visible = true
	copy.Parent = under
end

local function words(name: string, parent: Instance, size: number, at: UDim2, bounds: UDim2): TextLabel
	local label = UiKit.label(name, parent, size)
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = at
	label.Size = bounds
	return label
end

local function corner(parent: Instance, radius: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = parent
end

-- UiKit pieces are sized for a 1:1 screen, so on this stage they are built small and scaled up whole.
local function grow(object: GuiObject, scale: number)
	local s = Instance.new("UIScale")
	s.Scale = scale
	s.Parent = object
end

local function setCell(image: ImageLabel | ImageButton, cell: Vector2, columns: number, k: number)
	local target = image :: ImageLabel -- both classes share these two properties
	target.ImageRectSize = cell
	target.ImageRectOffset = cell * Vector2.new(k % columns, math.floor(k / columns))
end

local function emblem(name: string, parent: Instance, k: number, z: number): ImageLabel
	local image = picture(name, parent, PacksArt.Emblems, z)
	setCell(image, PacksArt.EmblemCell, 3, k)
	image.Visible = true
	return image
end

local function sink(made: Plate, down: boolean)
	setCell(made.button, PacksArt.PlateCell, 2, made.cell + (if down then 1 else 0))
	made.word.Position = UDim2.fromScale(0.5, if down then 0.5 else 0.42)
end

-- A slanted plate with a word on it: gold for the main press, navy for the rest. It sinks while held.
local function plate(
	name: string,
	parent: Instance,
	cell: number,
	text: string,
	at: { x: number, y: number, w: number, h: number },
	z: number,
	onPress: () -> ()
): Plate
	local button = Instance.new("ImageButton")
	button.Name = name
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.AutoButtonColor = false
	button.BackgroundTransparency = 1
	button.Image = PacksArt.Plates
	button.Position = UDim2.fromOffset(at.x, at.y)
	button.Size = UDim2.fromOffset(at.w, at.h)
	button.ZIndex = z
	local word = words("Word", button, at.h * 0.4, UDim2.fromScale(0.5, 0.42), UDim2.fromScale(0.72, 0.5))
	word.Text = text
	local made: Plate = { button = button, word = word, cell = cell }
	button.Activated:Connect(onPress)
	button:GetPropertyChangedSignal("GuiState"):Connect(function()
		sink(made, button.GuiState == Enum.GuiState.Press)
	end)
	sink(made, false)
	button.Parent = parent
	return made
end

local tint = PacksModel.tint

-- The summary came up under the player's finger a moment ago.
local function fresh(screen: Screen): boolean
	local clock = screen.clock
	return clock ~= nil and os.clock() - screen.startedAt < clock.summary + TAP_GUARD
end

local function memeMode(): boolean
	return Players.LocalPlayer:GetAttribute("SettingMemeMode") ~= 0
end

local function buildOdds(
	stage: Frame,
	rows: { PacksModel.OddsRow },
	pity: PacksModel.Pity
): (CanvasGroup, TextLabel, () -> ())
	local named: { [string]: TextLabel } = {}
	local odds = Instance.new("CanvasGroup")
	odds.Name = "Odds"
	odds.AnchorPoint = Vector2.new(0.5, 0.5)
	odds.BackgroundTransparency = 1
	odds.ZIndex = 5
	odds.Parent = stage
	local panel = picture("Panel", odds, PacksArt.OddsPanel, 1)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromScale(1, 1)
	panel.Visible = true

	-- Stage px as a share of the panel, so the whole panel scales as one when it leaves.
	local function at(x: number, y: number): UDim2
		return UDim2.fromScale((x - PANEL.x) / PANEL.w + 0.5, (y - PANEL.y) / PANEL.h + 0.5)
	end
	local function span(w: number, h: number): UDim2
		return UDim2.fromScale(w / PANEL.w, h / PANEL.h)
	end
	local title = words("Title", odds, 66, at(1090, 118), span(460, 80))
	title.Rotation = -8
	title.ZIndex = 3
	title.Text = PacksModel.WORDS.title
	-- the odds are for one card: pictures carry this and the pity rule, so little text grows when translated
	local card = picture("PerCard", odds, PacksArt.CardBack, 3)
	card.Position = at(1650, 140)
	card.Size = span(68, 96)
	card.Visible = true
	local one = words("PerCardCount", odds, 56, at(1735, 144), span(90, 72))
	one.TextXAlignment = Enum.TextXAlignment.Left
	one.ZIndex = 3
	one.Text = "x1"

	local step = (ROWS.bottom - ROWS.top) / #rows
	local height = math.min(step * 0.94, 140)
	for i, row in rows do
		local y = ROWS.top + step * (i - 0.5)
		local strip = picture(`Row{i}`, odds, PacksArt.OddsRow, 2)
		strip.Position = at(1335, y)
		strip.Size = span(930, height)
		strip.Visible = true
		local icon = emblem(`Emblem{i}`, odds, EMBLEM[row.tier], 3)
		icon.Position = at(990, y)
		icon.Size = span(height, height)
		local name = words(`Tier{i}`, odds, 66, at(1290, y), span(420, height * 0.7))
		name.TextColor3 = UiStyle.rarity(row.tier).color:Lerp(WHITE, 0.25)
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.ZIndex = 3
		named[row.tier] = name
		local percent = words(`Percent{i}`, odds, 72, at(1610, y), span(230, height * 0.7))
		percent.TextXAlignment = Enum.TextXAlignment.Right
		percent.ZIndex = 3
		percent.Text = row.percent
	end

	-- every 10th pack: a card of this tier or better; the line under it has the exact rule
	local pack = emblem("PityPack", odds, PACK_ICON, 3)
	pack.Position = at(1130, 636)
	pack.Size = span(84, 84)
	local every = words("PityEvery", odds, 60, at(1245, 636), span(130, 76))
	every.TextXAlignment = Enum.TextXAlignment.Left
	every.ZIndex = 3
	every.Text = `x{pity.every}`
	local arrow = picture("PityArrow", odds, PacksArt.Arrow, 3)
	arrow.Position = at(1372, 636)
	arrow.Size = span(104, 84)
	arrow.Visible = true
	local prize = emblem("PityTier", odds, EMBLEM[pity.tier], 3)
	prize.Position = at(1498, 636)
	prize.Size = span(84, 84)
	local plus = words("PityPlus", odds, 60, at(1572, 632), span(50, 76))
	plus.ZIndex = 3
	plus.Text = "+"
	local promise = words("Pity", odds, 40, at(1330, 735), span(960, 116))
	promise.TextWrapped = true
	promise.ZIndex = 3
	local note = words("Note", odds, 40, at(1330, 820), span(960, 56))
	note.TextColor3 = World.ButterWall
	note.ZIndex = 3
	-- Tier names follow the Meme Mode setting, so they are written each time the screen opens.
	local function rename()
		for tier, label in named do
			label.Text = UiStyle.tierName(tier, memeMode())
		end
		promise.Text = PacksModel.pityLine(UiStyle.tierName(pity.tier, memeMode()))
	end
	return odds, note, rename
end

local function buildSlot(stage: Frame, i: number): Slot
	local tag = picture(`Tag{i}`, stage, PacksArt.Plates, 8)
	setCell(tag, PacksArt.PlateCell, 2, NAVY)
	tag.Size = UDim2.fromOffset(330, 100)
	return {
		back = picture(`Back{i}`, stage, PacksArt.CardBack, 7),
		paper = picture(`Paper{i}`, stage, PacksArt.TornPaper, 6),
		halo = picture(`Halo{i}`, stage, PacksArt.Glow, 6),
		face = nil,
		shine = nil,
		tag = tag,
		tagWord = words("Word", tag, 56, UDim2.fromScale(0.5, 0.42), UDim2.fromScale(0.7, 0.5)),
		shown = nil,
	}
end

function PacksScreen.new(
	playerGui: Instance,
	rows: { PacksModel.OddsRow },
	pity: PacksModel.Pity,
	reducedMotion: boolean,
	callbacks: Callbacks
): Screen
	local gui = Instance.new("ScreenGui")
	gui.Name = "Packs"
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ClipToDeviceSafeArea = false -- the backdrop and the flood reach the screen's edges
	gui.DisplayOrder = 25 -- over the menu (21)

	local stage = box("Stage", gui, 1)
	stage.Position = UDim2.fromScale(0.5, 0.5)
	stage.Size = UDim2.fromOffset(STAGE.X, STAGE.Y)
	stage.SelectionGroup = true -- a gamepad can't wander into the menu behind
	stage.SelectionBehaviorUp = Enum.SelectionBehavior.Stop
	stage.SelectionBehaviorDown = Enum.SelectionBehavior.Stop
	stage.SelectionBehaviorLeft = Enum.SelectionBehavior.Stop
	stage.SelectionBehaviorRight = Enum.SelectionBehavior.Stop
	local scale = Instance.new("UIScale")
	scale.Parent = stage

	local function cover(name: string, z: number, color: Color3): Frame
		local f = box(name, stage, z, color)
		f.Position = UDim2.fromScale(0.5, 0.5)
		f.Size = UDim2.fromScale(3, 3)
		return f
	end
	cover("Behind", 1, Colors.Ink).Active = true -- swallows taps, so the menu behind can't be pressed
	local backdrop = picture("Backdrop", stage, PacksArt.Backdrop, 2)
	backdrop.Position = UDim2.fromScale(0.5, 0.5)
	backdrop.Visible = true
	local under = box("Warm", stage, 1)
	under.Position = UDim2.fromScale(0.5, 0.5)

	local shadow = picture("Shadow", stage, PacksArt.Glow, 3)
	shadow.ImageColor3 = Colors.Ink
	shadow.Position = UDim2.fromOffset(495, 1010)
	shadow.Size = UDim2.fromOffset(960, 240)
	shadow.Visible = true
	local machine = PacksMachine.new(stage, 3, 14)
	local sign = words("Sign", machine.view, 74, UDim2.fromOffset(556, 212), UDim2.fromOffset(250, 90))
	sign.Rotation = -9
	sign.Text = PacksModel.WORDS.topper

	local layers: { [string]: ImageLabel } = {}
	for name, def in LAYERS do
		layers[name] = picture(name, stage, def.art, def.z)
	end
	setCell(layers.Ring, PacksArt.RingCell, 4, 0)

	local vendPlate = plate("Vend", stage, GOLD, PacksModel.WORDS.vend, VEND, 5, callbacks.vend)
	local stock = emblem("Stock", stage, PACK_ICON, 5)
	stock.Position = UDim2.fromOffset(1765, 955)
	stock.Size = UDim2.fromOffset(200, 200)
	local count = words("Count", stock, 70, UDim2.fromScale(0.86, 0.8), UDim2.fromScale(0.8, 0.4))

	local pools: { [string]: { ImageLabel } } = {}
	for pool, size in POOLS do
		pools[pool] = {}
		for i = 1, size do
			local speck = picture(`{pool}{i}`, stage, PacksArt.Bits, 14)
			speck.ImageRectSize = PacksArt.BitCell
			table.insert(pools[pool], speck)
		end
	end

	local slots: { Slot } = {}
	for i = 1, SLOTS do
		table.insert(slots, buildSlot(stage, i))
	end

	local sticker = picture("Sticker", stage, PacksArt.Plates, 17)
	setCell(sticker, PacksArt.PlateCell, 2, GOLD)
	local stickerWord = words("Word", sticker, 76, UDim2.fromScale(0.5, 0.42), UDim2.fromScale(0.72, 0.5))
	local track = box("LevelTrack", stage, 17, Colors.Panel)
	track.Position = UDim2.fromOffset(CENTER.X, 161)
	track.Size = UDim2.fromOffset(CELLS * CELL_STEP + 14, 34)
	corner(track, UDim.new(0.5, 0))
	local cells: { Frame } = {}
	for i = 1, CELLS do
		local cell = box(`Cell{i}`, track, 2, World.SkyTable)
		cell.AnchorPoint = Vector2.new(0, 0.5)
		cell.Position = UDim2.new(0, 10 + (i - 1) * CELL_STEP, 0.5, 0)
		cell.Size = UDim2.fromOffset(52, 22)
		corner(cell, UDim.new(0.3, 0))
		table.insert(cells, cell)
	end

	local screen: Screen
	local skipButton = Instance.new("TextButton")
	skipButton.Name = "Skip"
	skipButton.AnchorPoint = Vector2.new(0.5, 0.5)
	skipButton.BackgroundTransparency = 1
	skipButton.Position = UDim2.fromScale(0.5, 0.5)
	skipButton.Size = UDim2.fromScale(3, 3)
	skipButton.Text = ""
	skipButton.ZIndex = 19
	local noRing = Instance.new("Frame") -- no selection ring around the whole screen on a gamepad
	noRing.BackgroundTransparency = 1
	skipButton.SelectionImageObject = noRing
	skipButton.Activated:Connect(function()
		PacksScreen.skip(screen)
	end)
	skipButton.Parent = stage

	local done = plate(
		"Done",
		stage,
		NAVY,
		PacksModel.WORDS.done,
		{ x = 690, y = 1002, w = 400, h = 126 },
		20,
		function()
			PacksScreen.finish(screen)
		end
	)
	local again = plate(
		"Again",
		stage,
		GOLD,
		PacksModel.WORDS.again,
		{ x = 1210, y = 1002, w = 500, h = 130 },
		20,
		function()
			if fresh(screen) then
				return
			end
			PacksScreen.reset(screen)
			callbacks.vend()
		end
	)
	local closeButton = UiKit.closeButton(stage, function()
		PacksScreen.hide(screen)
	end)
	closeButton.Position = UDim2.new(1, -20, 0, 20)
	closeButton.ZIndex = 20
	grow(closeButton, 2.8)

	local odds, note, rename = buildOdds(stage, rows, pity)
	screen = {
		gui = gui,
		scale = scale,
		stage = stage,
		backdrop = backdrop,
		reach = 1,
		under = under,
		machine = machine,
		sign = sign,
		odds = odds,
		note = note,
		rename = rename,
		layers = layers,
		flood = cover("Flood", 8, WHITE),
		flash = cover("Flash", 18, WHITE),
		pools = pools,
		slots = slots,
		sticker = sticker,
		stickerWord = stickerWord,
		track = track,
		cells = cells,
		count = count,
		stock = stock,
		vend = vendPlate,
		skipButton = skipButton,
		closeButton = closeButton,
		done = done,
		again = again,
		menuBadge = nil,
		menuCount = nil,
		menuButton = nil,
		packs = nil,
		phase = "Idle",
		startedAt = 0,
		last = { rows = "", t = 0 },
		clock = nil,
		reducedMotion = reducedMotion,
		callbacks = callbacks,
		connections = {},
	}
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		PacksScreen.layout(screen)
	end)
	gui.Parent = playerGui
	PacksScreen.layout(screen)
	PacksScreen.setPacks(screen, nil)
	task.spawn(function()
		local art: { Instance } =
			{ backdrop, odds, stock, sticker, pools.Bits[1], pools.Stars[1], slots[1].back, slots[1].paper }
		table.move(PacksMachine.instances(machine), 1, 2, #art + 1, art)
		for _, image in layers do
			table.insert(art, image)
		end
		for i, image in art do
			if image:IsA("ImageLabel") and image ~= backdrop then
				warm(under, image, `Art{i}`)
			end
		end
		pcall(function()
			ContentProvider:PreloadAsync(art)
		end)
	end)
	return screen
end

function PacksScreen.layout(screen: Screen)
	local size = screen.gui.AbsoluteSize
	if size.X > 0 and size.Y > 0 then
		local scale = math.min(size.X / STAGE.X, size.Y / STAGE.Y)
		screen.scale.Scale = scale
		-- The backdrop covers the whole display, past the safe area's insets on both sides.
		local cover = 1.16 * math.max(size.X / STAGE.X, size.Y / STAGE.Y) / scale
		screen.backdrop.Size = UDim2.fromOffset(STAGE.X * cover, STAGE.Y * cover)
		local streaks = LAYERS.Streaks
		screen.reach = math.max(1, STAGE.X * cover / streaks.w, STAGE.Y * cover / streaks.h)
	end
end

--------------------------------------------------------------------------------------------------------------
-- Drawing one moment

type Pose = PacksTimeline.Pose
type Poses = { [string]: Pose }
-- The part of a pose a card needs; resting cards have no row of their own.
type Place = { sx: number, sy: number, rotation: number, transparency: number, x: number, y: number }

local function drawLayers(screen: Screen, poses: Poses, accent: Color3)
	for name, image in screen.layers do
		local pose: Pose?, def = poses[name], LAYERS[name]
		image.Visible = pose ~= nil and not (screen.reducedMotion and name == "Streaks")
		if pose then
			local lift = ((def.pivotY or 0.5) - 0.5) * def.h * (1 - pose.sy)
			image.Position = UDim2.fromOffset(def.x + pose.x, def.y + pose.y + lift)
			local reach = if name == "Streaks" then screen.reach else 1
			image.Size = UDim2.fromOffset(def.w * pose.sx * reach, def.h * pose.sy * reach)
			image.Rotation = if screen.reducedMotion and (name == "Rays" or name == "Shafts" or name == "Burst")
				then 0
				else pose.rotation
			image.ImageTransparency = pose.transparency
			image.ImageColor3 = tint(pose.tint, accent)
		end
	end
	local ring: Pose? = poses.Ring
	if ring then
		setCell(screen.layers.Ring, PacksArt.RingCell, 4, math.min(15, math.floor(ring.u * 16)))
	end
	local flood: Pose? = poses.Flood
	screen.flood.Visible = flood ~= nil
	if flood then
		-- calmer with reduced motion: a full colour flood is close to a flash
		screen.flood.BackgroundTransparency = if screen.reducedMotion
			then math.max(flood.transparency, 0.4)
			else flood.transparency
		screen.flood.BackgroundColor3 = tint(flood.tint, accent)
	end
	local flash: Pose? = poses.WhiteFlash
	screen.flash.Visible = flash ~= nil and not screen.reducedMotion
	if flash then
		screen.flash.BackgroundTransparency = flash.transparency
	end
	local shake: Pose? = poses.ShakeRoot
	screen.stage.Position = if shake and not screen.reducedMotion
		then UDim2.new(0.5, shake.x * screen.scale.Scale, 0.5, shake.y * screen.scale.Scale)
		else UDim2.fromScale(0.5, 0.5)
end

local function drawOdds(screen: Screen, pose: Pose?)
	screen.odds.Visible = pose ~= nil
	if pose then
		screen.odds.Position = UDim2.fromOffset(PANEL.x + pose.x, PANEL.y + pose.y)
		screen.odds.Size = UDim2.fromOffset(PANEL.w * pose.sx, PANEL.h * pose.sy)
		screen.odds.Rotation = pose.rotation
		screen.odds.GroupTransparency = pose.transparency
	end
end

-- Positions and ages follow the motion spec: an even fan that slows as it spreads, food bits falling at the end.
local function drawPool(screen: Screen, name: "Bits" | "Stars", pose: Pose?, flip: number)
	local star = name == "Stars"
	for index, speck in screen.pools[name] do
		local i = index - 1
		speck.Visible = pose ~= nil and i < pose.count and (star or not screen.reducedMotion)
		if pose and speck.Visible then
			local u = pose.u
			local theta = 2 * math.pi * (i + (if star then 0.47 else 0.13)) / pose.count
			local reach = 0.75 + 0.05 * ((i * 7) % 6)
			local travel = 1 - (1 - u) ^ 3
			local x = math.cos(theta) * (225 + 790 * reach * travel)
			local y = math.sin(theta) * (280 + 345 * reach * travel) + (if star then 0 else 145 * u * u)
			local size = if star then 58 + 15 * (i % 4) else 54 + 18 * (i % 5)
			speck.Position = UDim2.fromOffset(CENTER.X + x, CENTER.Y + y)
			speck.Size = UDim2.fromOffset(size * pose.sx, size * pose.sy)
			speck.Rotation = pose.rotation + (if star then 0 else (i * 137) % 360)
			speck.ImageTransparency = pose.transparency
			local k = if star then FOOD + i % STARS else (i * 5 + 3 * (flip - 1)) % FOOD
			setCell(speck, PacksArt.BitCell, 4, k)
		end
	end
end

local function slotX(i: number): number
	return (i - (SLOTS + 1) / 2) * SLOT_GAP
end

local function drawCards(screen: Screen, phase: string, poses: Poses, flip: number)
	local others: Pose? = poses.RestOfRow
	local restShows = phase == "Flip" and (others == nil or others.transparency < 0.5)
	for i, slot in screen.slots do
		local x = slotX(i)
		local active = phase == "Flip" and i == flip
		local rest: Place = { sx = REST, sy = REST, rotation = 0, transparency = 0, x = x, y = 0 }
		local back: Place?, face: Place? = nil, nil
		if phase == "Vend" then
			back = poses[`Spread{i}`]
		elseif phase == "Summary" then
			face = poses[`Face{i}`]
		elseif active then
			back, face = poses.ActiveBack, poses.ActiveFace
		elseif restShows and i < flip then
			face = rest
		elseif restShows then
			back = rest
		end

		slot.back.Visible = back ~= nil and slot.shown ~= nil
		if back then
			slot.back.Position = UDim2.fromOffset(CENTER.X + back.x, CENTER.Y + back.y)
			slot.back.Size = UDim2.fromOffset(CARD.X * back.sx, CARD.Y * back.sy)
			slot.back.Rotation = back.rotation
			slot.back.ImageTransparency = back.transparency
			slot.back.ZIndex = if active then 16 elseif phase == "Vend" then 13 else 7 -- out of the pack, behind its front
		end
		local card = slot.face
		if card then
			card.Visible = face ~= nil and face.transparency < 0.5
			if face then
				card.Position = UDim2.fromOffset(CENTER.X + face.x, CENTER.Y + face.y)
				card.Size = UDim2.fromOffset(CARD.X * face.sx / CARD_SCALE, CARD.Y * face.sy / CARD_SCALE)
				card.Rotation = face.rotation
				card.ZIndex = if active then 16 else 7
			end
		end
		slot.paper.Visible = face ~= nil and card ~= nil and card.Visible
		if face then
			slot.paper.Position = UDim2.fromOffset(CENTER.X + face.x, CENTER.Y + face.y)
			slot.paper.Size = UDim2.fromOffset(PAPER.X * face.sx, PAPER.Y * face.sy)
			slot.paper.Rotation = face.rotation
			slot.paper.ZIndex = if active then 15 else 6
		end
		local shine = slot.shine
		if shine then
			local foil: Pose? = if active then poses.Foil else nil
			shine.Visible = foil ~= nil
			if foil then
				shine.Position = UDim2.fromScale(0.5 + foil.x / CARD.X, 0.5)
				shine.ImageTransparency = foil.transparency
			end
		end

		-- a card keeps its glow once revealed
		local halo: Place? = nil
		if phase == "Summary" then
			halo = poses[`Halo{i}`]
		elseif restShows and i < flip then
			halo = { sx = 0.8, sy = 0.8, rotation = 0, transparency = 0.58, x = x, y = 0 }
		end
		slot.halo.Visible = halo ~= nil and slot.shown ~= nil
		if halo then
			slot.halo.Position = UDim2.fromOffset(CENTER.X + halo.x, CENTER.Y + halo.y)
			slot.halo.Size = UDim2.fromOffset(HALO.X * halo.sx, HALO.Y * halo.sy)
			slot.halo.ImageTransparency = halo.transparency
		end
		slot.tag.Visible = phase == "Summary" and card ~= nil and card.Visible
		slot.tag.Position = UDim2.fromOffset(CENTER.X + x, 885) -- under the level dots, above the buttons
	end
end

-- The sticker slams on every card (NEW, LEVEL 3, or the Brain Cells of a maxed copy); the bar only on a level up.
local function drawSticker(screen: Screen, poses: Poses, shown: PacksModel.Shown?)
	local pose: Pose? = poses.Sticker
	screen.sticker.Visible = pose ~= nil and shown ~= nil
	if pose and shown then
		screen.sticker.Position = UDim2.fromOffset(CENTER.X, 90)
		screen.sticker.Size = UDim2.fromOffset(480 * pose.sx, 169 * pose.sy)
		screen.sticker.Rotation = pose.rotation
		screen.sticker.ImageTransparency = pose.transparency
		screen.stickerWord.TextTransparency = pose.transparency
		screen.stickerWord.Text = PacksModel.stickerText(shown)
	end
	local bar: Pose? = if shown and shown.sticker == "LevelUp" then poses.LevelTrack else nil
	screen.track.Visible = bar ~= nil
	if bar and shown then
		screen.track.BackgroundTransparency = bar.transparency
		local filling: Pose? = poses.NewCell
		for i, cell in screen.cells do
			local new = if i == shown.level then filling else nil
			cell.Visible = i <= shown.fromLevel or new ~= nil
			cell.Size = UDim2.fromOffset(52 * (if new then new.sx else 1), 22)
			cell.BackgroundTransparency = bar.transparency
		end
	end
end

-- Where the open is at `elapsed` seconds: the phase, its rows in PacksTiming, its local time, and which flip.
local function moment(clock: PacksModel.Clock, elapsed: number): (string, string, number, number)
	if elapsed >= clock.summary then
		return "Summary", "Summary", elapsed - clock.summary, 0
	end
	for i = #clock.flips, 1, -1 do
		if elapsed >= clock.flips[i] then
			return "Flip", `Flip{clock.keys[i]}`, elapsed - clock.flips[i], i
		end
	end
	return "Vend", `Vend{clock.vend}`, elapsed, 0
end

local function cue(screen: Screen, rows: string, t: number, levelUp: boolean)
	local play, last = screen.callbacks.cue, screen.last
	if play then
		play(rows, if last.rows == rows and last.t <= t then last.t else -1, t, levelUp)
	end
	screen.last = { rows = rows, t = t }
end

-- The zigzag burst comes and goes with the light rays, but stays solid ink in between.
local function burst(rays: Pose): Pose
	local pose = table.clone(rays)
	pose.rotation *= 0.15
	pose.transparency = math.clamp((rays.transparency - 0.7) / 0.3, 0, 1)
	pose.tint = nil
	return pose
end

-- Draws the screen at `elapsed` seconds into its phase.
local function draw(screen: Screen, elapsed: number)
	local phase, rows, t, flip = "Idle", "Idle", elapsed % PacksTimeline.length(PacksTiming.Idle), 0
	local clock = screen.clock
	if clock and (screen.phase == "Open" or screen.phase == "Closing") then
		phase, rows, t, flip = moment(clock, elapsed)
		if phase == "Summary" and screen.phase == "Open" then
			t = math.min(t, SUMMARY_HOLD - 0.01)
		end
	end
	local active: Slot? = screen.slots[flip]
	-- the machine's light climbs to the best card, which reveal order puts last
	local lit: Slot? = active or screen.slots[if clock then #clock.keys else 1]
	local accent = UiStyle.rarity(if lit and lit.shown then lit.shown.tier else "Common").color
	local poses = PacksTimeline.sample((PacksTiming :: any)[rows], t, slotX(if active then flip else SLOTS))
	if screen.phase == "Waiting" then
		poses.ButtonDown = poses.ButtonUp
		poses.ButtonUp = nil :: any
	elseif phase == "Summary" and t >= SUMMARY_HOLD then
		for name, pose in PacksTimeline.sample(PacksTiming.Idle, 0, 0) do -- the machine is back behind the cards
			poses[name] = pose
		end
	end
	if poses.Rays then
		poses.Burst = burst(poses.Rays)
	end
	drawLayers(screen, poses, accent)
	PacksMachine.draw(screen.machine, poses, accent, os.clock() % 600, screen.reducedMotion)
	local root: Pose? = poses.MachineRoot
	screen.sign.TextTransparency = if root then root.transparency else 0
	screen.sign.Visible = root == nil or root.transparency < 0.5
	drawOdds(screen, poses.Odds)
	drawPool(screen, "Bits", poses.Bits, flip)
	drawPool(screen, "Stars", poses.Stars, flip)
	drawCards(screen, phase, poses, flip)
	drawSticker(screen, poses, if active then active.shown else nil)
	local held = phase == "Summary" and screen.phase == "Open"
	screen.done.button.Visible = held
	screen.again.button.Visible = held and (screen.packs or 0) > 0
	screen.skipButton.Visible = screen.phase == "Open" and not held
	local offered = poses.Odds ~= nil and (phase ~= "Summary" or screen.phase == "Closing")
	screen.vend.button.Visible = offered
	screen.vend.button.Interactable = screen.phase == "Idle"
	screen.stock.Visible = offered and screen.packs ~= nil
	if screen.phase ~= "Idle" then
		sink(screen.vend, poses.ButtonDown ~= nil)
	end
	screen.closeButton.Visible = screen.phase == "Idle" or held
	cue(screen, rows, t, active ~= nil and active.shown ~= nil and active.shown.sticker == "LevelUp")
end

--------------------------------------------------------------------------------------------------------------
-- State

local function focus(screen: Screen, button: GuiButton)
	if screen.gui.Enabled and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = button
	end
end

local function enter(screen: Screen, phase: Phase)
	screen.phase = phase
	screen.startedAt = os.clock()
end

-- Back to the machine, ready for the next press.
function PacksScreen.reset(screen: Screen)
	enter(screen, "Idle")
	screen.vend.button.Visible = true -- a hidden button can't take focus
	focus(screen, screen.vend.button)
	sink(screen.vend, false)
	screen.callbacks.idle()
end

local function step(screen: Screen)
	local elapsed = os.clock() - screen.startedAt
	local clock = screen.clock
	if screen.phase == "Closing" and clock and elapsed >= clock.summary + PacksTimeline.length(PacksTiming.Summary) then
		PacksScreen.reset(screen)
		elapsed = 0
	end
	local wasHeld = screen.done.button.Visible
	draw(screen, elapsed)
	if screen.done.button.Visible and not wasHeld then
		focus(screen, if screen.again.button.Visible then screen.again.button else screen.done.button)
	end
end

function PacksScreen.setPacks(screen: Screen, packs: number?)
	screen.packs = packs
	screen.count.Text = if packs then `x{math.min(packs, 99)}` else ""
	screen.vend.cell = if packs and packs > 0 then GOLD else NAVY -- gold only when there is something to open
	sink(screen.vend, false)
	local badge, count = screen.menuBadge, screen.menuCount
	if badge and count then
		badge.Visible = packs ~= nil and packs > 0
		count.Text = tostring(math.min(packs or 0, 99))
	end
end

function PacksScreen.setReducedMotion(screen: Screen, reduced: boolean)
	screen.reducedMotion = reduced
end

-- Whether a press on VEND may ask the server now.
function PacksScreen.ready(screen: Screen): boolean
	return screen.gui.Enabled and screen.phase == "Idle"
end

function PacksScreen.show(screen: Screen)
	if screen.gui.Enabled then
		return
	end
	screen.note.Text = PacksModel.WORDS.earned
	screen.rename()
	screen.gui.Enabled = true
	PacksScreen.reset(screen)
	table.insert(
		screen.connections,
		RunService.RenderStepped:Connect(function()
			step(screen)
		end)
	)
	table.insert(
		screen.connections,
		UserInputService.InputBegan:Connect(function(input: InputObject)
			local close = input.KeyCode == Enum.KeyCode.ButtonB and screen.closeButton.Visible
			if close and not SettingsController.isOpen() then
				task.defer(PacksScreen.hide, screen) -- still open while the menu sees this B, so it keeps its page
			end
		end)
	)
end

-- Gives a gamepad its place on this screen again (a controller woke up, or Settings closed over it).
function PacksScreen.refocus(screen: Screen)
	for _, button in { screen.again.button, screen.done.button, screen.skipButton, screen.vend.button } :: { GuiButton } do
		if button.Visible then
			focus(screen, button)
			return
		end
	end
end

function PacksScreen.hide(screen: Screen)
	for _, connection in screen.connections do
		connection:Disconnect()
	end
	table.clear(screen.connections)
	enter(screen, "Idle")
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(screen.gui) then
		GuiService.SelectedObject = nil
	end
	local back = screen.menuButton
	if back then
		focus(screen, back)
	end
	screen.gui.Enabled = false
end

-- The press shows at once; the machine only drops the pack when the server has answered.
function PacksScreen.press(screen: Screen)
	screen.note.Text = PacksModel.WORDS.earned
	enter(screen, "Waiting")
end

function PacksScreen.refuse(screen: Screen, text: string)
	PacksScreen.reset(screen)
	screen.note.Text = text
end

-- Plays one opened pack. `cards` is the server's list; PacksModel picks the order (best card last).
function PacksScreen.reveal(screen: Screen, cards: { Types.PackCard })
	local ordered: { Types.PackCard } = {}
	for _, index in PacksModel.revealOrder(cards) do
		table.insert(ordered, cards[index])
	end
	for i, slot in screen.slots do
		if slot.face then
			slot.face:Destroy()
		end
		slot.face, slot.shine, slot.shown = nil, nil, nil
		local card = ordered[i]
		if card then
			local shown = PacksModel.reveal(card)
			local face = UiKit.card(`Face{i}`, screen.stage, {
				name = shown.name,
				tier = shown.tier,
				effect = shown.effect,
			}, { memeMode = memeMode() })
			face.AnchorPoint = Vector2.new(0.5, 0.5)
			face.Visible = false
			grow(face, CARD_SCALE)
			local window = assert(face:FindFirstChild("ArtWindow"), "UiKit.card builds ArtWindow") :: GuiObject
			CardArt.apply(window, shown.cardId)
			local art = window:FindFirstChild("Art")
			if art and art:IsA("ImageLabel") then
				warm(screen.under, art, `Card{i}`)
			end
			window.Size = UDim2.fromScale(0.8, 0.4) -- a little shorter than UiKit's, so the effect gets three lines
			local effect = assert(face:FindFirstChild("Effect"), "UiKit.card builds Effect") :: TextLabel
			effect.Position = UDim2.fromScale(0.5, 0.6)
			effect.Size = UDim2.fromScale(0.92, 0.18) -- ends where the tier name starts
			effect.TextWrapped = true
			effect.TextYAlignment = Enum.TextYAlignment.Top
			for _, line: Instance? in { effect :: Instance?, face:FindFirstChild("Banner") } do
				local limit = line and line:FindFirstChildOfClass("UITextSizeConstraint")
				if limit then
					limit.MinTextSize = 10 -- shortcut: below MinText on a small phone, as the draft cards (owner's call 2026-12-15)
				end
			end
			-- A summary card on the smallest phones has no room for a long effect even then: leave it out, never cut it.
			-- The big reveal showed it.
			local ink = effect:FindFirstChildOfClass("UIStroke")
			local function fit()
				local hidden = if effect.TextFits then 0 else 1
				effect.TextTransparency = hidden
				if ink then
					ink.Transparency = hidden
				end
			end
			effect:GetPropertyChangedSignal("TextFits"):Connect(fit)
			fit()
			local clip = box("Foil", face, 5)
			clip.Position = UDim2.fromScale(0.5, 0.5)
			clip.Size = UDim2.fromScale(1, 1)
			clip.ClipsDescendants = true
			local shine = picture("Shine", clip, PacksArt.Shine, 1)
			shine.Size = UDim2.fromScale(820 / CARD.X, 1)
			slot.face, slot.shine, slot.shown = face, shine, shown
			slot.halo.ImageColor3 = UiStyle.rarity(shown.tier).color
			slot.tagWord.Text = PacksModel.stickerText(shown)
		end
	end
	-- A hidden card downloads nothing, so fetch the pictures while the pack is still in the machine.
	local faces: { Instance } = {}
	for _, slot in screen.slots do
		if slot.face then
			table.insert(faces, slot.face)
		end
	end
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(faces)
		end)
	end)
	screen.note.Text = PacksModel.WORDS.earned -- a late pack answers "Taking a while"
	screen.clock = PacksModel.clock(ordered)
	enter(screen, "Open")
	screen.skipButton.Visible = true
	focus(screen, screen.skipButton)
end

-- Straight to the summary. Nothing is lost: the server saved the cards before it answered.
function PacksScreen.skip(screen: Screen)
	local clock = screen.clock
	local elapsed = os.clock() - screen.startedAt
	if screen.phase == "Open" and clock and elapsed >= TAP_GUARD and elapsed < clock.summary then
		screen.startedAt = os.clock() - clock.summary
	end
end

-- Leaves the summary: the cards drop away and the machine comes back.
function PacksScreen.finish(screen: Screen)
	local clock = screen.clock
	if screen.phase == "Open" and clock and not fresh(screen) then
		screen.phase = "Closing"
		screen.startedAt = os.clock() - clock.summary - SUMMARY_HOLD
	end
end

--------------------------------------------------------------------------------------------------------------
-- Menu entry

-- The menu's PACKS button with the unopened count on a badge; the caller places and sizes it.
function PacksScreen.menuButton(screen: Screen, parent: Instance): TextButton
	local button = UiKit.button("Packs", parent, PacksModel.WORDS.topper, "Secondary", function()
		PacksScreen.show(screen)
	end)
	local icon = emblem("Icon", button, PACK_ICON, 3)
	icon.Position = UDim2.fromScale(0.04, 0.45)
	icon.Size = UDim2.fromOffset(84, 84)
	local face, holder = UiKit.sticker("Badge", button, Colors.Danger, UDim.new(0.5, 0))
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(1, 0)
	holder.Size = UDim2.fromOffset(34, 34)
	local number = UiKit.number("Count", face, 20)
	number.Size = UDim2.fromScale(1, 1)
	screen.menuBadge, screen.menuCount, screen.menuButton = holder, number, button
	PacksScreen.setPacks(screen, screen.packs)
	return button
end

return PacksScreen
