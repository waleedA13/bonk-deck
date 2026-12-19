--!strict
-- The deck builder screen (#110): the owned cards, the deck, the counters (cards, Aura, Brainrot), a status line,
-- AUTO BUILD and SAVE. It draws inside the main menu's DECK page (MainMenu owns the title, BACK and paging) and
-- only draws what DeckBuilderModel returns; DeckBuilderController owns the data and the remotes.
-- The "Lunch tray" layout (picked by shakoifish-dotcom, 2026-12-16, over a card wall and a tray strip): the owned
-- cards in a grid on the left, the deck as a list on the right with the counters under it (Friends vs Friends'
-- split). Tapping (or pressing A on) a card adds a copy; tapping a deck row takes one out.
-- Every control is a Selectable button, so a gamepad moves between them with the D-pad.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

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

local DeckBuilderScreen = {}

-- What the status line says, and how: a rule to fix (Danger), ready or saved (Action), or a save on its way.
export type Status = { text: string, kind: "Problem" | "Ready" | "Saved" | "Saving", canSave: boolean }

export type Actions = {
	add: (cardId: string) -> (),
	remove: (cardId: string) -> (),
	autoBuild: () -> (),
	save: () -> (),
}

type Tile = { cell: Frame, button: TextButton, badge: TextLabel, dim: Frame }
type Counter = { value: TextLabel, mark: TextLabel }

export type Screen = {
	body: Frame,
	content: Frame,
	grid: Frame,
	gridLayout: UIGridLayout,
	deck: ScrollingFrame, -- the deck list
	counters: { cards: Counter, aura: Counter, brainrot: Counter },
	status: TextLabel,
	statusFace: Frame,
	statusHolder: Frame,
	autoBuild: any, -- MainMenu slabs
	save: any,
	tiles: { [string]: Tile },
	pool: { string },
	actions: Actions,
	parts: MenuPages.Parts,
	compact: boolean?,
}

local CARD_ASPECT = 0.72 -- width over height of a UiKit card
local COLUMNS = 5 -- 15 launch cards in 3 rows, no paging
local ROW_HEIGHT = 58 -- design px of a deck row: 43.5 px drawn on the smallest phone

-- Footer and top margins, in the menu's design px (MenuModel's WIDE and COMPACT `back` and `title`).
local function frameOf(compact: boolean): { margin: Vector2, height: number, top: number, save: number, auto: number }
	local layout = MenuModel.layout(compact)
	return {
		margin = layout.back.position,
		height = layout.back.size.Y,
		top = layout.title.position.Y + layout.title.size.Y + (if compact then 10 else 16),
		save = if compact then 150 else 200,
		auto = if compact then 200 else 260,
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
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = object
end

local function ink(object: GuiObject, thickness: number)
	local s = Instance.new("UIStroke")
	s.Color = Colors.Ink
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = object
end

-- The Aura coin: a yellow disc with the number, the same mark on every card and on the Aura counter.
local function coin(parent: Instance, text: string, size: UDim2, position: UDim2): TextLabel
	local disc = Instance.new("TextLabel")
	disc.Name = "Coin"
	disc.AnchorPoint = Vector2.new(0.5, 0.5)
	disc.Position = position
	disc.Size = size
	disc.SizeConstraint = Enum.SizeConstraint.RelativeXX
	disc.BackgroundColor3 = Colors.Action
	disc.FontFace = UiStyle.Font
	disc.TextColor3 = Colors.Ink
	disc.TextScaled = true
	disc.Text = text
	disc.ZIndex = 4
	disc.Active = false
	round(disc, UDim.new(0.5, 0))
	ink(disc, 2.5)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0.16, 0), UDim.new(0.16, 0)
	pad.Parent = disc
	disc.Parent = parent
	return disc
end

