--!strict
-- The deck builder screen (#110): the owned cards, the deck, the counters (cards, Aura, Brainrot), a status line,
-- AUTO BUILD and SAVE. It draws inside the main menu's DECK page (MainMenu owns the title, BACK and paging) and
-- only draws what DeckBuilderModel returns; DeckBuilderController owns the data and the remotes.
-- Laid out after Friends vs Friends' deck screen (shakoifish-dotcom, 2026-12-20): filter chips over pages of
-- four big cards a row with an arrow on each side, MY DECK on the right as coloured bars with a count box and the
-- counters under it, the status between BACK and the two footer buttons. Tapping (or pressing A on) a card adds a
-- copy; tapping a deck bar takes one out. Every control is a Selectable button, so a D-pad moves between them.
-- Pointing at a card, selecting it with a gamepad or holding a finger on it shows it big over MY DECK, with what it
-- does, like that screen's INFO (waleedA13's yes, 2026-12-22).

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local DeckRules = require(ReplicatedStorage.Shared.Decks.DeckRules)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local CardArt = require(script.Parent.Parent.CardIcons.CardArt)
local DeckBuilderModel = require(script.Parent.DeckBuilderModel)
local HudModel = require(script.Parent.Parent.HudModel)
local MenuIcons = require(script.Parent.Parent.MainMenu.MenuIcons)
local MenuModel = require(script.Parent.Parent.MainMenu.MenuModel)
local MenuPages = require(script.Parent.Parent.MainMenu.MenuPages)
local UiKit = require(script.Parent.Parent.UiKit)

local Colors = UiStyle.Colors
local LABEL_PAD = 0.16 -- of the footer buttons' height, the same above and below so the words sit in the middle

local DeckBuilderScreen = {}

export type Actions = {
	add: (cardId: string) -> (),
	remove: (cardId: string) -> (),
	autoBuild: () -> (),
	save: () -> (),
}

type Tile = {
	cell: Frame,
	button: TextButton,
	window: Frame,
	name: TextLabel,
	strip: TextLabel,
	outline: UIStroke,
	tier: string,
	held: boolean, -- a finger stayed down for HOLD_WAIT, so letting go is no tap
}
type Counter = { value: TextLabel, box: Frame, title: TextLabel }
type Row = { button: TextButton, window: Frame, name: TextLabel, count: TextLabel }
type Chip = { cell: Frame, button: TextButton, edge: UIStroke, tier: string? }

export type Screen = {
	body: Frame,
	content: Frame,
	grid: Frame,
	gridLayout: UIGridLayout,
	chipRow: Frame,
	chips: { Chip },
	prev: TextButton,
	next: TextButton,
	pageLabel: TextLabel,
	deckPanel: Frame,
	deckHeading: Frame,
	countersArea: Frame,
	tier: string?, -- the rarity chip that is on; nil is ALL
	page: number,
	deck: ScrollingFrame, -- the deck list
	rows: { [string]: Row }, -- its bars, kept between draws so a gamepad's selection survives a tap
	resized: RBXScriptConnection?,
	counters: { cards: Counter, aura: Counter, brainrot: Counter },
	status: TextLabel,
	statusFace: Frame,
	autoBuild: any, -- MainMenu slabs
	save: any,
	tiles: { [string]: Tile },
	builder: DeckBuilderModel.Builder?, -- the deck last drawn
	pool: { string },
	shown: { string }, -- the cards on the page in view
	actions: Actions,
	parts: MenuPages.Parts,
	compact: boolean,
	barHeight: number, -- a deck bar's, in design px
	info: Frame?, -- the big card over MY DECK
	pointed: string?, -- the card last pointed at, selected or held
	asked: number, -- counts the asks for that big card, so only the last one is answered
}

local CARD_ASPECT = 0.72 -- width over height of a card
local TALL_ASPECT = 0.6 -- a screen with height to spare makes its cards up to this tall, for a bigger picture
local COLUMNS = 4
DeckBuilderScreen.CHIP_GAP = 0.03 -- of the chip row's width

local BAR_GAP, BAR_EDGE = 5, 3 -- design px between two deck bars, and above the first for its outline
local POINT_WAIT = 0.12 -- s on or off a card before its panel shows or goes, so a mouse crossing cards doesn't flash
local HOLD_WAIT = 0.35 -- s a finger stays down before a tap is a hold
-- Real px at the smallest text: "(PLASTIC)", the longest word in most card names, and the three that are longer.
local LONGEST_WORD = 59
local WIDER_WORDS: { [string]: number } = { OPTIONAL = 61, UNDERDOG = 66, CHARACTER = 73 }
-- The smallest text of a name, an effect and the status on a phone: a whole word this small beats one broken or cut
-- off at 14.
local PHONE_TEXT = 11

-- Rows of cards on a page.
local function rowsOf(compact: boolean): number
	return if compact then 1 else 2
end

-- Footer and top margins, in the menu's design px (MenuModel's WIDE and COMPACT `back` and `title`).
local function frameOf(
	compact: boolean
): { margin: Vector2, height: number, top: number, save: number, auto: number, back: number }
	local layout = MenuModel.layout(compact)
	return {
		margin = layout.back.position,
		height = layout.back.size.Y,
		top = layout.title.position.Y + layout.title.size.Y + (if compact then 10 else 16),
		save = if compact then 180 else 250,
		auto = if compact then 184 else 260, -- narrower on a phone, for the status beside it
		back = layout.back.size.X,
	}
end

local function frame(name: string, parent: Instance): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

local function region(name: string, parent: Instance, x0: number, y0: number, x1: number, y1: number): Frame
	local f = frame(name, parent)
	f.Position = UDim2.fromScale(x0, y0)
	f.Size = UDim2.fromScale(x1 - x0, y1 - y0)
	return f
