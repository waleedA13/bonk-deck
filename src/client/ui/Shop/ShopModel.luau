--!strict
-- The shop page's items, what each item's button says, and where everything goes, in design px. Pure, so ShopPage only
-- draws what these return. Looks only, at fixed prices: nothing random, no cards and no packs for sale.
-- Spec: tests/unit/client/ui/Shop/ShopModel.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local MenuModel = require(script.Parent.Parent.MainMenu.MenuModel)

local ShopModel = {}

-- The one switch. On, SHOP takes the place of PACKS on the home screen and among the page icons, and the packs a player
-- earned wait in its MY PACKS box. Off, the menu is what it was and shows no shop.
ShopModel.ON_HOME = false

-- Each item's Game Pass id, by item id. An item with none here shows SOON.
ShopModel.PASSES = {} :: { [string]: number }

export type Item = {
	id: string, -- also its picture's name (ShopArt) and what the server knows it by
	name: string, -- until Roblox sends the pass's own
	line: string, -- what it does
	color: string, -- a UiStyle.Menu.Paint name
}

ShopModel.ITEMS = table.freeze({
	table.freeze({ id = "PopQuiz", name = "POP QUIZ", line = "Popcorn burst on KO!", color = "Pink" }),
	table.freeze({ id = "BigCheese", name = "BIG CHEESE", line = "Crown when you win", color = "Blue" }),
	table.freeze({ id = "Toasted", name = "TOASTED", line = "Your face in toast", color = "Teal" }),
}) :: { Item }

export type Product = { name: string, price: number? } -- no price: the pass is not for sale

-- What is known about an item. `owned` and `worn` are the server's word; nil means it hasn't said yet.
export type Facts = {
	passId: number?,
	product: Product?,
	owned: boolean?,
	worn: boolean?,
	failed: boolean?, -- Roblox couldn't say the price, or open its window
	asking: boolean?, -- Roblox's own purchase window is up
	cancelled: boolean?, -- it closed without a purchase, a moment ago
	bought: boolean?, -- it closed with one; the server hasn't said so yet
}

export type State = "Soon" | "Loading" | "Buy" | "Bought" | "Cancelled" | "Failed" | "Equip" | "Equipped"

-- BUY needs both Roblox's price and the server's "not owned": nobody pays for what they have, or for something the
-- server can't hand out.
function ShopModel.state(facts: Facts): State
	if facts.owned then
		return if facts.worn then "Equipped" else "Equip"
	elseif facts.bought then
		return "Bought"
	elseif not facts.passId then
		return "Soon"
	elseif facts.asking then
		return "Loading"
	elseif facts.failed then
		return "Failed"
	elseif facts.cancelled then
		return "Cancelled"
	elseif not facts.product or facts.owned == nil then
		return "Loading"
	end
	return if facts.product.price then "Buy" else "Soon"
end

type Rect = MenuModel.Rect

export type Locker = {
	box: Rect, -- on the page; everything else is in the locker
	rim: number,
	art: Rect,
	name: Rect,
	line: Rect?, -- nil where there is no room for it
	buy: Rect,
	vents: Rect?,
}

export type Layout = {
	lockers: { Locker }, -- as ITEMS: the first is the big one
	packs: { box: Rect, icon: Rect, title: Rect, line: Rect, open: Rect, wide: Rect }, -- `wide`: OPEN with no pack beside it
	cook: number, -- how far the cook stands right of the page's middle, so he shows over MY PACKS
}

local function rect(x: number, y: number, w: number, h: number): Rect
	return { position = Vector2.new(x, y), size = Vector2.new(w, h) }
end

-- The picked drawing's columns: the big locker, the two small ones, MY PACKS, and the gaps between them.
local BIG, SMALL, PACKS, GAP = 212, 249, 188, 17
local WIDTH = BIG + SMALL + PACKS + 2 * GAP
local MAX_WIDTH = 1360 -- the menu stops growing on a big monitor, so the row stops too
local TALLEST = 1 / 1.9 -- of the row's width, or an iPad's lockers are mostly empty
local TOUCH = UiStyle.MinTouch / 0.75 + 1 -- 0.75: HudModel.scale's least
local WORD = UiStyle.MinText / 0.75 + 1
local BUTTON = 90 -- as tall as a button gets on a big screen

