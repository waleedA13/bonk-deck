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
local LunchScene = require(script.Parent.Parent.MainMenu.LunchScene)
local UiKit = require(script.Parent.Parent.UiKit)
local PacksArt = require(script.Parent.PacksArt)
local PacksMachine = require(script.Parent.PacksMachine)
local PacksModel = require(script.Parent.PacksModel)
local PacksPhoneCard = require(script.Parent.PacksPhoneCard)
local PacksTimeline = require(script.Parent.PacksTimeline)
local PacksTiming = require(script.Parent.PacksTiming)
local SettingsController = require(script.Parent.Parent.Settings.SettingsController)

local PacksScreen = {}

local Colors = UiStyle.Colors
local World = UiStyle.World
local WHITE = Color3.new(1, 1, 1)

local STAGE = Vector2.new(1920, 1080)
local KITCHEN = Vector2.new(3072, 1490) -- the shape of the menu's kitchen, cut into 3 x 2 pictures (LunchScene)
local DIM = { vend = 1.26, flip = 0.3, clear = 0.4 } -- the room's dark while cards are shown; see draw
local KITCHEN_TINT = Color3.fromRGB(153, 149, 157) -- looks like 45 % ink over it, so the pack stays the brightest thing
local CENTER = Vector2.new(960, 549) -- where a card is revealed
local CARD = Vector2.new(512, 720)
local FLOOR = 934 -- where the room's floor meets a card standing on it
local THICK = 40 -- how deep a card is, seen edge-on
local LIP = 13 -- the part of its edge that shows under a card facing you
local SLOT_GAP = 552 -- between resting cards
local REST = 0.82 -- a resting card's scale during the reveals; PacksTiming.Summary grows them after
local HALO = Vector2.new(990, 1060)
local SHINE_WIDTH = 820
local CARD_SCALE = 2.4 -- UiKit.card is built at 1 / this, so its words and outlines grow with it
local SUMMARY_HOLD = 0.6 -- the summary waits here for the player; after it the timeline closes
local SLOTS = 3 -- shortcut: the timeline spreads exactly three cards, retime it if Config.Packs.CardsPerPack changes
local TAP_GUARD = 0.5 -- seconds a new button or beat ignores presses: a double tap can't skip one or open another pack
local CELLS = Config.Packs.MaxCardLevel
local CELL_STEP = 58

-- The odds panel and its picture's inside, in stage px.
local PANEL = { x = 1330, y = 435, w = 1060, h = 874 }
local ROWS = { top = 222, bottom = 590 } -- however many tiers can drop share this height
local VEND = { x = 1300, y = 962, w = 700, h = 246 }

-- The summary in stage px. Its buttons stand on one line, either side of the middle, and a sticker's top edge lies on
-- its card. PacksScreen.layout makes them bigger on a phone. Without AGAIN, DONE stands in the middle of their place.
local DONE = { x = 890, y = 1067, w = 400, h = 126 } -- its right end
local AGAIN = { x = 960, y = 1067, w = 500, h = 130 } -- its left end
local TAG = { top = 835, w = 330, h = 100, words = 0.5 } -- `words` is the share of its height its line gets
-- X in the screen's corner, clear of a card at its biggest. The vote's clock has the same place in the other corner, but
-- on a phone the first card is there, so it stands under X.
local CLOSE = { x = 0, y = 0, w = 132, h = 126, margin = 12 }
local AIR = 40 -- the whole summary stands this much higher where there is room, or its buttons touch the screen's edge
local RISE = 0.2 -- seconds the cards take to make room, as long as they swell
-- The pack's one best card stands bigger and higher than the others, in a stronger glow. It grows away from X: its right
-- edge stays put, but for a phone, whose cards are clear of X. `raise` is the most that fits under the top of a phone at
-- the peak of the swell.
local BEST = { grow = 0.05, raise = 18, left = 13, glow = 2, reach = 1.5 }

-- A small phone held sideways, in real px: its cards are PacksPhoneCard's and fill the height, with room over them for
-- their stickers, and the summary's buttons stand in a column under X.
local PHONE = {
	scale = 0.34, -- a stage drawn smaller than this has a usual card's effect under MinText
	shape = 1.9, -- and only a screen this much wider than high has room for the column
	edge = 8,
	right = 10,
	gap = 7, -- between cards
	over = 21.5,
	column = NumberRange.new(96, 124),
	thin = 0.58, -- a card's width over its height, at least
	done = 48,
	again = 66,
	new = 72, -- how wide a sticker is: NEW!, or any other
	level = 99,
}

-- Cells of the Plates picture, and of Emblems and Stickers.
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
	CalmGlow = { art = PacksArt.Glow, x = 960, y = 549, w = HALO.X, h = HALO.Y, z = 10 }, -- reduced motion's light in a reveal
	FloorGlow = { art = PacksArt.Glow, x = 960, y = FLOOR + 16, w = 1500, h = 250, z = 9 },
	Pop = { art = PacksArt.Glow, x = 960, y = 549, w = 1100, h = 1200, z = 11 }, -- the white-hot middle of a hit
	Ring = { art = PacksArt.Ring, x = 960, y = 549, w = 1670, h = 1670, z = 12 },
	Streaks = { art = PacksArt.Streaks, x = 960, y = 540, w = 2600, h = 1300, z = 13 },
}

-- DisplayOrder: over the main menu (21), or in a match over the awards and the map vote (18) but under Settings (20)
-- and LEAVE THE MATCH? (23).
PacksScreen.MENU_LAYER = 25
PacksScreen.MATCH_LAYER = 19

-- The shared pools. The spec keeps what moves at once, 3D shards included, at 40 or fewer (phone budget).
local POOLS: { [string]: number } = { Bits = 26, Stars = 10, Motes = 14 }

-- Lightning over a charging card, as corners in card px from its middle.
local CRACKS = {
	{ Vector2.new(-256, -150), Vector2.new(-190, -190), Vector2.new(-205, -270), Vector2.new(-120, -360) },
	{
		Vector2.new(256, 60),
		Vector2.new(180, 120),
		Vector2.new(215, 200),
		Vector2.new(120, 250),
		Vector2.new(140, 360),
	},
	{ Vector2.new(-256, 200), Vector2.new(-170, 170), Vector2.new(-150, 250), Vector2.new(-60, 280) },
	{ Vector2.new(256, -250), Vector2.new(170, -220), Vector2.new(150, -130), Vector2.new(70, -110) },
}

export type Callbacks = {
	vend: () -> (),
	idle: () -> (), -- the machine is ready again
	skipped: () -> (), -- a press moved the show on
	toVote: () -> (), -- the vote's clock was pressed
	-- Sounds for the part of a phase between two local times (PacksSounds); never the only signal.
	cue: ((rows: string, from: number, to: number, levelUp: boolean) -> ())?,
	click: (() -> ())?, -- X or DONE took a press
}

type Plate = {
	button: ImageButton,
	word: TextLabel,
	cell: number,
	wordY: number?, -- a word that stays at this height: the vote's seconds, over VOTE
}