end

local function round(object: GuiObject, radius: UDim)
	local c = object:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = object
end

local function edge(object: GuiObject, thickness: number, color: Color3?): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color or Colors.Ink
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = object
	return s
end

local function square(object: GuiObject)
	local a = Instance.new("UIAspectRatioConstraint")
	a.AspectRatio = 1
	a.Parent = object
end

-- The Aura coin: a yellow disc with the number, the same mark on every card and on the Aura counter.
local function coin(parent: Instance, text: string, size: UDim2, position: UDim2): TextLabel
	local disc = Instance.new("TextLabel")
	disc.Name = "Coin"
	disc.AnchorPoint = Vector2.new(0.5, 0.5)
	disc.Position = position
	disc.Size = size
	disc.BackgroundColor3 = Colors.Action
	disc.FontFace = UiStyle.Font
	disc.TextColor3 = Colors.Ink
	disc.TextScaled = true
	disc.Text = text
	disc.ZIndex = 4
	disc.Active = false
	square(disc)
	round(disc, UDim.new(0.5, 0))
	edge(disc, 2.5)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0.14, 0), UDim.new(0.14, 0)
	pad.Parent = disc
	disc.Parent = parent
	return disc
end

local function info(cardId: string): { name: string, tier: string, effect: string? }
	return HudModel.cardInfo(cardId, Cards.get(cardId), 1)
end

local function auraCost(cardId: string): number
	local card = DeckRules.lookup(cardId)
	return (if card then DeckRules.cost(card.rarity) else nil) or 0
end

-- A button with a fill darkens under the mouse or a press, all that Reduced Motion leaves of the feel; a card has no
-- fill of its own and answers with its strip.
local function plainButton(name: string, parent: Instance): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.Text = ""
	button.BackgroundTransparency = 1
	button.Selectable = true
	button.Parent = parent
	return button
end

-- A white picture window with the card's art. CardArt fills the "Art" label and clears the fill of the frame it is
-- given once the picture loads, so it gets an inner frame and the white window stays.
local function artWindow(parent: Instance, cardId: string, radius: number): Frame
	local window = frame("ArtWindow", parent)
	window.BackgroundTransparency = 0
	window.BackgroundColor3 = Color3.new(1, 1, 1)
	round(window, UDim.new(0, radius))
	edge(window, 2)
	local picture = region("Picture", window, 0.04, 0.04, 0.96, 0.96)
	local art = Instance.new("ImageLabel")
	art.Name = "Art"
	art.BackgroundTransparency = 1
	art.Size = UDim2.fromScale(1, 1)
	art.ScaleType = Enum.ScaleType.Fit
	art.Parent = picture
	CardArt.apply(picture, cardId)
	picture.BackgroundTransparency = 1 -- CardArt shows a plain fill while a picture loads; the window is that fill
	return window
end

local function paint(object: GuiObject, rarity: UiStyle.Rarity)
	object.BackgroundTransparency = 0
	object.BackgroundColor3 = if rarity.rainbow then Color3.new(1, 1, 1) else rarity.color
	if rarity.rainbow then
		local g = Instance.new("UIGradient")
		g.Color = rarity.rainbow :: ColorSequence
		g.Rotation = 45
		g.Parent = object
	end
end

-- A card top to bottom: picture, name (two lines: "ROCKET NOODLES"), and the strip that says a tap adds a copy.
-- At phone size two lines of the smallest text need more of the card, so the picture gives way, and again (on a
-- tablet too) for the third line of a three word name ("VAMPIRE FANGS (PLASTIC)").
-- `cardWidth` is in real px: on the narrowest phone the name takes the whole card, for its longest word.
local function fitTile(tile: Tile, compact: boolean, cardWidth: number)
	local long = #string.split(tile.name.Text, " ") >= 3
	local split = if compact then (if long then 0.28 else 0.43) elseif long then 0.5 else 0.55
	local strip = if compact then 0.79 else 0.81
	local widest = LONGEST_WORD
	for _, word in string.split(tile.name.Text, " ") do
		widest = math.max(widest, WIDER_WORDS[word] or 0)
	end
	local wide = math.clamp(widest / cardWidth, 0.92, 1.07) -- past the card, but not past its outline
	local limit = tile.name:FindFirstChildOfClass("UITextSizeConstraint")
	if limit then
		limit.MinTextSize = if compact then PHONE_TEXT else UiStyle.MinText
	end
	tile.window.Position = UDim2.fromScale(0.07, 0.05)
	tile.window.Size = UDim2.fromScale(0.86, split - 0.05)
	tile.name.Position = UDim2.fromScale((1 - wide) / 2, split + 0.015)
	tile.name.Size = UDim2.fromScale(wide, strip - split - (if compact then 0.02 else 0.03))
	tile.strip.Position = UDim2.fromScale(0.03, strip)
	tile.strip.Size = UDim2.fromScale(0.94, 0.96 - strip)
end

-- A deck bar's height, its picture, count box and the name's text size.
local function fitRow(row: Row, compact: boolean, height: number)
	row.button.Size = UDim2.new(1, -14, 0, height)
	-- The picture and the count box, of the bar's height: off the name on the narrowest phone's tallest bar.
	local box = if compact then 0.62 else 0.8
	row.window.Size = UDim2.fromScale(box, box)
	row.count.Size = UDim2.fromScale(box, box)
	row.name.Position = UDim2.fromScale(0.19, 0.03)
	row.name.Size = UDim2.fromScale(0.62, 0.94) -- room for two lines: the longest names need them in a narrow window
	local limit = row.name:FindFirstChildOfClass("UITextSizeConstraint")
	if limit then
		limit.MaxTextSize = if compact then 19 else 24
		limit.MinTextSize = if compact then PHONE_TEXT else UiStyle.MinText
	end
