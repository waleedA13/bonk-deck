--!strict
-- The main menu's data and layout numbers (#52): the mode list and where things sit, in design px. Pure, so
-- MainMenu.luau only draws what these return. Design px are what HudModel.scale fits to the screen (720 px
-- short side = scale 1, never under 0.75), so a size here times 0.75 is its smallest drawn size.
-- Spec: tests/unit/client/ui/MainMenu/MenuModel.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MenuBackdrop = require(ReplicatedStorage.Shared.MenuBackdrop)

local MenuModel = {}

export type Mode = {
	id: string, -- what the play hook receives
	name: string,
	detail: string, -- one exact line: what the mode is (Vee)
	color: string, -- a UiStyle.World colour name: not a rarity colour, so a mode never reads as a card tier
	enabled: boolean, -- false shows the card locked ("SOON")
	newUntil: string?, -- a Player attribute: the card wears a NEW tag until the server sets it true
}

-- Launch has one playlist (plan: one 6-player FFA). Warm-up unlocks when #24 lands.
MenuModel.MODES = table.freeze({
	table.freeze({
		id = "CafeteriaClash",
		name = "CAFETERIA CLASH",
		detail = `{Config.Match.MaxPlayers} PLAYERS · FIRST TO {Config.Match.WinsNeeded}`,
		color = "SkyTable",
		enabled = true,
	}),
	table.freeze({
		id = "WarmUp",
		name = "WARM-UP",
		detail = "YOU VS 1 BOT",
		color = "BerryMilk",
		enabled = false,
	}),
	table.freeze({
		id = "PracticeRange", -- #24 opens it through Range.RangeEntry
		name = "PRACTICE RANGE",
		detail = "SOLO · TRY YOUR AIM",
		color = "SlateCheck", -- saturated enough for the white words; ButterWall washed them out
		enabled = true,
		newUntil = "SeenWarmup",
	}),
}) :: { Mode }

