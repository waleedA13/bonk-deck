--!strict
-- The shop page's items, what each item's button says, and where everything goes, in design px. Pure, so ShopPage only
-- draws what these return. Looks only, at fixed prices: nothing random, no cards and no packs for sale.
-- Spec: tests/unit/client/ui/Shop/ShopModel.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local MenuModel = require(script.Parent.Parent.MainMenu.MenuModel)

local ShopModel = {}

-- The one switch. On, SHOP has a tray on the home screen and a page icon, beside PACKS. Off, the menu shows no shop.
ShopModel.ON_HOME = true

-- SOON, whatever Roblox says: what these do isn't in the game yet, and nobody pays for nothing. The change that brings
-- an item's effect takes its line out.
ShopModel.WAITS = table.freeze({
	PopQuiz = true,
}) :: { [string]: boolean }

export type Item = {
	id: Types.ShopItemId, -- as in the shared list (Shop.ShopItems); also its picture's name (ShopArt)
	name: string, -- until Roblox sends the pass's own
	kind: string, -- what kind of thing it is, on its locker's tag; never "card": those are not for sale
	short: string, -- the same where a phone has no room
	line: string, -- what it does, in two rows on the board
	long: string, -- and who sees it and when, in three, on a bigger one
}

ShopModel.ITEMS = table.freeze({
	table.freeze({
		id = "PopQuiz",
		name = "POP QUIZ",
		kind = "KNOCKOUT ANIMATION",
		short = "KO ANIMATION",
		line = "Knockouts pop\ninto popcorn",
		long = "Anyone you knock out\npops into popcorn.\nEveryone else sees it!",
	}),
	table.freeze({
		id = "BigCheese",
		name = "BIG CHEESE",
		kind = "WINNER CROWN",
		short = "WIN CROWN",
		line = "A cheese crown\nwhen you win",
		long = "Wear this cheese crown\nwhen you win a match.\nEveryone sees it!",
	}),
	table.freeze({
		id = "Toasted",
		name = "TOASTED",
		kind = "KNOCKOUT SCREEN",
		short = "KO SCREEN",
		line = "Toast on their\nknockout screen",
		long = "Whoever you knock out\nsees their own face\npop out of a toaster!",
	}),
}) :: { Item }

-- On the board while Roblox never tells the server of a purchase: the server asks again when they join.
ShopModel.LATE = "Yours after you\njoin again"

export type Product = { name: string, price: number? } -- no price: the pass is not for sale

-- What is known about an item. `owned` and `worn` are the server's word; nil means it hasn't said yet.
export type Facts = {
	passId: number?, -- none: not for sale yet
	product: Product?,
	owned: Types.ShopOwnership?,
	worn: boolean?,
	failed: boolean?, -- Roblox couldn't say the price, or open its window
	asking: number?, -- when Roblox's own purchase window was asked for (os.clock), until it closes
	cancelled: boolean?, -- it closed without a purchase, a moment ago
	bought: boolean?, -- it closed with one; the server hasn't said so yet
	checked: boolean?, -- and it is asking Roblox, or has asked
}

export type State = "Soon" | "Loading" | "Buy" | "Bought" | "Late" | "Cancelled" | "Failed" | "Equip" | "Equipped"

-- BUY needs both Roblox's price and the server's "not owned": nobody pays for what they have, or for something the
-- server can't hand out.
function ShopModel.state(facts: Facts): State
	if facts.owned == "Owned" then
		return if facts.worn then "Equipped" else "Equip"
	elseif facts.bought then
		return if facts.checked and facts.owned == "NotOwned" then "Late" else "Bought"
	elseif not facts.passId then
		return "Soon"
	elseif facts.asking then
		return "Loading"
	elseif facts.failed then
		return "Failed"
	elseif facts.cancelled then
		return "Cancelled"
	elseif not facts.product or facts.owned ~= "NotOwned" then
		return "Loading"
	end
	return if facts.product.price then "Buy" else "Soon"
end

type Rect = MenuModel.Rect

export type Spot = {
	view: Rect, -- the locker: a tap on it picks its item
	tag: Rect, -- on the locker's foot, over the name: what kind of thing it is
	kind: string, -- what the tag says here
	name: Rect,
	buy: Rect,
}

export type Layout = {
	unit: number, -- design px a scene unit
	origin: Vector2, -- where the scene's (0, 0) lies on the page
	top: number, -- how high the room is free, in scene units: the page icons hang above
	items: { Spot }, -- as ITEMS
	word: number, -- text size of the tags
	title: Rect, -- on the board: the picked item's name, and what it does
	line: Rect,
}