end

-- The add strip under every card: the copies in the deck, and whether a tap adds one. A phone card has no room for
-- the word ADD.
local function drawStrips(screen: Screen)
	local b = screen.builder
	if b == nil then
		return
	end
	local max = Config.Deck.MaxCopies
	local add = if screen.compact then "+" else "+ ADD "
	for id, tile in screen.tiles do
		local n = DeckBuilderModel.copies(b, id)
		local open = DeckBuilderModel.canAdd(b, id)
		tile.strip.Text = if open then `{add} {n}/{max}` elseif n >= max then `MAX {n}/{max}` else `{n}/{max}`
		tile.strip.TextColor3 = if open then Colors.Text else Colors.Action
	end
end

-- Shows the card big over MY DECK, or nil for MY DECK itself. A phone leaves out the picture: the words need the
-- room, and the finger is on the picture already.
function DeckBuilderScreen.showInfo(screen: Screen, cardId: string?)
	screen.asked += 1 -- nothing asked for earlier may still come
	if screen.info then
		screen.info:Destroy()
		screen.info = nil
	end
	if cardId == nil then
		return
	end
	local card = info(cardId)
	local face = frame("Info", screen.deckPanel)
	face.Active = true -- the bars under it can't be pressed
	face.Size = UDim2.fromScale(1, 1)
	paint(face, UiStyle.rarity(card.tier))
	round(face, UDim.new(0, 14))
	edge(face, UiStyle.Outline.Ui)
	local title = UiKit.label("Title", face, 30)
	title.Text = string.upper(card.name)
	title.Position = UDim2.fromScale(0.04, if screen.compact then 0.05 else 0.03)
	title.Size = UDim2.fromScale(0.92, if screen.compact then 0.25 else 0.11)
	if not screen.compact then
		local window = artWindow(face, cardId, 8)
		window.Position = UDim2.fromScale(0.04, 0.16)
		window.Size = UDim2.fromScale(0.92, 0.49)
	end
	local strip = if screen.compact
		then region("Strip", face, 0.03, 0.35, 0.97, 0.95)
		else region("Strip", face, 0.04, 0.68, 0.96, 0.96)
	strip.BackgroundTransparency = 0
	strip.BackgroundColor3 = Colors.Ink
	round(strip, UDim.new(0, 8))
	local effect = UiKit.label("Effect", strip, 26)
	effect.Text = card.effect or ""
	effect.Position = UDim2.fromScale(0.025, 0.04)
	effect.Size = UDim2.fromScale(0.95, 0.92)
	local limit = effect:FindFirstChildOfClass("UITextSizeConstraint")
	if limit and screen.compact then
		limit.MinTextSize = PHONE_TEXT
	end
	screen.info = face
end

-- Shows a card (nil: MY DECK) once the pointer, or a finger, has stayed for `wait` seconds. A later ask wins.
function DeckBuilderScreen.point(screen: Screen, cardId: string?, wait: number)
	local tile = if cardId then screen.tiles[cardId] else nil
	if tile then
		tile.held = false
	end
	screen.pointed = cardId
	screen.asked += 1
	local mine = screen.asked
	task.delay(wait, function()
		if screen.asked == mine then
			DeckBuilderScreen.showInfo(screen, cardId)
		end
	end)
end

-- Leaving one card can fire after entering the next, so it only counts for the card pointed at.
function DeckBuilderScreen.leave(screen: Screen, cardId: string)
	if screen.pointed == cardId then
		DeckBuilderScreen.point(screen, nil, POINT_WAIT)
	end
end

-- A finger on a card: a hold after `wait` seconds, whatever other fingers do. Call the returned function when it lifts.
function DeckBuilderScreen.touch(screen: Screen, cardId: string, wait: number): () -> ()
	DeckBuilderScreen.point(screen, cardId, wait)
	local tile, down = screen.tiles[cardId], true
	task.delay(wait, function()
		if down then
			tile.held = true
		end
	end)
	return function()
		down = false
		DeckBuilderScreen.leave(screen, cardId)
	end
end

-- Adds a copy and brings MY DECK back, so the player sees it go in. Letting go of a hold does neither.
function DeckBuilderScreen.press(screen: Screen, cardId: string)
	local tile = screen.tiles[cardId]
	if tile.held then
		tile.held = false
		return
	end
	DeckBuilderScreen.showInfo(screen, nil)
	screen.actions.add(cardId)
end

-- Mouse, gamepad and finger on a card.
local function bindInfo(screen: Screen, button: TextButton, cardId: string)
	local function enter()
		if UserInputService:GetLastInputType() ~= Enum.UserInputType.Touch then -- a finger also "enters"
			DeckBuilderScreen.point(screen, cardId, POINT_WAIT)
		end
	end
	local function leave()
		DeckBuilderScreen.leave(screen, cardId)
	end
	button.MouseEnter:Connect(enter)
	button.MouseLeave:Connect(leave)
	button.SelectionGained:Connect(enter)
	button.SelectionLost:Connect(leave)
	button.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local lift = DeckBuilderScreen.touch(screen, cardId, HOLD_WAIT)
		local ended: RBXScriptConnection
		ended = input:GetPropertyChangedSignal("UserInputState"):Connect(function() -- also when it lifts off the card
			local s = input.UserInputState
			if s == Enum.UserInputState.End or s == Enum.UserInputState.Cancel then
				ended:Disconnect()
				lift()
			end
		end)
	end)
	button.Activated:Connect(function() -- fires when a finger lifts, however long it was down
		DeckBuilderScreen.press(screen, cardId)
	end)
end