-- `menu` is the menu's own layout: its margins, and the page icons this stays under.
function ShopModel.layout(page: Vector2, menu: MenuModel.Layout): Layout
	local top, margin = menu.tabsY + menu.tab + menu.cardGap, menu.back.position.X
	local width = math.min(page.X - 2 * margin, MAX_WIDTH)
	local room = page.Y - top - menu.cardFoot
	local height = math.min(room, width * TALLEST)
	local k = width / WIDTH
	local x, y = (page.X - width) / 2, top + (room - height) / 2
	local rim = math.clamp(height * 0.035, 9, 18)
	local pad = rim * 0.5

	local w = BIG * k
	local buyH = math.clamp(height * 0.17, TOUCH, BUTTON)
	local buyY = height - rim - pad - buyH
	local lineH = math.max(WORD, height * 0.075)
	local nameH = math.max(WORD * 1.5, height * 0.14)
	local lineY = buyY - pad - lineH
	local nameY = lineY - nameH
	local rise = menu.cardGap * 0.8 -- the popcorn bursts out of the locker's top
	local big: Locker = {
		box = rect(x, y, w, height),
		rim = rim,
		art = rect(w * 0.02, -rise, w * 0.96, nameY + rise + nameH * 0.15),
		name = rect(w * 0.07, nameY, w * 0.86, nameH),
		line = rect(w * 0.07, lineY, w * 0.86, lineH),
		buy = rect(w * 0.095, buyY, w * 0.81, buyH),
		vents = nil,
	}

	local between = math.clamp(height * 0.045, 11, 26)
	local smallX, smallW, smallH = x + (BIG + GAP) * k, SMALL * k, (height - between) / 2
	local function small(i: number): Locker
		local buy = math.clamp(smallH * 0.35, TOUCH, BUTTON)
		local at = smallH - rim - pad - buy
		local free = at - rim -- over the button
		local line = math.max(WORD, smallH * 0.13)
		local name = math.max(WORD, smallH * 0.2)
		local hasLine = free >= name + line
		if not hasLine then
			line, name = 0, math.min(free, WORD * 1.5)
		end
		local vents = free - name - line
		local wordsX, wordsW = smallW * 0.42, smallW * 0.58 - rim - pad
		return {
			box = rect(smallX, y + (i - 1) * (smallH + between), smallW, smallH),
			rim = rim,
			art = rect(-smallW * 0.03, smallH * 0.04, smallW * 0.43, smallH * 0.9),
			name = rect(wordsX, at - line - name, wordsW, name),
			line = if hasLine then rect(wordsX, at - line, wordsW, line) else nil,
			buy = rect(wordsX, at, wordsW, buy),
			vents = if vents >= 24
				then rect(wordsX + wordsW * 0.6, rim + (vents - 16) / 2, wordsW * 0.4 - pad, 16)
				else nil,
		}
	end

	local packsX, packsW = smallX + (SMALL + GAP) * k, PACKS * k
	local open = math.max(TOUCH, packsW * 0.22)
	local title, earned = math.max(WORD * 1.3, packsW * 0.115), math.max(WORD, packsW * 0.09)
	local packsH = open + title + earned + 3 * pad + 6
	local wordsX = packsW * 0.33
	local openY = packsH - pad * 2 - open
	return {
		lockers = { big, small(1), small(2) },
		packs = {
			box = rect(packsX, y + height - packsH, packsW, packsH),
			icon = rect(packsW * 0.02, packsH * 0.08, packsW * 0.29, packsH * 0.84),
			title = rect(wordsX, pad, packsW - wordsX - pad, title),
			line = rect(wordsX, pad + title, packsW - wordsX - pad, earned),
			open = rect(wordsX, openY, packsW - wordsX - pad * 2, open),
			wide = rect(pad * 2, openY, packsW - pad * 4, open),
		},
		cook = packsX + packsW / 2 - page.X / 2,
	}
end

return ShopModel
