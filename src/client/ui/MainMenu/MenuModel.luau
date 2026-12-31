--!strict
-- The main menu's data and layout numbers (#52): the mode list and where things sit, in design px. Pure, so
-- MainMenu.luau only draws what these return. Design px are what HudModel.scale fits to the screen (720 px
-- short side = scale 1, never under 0.75), so a size here times 0.75 is its smallest drawn size.
-- Spec: tests/unit/client/ui/MainMenu/MenuModel.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MenuBackdrop = require(ReplicatedStorage.Shared.MenuBackdrop)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local MapVoteArt = require(script.Parent.Parent.MapVote.MapVoteArt)

local MenuModel = {}

export type Mode = {
	id: string, -- what the play hook receives
	name: string,
	detail: string, -- one exact line: what the mode is (Vee)
	color: string, -- its tray: a UiStyle.Menu.Paint name
	picture: string?, -- its place, 1536 x 896 and with no words in it; without one the card shows the mode's icon
	enabled: boolean, -- false: the menu shows no trace of it
	newUntil: string?, -- a Player attribute: the card wears a NEW tag while the server has it false
}

-- Launch has one playlist (plan: one 6-player FFA). Warm-up unlocks when #24 lands.
MenuModel.MODES = table.freeze({
	table.freeze({
		id = "CafeteriaClash",
		name = "CAFETERIA CLASH",
		detail = `{Config.Match.MaxPlayers} PLAYERS · FIRST TO {Config.Match.WinsNeeded}`,
		color = "Blue",
		picture = MapVoteArt.Maps.CafeteriaClash :: string?,
		enabled = true,
	}),
	table.freeze({
		id = "WarmUp",
		name = "WARM-UP",
		detail = "YOU VS 1 BOT",
		color = "Yellow",
		picture = nil :: string?,
		enabled = false,
	}),
	table.freeze({
		id = "PracticeRange", -- #24 opens it through Range.RangeEntry
		name = "PRACTICE RANGE",
		detail = "SOLO · TRY YOUR AIM",
		color = "Pink",
		picture = nil :: string?, -- drawn, not uploaded yet: until then the card shows its icon
		enabled = true,
		newUntil = "SeenWarmup",
	}),
}) :: { Mode }