-- One owned card: a rarity-coloured card on a hard shadow with its picture and name, the Aura coin on its corner
-- and the add strip. A card with a copy in the deck wears a white outline.
local function buildTile(screen: Screen, cardId: string, order: number): Tile
	local card = info(cardId)
	local cell = frame(cardId, screen.grid)
	cell.LayoutOrder = order
	local button = plainButton("Add", cell)
	button.AnchorPoint = Vector2.new(0.5, 0.5) -- the hover and press feel scales it from here
	button.Position = UDim2.fromScale(0.5, 0.5)
	button.Size = UDim2.fromScale(1, 1)
	local shadow = frame("Shadow", button)
	shadow.BackgroundTransparency = 0
	shadow.BackgroundColor3 = Colors.Ink
	shadow.Position = UDim2.fromOffset(0, 5)
	shadow.Size = UDim2.fromScale(1, 1)
	round(shadow, UiKit.CARD_RADIUS)
	local face = frame("Card", button)
	face.Size = UDim2.fromScale(1, 1)
	paint(face, UiStyle.rarity(card.tier))
	round(face, UiKit.CARD_RADIUS)
	local outline = edge(face, 3)
	local window = artWindow(face, cardId, 6)
	local name = UiKit.label("Name", face, 22)
	name.Text = string.upper(card.name)
	coin(button, tostring(auraCost(cardId)), UDim2.fromScale(0.3, 0.3), UDim2.fromScale(0.95, 0.04))
	local strip = UiKit.label("Copies", face, 20)
	strip.BackgroundTransparency = 0
	strip.BackgroundColor3 = Colors.Ink
	round(strip, UDim.new(0.3, 0))
	screen.parts.bind(button, button, true) -- the controller plays the add, remove and Auto Build sounds
	bindInfo(screen, button, cardId)
	return { -- fitGrid places the picture, name and strip
		cell = cell,
		button = button,
		window = window,
		name = name,
		strip = strip,
		outline = outline,
		tier = card.tier,
		held = false,
	}
end

-- One counter: "now/limit" (CARDS: a tick once met) in a box over its name. The box turns red when the
-- rule is broken, and the status line says the same in words, so the limit never relies on colour alone.
local function buildCounter(parent: Instance, kind: string, x: number): Counter
	local cell = region(kind, parent, x, 0, x + 1 / 3, 1)
	local box = region("Box", cell, 0.06, 0.06, 0.94, 0.62)
	box.BackgroundTransparency = 0
	box.BackgroundColor3 = Colors.Ink
	round(box, UDim.new(0.2, 0))
	edge(box, 2, Colors.Action)
	local value = UiKit.label("Value", box, 34)
	value.Position = UDim2.fromScale(0.06, 0.12)
	value.Size = UDim2.fromScale(0.88, 0.76)
	local title = UiKit.label("Title", cell, 20)
	title.Position = UDim2.fromScale(-0.05, 0.65) -- wider than its box: BRAINROT needs it on the narrowest phone
	title.Size = UDim2.fromScale(1.1, 0.34)
	title.Text = string.upper(kind)
	return { value = value, box = box, title = title }
end

-- The navy pill the list and counters sit on.
local function pill(name: string, parent: Instance, outline: Color3): Frame
	local p = UiKit.panel(name, parent)
	p.BackgroundTransparency = 0.06
	p.Size = UDim2.fromScale(1, 1)
	edge(p, UiStyle.Outline.Ui, outline)
	round(p, UDim.new(0, 14))
	return p
end

local function setFilter(screen: Screen, tier: string?)
	screen.tier = tier
	screen.page = 1
	DeckBuilderScreen.showPage(screen)
end

-- A chip's share of its row: four keep their size, more share the row, so none reaches the page number.
function DeckBuilderScreen.chipWidth(count: number): number
	return math.min(0.22, (1 - DeckBuilderScreen.CHIP_GAP * (count - 1)) / count)
end

-- A filter chip: ALL as a word, a rarity as its colour and pips.
local function buildChip(screen: Screen, order: number, tier: string?, width: number): Chip
	local cell = frame(tier or "All", screen.chipRow) -- the row places the cell, so the button in it can grow
	cell.LayoutOrder = order
	cell.Size = UDim2.fromScale(width, 1)
	local button = plainButton("Filter", cell)
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Position = UDim2.fromScale(0.5, 0.5)
	button.Size = UDim2.fromScale(1, 1)
	button.BackgroundTransparency = 0
	button.BackgroundColor3 = Colors.Action
	round(button, UDim.new(0.25, 0))
	local stroke = edge(button, 3)
	if tier then
		local rarity = UiStyle.rarity(tier)
		paint(button, rarity)
		local dots = region("Pips", button, 0.1, 0.34, 0.9, 0.66)
		local list = Instance.new("UIListLayout")
		list.FillDirection = Enum.FillDirection.Horizontal
		list.HorizontalAlignment = Enum.HorizontalAlignment.Center
		list.VerticalAlignment = Enum.VerticalAlignment.Center
		list.Padding = UDim.new(0.06, 0)
		list.Parent = dots
		for _ = 1, rarity.pips do
			local dot = frame("Pip", dots)
			dot.BackgroundTransparency = 0
			dot.BackgroundColor3 = Colors.Text
			dot.Size = UDim2.fromScale((1 - 0.06 * (rarity.pips - 1)) / rarity.pips, 1)
			square(dot) -- as big as the chip's height or its share of the width allows
			round(dot, UDim.new(0.5, 0))
			edge(dot, 2)
		end
	else
		local word = UiKit.label("Word", button, 24)
		word.Position = UDim2.fromScale(0.08, 0.18)
		word.Size = UDim2.fromScale(0.84, 0.64)
		word.Text = "ALL"
	end
	screen.parts.bind(button, button)
	button.Activated:Connect(function()
		setFilter(screen, tier)
	end)
	return { cell = cell, button = button, edge = stroke, tier = tier }