-- The Brainrot mark: a small rainbow disc (the tier's own colours).
local function rainbowDot(parent: Instance, size: UDim2, position: UDim2): Frame
	local dot = frame("Rainbow", parent)
	dot.BackgroundTransparency = 0
	dot.BackgroundColor3 = Color3.new(1, 1, 1)
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = position
	dot.Size = size
	dot.SizeConstraint = Enum.SizeConstraint.RelativeYY
	round(dot, UDim.new(0.5, 0))
	ink(dot, 2.5)
	local gradient = Instance.new("UIGradient")
	gradient.Color = UiStyle.rarity("Mythic").rainbow :: ColorSequence
	gradient.Rotation = 45
	gradient.Parent = dot
	return dot
end

local function info(cardId: string): UiKit.CardInfo
	local card = HudModel.cardInfo(cardId, Cards.get(cardId), 1)
	return { name = card.name, tier = card.tier } -- no effect line: too small to read at tile size
end

local function auraCost(cardId: string): number
	local card = DeckRules.lookup(cardId)
	return (if card then DeckRules.cost(card.rarity) else nil) or 0
end

local function artWindow(card: Frame): Frame
	return assert(card:FindFirstChild("ArtWindow"), "UiKit.card has an ArtWindow") :: Frame
end

local function plainButton(name: string, parent: Instance): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.Text = ""
	button.AutoButtonColor = false
	button.BackgroundTransparency = 1
	button.Selectable = true
	button.Parent = parent
	return button
end

-- One owned card: the comic card, its Aura coin, a copies badge and a dim cover while none are in the deck.
local function buildTile(screen: Screen, cardId: string, order: number): Tile
	local cell = frame(cardId, screen.grid)
	cell.LayoutOrder = order
	local button = plainButton("Add", cell)
	button.Size = UDim2.fromScale(1, 1)
	local card = UiKit.card("Card", button, info(cardId), {})
	card.Size = UDim2.fromScale(1, 1)
	CardArt.apply(artWindow(card), cardId)
	coin(button, tostring(auraCost(cardId)), UDim2.fromScale(0.3, 0.3), UDim2.fromScale(0.08, 0.06))
	local dim = frame("Dim", button)
	dim.BackgroundColor3 = Colors.Ink
	dim.BackgroundTransparency = 0.5
	dim.Size = UDim2.fromScale(1, 1)
	dim.ZIndex = 3
	round(dim, UiKit.CARD_RADIUS)
	local badge = UiKit.label("Copies", button, 30)
	badge.BackgroundTransparency = 0
	badge.BackgroundColor3 = Colors.Panel
	badge.AnchorPoint = Vector2.new(1, 1)
	badge.Position = UDim2.fromScale(1.04, 1.03)
	badge.Size = UDim2.fromScale(0.5, 0.15)
	badge.ZIndex = 4
	round(badge, UDim.new(0.3, 0))
	ink(badge, 2)
	screen.parts.bind(button, button)
	button.Activated:Connect(function()
		screen.actions.add(cardId)
	end)
	local tile: Tile = { cell = cell, button = button, badge = badge, dim = dim }
	return tile
end

-- One counter: an icon, "now/limit" and a tick or a cross, so the limit never relies on colour alone.
local function buildCounter(parent: Instance, kind: "cards" | "aura" | "brainrot", order: number): Counter
	local row = frame(kind, parent)
	row.LayoutOrder = order
	row.Size = UDim2.fromScale(1 / 3, 1)
	local iconBox = frame("Icon", row)
	iconBox.Size = UDim2.fromScale(1, 0.8)
	iconBox.SizeConstraint = Enum.SizeConstraint.RelativeYY
	iconBox.AnchorPoint = Vector2.new(0, 0.5)
	iconBox.Position = UDim2.fromScale(0, 0.5)
	if kind == "cards" then
		local icon = MenuIcons.add(iconBox, "Cards")
		icon.Size = UDim2.fromScale(1.15, 1.15)
		icon.Position = UDim2.fromScale(-0.08, -0.08)
	elseif kind == "aura" then
		coin(iconBox, "", UDim2.fromScale(0.86, 0.86), UDim2.fromScale(0.5, 0.5))
	else
		rainbowDot(iconBox, UDim2.fromScale(0.8, 0.8), UDim2.fromScale(0.5, 0.5))
	end
	local value = UiKit.label("Value", row, 40)
	value.TextXAlignment = Enum.TextXAlignment.Left
	value.AnchorPoint = Vector2.new(0, 0.5)
	value.Size = UDim2.fromScale(0.6, 0.62) -- placed right of the icon by buildCounters
	local mark = UiKit.label("Mark", row, 40)
	mark.AnchorPoint = Vector2.new(1, 0.5)
	mark.Position = UDim2.fromScale(1, 0.5)
	mark.Size = UDim2.fromScale(0.14, 0.62)
	local counter: Counter = { value = value, mark = mark }
	return counter
end

local function buildCounters(screen: Screen, parent: Frame)
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = parent
	screen.counters = {
		cards = buildCounter(parent, "cards", 1),
		aura = buildCounter(parent, "aura", 2),
		brainrot = buildCounter(parent, "brainrot", 3),
	}
	-- Every value label starts just right of its icon square.
	for _, c: Counter in { screen.counters.cards, screen.counters.aura, screen.counters.brainrot } do
		local row = c.value.Parent :: Frame
		local function place()
			local h = row.AbsoluteSize.Y * 0.8
			local w = math.max(row.AbsoluteSize.X, 1)
			c.value.Position = UDim2.fromScale((h + 8) / w, 0.5)
		end
		row:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
		place()
	end
end

-- The navy pill the list and counters sit on.
local function pill(name: string, parent: Instance): Frame
	local p = UiKit.panel(name, parent)
	p.BackgroundTransparency = 0.08
	p.Size = UDim2.fromScale(1, 1)
	ink(p, UiStyle.Outline.Ui)
	round(p, UDim.new(0, 14))
	return p
end

local function scroller(name: string, parent: Instance): ScrollingFrame
	local s = Instance.new("ScrollingFrame")
	s.Name = name
	s.BackgroundTransparency = 1
	s.BorderSizePixel = 0
	s.Position = UDim2.fromOffset(8, 8)
	s.Size = UDim2.new(1, -16, 1, -16)
	s.ScrollBarThickness = 6
	s.ScrollBarImageColor3 = Colors.Text
	s.CanvasSize = UDim2.new()
	s.AutomaticCanvasSize = Enum.AutomaticSize.Y
	s.ScrollingDirection = Enum.ScrollingDirection.Y
	s.Selectable = false
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 4)
	list.Parent = s
	s.Parent = parent
	return s