type Slot = {
	back: ImageLabel,
	edge: Frame, -- the card's thickness, lit from above
	halo: ImageLabel,
	face: Frame?,
	shine: ImageLabel?,
	tag: ImageLabel, -- the summary's sticker: under the card, on a phone on its corner
	tagWord: TextLabel,
	shown: PacksModel.Shown?,
}

type Phase = "Idle" | "Waiting" | "Open" | "Closing"

export type Screen = {
	gui: ScreenGui,
	scale: UIScale,
	stage: Frame,
	backdrop: Frame,
	reach: number, -- how much bigger the speed lines are on a wide phone, so they end past its edges
	under: Frame, -- pictures drawn once behind the backdrop, so none is blank when it first shows
	machine: PacksMachine.Machine,
	shadows: { ImageLabel }, -- behind and under the machine; they come and go with it
	sign: TextLabel,
	odds: CanvasGroup,
	note: TextLabel, -- where packs come from, or why the last press was refused
	layers: { [string]: ImageLabel },
	flood: Frame,
	flash: Frame,
	pools: { [string]: { ImageLabel } },
	cracks: Frame,
	slots: { Slot },
	sticker: ImageLabel,
	stickerWord: TextLabel,
	track: Frame,
	cells: { Frame },
	count: TextLabel,
	stock: ImageLabel, -- the pack icon the count sits on
	vend: Plate,
	skipButton: TextButton,
	closeButton: ImageButton,
	phone: boolean, -- see PHONE
	top: number, -- of the safe area, in stage px
	card: Vector2, -- a card's size at scale 1, in stage px
	shift: { Vector2 }, -- how far the summary's cards move from the timeline's places, so everything fits around them
	vote: Plate, -- the map vote's seconds, while a vote runs behind this screen
	done: Plate,
	beside: UDim2, -- where DONE stands with AGAIN
	alone: UDim2, -- and without
	again: Plate,
	from: GuiButton?, -- what opened it: a gamepad goes back there
	rename: () -> (),
	packs: number?,
	phase: Phase,
	startedAt: number,
	last: { rows: string, t: number },
	clock: PacksModel.Clock?,
	reducedMotion: boolean,
	match: boolean, -- opened between two matches, not from the menu
	late: boolean, -- no time for another pack before the fight
	underWindow: boolean, -- Settings or LEAVE THE MATCH? stood over it in the last frame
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

-- A word's outline doesn't fade with its text.
local function fadeWord(label: TextLabel, transparency: number)
	label.TextTransparency = transparency
	local ink = label:FindFirstChildOfClass("UIStroke")
	if ink then
		ink.Transparency = transparency
	end
end

-- The text size limits are real px, so on a big screen UiKit's keep words tiny here: let each line fill its box.
local function fillBox(line: Instance?, smallest: number?)
	local limit = line and line:FindFirstChildOfClass("UITextSizeConstraint")
	if limit then
		limit.MaxTextSize = 100
		limit.MinTextSize = smallest or limit.MinTextSize
	end
end

local function corner(parent: Instance, radius: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = parent
end

-- UiKit pieces are sized for a 1:1 screen, so on this stage they are built small and scaled up whole.
local function grow(object: GuiObject, scale: number): UIScale
	local s = Instance.new("UIScale")
	s.Scale = scale
	s.Parent = object
	return s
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

-- Public for the spec: a script can't set GuiState.
function PacksScreen.sink(made: Plate, down: boolean)
	setCell(made.button, PacksArt.PlateCell, 2, made.cell + (if down then 1 else 0))
	made.word.Position = UDim2.fromScale(0.5, made.wordY or (if down then 0.5 else 0.42))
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
		if button.Interactable then -- else `draw` holds it: VEND while a pack opens
			PacksScreen.sink(made, button.GuiState == Enum.GuiState.Press)
		end
	end)
	PacksScreen.sink(made, false)
	button.Parent = parent
	return made
end

-- A small button in the other buttons' style: the gold plate's two ends side by side, tinted. The cut falls where the
-- two match best, and the right end fades in over the left one before it, or the scratches and shine stop at a line.
local LEFT_END, RIGHT_END, BLEND = 121, 88, 40
local function smallPlate(name: string, stage: Frame, text: string, color: Color3, onPress: () -> ()): Plate
	local made = plate(name, stage, GOLD, text, CLOSE, 20, onPress)
	local button = made.button
	button.ImageTransparency = 1 -- it only says which cell, up or pressed
	made.word.Size = UDim2.fromScale(0.72, 0.45)
	made.word.ZIndex = 2
	fillBox(made.word)
	local whole = LEFT_END + RIGHT_END
	local function half(side: string, x: number, from: number, px: number): ImageLabel
		local image = picture(side, button, PacksArt.Plates, 1)
		image.AnchorPoint = Vector2.zero
		image.ImageColor3 = color
		image.ImageRectSize = Vector2.new(px, PacksArt.PlateCell.Y)
		image.Position = UDim2.fromScale(x / whole, 0)
		image.Size = UDim2.fromScale(px / whole, 1)
		image.Visible = true
		local function follow()
			image.ImageRectOffset = button.ImageRectOffset + Vector2.new(from, 0)
		end
		button:GetPropertyChangedSignal("ImageRectOffset"):Connect(follow)
		follow()
		return image
	end
	half("Left", 0, 0, LEFT_END)
	local wide = BLEND + RIGHT_END
	local right = half("Right", LEFT_END - BLEND, PacksArt.PlateCell.X - wide, wide) -- made last, so it is on top
	local fade = Instance.new("UIGradient")
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(BLEND / wide, 0),
		NumberSequenceKeypoint.new(1, 0),
	})
	fade.Parent = right
	return made
end

local tint = PacksModel.tint

-- The summary came up under the player's finger a moment ago.
local function fresh(screen: Screen): boolean
	local clock = screen.clock
	return clock ~= nil and os.clock() - screen.startedAt < clock.summary + TAP_GUARD
end

local function click(screen: Screen)
	local play = screen.callbacks.click
	if play then
		play()
	end
end

local function memeMode(): boolean
	local player: Player? = Players.LocalPlayer -- none in the specs
	return player == nil or player:GetAttribute("SettingMemeMode") ~= 0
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
	local promise = words("Pity", odds, 40, at(1330, 726), span(960, 128))
	promise.TextWrapped = true
	promise.ZIndex = 3
	local note = words("Note", odds, 40, at(1330, 818), span(960, 58))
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

local function buildCracks(stage: Frame): Frame
	local cracks = box("Cracks", stage, 17)
	for _, line in CRACKS do
		for k = 2, #line do
			local a, b = line[k - 1], line[k]
			local along = b - a
			local bolt = box("Bolt", cracks, 1, WHITE)
			bolt.Position = UDim2.fromScale(0.5 + (a.X + b.X) / 2 / CARD.X, 0.5 + (a.Y + b.Y) / 2 / CARD.Y)
			bolt.Size = UDim2.new((along.Magnitude + 6) / CARD.X, 0, 0, 9 - k) -- shrinks with the card
			bolt.Rotation = math.deg(math.atan2(along.Y, along.X))
			local glow = Instance.new("UIStroke")
			glow.Thickness = 7
			glow.Parent = bolt
		end
	end
	return cracks