end

function DeckBuilderScreen.new(body: Frame, parts: MenuPages.Parts, actions: Actions): Screen
	local content = frame("DeckBuilder", body)
	local screen: Screen = {
		body = body,
		content = content,
		grid = nil :: any, -- the nils are set below
		gridLayout = nil :: any,
		chipRow = nil :: any,
		chips = {},
		prev = nil :: any,
		next = nil :: any,
		pageLabel = nil :: any,
		deckPanel = nil :: any,
		deckHeading = nil :: any,
		countersArea = nil :: any,
		tier = nil,
		page = 1,
		deck = nil :: any,
		rows = {},
		resized = nil,
		counters = nil :: any,
		status = nil :: any,
		statusFace = nil :: any,
		autoBuild = nil,
		save = nil,
		tiles = {},
		builder = nil,
		pool = {},
		shown = {},
		actions = actions,
		parts = parts,
		compact = false,
		barHeight = 46,
		info = nil,
		pointed = nil,
		asked = 0,
	}

	-- Left: the filter chips and the page number, then a page of cards between two arrows.
	local sheet = region("Cards", content, 0, 0, 0.62, 1)
	screen.chipRow = frame("Chips", sheet)
	local chipList = Instance.new("UIListLayout")
	chipList.FillDirection = Enum.FillDirection.Horizontal
	chipList.SortOrder = Enum.SortOrder.LayoutOrder
	chipList.Padding = UDim.new(DeckBuilderScreen.CHIP_GAP, 0)
	chipList.Parent = screen.chipRow
	local pageLabel = UiKit.label("Page", sheet, 30)
	pageLabel.TextXAlignment = Enum.TextXAlignment.Right
	pageLabel.TextColor3 = Colors.Action
	screen.pageLabel = pageLabel
	local function arrow(name: string, step: number): TextButton
		local button = plainButton(name, sheet)
		button.AnchorPoint = Vector2.new(0.5, 0.5)
		button.BackgroundTransparency = 0
		button.BackgroundColor3 = UiStyle.World.CreamFloor
		round(button, UDim.new(0, 10))
		edge(button, 3)
		local icon = MenuIcons.add(button, "Play") -- the menu's own triangle; turned round for "back a page"
		icon.SizeConstraint = Enum.SizeConstraint.RelativeXX
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.Size = UDim2.fromScale(0.8, 0.8)
		icon.Rotation = if step < 0 then 180 else 0
		parts.bind(button, button)
		button.Activated:Connect(function()
			screen.page += step -- showPage wraps past either end
			DeckBuilderScreen.showPage(screen)
		end)
		return button
	end
	screen.prev = arrow("Prev", -1)
	screen.next = arrow("Next", 1)
	screen.grid = frame("Grid", sheet)
	local grid = Instance.new("UIGridLayout")
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.FillDirectionMaxCells = COLUMNS
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Left -- a page with a few cards keeps them in place
	grid.VerticalAlignment = Enum.VerticalAlignment.Top
	grid.Parent = screen.grid
	screen.gridLayout = grid
	sheet:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		DeckBuilderScreen.fitGrid(screen)
	end)

	-- Right: MY DECK as a list of bars, the counters under it.
	local listArea = region("DeckList", content, 0.655, 0, 1, 0.77)
	pill("Panel", listArea, Colors.Action)
	screen.deckPanel = listArea
	listArea.MouseEnter:Connect(function() -- a mouse here has left the cards, even if MouseLeave never fired
		DeckBuilderScreen.showInfo(screen, nil)
	end)
	local heading = region("Heading", listArea, 0.03, 0.025, 0.97, 0.115)
	heading.BackgroundTransparency = 0
	heading.BackgroundColor3 = Colors.Action
	round(heading, UDim.new(0, 8))
	local headingText = UiKit.label("Text", heading, 28)
	headingText.TextXAlignment = Enum.TextXAlignment.Left
	headingText.TextColor3 = Colors.Ink
	local headingStroke = headingText:FindFirstChildOfClass("UIStroke")
	if headingStroke then
		headingStroke:Destroy() -- ink words on yellow need no ink stroke
	end
	headingText.Position = UDim2.fromScale(0.04, 0.12)
	headingText.Size = UDim2.fromScale(0.92, 0.76)
	headingText.Text = "MY DECK"
	screen.deckHeading = heading
	local rows = Instance.new("ScrollingFrame")
	rows.Name = "Rows"
	rows.BackgroundTransparency = 1
	rows.BorderSizePixel = 0
	rows.ScrollBarThickness = 6
	rows.ScrollBarImageColor3 = Colors.Action
	rows.CanvasSize = UDim2.new()
	rows.AutomaticCanvasSize = Enum.AutomaticSize.Y
	rows.ScrollingDirection = Enum.ScrollingDirection.Y
	rows.Selectable = false
	local rowList = Instance.new("UIListLayout")
	rowList.SortOrder = Enum.SortOrder.LayoutOrder
	rowList.Padding = UDim.new(0, BAR_GAP)
	rowList.Parent = rows
	local rowPad = Instance.new("UIPadding") -- room for the bars' outlines
	rowPad.PaddingTop, rowPad.PaddingLeft = UDim.new(0, BAR_EDGE), UDim.new(0, 3)
	rowPad.Parent = rows
	rows.Parent = listArea
	screen.deck = rows
	local countersArea = region("Counters", content, 0.655, 0.8, 1, 1)
	pill("Panel", countersArea, Colors.Action)
	screen.countersArea = countersArea
	local inner = region("Inner", countersArea, 0.03, 0.08, 0.97, 0.94)
	screen.counters = {
		cards = buildCounter(inner, "cards", 0),
		aura = buildCounter(inner, "aura", 1 / 3),
		brainrot = buildCounter(inner, "brainrot", 2 / 3),
	}
	local tick = MenuIcons.add(screen.counters.cards.box, "Picked")
	tick.AnchorPoint = Vector2.new(0, 0.5)
	tick.Position = UDim2.fromScale(0.53, 0.5)
	tick.Size = UDim2.fromScale(0.66, 0.66)
	tick.Visible = false

	-- The footer, right of the menu's BACK: the status, AUTO BUILD in navy and SAVE DECK in the action yellow.
	-- The status is flat, with no outline or shadow: a message, beside the buttons you press.
	local face = UiKit.panel("Status", body)
	face.BackgroundTransparency = 0
	face.AnchorPoint = Vector2.new(0, 1)
	screen.statusFace = face
	screen.status = UiKit.label("Text", face, 26)
	screen.autoBuild = parts.slab("AutoBuild", body, "AUTO BUILD", "Secondary", actions.autoBuild, nil, true)
	screen.save = parts.slab("Save", body, "SAVE DECK", "Primary", actions.save)
	for _, slab in { screen.autoBuild, screen.save } do
		slab.holder.AnchorPoint = Vector2.new(1, 1)
		slab.button.FontFace = UiStyle.Font
		local padding = slab.button:FindFirstChildOfClass("UIPadding")
		if padding then
			padding.PaddingLeft, padding.PaddingRight = UDim.new(0.07, 0), UDim.new(0.07, 0)
			padding.PaddingTop, padding.PaddingBottom = UDim.new(LABEL_PAD, 0), UDim.new(LABEL_PAD, 0)
		end
		-- The menu's shine sits inside the padding: keep it level with BACK's (0.06 down), clear of the words.
		local shine = slab.button:FindFirstChild("Shine")
		if shine then
			shine.Position = UDim2.fromScale(0.5, (0.06 - LABEL_PAD) / (1 - 2 * LABEL_PAD))
			shine.Size = UDim2.new(1 / (1 - 2 * 0.07), -14, 0, 5)
		end
	end
	screen.autoBuild.button.BackgroundColor3 = Colors.PanelLight
	screen.autoBuild.button.TextColor3 = Colors.Text
	screen.save.button.BackgroundColor3 = Colors.Action
	screen.resized = body:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		DeckBuilderScreen.fit(screen)
	end)
	DeckBuilderScreen.fit(screen)
	return screen