end

function DeckBuilderScreen.new(body: Frame, parts: MenuPages.Parts, actions: Actions): Screen
	local content = frame("DeckBuilder", body)
	local screen: Screen = {
		body = body,
		content = content,
		grid = nil :: any,
		gridLayout = nil :: any,
		deck = nil :: any, -- set below
		counters = nil :: any,
		status = nil :: any,
		statusFace = nil :: any,
		statusHolder = nil :: any,
		autoBuild = nil,
		save = nil,
		tiles = {},
		pool = {},
		actions = actions,
		parts = parts,
		compact = nil,
	}
	local gridArea = region("Cards", content, 0, 0, 0.62, 1)
	local listArea = region("DeckList", content, 0.645, 0, 1, 0.8)
	pill("Panel", listArea)
	screen.deck = scroller("Rows", listArea)
	local countersArea = region("Counters", content, 0.645, 0.83, 1, 1)
	pill("Panel", countersArea)
	buildCounters(screen, region("Inner", countersArea, 0.04, 0.1, 0.96, 0.9))
	screen.grid = gridArea
	local grid = Instance.new("UIGridLayout")
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
	grid.VerticalAlignment = Enum.VerticalAlignment.Top
	grid.Parent = gridArea
	screen.gridLayout = grid
	gridArea:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		DeckBuilderScreen.fitGrid(screen)
	end)

	-- The footer: the status line between the menu's BACK and AUTO BUILD, then SAVE in the corner.
	local face, holder = UiKit.sticker("Status", body, Colors.Danger, UDim.new(0, 12))
	screen.statusFace, screen.statusHolder = face, holder
	local status = UiKit.label("Text", face, 30)
	status.Position = UDim2.fromScale(0.04, 0.15)
	status.Size = UDim2.fromScale(0.92, 0.7)
	screen.status = status
	screen.autoBuild = parts.slab("AutoBuild", body, "AUTO BUILD", "Secondary", actions.autoBuild)
	screen.save = parts.slab("Save", body, "SAVE", "Primary", actions.save)
	for _, slab in { screen.autoBuild, screen.save } do
		slab.holder.AnchorPoint = Vector2.new(1, 1)
	end
	holder.AnchorPoint = Vector2.new(0, 1)
	body:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		DeckBuilderScreen.fit(screen)
	end)
	DeckBuilderScreen.fit(screen)
	return screen