end

local function slotX(i: number): number
	return (i - (SLOTS + 1) / 2) * SLOT_GAP
end

local function buildSlot(stage: Frame, i: number): Slot
	local tag = picture(`Tag{i}`, stage, PacksArt.Plates, 8)
	setCell(tag, PacksArt.PlateCell, 2, NAVY)
	tag.AnchorPoint = Vector2.new(0.5, 0)
	local edge = box(`Edge{i}`, stage, 6, WHITE)
	corner(edge, UDim.new(0, 30))
	local lit = Instance.new("UIGradient")
	lit.Rotation = 90
	lit.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, WHITE),
		ColorSequenceKeypoint.new(0.5, Color3.new(0.8, 0.8, 0.8)),
		ColorSequenceKeypoint.new(1, Color3.new(0.55, 0.55, 0.55)),
	})
	lit.Parent = edge
	return {
		back = picture(`Back{i}`, stage, PacksArt.CardBack, 7),
		edge = edge,
		halo = picture(`Halo{i}`, stage, PacksArt.Glow, 6),
		face = nil,
		shine = nil,
		tag = tag,
		tagWord = words("Word", tag, 56, UDim2.fromScale(0.5, 0.42), UDim2.fromScale(0.7, TAG.words)),
		shown = nil,
	}
end