-- Whether MENU asks LEAVE THE MATCH? first. Not once the match is over: the cards are gone and the XP is paid, so there
-- is nothing to lose, and the menu is where packs open (#28).
function MenuModel.asksToLeave(phase: unknown): boolean
	return phase ~= "MatchEnd"
end

-- The modes a player can start now, in their order: the menu hangs a sign and lays a card for each. `shut` closes one
-- whose way in isn't in the game yet (#135: the Practice Range until its place exists), which would close the menu onto
-- a player with no body.
function MenuModel.openModes(modes: { Mode }, shut: { [string]: boolean }): { Mode }
	local open = {}
	for _, mode in modes do
		if mode.enabled and not shut[mode.id] then
			table.insert(open, mode)
		end
	end
	return open
end

-- The menu backdrop (#52): when this map folder is in the world, the camera stands at EYE, past the salad bar,
-- and looks north at the menu board over the serving counter, behind the lunch counter the menu draws. The spot lives in
-- Shared.MenuBackdrop, so the server streams the same place for a player with no character (#135).
MenuModel.MAP_NAME = MenuBackdrop.MAP_NAME

-- The map the server loaded (#98 puts it in Workspace under its id and sets `MapId`), else Cafeteria Clash.
function MenuModel.mapName(): string
	local id = workspace:GetAttribute("MapId")
	return if type(id) == "string" and id ~= "" then id else MenuModel.MAP_NAME
end
MenuModel.BACKDROP_EYE = MenuBackdrop.EYE
MenuModel.BACKDROP_TARGET = MenuBackdrop.TARGET

-- Our camera spot on each map. A new map needs a line here: its own `MenuCamera` part wins if it is there in time, but a
-- part can stream in after the menu has looked for it. Without either, closing the menu
-- leaves the camera where it was.
local SHOTS: { [string]: CFrame } = {
	[MenuModel.MAP_NAME] = CFrame.lookAt(MenuModel.BACKDROP_EYE, MenuModel.BACKDROP_TARGET),
	-- Over spawn 4: the blossom tree and grandma's windows, the pool on the left, the shed on the right.
	GrandmasBackyard = CFrame.lookAt(Vector3.new(54, 10, 40), Vector3.new(22, 11, 2)),
	MicrowaveKitchen = CFrame.lookAt(Vector3.new(36, 24, 45), Vector3.new(2, 11, -4)), -- where its own part stands (#100)
}

function MenuModel.shot(map: Instance?): CFrame?
	local spot = map and map:FindFirstChild("MenuCamera", true)
	if spot and spot:IsA("BasePart") then
		return spot.CFrame
	end
	return map and SHOTS[map.Name]
end

MenuModel.COMPACT_BELOW = 500 -- drawn px of safe-area height: under this the phone layout is used
-- px: how far a sign's or tray's words may shrink. A 568 px phone can't fit CAFETERIA at the usual 14, and Roblox then
-- breaks the word or drops the second row.
MenuModel.SMALL_TEXT = 9

function MenuModel.compact(safeArea: Vector2): boolean
	return safeArea.Y < MenuModel.COMPACT_BELOW
end

export type Rect = { position: Vector2, size: Vector2 }

export type Layout = {
	logo: Vector2, -- top-left; MainMenu shrinks it to the room beside the hanging boards
	settings: Vector2, -- size of SETTINGS, under the player badge
	heroX: number, -- the held card's centre, as a share of the width
	badge: Vector2, -- the player badge, top-right
	news: Vector2, -- the "What's new" panel, bottom-right; zero on the phone, where PLAY owns that corner
	heroCard: Vector2, -- the last card picked
	title: Rect, -- a page title, level with the tabs; its y is the deck page's: its title, and where its lists start
	back: Rect, -- position is the margin from the corner on the deck page; elsewhere BACK is level with the tabs
	tab: number, -- a page tab's side
	tabsY: number,
	cardGap: number, -- clear room between mode cards, and between the tabs and the cards; the ink outlines use 4 px each
	cardFoot: number, -- kept free under the cards; a tray's handle hangs in it
}

local function rect(x: number, y: number, w: number, h: number): Rect
	return { position = Vector2.new(x, y), size = Vector2.new(w, h) }
end

local WIDE: Layout = {
	logo = Vector2.new(330, 165),
	settings = Vector2.new(210, 60),
	-- The title screen shows no character, held card or news panel: a zero size switches each off.
	heroX = 0.2,
	badge = Vector2.new(330, 84),
	news = Vector2.zero,
	heroCard = Vector2.zero,
	title = rect(0, 36, 520, 60),
	back = rect(40, 28, 190, 62),
	tab = 64,
	tabsY = 28,
	cardGap = 20,
	cardFoot = 40,
}

-- Phone: the same picture, smaller corners.
local COMPACT: Layout = {
	logo = Vector2.new(210, 105),
	settings = Vector2.new(190, 60),
	heroX = 0.18,
	badge = Vector2.new(310, 72),
	news = Vector2.zero,
	heroCard = Vector2.zero,
	title = rect(0, 16, 420, 50),
	back = rect(20, 16, 130, 60),
	tab = 60, -- 45 px on the smallest phone
	tabsY = 2,
	cardGap = 14,
	cardFoot = 14,
}

-- The home screen's buttons (#52), in stage units (LunchScene): 16 x 9 round the middle of the hatch, x right, y down.
-- (x, y) is the middle of the picture; the tap area is `hitW` x `hitH`, `hitY` below it. A board's middle is the
-- point it hangs from.
export type Units = { x: number, y: number, hitY: number, hitW: number, hitH: number }

MenuModel.TRAYS = {
	Deck = { x = -5.644, y = 2.918, hitY = 0, hitW = 2.95, hitH = 2.2 },
	Skins = { x = -2.53, y = 2.918, hitY = 0, hitW = 2.75, hitH = 2.2 },
	Packs = { x = 0.648, y = 2.918, hitY = 0, hitW = 2.69, hitH = 2.2 },
	Play = { x = 4.761, y = 2.943, hitY = 0, hitW = 4.86, hitH = 2.75 },
} :: { [string]: Units }

-- A phone's screen is wider than the counter needs, so there the three small trays are bigger and the row is wider.
-- The pictures are wider than the tap areas and tilted: 12 px between tap areas leaves about 4 px between trays.
-- PLAY can't grow: its top is at the counter's edge and its bottom at the safe area's.
MenuModel.PHONE_TRAYS = {
	Deck = { x = -6.193, y = 2.918, hitY = 0, hitW = 3.304, hitH = 2.464 },
	Skins = { x = -2.587, y = 2.918, hitY = 0, hitW = 3.08, hitH = 2.464 },
	Packs = { x = 1.068, y = 2.918, hitY = 0, hitW = 3.013, hitH = 2.464 },
	Play = { x = 5.492, y = 2.943, hitY = 0, hitW = 4.86, hitH = 2.75 },
} :: { [string]: Units }

MenuModel.SIGN_STEP = 2.654 -- between the middles of three signs
MenuModel.BOARDS = {
	WarmUp = { x = -MenuModel.SIGN_STEP, y = -4.964, hitY = 1.36, hitW = 2.38, hitH = 1.5 },
	CafeteriaClash = { x = 0, y = -4.964, hitY = 1.36, hitW = 2.38, hitH = 1.5 },
	PracticeRange = { x = MenuModel.SIGN_STEP, y = -4.964, hitY = 1.36, hitW = 2.38, hitH = 1.5 },
} :: { [string]: Units }

MenuModel.SIGN_GROW = 1.22 -- one or two signs hang this much bigger, in the room three need

-- Where each mode's sign hangs and how big it is: in the order of BOARDS from left to right, round the middle.
function MenuModel.signs(modes: { Mode }): { [string]: { x: number, grow: number } }
	local ids = {}
	for i, mode in modes do
		ids[i] = mode.id
	end
	table.sort(ids, function(a, b)
		return MenuModel.BOARDS[a].x < MenuModel.BOARDS[b].x
	end)
	local grow = if #ids < 3 then MenuModel.SIGN_GROW else 1
	local signs = {}
	for i, id in ids do
		signs[id] = { x = (i - (#ids + 1) / 2) * MenuModel.SIGN_STEP * grow, grow = grow }
	end
	return signs
end

local CONTENT = Vector2.new(15, 8.85) -- everything that must stay in the safe area: boards' tops to PLAY's bottom

-- How big a stage unit is, in px, and where the stage's middle goes in the safe area.
function MenuModel.stage(safeArea: Vector2): (number, Vector2)
	local unit = math.max(math.min(safeArea.X / CONTENT.X, safeArea.Y / CONTENT.Y), 1)
	return unit, safeArea / 2
end

-- A tray at its full size. SHOP's (#451) is PACKS' in another colour.
function MenuModel.tray(name: string): Units
	return MenuModel.TRAYS[name] or MenuModel.TRAYS.Packs
end

local WITH_SHOP = { "Deck", "Skins", "Packs", "Shop", "Play" }

-- Where the trays go on a safe area of this size. With the shop on there are five: one row round the middle, as big as
-- the screen's width allows.
function MenuModel.trays(safeArea: Vector2, shop: boolean?): { [string]: Units }
	local unit = MenuModel.stage(safeArea)
	if shop then
		local gap = math.max(12 / unit, 0.26) -- as in the rows of four
		local wide = 0
		for _, name in WITH_SHOP do
			wide += MenuModel.tray(name).hitW
		end
		local gaps = gap * (#WITH_SHOP - 1)
		local size = math.min((safeArea.X - 16) / unit - gaps, wide) / wide
		local trays, x = {}, -(wide * size + gaps) / 2
		for _, name in WITH_SHOP do
			local full = MenuModel.tray(name)
			local w = full.hitW * size
			trays[name] = { x = x + w / 2, y = full.y, hitY = 0, hitW = w, hitH = full.hitH * size }
			x += w + gap
		end
		return trays
	end
	local row = 2 * (MenuModel.PHONE_TRAYS.Play.x + MenuModel.PHONE_TRAYS.Play.hitW / 2)
	local room = safeArea.X >= row * unit + 16 -- 8 px at each end
	return if MenuModel.compact(safeArea) and room then MenuModel.PHONE_TRAYS else MenuModel.TRAYS
end

function MenuModel.layout(compact: boolean): Layout
	return if compact then COMPACT else WIDE
end

MenuModel.CARD_LEAN = 2 -- degrees, left and right in turn
MenuModel.CARD_HOVER = 1.03 -- the cards are big: more would push one into the tabs and its neighbour
MenuModel.CARD_MAX = 500 -- design px wide: the UI stops scaling on big monitors, so the cards stop too
MenuModel.CARD_LIP = 9 -- design px: the tray's darker front edge
MenuModel.CAPY_HALF = 1.9 -- stage units either side of the page's middle that the cook needs, arms and all
local CARD_WIDE, CARD_TALL = 1.25, 1.12 -- the widest and tallest a mode card gets, as a share of its other side

-- The mode cards for a page of this size (design px), as big as the room under the tabs allows: two stand either side of
-- the cook, any other number shares one row. `xs` are the cards' middles from the page's, `y` is their height.
function MenuModel.cards(page: Vector2, layout: Layout, count: number): { size: Vector2, xs: { number }, y: number }
	local margin, gap = layout.back.position.X, layout.cardGap
	local top = layout.tabsY + layout.tab + gap
	local height = page.Y - top - layout.cardFoot
	local cook = MenuModel.CAPY_HALF * MenuModel.stage(page) + gap
	local room = if count == 2 then page.X / 2 - margin - cook else (page.X - 2 * margin - (count - 1) * gap) / count
	local lean = math.rad(MenuModel.CARD_LEAN)
	-- What the lean and the hover add to either side, at most.
	local fit = (math.cos(lean) + CARD_WIDE * math.sin(lean)) * MenuModel.CARD_HOVER
	local width = math.min(room / fit, height / fit * CARD_WIDE, MenuModel.CARD_MAX)
	local xs = {}
	for i = 1, count do
		xs[i] = if count == 2 then (2 * i - 3) * (cook + room / 2) else (i - (count + 1) / 2) * (room + gap)
	end
	return { size = Vector2.new(width, math.min(height / fit, width * CARD_TALL)), xs = xs, y = top + height / 2 }
end

-- Where a mode card of this size keeps its parts, in design px: its name and its white panel in the card; the picture,
-- the line under it and PLAY in the panel. PLAY and the words have a least size, the picture takes the rest.
function MenuModel.card(size: Vector2): { name: Rect, panel: Rect, art: Rect, detail: Rect, play: Rect }
	local rim = math.clamp(size.X * 0.035, 8, 18)
	local pad = rim * 0.6
	local name = math.max(28, size.Y * 0.11)
	local panelY = pad + name + pad / 2
	local panel = rect(rim, panelY, size.X - 2 * rim, size.Y - panelY - rim - MenuModel.CARD_LIP)
	local wide = panel.size.X - 2 * pad
	local play = math.max(UiStyle.MinTouch / 0.75 + 1, size.Y * 0.17) -- 0.75: HudModel.scale's least
	local detail = math.max(24, size.Y * 0.075)
	local playY = panel.size.Y - pad - play
	local detailY = playY - pad / 2 - detail
	return {
		name = rect(rim, pad, panel.size.X, name),
		panel = panel,
		art = rect(pad, pad, wide, detailY - pad / 2 - pad),
		detail = rect(pad, detailY, wide, detail),
		play = rect(pad, playY, wide, play),
	}
end

MenuModel.MAX_STAGGER = 0.4 -- s: the longest any staggered entrance may take to start its last item

-- Start delays for `count` items popping in one after another, squeezed so the last starts by MAX_STAGGER.
function MenuModel.stagger(count: number, step: number): { number }
	local delays = {}
	if count > 1 then
		step = math.min(step, MenuModel.MAX_STAGGER / (count - 1))
	end
	for i = 1, count do
		delays[i] = (i - 1) * step
	end
	return delays
end

-- 1250 -> "1,250": a currency count with thousands separators.
function MenuModel.count(n: number): string
	if n ~= n or n < 0 or n == math.huge then
		return "0"
	end
	local digits = string.format("%d", math.floor(n))
	local out = string.reverse((string.gsub(string.reverse(digits), "(%d%d%d)", "%1,")))
	return (string.gsub(out, "^,", ""))
end

return MenuModel
