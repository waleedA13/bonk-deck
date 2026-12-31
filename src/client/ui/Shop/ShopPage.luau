--!strict
-- The shop page, "School Lockers": the first item in a big locker, two in small ones. It draws what ShopController
-- tells it and decides nothing. Sizes: ShopModel.layout.
-- Only a locker's button asks for a purchase; a tap on the locker just makes its picture jump.
-- No label here is ever hidden, only emptied: the menu hides and shows words while a page pops in.
-- Spec: tests/unit/client/ui/Shop/ShopController.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local MenuIcons = require(script.Parent.Parent.MainMenu.MenuIcons)
local MenuModel = require(script.Parent.Parent.MainMenu.MenuModel)
local MenuMotion = require(script.Parent.Parent.MainMenu.MenuMotion)
local MenuPages = require(script.Parent.Parent.MainMenu.MenuPages)
local UiKit = require(script.Parent.Parent.UiKit)
local ShopArt = require(script.Parent.ShopArt)
local ShopModel = require(script.Parent.ShopModel)

local ShopPage = {}

local Colors, Paint = UiStyle.Colors, UiStyle.Menu.Paint
local ROBUX = utf8.char(0xE002)
local EM = 0.66 -- how wide a capital of the font is, as a share of its size

type Slab = { holder: Frame, button: TextButton }

export type Locker = {
	holder: Frame,
	inner: Frame,
	hinges: { Frame },
	vents: Frame,
	art: Frame,
	picture: ImageLabel,
	name: TextLabel,
	line: TextLabel,
	buy: Slab,
	word: TextLabel,
	price: TextLabel,
	divider: Frame,
	tick: ImageLabel,
	state: ShopModel.State,
}

export type Page = {
	lockers: { [string]: Locker },
	pops: { UIScale }, -- what the menu pops in as the page opens, in order
	loop: Tween?,
	at: ShopModel.Layout?,
	scale: number,
}

-- What a button says in each state; no paint: flat and grey, as nothing happens when it is pressed.
local LOOK: { [ShopModel.State]: { word: string, paint: UiStyle.Paint? } } = {
	Soon = { word = "SOON" },
	Loading = { word = "LOADING" },
	Buy = { word = "BUY", paint = Paint.White },
	Bought = { word = "UNLOCKING" },
	Cancelled = { word = "CANCELLED", paint = Paint.White },
	Failed = { word = "TRY AGAIN", paint = Paint.White },
	Equip = { word = "EQUIP", paint = Paint.Green },
	Equipped = { word = "EQUIPPED", paint = Paint.Yellow },
}
local GREY: UiStyle.Paint = { face = Colors.Disabled, lip = Colors.Ink }

local function box(name: string, parent: Instance, color: Color3?): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundTransparency = if color then 0 else 1
	frame.BackgroundColor3 = color or Colors.Text
	frame.BorderSizePixel = 0
	frame.Active = false
	frame.Parent = parent
	return frame
end

-- Ink words on a pale face need no ink stroke: it fills the gaps in the letters.
local function inkWord(label: TextLabel)
	label.TextColor3 = Colors.Ink
	local line = label:FindFirstChildOfClass("UIStroke")
	if line then
		line:Destroy()
	end
end

local function dress(button: TextButton, paint: UiStyle.Paint?, pressable: boolean)
	UiKit.paint(button, paint or GREY);
	(button:FindFirstChild("Slab") :: UIGradient).Enabled = paint ~= nil
	button.Interactable = pressable
end