-- The room behind the machine: the lunch menu's kitchen, still and darker. PacksScreen.layout sets its size.
local function kitchen(stage: Instance): Frame
	local room = box("Backdrop", stage, 2)
	room.Position = UDim2.fromScale(0.5, 0.5)
	local function add(name: string, z: number, x: number, y: number, size: UDim2)
		local image = picture(name, room, LunchScene.SHEETS[name], z)
		image.Position = UDim2.fromScale(x, y)
		image.Size = size
		image.ImageColor3 = KITCHEN_TINT
		image.Visible = true
	end
	local sun = 12.002 / 26 -- of the width, as in the menu
	add("Sunburst", 1, 0.5, 0.46, UDim2.fromScale(sun, sun * KITCHEN.X / KITCHEN.Y)) -- seen through the hatch
	for i = 0, 5 do
		-- a hair bigger than its share, so no gap shows between two pictures: 3 px is about one on a phone
		add(`Set{i + 1}`, 2, (i % 3 + 0.5) / 3, (i // 3 + 0.5) / 2, UDim2.new(1 / 3, 3, 1 / 2, 3))
	end
	return room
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
	gui.DisplayOrder = PacksScreen.MENU_LAYER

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
	local backdrop = kitchen(stage)
	local under = box("Warm", stage, 1)
	under.Position = UDim2.fromScale(0.5, 0.5)

	local shadows: { ImageLabel } = {}
	local function shadow(name: string, x: number, y: number, w: number, h: number)
		local image = picture(name, stage, PacksArt.Glow, 3)
		image.ImageColor3 = Colors.Ink
		image.Position = UDim2.fromOffset(x, y)
		image.Size = UDim2.fromOffset(w, h)
		image.Visible = true
		table.insert(shadows, image)
	end
	shadow("WallShadow", 513, 561, 1400, 1550) -- the machine is as green as the kitchen's wall
	shadow("FloorShadow", 495, 940, 890, 220)
	local machine = PacksMachine.new(stage, 3, 14)
	local sign = words("Sign", machine.view, 68, UDim2.fromOffset(559, 228), UDim2.fromOffset(231, 83))
	sign.Rotation = -9
	sign.Text = PacksModel.WORDS.topper

	local layers: { [string]: ImageLabel } = {}
	for name, def in LAYERS do
		layers[name] = picture(name, stage, def.art, def.z)
	end
	setCell(layers.Ring, PacksArt.RingCell, 4, 0)

	local screen: Screen
	local vendPlate = plate("Vend", stage, GOLD, PacksModel.WORDS.vend, VEND, 5, function()
		PacksScreen.vend(screen)
	end)
	local stock = emblem("Stock", stage, PACK_ICON, 5)
	stock.Position = UDim2.fromOffset(1765, 955)
	stock.Size = UDim2.fromOffset(200, 200)
	local count = words("Count", stock, 70, UDim2.fromScale(0.86, 0.8), UDim2.fromScale(0.8, 0.4))

	local pools: { [string]: { ImageLabel } } = {}
	for pool, size in POOLS do
		pools[pool] = {}
		for i = 1, size do
			local mote = pool == "Motes"
			local speck = picture(`{pool}{i}`, stage, if mote then PacksArt.Glow else PacksArt.Bits, 14)
			if not mote then
				speck.ImageRectSize = PacksArt.BitCell
			end
			table.insert(pools[pool], speck)
		end
	end

	local slots: { Slot } = {}
	for i = 1, SLOTS do
		table.insert(slots, buildSlot(stage, i))
	end

	local cracks = buildCracks(stage)
	local sticker = picture("Sticker", stage, PacksArt.Stickers, 17)
	setCell(sticker, PacksArt.PlateCell, 2, 0)
	local stickerWord = words("Word", sticker, 76, UDim2.fromScale(0.5, 0.42), UDim2.fromScale(0.72, 0.5))
	local track = box("LevelTrack", stage, 17, Colors.Panel)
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

	local done = plate("Done", stage, NAVY, PacksModel.WORDS.done, DONE, 20, function()
		PacksScreen.finish(screen)
	end)
	done.button.AnchorPoint = Vector2.new(1, 1)
	local again = plate("Again", stage, GOLD, PacksModel.WORDS.again, AGAIN, 20, function()
		if fresh(screen) then
			return
		end
		PacksScreen.reset(screen)
		callbacks.vend()
	end)
	again.button.AnchorPoint = Vector2.new(0, 1)
	local closeButton = smallPlate("Close", stage, "X", Colors.Danger, function()
		PacksScreen.close(screen)
	end).button
	closeButton.AnchorPoint = Vector2.new(1, 0)
	local vote = smallPlate("Vote", stage, "", WHITE, function()
		callbacks.toVote()
	end)
	vote.button.AnchorPoint = Vector2.zero
	vote.button.Visible = false
	vote.word.Size, vote.wordY = UDim2.fromScale(0.86, 0.36), 0.26
	PacksScreen.sink(vote, false)
	local voteWord = words("Under", vote.button, 40, UDim2.fromScale(0.5, 0.6), UDim2.fromScale(0.86, 0.33))
	voteWord.Text = PacksModel.WORDS.vote
	voteWord.ZIndex = 2
	fillBox(voteWord)

	local odds, note, rename = buildOdds(stage, rows, pity)
	screen = {
		gui = gui,
		scale = scale,
		stage = stage,
		backdrop = backdrop,
		reach = 1,
		under = under,
		machine = machine,
		shadows = shadows,
		sign = sign,
		odds = odds,
		note = note,
		rename = rename,
		layers = layers,
		flood = cover("Flood", 8, WHITE),
		flash = cover("Flash", 18, WHITE),
		pools = pools,
		cracks = cracks,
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
		phone = false,
		top = 0,
		card = CARD,
		shift = {},
		vote = vote,
		done = done,
		beside = done.button.Position,
		alone = done.button.Position,
		again = again,
		from = nil,
		packs = nil,
		phase = "Idle",
		startedAt = 0,
		last = { rows = "", t = 0 },
		clock = nil,
		reducedMotion = reducedMotion,
		match = false,
		late = false,
		underWindow = false,
		callbacks = callbacks,
		connections = {},
	}
	local function fit()
		PacksScreen.layout(screen, gui.AbsoluteSize, GuiService.TopbarInset.Max.Y)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(fit) -- the bar's height comes later than the screen
	gui.Parent = playerGui
	fit()
	PacksScreen.setPacks(screen, nil)
	task.spawn(function()
		local art: { Instance } = { odds, stock, sticker, pools.Bits[1], pools.Stars[1], slots[1].back }
		table.move(PacksMachine.instances(machine), 1, 2, #art + 1, art)
		for _, image in layers do
			table.insert(art, image)
		end
		for i, image in art do
			if image:IsA("ImageLabel") then
				warm(under, image, `Art{i}`)
			end
		end
		for _, piece in backdrop:GetChildren() do -- not warmed: the menu behind has drawn them already
			table.insert(art, piece)
		end
		pcall(function()
			ContentProvider:PreloadAsync(art)
		end)
	end)
	return screen
end

-- The summary on a small phone (PHONE): the cards as big as they can be, beside a column with its two buttons.
local function layoutPhone(screen: Screen, size: Vector2, scale: number)
	local held, below = PacksTimeline.sample(PacksTiming.Summary, SUMMARY_HOLD - 0.01, 0).Face2, CENTER.Y - STAGE.Y / 2
	local column = math.clamp(size.X * 0.17, PHONE.column.Min, PHONE.column.Max)
	local room = size.X - PHONE.edge - PHONE.gap - column - PHONE.right
	local wide = (room - (SLOTS - 1) * PHONE.gap) / SLOTS
	local high = math.min(size.Y - PHONE.over - PHONE.edge, wide / PHONE.thin)
	wide = math.min(wide, (SLOT_GAP * scale - 2) * held.sx / REST) -- 2 px between them if they stood straight; leaning corners may cross
	screen.card = Vector2.new(wide, high) / held.sx / scale

	local middle = (Vector2.new(PHONE.edge + room / 2, size.Y - PHONE.edge - high / 2) - size / 2) / scale
	for i, slot in screen.slots do
		local x = middle.X + (i - (SLOTS + 1) / 2) * (wide + PHONE.gap) / scale
		screen.shift[i] = Vector2.new(x - slotX(i), middle.Y - below - held.y)
		slot.tag.Rotation = -4
	end
	local low = (STAGE + size / scale) / 2 - Vector2.new(PHONE.right, PHONE.edge) / scale -- of the column, stage px
	local done, again = screen.done.button, screen.again.button
	done.Size = UDim2.fromOffset(math.ceil(column / scale), math.ceil(PHONE.done / scale))
	again.Size = UDim2.fromOffset(math.ceil(column / scale), math.ceil(PHONE.again / scale))
	again.Position = UDim2.fromOffset(low.X - column / scale, low.Y)
	local up = (PHONE.again + PHONE.edge + 1) / scale
	screen.beside, screen.alone = UDim2.fromOffset(low.X, low.Y - up), UDim2.fromOffset(low.X, low.Y - up / 2)
end

local function placeDone(screen: Screen)
	screen.done.button.Position = if screen.again.button.Visible then screen.beside else screen.alone
end

-- `size` is the safe area's, `top` the height of Roblox's bar over it.
function PacksScreen.layout(screen: Screen, size: Vector2, top: number)
	if size.X > 0 and size.Y > 0 then
		local scale = math.min(size.X / STAGE.X, size.Y / STAGE.Y)
		screen.scale.Scale = scale
		-- The backdrop covers the whole display, past the safe area's insets on both sides.
		local cover = 1.16 * math.max(size.X / STAGE.X, size.Y / STAGE.Y) / scale
		-- The stage is centred under the top bar, so the room reaches that much further, both ways, with 24 px to spare.
		local high = math.max(STAGE.Y * cover, (size.Y + 2 * (top + 24)) / scale)
		screen.backdrop.Size = UDim2.fromOffset(high * KITCHEN.X / KITCHEN.Y, high)
		local streaks = LAYERS.Streaks
		screen.reach = math.max(1, STAGE.X * cover / streaks.w, STAGE.Y * cover / streaks.h)

		-- On a phone the stage is drawn at a quarter: nothing to press goes under MinTouch, no sticker's words under
		-- MinText (1 px over, for rounding), and the cards rise by what that takes.
		local buttons = math.max(1, UiStyle.MinTouch / (DONE.h * scale))
		local tags = math.max(1, (UiStyle.MinText + 1) / (TAG.words * TAG.h * scale))
		local grown = AGAIN.h * (buttons - 1) + TAG.h * (tags - 1)
		local air = if buttons > 1 then 0 else math.max(0, AIR - grown) -- in a tiny window the last card would reach X
		screen.beside = UDim2.fromOffset(DONE.x, DONE.y - air)
		screen.alone = UDim2.fromOffset(CENTER.X + DONE.w * buttons / 2, DONE.y - air)
		screen.again.button.Position = UDim2.fromOffset(AGAIN.x, AGAIN.y - air)
		-- rounded up: Roblox cuts an offset to a whole number, which would leave them just short
		screen.done.button.Size = UDim2.fromOffset(DONE.w * buttons, math.ceil(DONE.h * buttons))
		screen.again.button.Size = UDim2.fromOffset(AGAIN.w * buttons, math.ceil(AGAIN.h * buttons))
		for i, slot in screen.slots do
			slot.tag.Position = UDim2.fromOffset(CENTER.X + slotX(i), TAG.top - grown - air)
			slot.tag.Size = UDim2.fromOffset(TAG.w * tags, TAG.h * tags)
			slot.tag.Rotation = 0
			screen.shift[i] = Vector2.new(0, -grown - air)
		end
		screen.phone = scale < PHONE.scale and size.X >= PHONE.shape * size.Y
		screen.top = (STAGE.Y - size.Y / scale) / 2
		screen.card = CARD
		screen.again.word.Size = UDim2.fromScale(0.72, if screen.phone then 0.62 else 0.5) -- there VEND over AGAIN
		if screen.phone then
			layoutPhone(screen, size, scale)
		end
		placeDone(screen)
		local corners = { [screen.closeButton] = 1, [screen.vote.button] = -1 }
		for button, side in corners do
			button.Size = UDim2.fromOffset(CLOSE.w * buttons, math.ceil(CLOSE.h * buttons))
			local from = (STAGE + Vector2.new(side * size.X, -size.Y) / scale) / 2 -- the screen's corner, in stage px
			button.Position = UDim2.fromOffset(from.X - side * CLOSE.margin, from.Y + CLOSE.margin)
		end
		if screen.phone then
			local close = screen.closeButton
			screen.vote.button.Position = close.Position
				+ UDim2.fromOffset(-close.Size.X.Offset, close.Size.Y.Offset + math.ceil(PHONE.edge / scale))
		end
	end
end

--------------------------------------------------------------------------------------------------------------
-- Drawing one moment

type Pose = PacksTimeline.Pose
type Poses = { [string]: Pose }
-- The part of a pose a card needs; resting cards have no row of their own.
type Place = { sx: number, sy: number, rotation: number, transparency: number, x: number, y: number }

-- Reduced motion's glow behind the pack: one size, and never brighter than `veil`.
local CALM = { scale = 1.15, veil = 0.5 }

-- Whether a layer may show. Reduced motion keeps one soft light: behind the pack, then in a flip.
local function allowed(name: string, flipping: boolean, reducedMotion: boolean): boolean
	if not reducedMotion then
		return name ~= "CalmGlow"
	end
	return name == (if flipping then "CalmGlow" else "FocusGlow")
end

local function drawLayers(screen: Screen, poses: Poses, accent: Color3, flipping: boolean, dim: boolean)
	for name, image in screen.layers do
		local pose: Pose?, def = poses[name], LAYERS[name]
		image.Visible = pose ~= nil and allowed(name, flipping, screen.reducedMotion)
		if pose then
			local lift = ((def.pivotY or 0.5) - 0.5) * def.h * (1 - pose.sy)
			if name == "FloorGlow" then
				lift += (screen.card.Y - CARD.Y) / 2 -- under a phone's taller card
			end
			image.Position = UDim2.fromOffset(def.x + pose.x, def.y + pose.y + lift)
			local reach = if name == "Streaks" then screen.reach else 1
			image.Size = UDim2.fromOffset(def.w * pose.sx * reach, def.h * pose.sy * reach)
			image.Rotation = pose.rotation
			image.ImageTransparency = pose.transparency
			if screen.reducedMotion and name == "FocusGlow" then
				image.Visible = image.Visible and pose.x == 0 -- not again at the best card's place
				image.Size = UDim2.fromOffset(def.w * CALM.scale, def.h * CALM.scale)
				image.ImageTransparency = math.max(pose.transparency, CALM.veil)
			end
			image.ImageColor3 = tint(pose.tint, accent)
		end
	end
	local ring: Pose? = poses.Ring
	if ring then
		setCell(screen.layers.Ring, PacksArt.RingCell, 4, math.min(15, math.floor(ring.u * 16)))
	end
	local flood: Pose? = poses.Flood
	local clear = math.min(if flood then flood.transparency else 1, if dim then DIM.clear else 1)
	screen.flood.Visible = clear < 1
	screen.flood.BackgroundTransparency = clear
	if flood then
		screen.flood.BackgroundColor3 = tint(flood.tint, accent)
	end
	local flash: Pose? = poses.WhiteFlash
	screen.flash.Visible = flash ~= nil and not screen.reducedMotion
	if flash then
		screen.flash.BackgroundTransparency = flash.transparency
		screen.flash.BackgroundColor3 = tint(flash.tint, accent)
		screen.flash.ZIndex = if flipping then 14 else 18 -- behind a turned card (15 up), over the torn pack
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
		speck.Visible = pose ~= nil and i < pose.count and not screen.reducedMotion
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

-- Soft specks: a puff along the floor when a plain card lands, or dust hanging in a bright card's light.
local function drawMotes(screen: Screen, poses: Poses, accent: Color3)
	local dust: Pose? = poses.Dust
	local pose: Pose? = dust or poses.Motes
	for index, speck in screen.pools.Motes do
		local i = index - 1
		speck.Visible = pose ~= nil and i < pose.count and not screen.reducedMotion
		if pose and speck.Visible then
			local a, b = (i * 0.618) % 1, (i * 0.414 + 0.3) % 1
			if dust then
				local side = if i % 2 == 0 then 1 else -1
				local travel = 1 - (1 - pose.u) ^ 3
				speck.Position = UDim2.fromOffset(
					CENTER.X + side * (150 + 110 * a + (120 + 150 * b) * travel),
					FLOOR + (screen.card.Y - CARD.Y) / 2 - 10 - 55 * b * travel
				)
				speck.Size = UDim2.fromOffset(130 + 190 * travel, 70 + 90 * travel)
				speck.ImageTransparency = pose.transparency
			else
				speck.Position =
					UDim2.fromOffset(CENTER.X + (a - 0.5) * 1560, FLOOR - 760 * ((b + 0.12 * os.clock()) % 1))
				local size = 16 + 12 * (i % 3)
				speck.Size = UDim2.fromOffset(size, size)
				speck.ImageTransparency = math.max(pose.transparency, 0.35 * math.sin(os.clock() * 3 + i))
			end
			speck.ImageColor3 = accent:Lerp(WHITE, 0.55)
		end
	end
end

-- The slab a card is cut from: its lit lip under the card, and its whole depth once the card turns.
local function drawEdge(edge: Frame, size: Vector2, place: Place, yaw: number, color: Color3)
	local depth = THICK * math.sin(math.rad(yaw))
	local tilt = math.rad(place.rotation)
	local x, y = depth / 2 * place.sy, LIP / 2 * place.sy
	edge.Position = UDim2.fromOffset(
		CENTER.X + place.x + x * math.cos(tilt) - y * math.sin(tilt),
		CENTER.Y + place.y + x * math.sin(tilt) + y * math.cos(tilt)
	)
	edge.Size = UDim2.fromOffset(size.X * place.sx + math.abs(depth) * place.sy + 20, (size.Y + LIP) * place.sy + 20)
	edge.Rotation = place.rotation
	edge.BackgroundColor3 = color:Lerp(WHITE, 0.25 + 0.6 * math.abs(depth) / THICK)
end

-- The lightning over the card's back while it charges.
local function drawCracks(screen: Screen, poses: Poses, card: PacksTimeline.CardPose?, wide: number, accent: Color3)
	local cracks: Pose? = poses.Cracks
	screen.cracks.Visible = cracks ~= nil and card ~= nil and not card.face and not screen.reducedMotion
	if cracks and card and screen.cracks.Visible then
		screen.cracks.Position = UDim2.fromOffset(CENTER.X + card.x, CENTER.Y + card.y)
		screen.cracks.Size = UDim2.fromOffset(screen.card.X * card.sx * wide, screen.card.Y * card.sy)
		screen.cracks.Rotation = card.rotation
		local bolts = screen.cracks:GetChildren() :: { any }
		for i, bolt in bolts do
			bolt.Visible = i <= math.ceil(cracks.sx * #bolts) -- they spread as it charges
			bolt.BackgroundTransparency = cracks.transparency
			bolt.UIStroke.Transparency = 0.45 + 0.55 * cracks.transparency
			bolt.UIStroke.Color = accent
		end
	end
end

local function drawCards(screen: Screen, phase: string, poses: Poses, flip: number, accent: Color3)
	local turning = if phase == "Flip" then PacksTimeline.card(poses, screen.reducedMotion) else nil
	local wide = if turning then math.max(0.015, math.abs(math.cos(math.rad(turning.yaw)))) else 1
	drawCracks(screen, poses, turning, wide, accent)
	local size = screen.card
	local others: Pose? = poses.RestOfRow
	local restShows = phase == "Flip" and (others == nil or others.transparency < 0.5)
	for i, slot in screen.slots do
		local x = slotX(i)
		local active = phase == "Flip" and i == flip
		local lean = if screen.reducedMotion then 0 else PacksModel.LEAN[i]
		local rest: Place = { sx = REST, sy = REST, rotation = 0, transparency = 0, x = x, y = 0 }
		local back: Place?, face: Place? = nil, nil
		if phase == "Vend" then
			back = poses[`Spread{i}`]
			if back and screen.reducedMotion then
				back.rotation = 0
			end
		elseif phase == "Summary" then
			face = poses[`Face{i}`]
		elseif active and turning then
			local place: Place = {
				sx = turning.sx * wide,
				sy = turning.sy,
				-- its lean goes as the other cards do
				rotation = turning.rotation
					+ (if turning.face or not others then 0 else lean * (1 - others.transparency)),
				transparency = 0,
				x = turning.x,
				y = turning.y,
			}
			if turning.face then
				face = place
			end
			if turning.veil < 1 then
				local cover = table.clone(place)
				cover.transparency = turning.veil
				back = cover
			end
		elseif restShows and i < flip then
			face = rest
		elseif restShows then
			rest.rotation = lean
			back = rest
		end

		slot.back.Visible = back ~= nil and slot.shown ~= nil
		if back then
			slot.back.Position = UDim2.fromOffset(CENTER.X + back.x, CENTER.Y + back.y)
			slot.back.Size = UDim2.fromOffset(size.X * back.sx, size.Y * back.sy)
			slot.back.Rotation = back.rotation
			slot.back.ImageTransparency = back.transparency
			slot.back.ZIndex = if active then 17 elseif phase == "Vend" then 13 else 7 -- out of the pack, behind its front
		end
		local card = slot.face
		if card then
			card.Visible = face ~= nil and face.transparency < 0.5
			if face then
				card.Position = UDim2.fromOffset(CENTER.X + face.x, CENTER.Y + face.y)
				card.Size = UDim2.fromOffset(size.X * face.sx / CARD_SCALE, size.Y * face.sy / CARD_SCALE)
				card.Rotation = face.rotation
				card.ZIndex = if active then 16 else 7
			end
		end
		local seen: Place? = face or back
		slot.edge.Visible = seen ~= nil and slot.shown ~= nil and seen.transparency < 0.5
		if seen and slot.shown then
			-- a card's own colour only once its face shows
			local color = if face or active then UiStyle.rarity(slot.shown.tier).color else World.ButterWall
			drawEdge(slot.edge, size, seen, if active and turning then turning.yaw else 0, color)
			slot.edge.ZIndex = if active then 15 elseif phase == "Vend" then 12 else 6
			-- a designed background has its own shaped outline, so the straight slab behind it only shows near edge-on
			local designed = if face and card then card:FindFirstChild("Picture") :: ImageLabel? else nil
			local solid = 1
			if designed and designed.ImageTransparency == 0 then
				solid = if not (active and turning)
					then 0
					elseif screen.reducedMotion then 1 - turning.veil
					else PacksModel.slab(turning.yaw)
			end
			slot.edge.BackgroundTransparency = 1 - solid
		end
		local shine = slot.shine
		if shine then
			local foil: Pose? = if active and not screen.reducedMotion then poses.Foil else nil
			shine.Visible = foil ~= nil
			if foil then
				local left, right, from, to = PacksModel.shine(foil.x / CARD.X, SHINE_WIDTH / CARD.X)
				shine.Position = UDim2.fromScale((left + right) / 2, 0.5)
				shine.Size = UDim2.fromScale(right - left, 0.88)
				shine.ImageRectOffset = Vector2.new(from * PacksArt.ShineSize.X, 0)
				shine.ImageRectSize = Vector2.new((to - from) * PacksArt.ShineSize.X, PacksArt.ShineSize.Y)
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
			slot.halo.Size = UDim2.fromOffset(HALO.X * halo.sx * size.X / CARD.X, HALO.Y * halo.sy * size.Y / CARD.Y)
			slot.halo.ImageTransparency = halo.transparency
		end
		slot.tag.Visible = phase == "Summary" and card ~= nil and card.Visible
		if slot.tag.Visible and face and slot.shown and (screen.phone or screen.phase == "Open") then
			local high = slot.tag.Size.Y.Offset
			if screen.phone then -- on the card's top left corner: under it there is no room
				local broad = (if slot.shown.sticker == "New" then PHONE.new else PHONE.level) / screen.scale.Scale
				local left, top = face.x - size.X * face.sx / 2, face.y - size.Y * face.sy / 2
				slot.tag.Size = UDim2.fromOffset(broad, high)
				slot.tag.Position =
					UDim2.fromOffset(CENTER.X + left + broad / 2, math.max(CENTER.Y + top - high / 2, screen.top))
			else
				slot.tag.Position = UDim2.fromOffset(CENTER.X + face.x, slot.tag.Position.Y.Offset)
			end
		end
	end
end

-- Whether the last card is rarer than the one before it: cards lie in reveal order, so it is the only best one.
local function standsOut(slots: { Slot }): boolean
	local last, before = slots[SLOTS].shown, slots[SLOTS - 1].shown
	return last ~= nil and before ~= nil and last.tier ~= before.tier
end

-- `grown`: how far the pack's best card is on its way to standing out, 0 to 1.
local function drawBest(screen: Screen, face: Pose, halo: Pose, grown: number)
	for _, pose in { face, halo } do
		pose.sx *= 1 + BEST.grow * grown
		pose.sy *= 1 + BEST.grow * grown
		pose.x -= if screen.phone then 0 else BEST.left * grown
		pose.y -= BEST.raise * grown
	end
	halo.transparency = math.max(0, 1 - (1 - halo.transparency) * (1 + (BEST.glow - 1) * grown))
	halo.sx *= 1 + (BEST.reach - 1) * grown
	halo.sy *= 1 + (BEST.reach - 1) * grown
end

-- The sticker slams on every card (NEW, LEVEL 3, or the Brain Cells of a maxed copy); the bar only on a level up.
local function drawSticker(screen: Screen, poses: Poses, shown: PacksModel.Shown?)
	local pose: Pose? = poses.Sticker
	screen.sticker.Visible = pose ~= nil and shown ~= nil
	local card = PacksTimeline.card(poses, screen.reducedMotion)
	local x = CENTER.X + (if card then card.x else 0) -- over its card
	local top = CENTER.Y - screen.card.Y / 2
	if screen.phone and card then -- there they sit on the card's edge, so they follow it down into the row
		top += card.y + screen.card.Y * (1 - math.min(card.sy, 1)) / 2
	end
	if pose and shown then
		setCell(screen.sticker, PacksArt.PlateCell, 2, EMBLEM[shown.tier] or 0)
		screen.sticker.Position = UDim2.fromOffset(x, top - (if screen.phone then 40 else 99))
		screen.sticker.Size = UDim2.fromOffset(480 * pose.sx, 169 * pose.sy)
		screen.sticker.Rotation = pose.rotation
		screen.sticker.ImageTransparency = pose.transparency
		fadeWord(screen.stickerWord, pose.transparency)
		screen.stickerWord.Text = PacksModel.stickerText(shown)
	end
	local bar: Pose? = if shown and shown.sticker == "LevelUp" then poses.LevelTrack else nil
	screen.track.Visible = bar ~= nil
	if bar and shown then
		screen.track.Position = UDim2.fromOffset(x, top + (if screen.phone then 92 else -28))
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
			t = if screen.reducedMotion then SUMMARY_HOLD - 0.01 else math.min(t, SUMMARY_HOLD - 0.01)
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
		poses.MachineRoot = poses.IdleRoot -- fades in, its shadows and sign with it
	end
	if phase == "Vend" and poses.Rays then
		poses.Burst = burst(poses.Rays)
	elseif phase == "Summary" then
		local moved = math.sin(math.min(t / RISE, 1) * math.pi / 2)
		for i, shift in screen.shift do
			for _, name in { `Face{i}`, `Halo{i}` } do
				local pose: Pose? = poses[name]
				if pose then
					pose.x += shift.X * moved
					pose.y += shift.Y * moved
				end
			end
		end
		local bestFace: Pose?, bestHalo: Pose? = poses[`Face{SLOTS}`], poses[`Halo{SLOTS}`]
		if bestFace and bestHalo and standsOut(screen.slots) then
			drawBest(screen, bestFace, bestHalo, moved)
		end
	end
	-- PacksTiming clears the dark after every card, which would blink the bright kitchen. So the dark stays, from the
	-- machine's exit until the last card's own dark is in: both times are when PacksTiming's dark is deeper than DIM's.
	local dim = clock ~= nil
		and (phase == "Vend" and t >= DIM.vend or phase == "Flip" and (flip < #clock.flips or t < DIM.flip))
	drawLayers(screen, poses, accent, phase == "Flip", dim)
	PacksMachine.draw(screen.machine, poses, accent, os.clock() % 600, screen.reducedMotion)
	local view = screen.machine.view
	for _, image in screen.shadows do
		image.Visible, image.ImageTransparency = view.Visible, view.ImageTransparency
	end
	PacksMachine.drawShards(screen.machine, poses, accent, screen.reducedMotion)
	local root: Pose? = poses.MachineRoot
	fadeWord(screen.sign, if root then root.transparency else 0)
	screen.sign.Visible = root == nil or root.transparency < 0.5
	drawOdds(screen, poses.Odds)
	drawPool(screen, "Bits", poses.Bits, flip)
	drawPool(screen, "Stars", poses.Stars, flip)
	drawMotes(screen, poses, accent)
	drawCards(screen, phase, poses, flip, accent)
	drawSticker(screen, poses, if active then active.shown else nil)
	local held = phase == "Summary" and screen.phase == "Open"
	screen.done.button.Visible = held
	screen.again.button.Visible = held and (screen.packs or 0) > 0 and not screen.late
	placeDone(screen)
	screen.skipButton.Visible = screen.phase == "Open" and not held
	local machine = if screen.phase == "Idle" then not screen.late else phase ~= "Summary" or screen.phase == "Closing"
	local offered = machine and poses.Odds ~= nil
	screen.vend.button.Visible = offered
	screen.vend.button.Interactable = screen.phase == "Idle"
	screen.stock.Visible = offered and screen.packs ~= nil
	if screen.phase ~= "Idle" then
		PacksScreen.sink(screen.vend, poses.ButtonDown ~= nil)
	end
	screen.closeButton.Visible = screen.phase == "Idle" or held
	cue(screen, rows, t, active ~= nil and active.shown ~= nil and active.shown.sticker == "LevelUp")
end

--------------------------------------------------------------------------------------------------------------
-- State

-- Whether the ScreenGui `name` beside this one is up.
function PacksScreen.shown(screen: Screen, name: string): boolean
	local gui = screen.gui.Parent and screen.gui.Parent:FindFirstChild(name)
	return gui ~= nil and gui:IsA("ScreenGui") and gui.Enabled
end

-- Settings, LEAVE THE MATCH? or, in a match, the main menu stands over this screen, so a gamepad's selection and its B
-- belong there.
function PacksScreen.covered(screen: Screen): boolean
	return SettingsController.isOpen()
		or PacksScreen.shown(screen, "LeaveBox")
		or (screen.match and PacksScreen.shown(screen, "MainMenu"))
end

local function focus(screen: Screen, button: GuiButton)
	local gamepad = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
	if screen.gui.Enabled and gamepad and not PacksScreen.covered(screen) then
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
	PacksScreen.sink(screen.vend, false)
	screen.callbacks.idle()
end

-- One frame of the show, at `now` on os.clock (specs set it).
function PacksScreen.step(screen: Screen, now: number?)
	local elapsed = (now or os.clock()) - screen.startedAt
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
	local selected, covered = GuiService.SelectedObject, PacksScreen.covered(screen)
	local machine = screen.phase == "Idle" and selected == screen.vend.button
	local gone = (machine or selected == screen.again.button or selected == screen.vote.button)
		and not (selected :: GuiObject).Visible
	if gone or (screen.underWindow and not covered) then
		PacksScreen.refocus(screen)
	end
	screen.underWindow = covered
end

function PacksScreen.setMatch(screen: Screen, on: boolean)
	screen.match, screen.late = on, false
	screen.gui.DisplayOrder = if on then PacksScreen.MATCH_LAYER else PacksScreen.MENU_LAYER
end

-- The seconds the map vote behind this screen still takes; nil while there is none.
function PacksScreen.setVote(screen: Screen, seconds: number?)
	screen.vote.button.Visible = seconds ~= nil
	screen.vote.word.Text = tostring(seconds or "")
end

function PacksScreen.setPacks(screen: Screen, packs: number?)
	screen.packs = packs
	screen.count.Text = if packs then `x{math.min(packs, 99)}` else ""
	screen.vend.cell = if packs and packs > 0 then GOLD else NAVY -- gold only when there is something to open
	if screen.phase == "Idle" then -- else `draw` holds it
		PacksScreen.sink(screen.vend, false)
	end
end

function PacksScreen.setReducedMotion(screen: Screen, reduced: boolean)
	screen.reducedMotion = reduced
end

-- Whether a press on VEND may ask the server now.
function PacksScreen.ready(screen: Screen): boolean
	return screen.gui.Enabled and screen.phase == "Idle"
end

-- VEND. DONE puts a gamepad's focus here, so a double press of it must not open another pack.
function PacksScreen.vend(screen: Screen)
	if os.clock() - screen.startedAt >= TAP_GUARD then
		screen.callbacks.vend()
	end
end

-- X. A double tap that skips to the summary must not close it too.
function PacksScreen.close(screen: Screen)
	if not (screen.phase == "Open" and fresh(screen)) then
		click(screen)
		PacksScreen.hide(screen)
	end
end

-- Draws a copy of this screen until the result is called, about 60 px wide: only for behind something. A picture that was
-- only downloaded comes about half a second late the first time it is drawn: OPEN PACK opened a dark room with loose
-- words (Studio, #367).
function PacksScreen.warm(screen: Screen): () -> ()
	local copy = screen.gui:Clone()
	copy.Name = "PacksWarm"
	copy.DisplayOrder = 0
	local stage = copy:FindFirstChild("Stage") :: Frame
	local scale = stage:FindFirstChildOfClass("UIScale") :: UIScale
	scale.Scale = 0.01
	for _, piece in stage:GetDescendants() do
		if piece:IsA("GuiButton") then
			piece.Selectable = false
		elseif piece:IsA("ImageLabel") and piece:FindFirstAncestorWhichIsA("CanvasGroup") then
			piece.Parent = stage -- a CanvasGroup this small isn't drawn
		end
	end
	-- A closed screen doesn't know its size yet: the first frame came out too big.
	copy:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		PacksScreen.layout(screen, copy.AbsoluteSize, GuiService.TopbarInset.Max.Y)
	end)
	copy.Enabled = true
	copy.Parent = screen.gui.Parent
	return function()
		copy:Destroy()
	end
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
			PacksScreen.step(screen)
		end)
	)
	table.insert(
		screen.connections,
		UserInputService.InputBegan:Connect(function(input: InputObject)
			local close = input.KeyCode == Enum.KeyCode.ButtonB and screen.closeButton.Visible
			-- `underWindow` too: the B that closes a window over this screen may close it first
			if close and not (screen.underWindow or PacksScreen.covered(screen)) then
				task.defer(PacksScreen.hide, screen) -- still open while the menu sees this B, so it keeps its page
			end
		end)
	)
end

-- The button a gamepad starts on now.
function PacksScreen.first(screen: Screen): GuiButton?
	for _, button in
		{
			screen.again.button,
			screen.done.button,
			screen.skipButton,
			screen.vend.button,
			screen.closeButton,
		} :: { GuiButton }
	do
		if button.Visible then
			return button
		end
	end
	return nil
end

-- Gives a gamepad its place on this screen again (a controller woke up, or Settings closed over it).
function PacksScreen.refocus(screen: Screen)
	local button = PacksScreen.first(screen)
	if button then
		focus(screen, button)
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
	local back = screen.from
	screen.from = nil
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

-- UiKit's card, its words let as big as this stage allows.
local function usualCard(name: string, parent: Instance, info: UiKit.CardInfo): Frame
	local face = UiKit.card(name, parent, info, { memeMode = memeMode() })
	local window = assert(face:FindFirstChild("ArtWindow"), "UiKit.card builds ArtWindow") :: GuiObject
	window.Size = UDim2.fromScale(0.8, 0.4) -- a little shorter than UiKit's, so the effect gets three lines
	local effect = assert(face:FindFirstChild("Effect"), "UiKit.card builds Effect") :: TextLabel
	effect.Position = UDim2.fromScale(0.5, 0.6)
	effect.Size = UDim2.fromScale(effect.Size.X.Scale, 0.18) -- ends where the tier name starts
	effect.TextWrapped = true
	-- shortcut: below MinText in a small upright window (a phone gets PacksPhoneCard); a small line beats an empty panel
	fillBox(face:FindFirstChild("Banner"), 8)
	fillBox(effect, 8)
	fillBox(face:FindFirstChild("Tier"))
	-- An effect with no room even then is left out, never cut. The big reveal showed it.
	local function fit()
		fadeWord(effect, if effect.TextFits then 0 else 1)
	end
	effect:GetPropertyChangedSignal("TextFits"):Connect(fit)
	fit()
	return face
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
			local info = { name = shown.name, tier = shown.tier, effect = shown.effect }
			-- shortcut: a window resized past PHONE's limit has the wrong kind of card until its next pack, build both if
			-- players turn out to do that
			local face = if screen.phone
				then PacksPhoneCard.new(`Face{i}`, screen.stage, info, memeMode())
				else usualCard(`Face{i}`, screen.stage, info)
			face.AnchorPoint = Vector2.new(0.5, 0.5)
			face.Visible = false
			grow(face, CARD_SCALE)
			local window = assert(face:FindFirstChild("ArtWindow"), "a card has an ArtWindow") :: GuiObject
			CardArt.apply(window, shown.cardId)
			local pieces: { [string]: Instance? } = {
				Card = window:FindFirstChild("Art"),
				Back = face:FindFirstChild("Picture"),
				Band = face:FindFirstChild("Band"), -- PacksPhoneCard's
			}
			for name, piece in pieces do
				if piece and piece:IsA("ImageLabel") then
					warm(screen.under, piece, `{name}{i}`)
				end
			end
			local shine = picture("Shine", face, PacksArt.Shine, 5)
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

-- A press moves the show on to its next beat, not straight to the end: a thumb keeps tapping on a phone, and one stray
-- tap threw the whole opening away (playtest, 29 Dec 2026). A card's turn is a beat too, or the best one never turned.
function PacksScreen.skip(screen: Screen)
	local clock = screen.clock
	if screen.phase ~= "Open" or clock == nil then
		return
	end
	local elapsed, began = os.clock() - screen.startedAt, 0
	for _, beat in clock.beats do
		if elapsed < beat then
			if elapsed - began >= TAP_GUARD then
				local _, rows, t = moment(clock, beat)
				screen.startedAt = os.clock() - beat - 0.001 -- past it, so rounding can't draw what came before
				screen.last = { rows = rows, t = t - 0.01 } -- no sound of what was jumped over
				screen.callbacks.skipped()
			end
			return
		end
		began = beat
	end
end

-- Leaves the summary: the cards drop away and the machine comes back. In a match the player goes straight back to it.
function PacksScreen.finish(screen: Screen)
	local clock = screen.clock
	if screen.phase == "Open" and clock and not fresh(screen) then
		click(screen)
		if screen.match then
			PacksScreen.hide(screen)
			return
		elseif screen.reducedMotion then
			PacksScreen.reset(screen)
			return
		end
		screen.phase = "Closing"
		screen.startedAt = os.clock() - clock.summary - SUMMARY_HOLD
	end
end

return PacksScreen