end

-- Places the content box and the footer for PC or phone (the menu's own margins), then sizes the cards.
function DeckBuilderScreen.fit(screen: Screen)
	local compact = MenuModel.compact(screen.body.AbsoluteSize)
	local changed = compact ~= screen.compact
	screen.compact = compact
	local f = frameOf(compact)
	local bottom = f.margin.Y + f.height + 14
	screen.content.Position = UDim2.fromOffset(f.margin.X, f.top)
	screen.content.Size = UDim2.new(1, -2 * f.margin.X, 1, -(f.top + bottom))
	local y = -f.margin.Y
	screen.save.holder.Size = UDim2.fromOffset(f.save, f.height)
	screen.save.holder.Position = UDim2.new(1, -f.margin.X, 1, y)
	screen.autoBuild.holder.Size = UDim2.fromOffset(f.auto, f.height)
	screen.autoBuild.holder.Position = UDim2.new(1, -(f.margin.X + f.save + 16), 1, y)
	local right = f.margin.X + f.save + 16 + f.auto + 20
	local left = f.margin.X + f.back + 20
	screen.statusFace.Position = UDim2.new(0, left, 1, y - 6)
	screen.statusFace.Size = UDim2.new(1, -(left + right), 0, f.height - 12)
	-- A phone's status is narrow: "NOT OWNED: VAMPIRE FANGS (PLASTIC)" needs nearly all its width: Roblox
	-- draws 11 px letters about a tenth wider than the font file says.
	screen.status.Position = if compact then UDim2.fromScale(0.02, 0.06) else UDim2.fromScale(0.04, 0.1)
	screen.status.Size = if compact then UDim2.fromScale(0.96, 0.88) else UDim2.fromScale(0.92, 0.8)
	local limit = screen.status:FindFirstChildOfClass("UITextSizeConstraint")
	if limit then
		limit.MinTextSize = if compact then PHONE_TEXT else UiStyle.MinText
	end
	-- On a phone the chip row and the counters take more of the short screen, so they stay big enough to tap
	-- and read; the MY DECK heading goes, so more of the list shows.
	local scale = HudModel.scale(screen.body.AbsoluteSize) -- the menu's own
	local tap = math.ceil(UiStyle.MinTouch / scale) -- design px
	local height = screen.body.AbsoluteSize.Y / scale - (f.top + bottom) -- the content's, design px
	local chips = if compact then math.clamp(tap / height, 0.15, 0.35) else 0.12
	screen.chipRow.Position = UDim2.fromScale(0, 0)
	screen.chipRow.Size = UDim2.fromScale(0.72, chips)
	screen.pageLabel.Position = UDim2.fromScale(0.74, chips * 0.15)
	screen.pageLabel.Size = UDim2.fromScale(0.26, chips * 0.7)
	local top = chips + 0.04
	local tall = (1 - top) * (if compact then 0.52 else 0.26) -- about as tall as wide on PC
	local wide, out = if compact then 15 else 0, if compact then 10 else 0 -- px past the sheet: 44 on a phone
	screen.prev.Position = UDim2.new(0.05, wide / 2 - out, (top + 1) / 2, 0)
	screen.prev.Size = UDim2.new(0.1, wide, tall, 0)
	screen.next.Position = UDim2.new(0.95, out - wide / 2, (top + 1) / 2, 0)
	screen.next.Size = UDim2.new(0.1, wide, tall, 0)
	screen.grid.Size = UDim2.fromScale(0.77, 1 - top) -- fitGrid places it
	local counters = if compact then 0.36 else 0.2
	screen.countersArea.Position = UDim2.fromScale(0.655, 1 - counters)
	screen.countersArea.Size = UDim2.fromScale(0.345, counters)
	local panel = 1 - counters - 0.03
	screen.deckPanel.Size = UDim2.fromScale(0.345, panel)
	screen.deckHeading.Visible = not compact
	local listTop = if compact then 0.04 else 0.135
	screen.deck.Position = UDim2.fromScale(0.03, listTop)
	screen.deck.Size = UDim2.fromScale(0.94, 0.975 - listTop)
	screen.barHeight = math.max(46, tap) -- on a short phone the second bar is cut off, which shows the list scrolls
	for _, row in screen.rows do
		fitRow(row, compact, screen.barHeight)
	end
	if changed then
		drawStrips(screen)
		DeckBuilderScreen.showPage(screen) -- a phone page holds one row of cards, a PC page two
	end
	DeckBuilderScreen.fitGrid(screen)
end

-- The biggest cards that fit a full page in the grid's box, in Scale so the menu's UIScale doesn't matter. A full
-- row always reaches both sides, and height left over goes half above the cards, level with the arrows.
function DeckBuilderScreen.fitGrid(screen: Screen)
	-- Measured on the sheet, not the grid: moving the grid can round its AbsoluteSize, which would call this again.
	local share = screen.grid.Size
	local size = (screen.grid.Parent :: Frame).AbsoluteSize * Vector2.new(share.X.Scale, share.Y.Scale)
	if size.X <= 0 or size.Y <= 0 then
		return
	end
	local rows = rowsOf(screen.compact)
	local gap = size.X * 0.035
	local w = (size.X - gap * (COLUMNS - 1)) / COLUMNS
	local h = math.min(w / TALL_ASPECT, (size.Y - gap * (rows - 1)) / rows)
	w = math.min(w, h * CARD_ASPECT)
	local across = (size.X - 1 - w * COLUMNS) / (COLUMNS - 1) -- 1 px spare, so rounding can't wrap the fourth card
	screen.gridLayout.CellSize = UDim2.fromScale(w / size.X, h / size.Y)
	screen.gridLayout.CellPadding = UDim2.fromScale(across / size.X, gap / size.Y)
	local free = 1 - (h * rows + gap * (rows - 1)) / size.Y
	screen.grid.Position = UDim2.fromScale(0.115, 1 - share.Y.Scale * (1 - free / 2))
	for _, tile in screen.tiles do
		fitTile(tile, screen.compact, w)
	end
end

-- Shows the page in view of the cards the chip in use lets through, and marks that chip.
function DeckBuilderScreen.showPage(screen: Screen)
	DeckBuilderScreen.showInfo(screen, nil) -- its card may be gone from the page
	local passing = {}
	for _, id in screen.pool do
		if screen.tier == nil or screen.tiles[id].tier == screen.tier then
			table.insert(passing, id)
		end
	end
	local per = COLUMNS * rowsOf(screen.compact)
	local pages = math.max(1, math.ceil(#passing / per))
	if screen.page > pages then
		screen.page = 1
	elseif screen.page < 1 then
		screen.page = pages
	end
	local first = (screen.page - 1) * per + 1
	table.clear(screen.shown)
	for _, tile in screen.tiles do
		tile.cell.Visible = false
	end
	for i = first, math.min(first + per - 1, #passing) do
		screen.tiles[passing[i]].cell.Visible = true
		table.insert(screen.shown, passing[i])
	end
	screen.prev.Visible = pages > 1
	screen.next.Visible = pages > 1
	screen.pageLabel.Visible = pages > 1
	screen.pageLabel.Text = `{screen.page}/{pages}`
	for _, chip in screen.chips do
		chip.edge.Color = if chip.tier == screen.tier then Colors.Text else Colors.Ink
	end
end

-- A deck bar the player taps to take one copy out: the rarity's colour, picture, name, copies in a box.
local function deckRow(screen: Screen, cardId: string, order: number): Row
	local card = info(cardId)
	local button = plainButton(cardId, screen.deck)
	button.LayoutOrder = order
	paint(button, UiStyle.rarity(card.tier))
	round(button, UDim.new(0, 7))
	edge(button, 2.5)
	button.Activated:Connect(function()
		screen.actions.remove(cardId)
	end)
	local window = artWindow(button, cardId, 5)
	window.AnchorPoint = Vector2.new(0, 0.5)
	window.Position = UDim2.fromScale(0.02, 0.5)
	window.SizeConstraint = Enum.SizeConstraint.RelativeYY
	local name = UiKit.label("Name", button, 24)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Text = string.upper(card.name)
	local count = UiKit.label("Copies", button, 26)
	count.BackgroundTransparency = 0
	count.BackgroundColor3 = Colors.Ink
	count.TextColor3 = Colors.Action
	count.AnchorPoint = Vector2.new(1, 0.5)
	count.Position = UDim2.fromScale(0.985, 0.5)
	count.SizeConstraint = Enum.SizeConstraint.RelativeYY
	round(count, UDim.new(0.25, 0))
	screen.parts.bind(button, count, true) -- only the count box pops: the list would clip a bar that grows
	local row: Row = { button = button, window = window, name = name, count = count }
	fitRow(row, screen.compact, screen.barHeight)
	return row
end

-- CARDS is the only minimum: with enough cards its tick replaces the limit, so 26 never reads as one too many.
local function setCounter(c: Counter, now: number, limit: number, ok: boolean)
	local tick = c.box:FindFirstChild("Icon") :: ImageLabel?
	local ticked = tick ~= nil and ok
	if tick then
		tick.Visible = ticked
	end
	c.value.Text = if ticked then tostring(now) else `{now}/{limit}`
	c.value.Size = UDim2.fromScale(if ticked then 0.44 else 0.88, 0.76)
	c.value.TextXAlignment = if ticked then Enum.TextXAlignment.Right else Enum.TextXAlignment.Center
	c.value.TextColor3 = if ok then Colors.Action else Colors.Text
	c.box.BackgroundColor3 = if ok then Colors.Ink else Colors.Danger
end

-- Only a rule to fix fills the strip; the rest are coloured words on navy.
local STATUS_LOOK = {
	Problem = { fill = Colors.Danger, word = Colors.Text },
	Ready = { fill = Colors.Panel, word = Colors.Action },
	Saved = { fill = Colors.Panel, word = UiStyle.World.SkyTable },
	Saving = { fill = Colors.Panel, word = Colors.Text },
}

local function setStatus(screen: Screen, kind: "Problem" | "Ready" | "Saved" | "Saving", text: string)
	screen.status.Text = text
	screen.status.TextColor3 = STATUS_LOOK[kind].word
	screen.statusFace.BackgroundColor3 = STATUS_LOOK[kind].fill
end

-- Draws the builder: tiles and chips (rebuilt only when the owned cards change), copies, the deck, counters and
-- status.
function DeckBuilderScreen.draw(
	screen: Screen,
	b: DeckBuilderModel.Builder,
	status: DeckBuilderModel.Status,
	memeMode: boolean?
)
	local pool = DeckBuilderModel.pool(b)
	if table.concat(pool, ",") ~= table.concat(screen.pool, ",") then
		for _, tile in screen.tiles do
			tile.cell:Destroy()
		end
		for _, chip in screen.chips do
			chip.cell:Destroy()
		end
		for _, row in screen.rows do
			row.button:Destroy()
		end
		table.clear(screen.tiles)
		table.clear(screen.chips)
		table.clear(screen.rows)
		screen.pool = pool
		local tiers: { string } = {}
		for i, id in pool do
			local tile = buildTile(screen, id, i)
			screen.tiles[id] = tile
			if not table.find(tiers, tile.tier) then
				table.insert(tiers, tile.tier) -- the pool is cheapest first, so the chips are too
			end
		end
		local width = DeckBuilderScreen.chipWidth(#tiers + 1)
		table.insert(screen.chips, buildChip(screen, 0, nil, width))
		for i, tier in tiers do
			table.insert(screen.chips, buildChip(screen, i, tier, width))
		end
		if screen.tier and not table.find(tiers, screen.tier) then
			screen.tier = nil
		end
		DeckBuilderScreen.showPage(screen)
		DeckBuilderScreen.fitGrid(screen)
	end
	screen.builder = b
	drawStrips(screen)
	for id, tile in screen.tiles do
		tile.outline.Color = if DeckBuilderModel.copies(b, id) > 0 then Colors.Text else Colors.Ink
	end
	for i, id in pool do
		local n = DeckBuilderModel.copies(b, id)
		local row = screen.rows[id]
		if n > 0 then
			if row == nil then
				row = deckRow(screen, id, i)
				screen.rows[id] = row
			end
			row.count.Text = tostring(n)
		elseif row then
			if GuiService.SelectedObject == row.button then
				local near = DeckBuilderModel.nearest(b, id) -- a gamepad stays in the deck list
				local bar = if near then screen.rows[near] else nil
				GuiService.SelectedObject = if bar then bar.button else DeckBuilderScreen.firstButton(screen)
			end
			row.button:Destroy()
			screen.rows[id] = nil
		end
	end
	local totals = DeckBuilderModel.totals(b)
	local rules = Config.Deck
	setCounter(screen.counters.cards, totals.cards, rules.MinCards, totals.cards >= rules.MinCards)
	setCounter(screen.counters.aura, totals.aura, rules.MaxAura, totals.aura <= rules.MaxAura)
	setCounter(screen.counters.brainrot, totals.brainrot, rules.MaxBrainrot, totals.brainrot <= rules.MaxBrainrot)
	screen.counters.brainrot.title.Text = DeckBuilderModel.brainrotWord(memeMode)
	setStatus(screen, status.kind, status.text)
	UiKit.setEnabled(screen.autoBuild.button, true)
	UiKit.setEnabled(screen.save.button, status.canSave)
end

-- Before the first DeckState: say so, with nothing to press and no pages to turn.
function DeckBuilderScreen.loading(screen: Screen, memeMode: boolean?)
	screen.counters.brainrot.title.Text = DeckBuilderModel.brainrotWord(memeMode)
	setStatus(screen, "Saving", "LOADING DECK...")
	UiKit.setEnabled(screen.autoBuild.button, false)
	UiKit.setEnabled(screen.save.button, false)
	DeckBuilderScreen.showPage(screen)
end

function DeckBuilderScreen.destroy(screen: Screen)
	if screen.resized then
		screen.resized:Disconnect()
	end
	DeckBuilderScreen.showInfo(screen, nil)
	for _, object in { screen.content, screen.statusFace, screen.autoBuild.holder, screen.save.holder } do
		object:Destroy()
	end
end

-- The first control for a gamepad: the first card on the page. Nil while the deck loads, so the menu picks BACK.
function DeckBuilderScreen.firstButton(screen: Screen): GuiObject?
	local first = screen.shown[1]
	if first then
		return screen.tiles[first].button
	end
	return if screen.builder then screen.autoBuild.button else nil
end

return DeckBuilderScreen