local function newLocker(
	parts: MenuPages.Parts,
	body: Instance,
	item: ShopModel.Item,
	big: boolean,
	onPress: (id: string) -> ()
): (Locker, UIScale, UIScale)
	local paint = Paint[item.color]
	local holder = box(item.id, body)
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	local pop = Instance.new("UIScale")
	pop.Name = "Pop"
	pop.Parent = holder
	local radius = UDim.new(0, 16)
	local shadow = box("Shadow", holder, Colors.Ink)
	shadow.Position = UDim2.fromOffset(5, 7)
	shadow.Size = UDim2.fromScale(1, 1)
	parts.corner(shadow, radius)
	local door = Instance.new("TextButton")
	door.Name = "Door"
	door.Text = ""
	door.AutoButtonColor = false
	door.Selectable = false -- it does nothing a gamepad would come for
	door.BackgroundColor3 = paint.face
	door.Size = UDim2.fromScale(1, 1)
	parts.corner(door, radius)
	parts.inkStroke(door, UiStyle.Outline.CardFrame)
	door.Parent = holder
	local inner = box("Inner", holder, paint.lip)
	parts.corner(inner, UDim.new(0, 10))
	parts.inkStroke(inner, UiStyle.Outline.Ui)
	local vents = box("Vents", holder)
	for i = 1, 2 do
		local slot = box("Slot", vents, Colors.Ink)
		slot.Position = UDim2.fromScale(0, (i - 1) * 0.7)
		slot.Size = UDim2.fromScale(1, 0.3)
		parts.corner(slot, UDim.new(0.5, 0))
	end
	local hinges = {}
	for i = 1, 2 do
		local hinge = box("Hinge", holder, paint.face)
		hinge.AnchorPoint = Vector2.new(0.5, 0.5)
		hinge.Position = UDim2.fromScale(0, if i == 1 then 0.2 else 0.8)
		parts.corner(hinge, UDim.new(0, 5))
		parts.inkStroke(hinge, UiStyle.Outline.Ui)
		hinges[i] = hinge
	end

	local art = box("Art", holder)
	art.AnchorPoint = Vector2.new(0.5, 0.5)
	art.Rotation = if big then 0 else -4
	local burst = Instance.new("ImageLabel")
	burst.Name = "Burst"
	burst.BackgroundTransparency = 1
	burst.Image = ShopArt.BURST
	burst.ImageColor3 = if big then Colors.Action else paint.face
	burst.ScaleType = Enum.ScaleType.Fit
	burst.AnchorPoint = Vector2.new(0.5, 0.5)
	burst.Position = UDim2.fromScale(0.5, 0.5)
	burst.Size = UDim2.fromScale(1.06, 1.06)
	burst.Active = false
	burst.Parent = art
	local picture = ShopArt.add(art, item.id)
	parts.bind(door, art) -- hover and press move the picture, not the locker

	local name = UiKit.label("Name", holder, 100)
	name.Text = item.name
	local line = UiKit.label("Line", holder, 100)
	line.Text = item.line
	local buy: Slab = parts.slab("Buy", holder, "", "Secondary", function()
		onPress(item.id)
	end, 1.05)
	local word = UiKit.label("Word", buy.button, 100)
	local price = UiKit.label("Price", buy.button, 100)
	inkWord(word)
	inkWord(price)
	price.Position, price.Size = UDim2.fromScale(0.52, 0), UDim2.fromScale(0.45, 1)
	price.Text = ""
	local divider = box("Divider", buy.button, Colors.Ink)
	divider.AnchorPoint = Vector2.new(0.5, 0.5)
	divider.Position = UDim2.fromScale(0.48, 0.5)
	divider.Size = UDim2.new(0, 3, 0.7, 0)
	local tick = MenuIcons.add(buy.button, "Picked")
	tick.AnchorPoint = Vector2.new(0.5, 0.5)
	tick.Position = UDim2.fromScale(0.13, 0.5)
	tick.Size = UDim2.fromScale(0.95, 0.95)
	return {
		holder = holder,
		inner = inner,
		hinges = hinges,
		vents = vents,
		art = art,
		picture = picture,
		name = name,
		line = line,
		buy = buy,
		word = word,
		price = price,
		divider = divider,
		tick = tick,
		state = "Loading" :: ShopModel.State,
	},
		pop,
		art:FindFirstChild("Pop") :: UIScale
end

function ShopPage.new(body: Frame, parts: MenuPages.Parts, onPress: (id: string) -> ()): Page
	local lockers, pops = {}, {}
	local bigArt: UIScale
	for i, item in ShopModel.ITEMS do
		local locker, pop, artPop = newLocker(parts, body, item, i == 1, onPress)
		lockers[item.id] = locker
		pops[i] = pop
		if i == 1 then
			bigArt = artPop
		end
	end

	table.insert(pops, bigArt) -- the popcorn lands last
	local page: Page = { lockers = lockers, pops = pops, loop = nil, at = nil, scale = 1 }
	return page
end

local function put(object: GuiObject, at: MenuModel.Rect)
	object.Size = UDim2.fromOffset(at.size.X, at.size.Y)
	local spot = at.position + at.size * object.AnchorPoint
	object.Position = UDim2.fromOffset(spot.X, spot.Y)