-- #135: the modes as the picker shows them, with the ones in `locked` shown locked (SOON): a mode whose way in isn't
-- in the game yet (the Practice Range until #24's remote exists) would close the menu onto a player with no body.
function MenuModel.withLocked(modes: { Mode }, locked: { [string]: boolean }): { Mode }
	local shown = {}
	for _, mode in modes do
		if locked[mode.id] and mode.enabled then
			local copy = table.clone(mode)
			copy.enabled = false
			table.insert(shown, table.freeze(copy))
		else
			table.insert(shown, mode)
		end
	end
	return shown
end

-- The card the picker opens on: the first one that can be played.
function MenuModel.defaultMode(modes: { Mode }): number
	for i, mode in modes do
		if mode.enabled then
			return i
		end
	end
	return 1
end

export type Skin = {
	id: string,
	name: string,
	color: string, -- a UiStyle.World key
	enabled: boolean, -- false hides it behind SOON even when its model is in the game
	portrait: boolean, -- true when the tile shows an image (the player's own headshot)
	blurb: string, -- one short line for the card beside the character
}

-- A skin with no model in ReplicatedStorage.Skins (named by its id) is drawn locked, so listing one early is safe.
MenuModel.SKINS = {
	{
		id = "Avatar",
		name = "YOUR AVATAR",
		color = "SkyTable",
		enabled = true,
		portrait = true,
		blurb = "Your own Roblox look.",
	},
	{
		id = "SirYapsalot",
		name = "SIR YAPSALOT",
		color = "BerryMilk",
		enabled = true,
		portrait = false,
		blurb = "Never stops talking. Never.",
	},
	{
		id = "CapyBaraBa",
		name = "CAPY BARA-BA",
		color = "RubberYellow",
		enabled = true,
		portrait = false,
		blurb = "Too chill to lose.",
	},
	{
		id = "LilRizzler",
		name = "LIL RIZZLER",
		color = "SkyTable",
		enabled = true,
		portrait = false,
		blurb = "Small kid. Big talk.",
	},
	{
		id = "Gilt",
		name = "GILT",
		color = "ButterWall",
		enabled = true,
		portrait = false,
		blurb = "All gold, no guilt.",
	},
	{
		id = "Rook",
		name = "ROOK",
		color = "Steel",
		enabled = true,
		portrait = false,
		blurb = "Top hat. Straight face.",
	},
	{
		id = "Iris",
		name = "IRIS",
		color = "BerryMilk",
		enabled = true,
		portrait = false,
		blurb = "Sweet until the draft.",
	},
	{ id = "Forge", name = "FORGE", color = "SkyTable", enabled = true, portrait = false, blurb = "Runs hot. Always." },
} :: { Skin }

export type StoreItem = { id: string, name: string } -- `id` names its icon in MenuIcons' item sheet
export type Shelf = { id: string, name: string, color: string, items: { StoreItem } }

-- What the cosmetic shop opens with (plan: week 2, fixed prices, no random items). Launch week shows it as a
-- showcase: every item is marked SOON and there is nothing to buy, so no prices live here yet.
MenuModel.SHELVES = {
	{
		id = "Skins",
		name = "CHARACTER SKINS",
		color = "BerryMilk",
		items = {
			{ id = "skin_yapsalot_gold", name = "GOLDEN YAPSALOT" },
			{ id = "skin_capy_pool", name = "POOL PARTY CAPY" },
		},
	},
	{
		id = "Weapons",
		name = "WEAPON SKINS",
		color = "SkyTable",
		items = {
			{ id = "weapon_golden_chicken", name = "GOLDEN CHICKEN" },
			{ id = "weapon_neon_noodle", name = "NEON NOODLE" },
		},
	},
	{
		id = "Knockouts",
		name = "KNOCKOUT FX",
		color = "RubberYellow",
		items = {
			{ id = "ko_confetti", name = "CONFETTI POP" },
			{ id = "ko_rubber_ducks", name = "DUCK PARADE" },
			{ id = "ko_bruh_cloud", name = "GRUMPY CLOUD" },
		},
	},
	{
		id = "CardBacks",
		name = "CARD PACKS",
		color = "Steel",
		items = {
			{ id = "cardback_lunch_tray", name = "LUNCH TRAY" },
			{ id = "cardback_pizza", name = "PIZZA PARTY" },
		},
	},
	{
		id = "PrivateServer",
		name = "PRIVATE SERVER",
		color = "SlateCheck",
		items = { { id = "private_server", name = "PRIVATE SERVER" } },
	},
} :: { Shelf }

-- The menu backdrop (#52): when this map folder is in the world, the camera stands at EYE, past the salad bar,
-- and looks north at the menu board over the serving counter; the drawn sky is left out and an ink dim pushes
-- the map back, further on the inner pages, whose small labels sit over the wall pictures. The spot lives in
-- Shared.MenuBackdrop, so the server streams the same place for a player with no character (#135).
MenuModel.MAP_NAME = MenuBackdrop.MAP_NAME

-- The map the server loaded (#98 puts it in Workspace under its id and sets `MapId`), else Cafeteria Clash.
function MenuModel.mapName(): string
	local id = workspace:GetAttribute("MapId")
	return if type(id) == "string" and id ~= "" then id else MenuModel.MAP_NAME
end
MenuModel.BACKDROP_EYE = MenuBackdrop.EYE
MenuModel.BACKDROP_TARGET = MenuBackdrop.TARGET
MenuModel.DIM_HOME = 0.78
MenuModel.DIM_PAGE = 0.45
MenuModel.COMPACT_BELOW = 500 -- drawn px of safe-area height: under this the phone layout is used
MenuModel.FOCUS_SCALE = 1.12 -- the focused mode card
MenuModel.REST_SCALE = 0.92 -- the other mode cards

function MenuModel.compact(safeArea: Vector2): boolean
	return safeArea.Y < MenuModel.COMPACT_BELOW
end

export type Rect = { position: Vector2, size: Vector2 }

export type Layout = {
	logo: Rect,
	buttons: { Play: Rect, Deck: Rect, Skins: Rect, Settings: Rect, Store: Rect },
	hero: Vector2, -- size of the character window
	heroX: number, -- its centre, as a share of the width
	badge: Vector2, -- the player badge, top-right
	news: Vector2, -- the "What's new" panel, bottom-right; zero on the phone, where PLAY owns that corner
	heroCard: Vector2, -- the card beside the character
	title: Rect, -- "PICK A MODE": x is ignored, it is centred
	back: Rect, -- position is the margin from the bottom-left corner
	card: Vector2, -- a mode card
	body: Vector2, -- the content box of a side page (Characters, Settings, Store), centred under the title
	bodyTop: number,
	cardTop: number, -- where the focused card's top edge sits
	cardGap: number, -- between card centres
	rowShift: number, -- the card row's centre, right of the screen's middle (clear of BACK on phones)
}

local function rect(x: number, y: number, w: number, h: number): Rect
	return { position = Vector2.new(x, y), size = Vector2.new(w, h) }
end

local WIDE: Layout = {
	logo = rect(0, 10, 560, 244),
	-- The home screen is one centred column: a button's x is its offset from the screen's middle.
	buttons = {
		Play = rect(0, 262, 360, 60),
		Deck = rect(0, 334, 360, 60),
		Skins = rect(0, 406, 360, 60),
		Settings = rect(0, 478, 360, 60),
		Store = rect(0, 550, 360, 60),
	},
	-- The title screen shows no character, held card or news panel: a zero size switches each off.
	hero = Vector2.zero,
	heroX = 0.2,
	badge = Vector2.new(330, 84),
	news = Vector2.zero,
	heroCard = Vector2.zero,
	title = rect(0, 36, 520, 60),
	back = rect(40, 28, 190, 62),
	card = Vector2.new(230, 330),
	body = Vector2.new(980, 420),
	bodyTop = 150,
	cardTop = 110,
	cardGap = 292,
	rowShift = 0,
}

-- Phone: the logo on top and the five words as a row of three over a row of two, so the logo keeps half the
-- screen (a third row would fall off a Galaxy A06).
local COMPACT: Layout = {
	logo = rect(-60, 4, 330, 188), -- x is an offset from the middle: left of it, clear of the player badge
	buttons = {
		Play = rect(-204, 204, 190, 60),
		Deck = rect(0, 204, 190, 60),
		Skins = rect(204, 204, 190, 60),
		Settings = rect(-102, 276, 190, 60),
		Store = rect(102, 276, 190, 60),
	},
	hero = Vector2.zero,
	heroX = 0.18,
	badge = Vector2.new(310, 72),
	news = Vector2.zero,
	heroCard = Vector2.zero,
	title = rect(0, 16, 420, 50),
	back = rect(20, 16, 130, 60),
	card = Vector2.new(190, 262), -- three cards fit beside BACK on a 568 x 320 phone
	body = Vector2.new(720, 216),
	bodyTop = 72,
	cardTop = 78,
	cardGap = 196,
	rowShift = 75, -- half of BACK's right edge: the row centres in the space right of it
}

function MenuModel.layout(compact: boolean): Layout
	return if compact then COMPACT else WIDE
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