end

-- Places the content box and the footer for PC or phone (the menu's own margins), then sizes the cards.
function DeckBuilderScreen.fit(screen: Screen)
	local compact = MenuModel.compact(screen.body.AbsoluteSize)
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
	local backRight = f.margin.X + MenuModel.layout(compact).back.size.X + 16
	local autoLeft = f.margin.X + f.save + 16 + f.auto + 16
	screen.statusHolder.Position = UDim2.new(0, backRight, 1, y)
	screen.statusHolder.Size = UDim2.new(1, -(backRight + autoLeft), 0, f.height)
	DeckBuilderScreen.fitGrid(screen)
end

-- The biggest cards that fit the grid's box at its column count, in Scale so the menu's UIScale doesn't matter.
function DeckBuilderScreen.fitGrid(screen: Screen)
	local size = screen.grid.AbsoluteSize
	local count = math.max(#screen.pool, 1)
	if size.X <= 0 or size.Y <= 0 then
		return
	end
	local cols = math.min(COLUMNS, count)
	local rows = math.ceil(count / cols)
	local gap = size.X * 0.018
	local w = (size.X - gap * (cols - 1)) / cols
	local h = w / CARD_ASPECT
	local maxH = (size.Y - gap * (rows - 1)) / rows
	if h > maxH then
		h = maxH
		w = h * CARD_ASPECT
	end
	screen.gridLayout.CellSize = UDim2.fromScale(w / size.X, h / size.Y)
	screen.gridLayout.CellPadding = UDim2.fromScale(gap / size.X, gap / size.Y)
end

-- A deck row the player taps to take one copy out.
local function deckEntry(screen: Screen, cardId: string, copies: number, order: number)
	local button = plainButton(cardId, screen.deck)
	button.LayoutOrder = order
	button.Activated:Connect(function()
		screen.actions.remove(cardId)
	end)
	screen.parts.bind(button, button)
	button.Size = UDim2.new(1, -8, 0, ROW_HEIGHT)
	local rarity = UiStyle.rarity(info(cardId).tier)
	local strip = frame("Tier", button)
	strip.BackgroundTransparency = 0
	strip.BackgroundColor3 = rarity.color
	strip.AnchorPoint = Vector2.new(0, 0.5)
	strip.Position = UDim2.fromScale(0, 0.5)
	strip.Size = UDim2.new(0, 10, 0.7, 0)
	round(strip, UDim.new(0, 4))
	ink(strip, 2)
	if rarity.rainbow then
		local g = Instance.new("UIGradient")
		g.Color = rarity.rainbow :: ColorSequence
		g.Parent = strip
	end
	local window = frame("ArtWindow", button)
	window.BackgroundTransparency = 0
	window.BackgroundColor3 = Color3.new(1, 1, 1)
	window.AnchorPoint = Vector2.new(0, 0.5)
	window.Position = UDim2.new(0, 18, 0.5, 0)
	window.Size = UDim2.fromScale(0.78, 0.78)
	window.SizeConstraint = Enum.SizeConstraint.RelativeYY
	round(window, UDim.new(0, 6))
	ink(window, 2)
	local art = Instance.new("ImageLabel")
	art.Name = "Art"
	art.BackgroundTransparency = 1
	art.Size = UDim2.fromScale(1, 1)
	art.ScaleType = Enum.ScaleType.Fit
	art.Parent = window
	CardArt.apply(window, cardId)
	coin(
		button,
		tostring(auraCost(cardId)),
		UDim2.fromOffset(30, 30),
		UDim2.new(0, 18 + ROW_HEIGHT * 0.78 + 20, 0.5, 0)
	)
	local name = UiKit.label("Name", button, 26)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.AnchorPoint = Vector2.new(0, 0.5)
	name.Position = UDim2.new(0, 18 + ROW_HEIGHT * 0.78 + 44, 0.5, 0)
	name.Size = UDim2.new(1, -(18 + ROW_HEIGHT * 0.78 + 44 + 96), 0.55, 0)
	name.Text = string.upper(info(cardId).name)
	local count = UiKit.label("Copies", button, 30)
	count.AnchorPoint = Vector2.new(1, 0.5)
	count.Position = UDim2.new(1, -44, 0.5, 0)
	count.Size = UDim2.new(0, 48, 0.6, 0)
	count.TextColor3 = Colors.Action
	count.Text = `x{copies}`
	local minus = UiKit.label("Minus", button, 34)
	minus.AnchorPoint = Vector2.new(1, 0.5)
	minus.Position = UDim2.new(1, -4, 0.5, 0)
	minus.Size = UDim2.new(0, 34, 0.6, 0)
	minus.TextColor3 = Colors.Danger
	minus.Text = "-"
end

local function setCounter(c: Counter, now: number, limit: number, ok: boolean)
	c.value.Text = `{now}/{limit}`
	c.mark.Text = if ok then "✓" else "✕"
	c.mark.TextColor3 = if ok then Colors.Text else Colors.Danger
end

local STATUS_FILL = {
	Problem = Colors.Danger,
	Ready = Colors.Action,
	Saved = UiStyle.World.SkyTable,
	Saving = Colors.PanelLight,
}

-- Draws the builder: tiles (rebuilt only when the owned cards change), copies, the deck, counters and status.
function DeckBuilderScreen.draw(screen: Screen, b: DeckBuilderModel.Builder, status: Status)
	local pool = DeckBuilderModel.pool(b)
	if table.concat(pool, ",") ~= table.concat(screen.pool, ",") then
		for _, tile in screen.tiles do
			tile.cell:Destroy()
		end
		table.clear(screen.tiles)
		screen.pool = pool
		for i, id in pool do
			screen.tiles[id] = buildTile(screen, id, i)
		end
		DeckBuilderScreen.fitGrid(screen)
	end
	local max = Config.Deck.MaxCopies
	for id, tile in screen.tiles do
		local n = DeckBuilderModel.copies(b, id)
		tile.badge.Text = `{n}/{max}`
		tile.badge.TextColor3 = if n >= max then Colors.Action else Colors.Text
		tile.dim.Visible = n == 0
	end
	for _, child in screen.deck:GetChildren() do
		if child:IsA("GuiButton") then
			child:Destroy()
		end
	end
	for i, id in pool do
		local n = DeckBuilderModel.copies(b, id)
		if n > 0 then
			deckEntry(screen, id, n, i)
		end
	end
	local totals = DeckBuilderModel.totals(b)
	local rules = Config.Deck
	setCounter(screen.counters.cards, totals.cards, rules.MinCards, totals.cards >= rules.MinCards)
	setCounter(screen.counters.aura, totals.aura, rules.MaxAura, totals.aura <= rules.MaxAura)
	setCounter(screen.counters.brainrot, totals.brainrot, rules.MaxBrainrot, totals.brainrot <= rules.MaxBrainrot)
	screen.status.Text = status.text
	screen.statusFace.BackgroundColor3 = STATUS_FILL[status.kind]
	screen.status.TextColor3 = if status.kind == "Ready" then Colors.Ink else Colors.Text
	UiKit.setEnabled(screen.save.button, status.canSave)
end

-- The first control for a gamepad: the first card.
function DeckBuilderScreen.firstButton(screen: Screen): GuiObject?
	local first = screen.pool[1]
	return if first then screen.tiles[first].button else screen.autoBuild.button
end

return DeckBuilderScreen