end

-- As big as the word fits on one line of `width` design px: a scaled label breaks its line before it shrinks.
local function fitWord(page: Page, label: TextLabel, width: number)
	local limit = label:FindFirstChildOfClass("UITextSizeConstraint") :: UITextSizeConstraint
	local letters = math.max(utf8.len(label.Text) or 1, 1)
	limit.MaxTextSize = math.max(UiStyle.MinText, width * page.scale / (EM * letters))
end

local function fitLocker(page: Page, locker: Locker, at: ShopModel.Locker)
	fitWord(page, locker.name, at.name.size.X)
	fitWord(page, locker.line, at.name.size.X * 1.25) -- small letters are narrower
	fitWord(page, locker.price, at.buy.size.X * locker.price.Size.X.Scale)
	fitWord(page, locker.word, at.buy.size.X * locker.word.Size.X.Scale)
end

-- `scale` is the menu's UIScale: a text limit counts real px.
function ShopPage.fit(page: Page, design: Vector2, menu: MenuModel.Layout, scale: number)
	local at = ShopModel.layout(design, menu)
	page.at, page.scale = at, scale
	for i, item in ShopModel.ITEMS do
		local locker, spots = page.lockers[item.id], at.lockers[i]
		put(locker.holder, spots.box)
		locker.inner.Position = UDim2.fromOffset(spots.rim, spots.rim)
		locker.inner.Size = UDim2.new(1, -2 * spots.rim, 1, -2 * spots.rim)
		for _, hinge in locker.hinges do
			hinge.Size = UDim2.fromOffset(spots.rim, spots.rim * 2.4)
		end
		put(locker.art, spots.art)
		put(locker.name, spots.name)
		put(locker.buy.holder, spots.buy)
		locker.vents.Visible = spots.vents ~= nil
		if spots.vents then
			put(locker.vents, spots.vents)
		end
		local line = spots.line
		if line then
			put(locker.line, line)
		else
			locker.line.Size = UDim2.new() -- no room on the shortest phone
		end
		locker.line.TextTransparency = if line then 0 else 1
		(locker.line:FindFirstChildOfClass("UIStroke") :: UIStroke).Enabled = line ~= nil
		fitLocker(page, locker, spots)
	end
end

function ShopPage.setItem(page: Page, id: string, state: ShopModel.State, product: ShopModel.Product?)
	local locker, look = page.lockers[id], LOOK[state]
	locker.state = state
	if product then
		locker.name.Text = string.upper(product.name)
	end
	local priced = state == "Buy"
	locker.price.Text = if priced and product then `{ROBUX}{product.price}` else ""
	locker.divider.Visible = priced
	locker.tick.Visible = state == "Equipped"
	locker.word.Text = look.word
	locker.word.TextColor3 = if look.paint then Colors.Ink else Colors.DisabledText
	local left = if state == "Equipped" then 0.25 else 0.04
	locker.word.Position = UDim2.fromScale(left, 0)
	locker.word.Size = UDim2.fromScale(if priced then 0.4 else 0.96 - left, 1)
	-- A button that waits stays one a gamepad can rest on; its press does nothing (ShopController).
	dress(locker.buy.button, look.paint, state ~= "Soon")
	local at = page.at
	if at then
		for i, item in ShopModel.ITEMS do
			if item.id == id then
				fitLocker(page, locker, at.lockers[i])
			end
		end
	end
end

-- The popcorn breathes while the page shows.
function ShopPage.idle(page: Page, on: boolean)
	if on and not page.loop and not MenuMotion.reduced then
		local picture = page.lockers[ShopModel.ITEMS[1].id].picture
		page.loop = MenuMotion.loop(picture, 1.4, 0, {
			Position = UDim2.new(0.5, 0, 0.5, -3),
			Size = UDim2.fromScale(1.03, 1.03),
		})
	elseif not on and page.loop then
		page.loop:Cancel()
		page.loop = nil
	end
end

-- Where a gamepad starts: the first button that does something; nil leaves it on BACK.
function ShopPage.firstButton(page: Page): GuiObject?
	for _, item in ShopModel.ITEMS do
		local locker = page.lockers[item.id]
		if LOOK[locker.state].paint then
			return locker.buy.button
		end
	end
	return nil
end

return ShopPage