-- The room in scene units, x right and z up from the counter's foot: the numbers its Blender scene was built with.
local LEFT, RIGHT, TOP = -10.2, 10.77, 8 -- what must stay on the page: the panel, the board, the lockers' tops
local LOCKERS = { -- as ITEMS: left edge, width, height
	{ -5, 5.05, 4.5 },
	{ -9.2, 4.2, 4.1 },
	{ 0.05, 4.1, 4.1 },
}
local FOOT = 3.3 -- z the lockers stand at
local PLATES = { -2.5, -7.35, 2.35 } -- the middle of each item's place on the panel
local PLATE_HALF, PLATE_TOP, PLATE_FOOT = 2.2, 3, 0.43
local BOARD = { left = 5.74, right = 10.6, top = 2.05, foot = 0.25 } -- inside its gold frame
local SIDE = 8 -- design px kept free left and right
local TABS_GAP = 8 -- under the page icons, whose picked one is a little bigger
local TOUCH = UiStyle.MinTouch / 0.75 + 1 -- 0.75: HudModel.scale's least
local WORD = UiStyle.MinText / 0.75
local TAG = { letter = 0.55, pad = 0.6, tall = 1.25 } -- shares of its text size: a letter, its sides, its height
local TAG_GAP, TAG_LIFT = 10, 4 -- design px to the next tag and to the name, for its outline and shadow

local function rect(x: number, y: number, w: number, h: number): Rect
	return { position = Vector2.new(x, y), size = Vector2.new(w, h) }
end

-- Item `i`'s locker in the scene: its left edge, its top, its width and height.
function ShopModel.locker(i: number): (number, number, number, number)
	local at = LOCKERS[i]
	return at[1], FOOT + at[3], at[2], at[3]
end

-- `page` is the safe area in design px, `menu` the menu's own layout: its page icons, which this stays under.
function ShopModel.layout(page: Vector2, menu: MenuModel.Layout): Layout
	local top = menu.tabsY + menu.tab + TABS_GAP
	local unit = math.min((page.X - 2 * SIDE) / (RIGHT - LEFT), (page.Y - top) / TOP)
	local spare = page.Y - top - TOP * unit -- a tall screen: more wall over the lockers, more counter under them
	local origin = Vector2.new(page.X / 2 - (LEFT + RIGHT) / 2 * unit, page.Y - math.min(spare * 0.35, 3 * unit))
	local function at(left: number, right: number, high: number, low: number): Rect
		return rect(origin.X + left * unit, origin.Y - high * unit, (right - left) * unit, (high - low) * unit)
	end
	local word = math.max(WORD, unit * 0.33)
	local function wide(kind: string): number
		return (TAG.letter * #kind + TAG.pad) * word
	end
	local full = true -- room for the whole words, beside each other
	for i = 2, #PLATES do
		local both = (wide(ShopModel.ITEMS[1].kind) + wide(ShopModel.ITEMS[i].kind)) / 2
		full = full and both + TAG_GAP <= math.abs(PLATES[i] - PLATES[1]) * unit
	end
	local items = {}
	for i, locker in LOCKERS do
		local item = ShopModel.ITEMS[i]
		local kind = if full then item.kind else item.short
		local across, tall = wide(kind), TAG.tall * word
		local plate = at(PLATES[i] - PLATE_HALF, PLATES[i] + PLATE_HALF, PLATE_TOP, PLATE_FOOT)
		local x, y, w, h = plate.position.X, plate.position.Y, plate.size.X, plate.size.Y
		local buy = math.max(TOUCH, h * 0.53)
		items[i] = {
			view = at(locker[1], locker[1] + locker[2], FOOT + locker[3], PLATE_TOP), -- with its tag
			tag = rect(x + (w - across) / 2, y - TAG_LIFT - tall, across, tall),
			kind = kind,
			name = rect(x, y, w, h - buy),
			buy = rect(x, y + h - buy, w, buy),
		}
	end
	local board = at(BOARD.left, BOARD.right, BOARD.top, BOARD.foot)
	local row = board.size.Y / 3
	return {
		unit = unit,
		origin = origin,
		top = (origin.Y - top) / unit,
		items = items,
		word = word,
		title = rect(board.position.X, board.position.Y, board.size.X, row),
		line = rect(board.position.X, board.position.Y + row, board.size.X, row * 2),
	}
end

return ShopModel
