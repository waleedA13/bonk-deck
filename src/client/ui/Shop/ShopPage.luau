--!strict
-- The shop page: the room of lockers (ShopScene), and on it each item's tag, name and button and the board that says what
-- the picked one does. It draws what ShopController tells it and decides nothing. Sizes: ShopModel.layout.
-- Only a button asks for a purchase; a tap on a locker, or a pointer or gamepad coming to it, just picks its item.
-- Its buttons are there from the first frame: buying never waits for the opening.
-- Spec: tests/unit/client/ui/Shop/ShopController.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local MenuIcons = require(script.Parent.Parent.MainMenu.MenuIcons)
local MenuModel = require(script.Parent.Parent.MainMenu.MenuModel)
local MenuMotion = require(script.Parent.Parent.MainMenu.MenuMotion)
local MenuPages = require(script.Parent.Parent.MainMenu.MenuPages)
local UiKit = require(script.Parent.Parent.UiKit)
local ShopModel = require(script.Parent.ShopModel)
local ShopScene = require(script.Parent.ShopScene)

local ShopPage = {}

local Colors, Paint = UiStyle.Colors, UiStyle.Menu.Paint
local ROBUX = utf8.char(0xE002)
local EM = 0.66 -- how wide a capital of the font is, as a share of its size
local ROW = 1.2 -- how high a row of it is
local LONG = 15 -- px, the smallest text the board's long words get; below it stands the short line

type Slab = { holder: Frame, button: TextButton }

export type Locker = {
	holder: Frame, -- the name and the button
	view: TextButton, -- over the locker in the picture
	tag: Frame, -- on the locker's foot, in the room: the show flies over it
	kind: TextLabel,
	name: TextLabel,
	buy: Slab,
	word: TextLabel,
	price: TextLabel,
	divider: Frame,
	tick: ImageLabel,
	state: ShopModel.State,
}

export type Page = {
	scene: ShopScene.Scene,
	lockers: { [string]: Locker },
	title: TextLabel, -- on the board
	line: TextLabel,
	picked: string,
	two: number, -- px, how big the board's line is in two rows, and in three
	three: number,
	at: ShopModel.Layout?,
	scale: number,
	shown: boolean,
}

-- What a button says in each state; no paint: flat and grey, as nothing happens when it is pressed.
local LOOK: { [ShopModel.State]: { word: string, paint: UiStyle.Paint? } } = {
	Soon = { word = "SOON" },
	Loading = { word = "LOADING" },
	Buy = { word = "BUY", paint = Paint.Green },
	Bought = { word = "UNLOCKING" },
	Late = { word = "PAID" }, -- the board says what to do
	Cancelled = { word = "CANCELLED", paint = Paint.White },
	Failed = { word = "TRY AGAIN", paint = Paint.White },
	Equip = { word = "EQUIP", paint = Paint.White },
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

local function dress(button: TextButton, paint: UiStyle.Paint?)
	UiKit.paint(button, paint or GREY);
	(button:FindFirstChild("Slab") :: UIGradient).Enabled = paint ~= nil
end

local function newLocker(
	parts: MenuPages.Parts,
	body: Instance,
	room: Frame,
	item: ShopModel.Item,
	onPick: () -> (),
	onPress: (id: string) -> ()
): Locker
	local view = Instance.new("TextButton")
	view.Name = `{item.id}Locker`
	view.Text = ""
	view.AutoButtonColor = false
	view.BackgroundTransparency = 1
	view.Selectable = false -- a gamepad picks an item by coming to its button
	view.Parent = body
	view.Activated:Connect(onPick)
	view.MouseEnter:Connect(onPick)

	local face, tag = UiKit.sticker(`{item.id}Kind`, room, Colors.Text)
	tag.AnchorPoint = Vector2.new(0.5, 0.5)
	parts.bind(view, tag) -- never the view: it shrank away from under a press near its foot
	local kind = UiKit.number("Kind", face, UiStyle.MinText) -- a fixed size, so the three are alike
	kind.Size = UDim2.fromScale(1, 1)
	inkWord(kind)

	local holder = box(item.id, body)
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	local name = UiKit.label("Name", holder, 100)
	name.Text = item.name
	local buy: Slab = parts.slab("Buy", holder, "", "Secondary", function()
		onPress(item.id)
	end, 1.05)
	buy.button.MouseEnter:Connect(onPick)
	buy.button.SelectionGained:Connect(onPick)
	local word = UiKit.label("Word", buy.button, 100)
	local price = UiKit.label("Price", buy.button, 100)
	inkWord(word)
	inkWord(price)
	price.Position, price.Size = UDim2.fromScale(0.505, 0), UDim2.fromScale(0.435, 1)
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
		view = view,
		tag = tag,
		kind = kind,
		name = name,
		buy = buy,
		word = word,
		price = price,
		divider = divider,
		tick = tick,
		state = "Loading" :: ShopModel.State,
	}
end

function ShopPage.new(body: Frame, parts: MenuPages.Parts, onPress: (id: string) -> ()): Page
	local scene = ShopScene.new(body)
	local page: Page
	local lockers = {}
	for _, item in ShopModel.ITEMS do
		lockers[item.id] = newLocker(parts, body, scene.stage, item, function()
			ShopPage.pick(page, item.id)
		end, onPress)
	end
	local title, line = UiKit.label("BoardTitle", body, 100), UiKit.label("BoardLine", body, 100)
	title.TextColor3 = Colors.Action
	page = {
		scene = scene,
		lockers = lockers,
		title = title,
		line = line,
		picked = "",
		two = UiStyle.MinText,
		three = 0,
		at = nil,
		scale = 1,
		shown = false,
	}
	ShopPage.pick(page, ShopModel.ITEMS[1].id)
	return page
end

local function put(object: GuiObject, at: MenuModel.Rect)
	object.Size = UDim2.fromOffset(at.size.X, at.size.Y)
	local spot = at.position + at.size * object.AnchorPoint
	object.Position = UDim2.fromOffset(spot.X, spot.Y)
end

-- As big as the word fits on one line of `width` design px: a scaled label breaks its line before it shrinks.
local function fitWord(page: Page, label: TextLabel, width: number, word: string?)
	local limit = label:FindFirstChildOfClass("UITextSizeConstraint") :: UITextSizeConstraint
	local letters = math.max(utf8.len(word or label.Text) or 1, 1)
	limit.MaxTextSize = math.max(UiStyle.MinText, width * page.scale / (EM * letters))
end

-- One size for the three names: what the longest can have.
local function fitNames(page: Page, at: ShopModel.Layout)
	local longest = ""
	for _, locker in page.lockers do
		longest = if #locker.name.Text > #longest then locker.name.Text else longest
	end
	for i, item in ShopModel.ITEMS do
		fitWord(page, page.lockers[item.id].name, at.items[i].name.size.X, longest)
	end
end

local function fitLocker(page: Page, locker: Locker, at: ShopModel.Spot)
	fitWord(page, locker.price, at.buy.size.X * locker.price.Size.X.Scale)
	fitWord(page, locker.word, at.buy.size.X * locker.word.Size.X.Scale)
end

-- The board: the picked item's name and what it does, or what to do about it.
local function tell(page: Page)
	for _, item in ShopModel.ITEMS do
		if item.id == page.picked then
			local locker = page.lockers[item.id]
			local late = locker.state == "Late"
			local long = not late and page.three >= LONG
			page.title.Text = locker.name.Text
			page.line.Text = if late then ShopModel.LATE elseif long then item.long else item.line;
			(page.line:FindFirstChildOfClass("UITextSizeConstraint") :: UITextSizeConstraint).MaxTextSize = if long
				then page.three
				else page.two
		end
	end
	if page.at then
		fitWord(page, page.title, page.at.title.size.X)
	end
end

-- Puts an item on the board, its locker marked, its name in the board's yellow.
function ShopPage.pick(page: Page, id: string)
	if page.picked == id then
		return
	end
	page.picked = id
	for _, item in ShopModel.ITEMS do
		local name = page.lockers[item.id].name
		name.TextColor3 = if item.id == id then Colors.Action else Colors.Text
	end
	tell(page)
	ShopScene.pick(page.scene, id)
end

-- `scale` is the menu's UIScale: a text limit counts real px. `edge`: design px from the safe area to the screen's side.
function ShopPage.fit(page: Page, design: Vector2, menu: MenuModel.Layout, scale: number, edge: number)
	local at = ShopModel.layout(design, menu)
	page.at, page.scale = at, scale
	ShopScene.fit(page.scene, at, menu.tabsY > 10, design, edge)
	local room = page.scene.stage.Position - UDim2.fromOffset(edge, design.Y) -- where its corner lies on the page
	for i, item in ShopModel.ITEMS do
		local locker, spot = page.lockers[item.id], at.items[i]
		put(locker.view, spot.view)
		put(locker.tag, spot.tag)
		locker.tag.Position -= room
		locker.kind.Text, locker.kind.TextSize = spot.kind, at.word
		put(locker.holder, { position = spot.name.position, size = spot.name.size + Vector2.new(0, spot.buy.size.Y) })
		put(locker.name, { position = Vector2.zero, size = spot.name.size })
		put(locker.buy.holder, { position = Vector2.new(0, spot.name.size.Y), size = spot.buy.size })
		fitLocker(page, locker, spot)
	end
	fitNames(page, at)
	-- The smallest phone has no height for three rows: what it does stays, its name is lit over its button anyway.
	local line = at.line
	page.title.Visible = line.size.Y * scale >= 2 * ROW * UiStyle.MinText
	if not page.title.Visible then
		line = { position = at.title.position, size = at.title.size + Vector2.new(0, line.size.Y) }
	end
	put(page.title, at.title)
	put(page.line, line)
	-- Each row is no longer than its box is wide: ShopModel's spec has the letters.
	page.two = math.max(UiStyle.MinText, math.min(line.size.Y / 2.15, line.size.X / 8) * scale)
	page.three = math.min(line.size.Y / 3.65, line.size.X / 12) * scale
	tell(page)
end

function ShopPage.setItem(page: Page, id: string, state: ShopModel.State, product: ShopModel.Product?)
	local locker, look = page.lockers[id], LOOK[state]
	locker.state = state
	if product then
		locker.name.Text = string.upper(product.name)
	end
	if page.picked == id then
		tell(page)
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
	-- A grey one stays a button: a gamepad rests on it to read the board, and its press asks for nothing (ShopController).
	dress(locker.buy.button, look.paint)
	local at = page.at
	if at then
		for i, item in ShopModel.ITEMS do
			if item.id == id then
				fitLocker(page, locker, at.items[i])
			end
		end
		fitNames(page, at)
	end
end

-- The room lives while the page shows; its opening plays the first time.
function ShopPage.idle(page: Page, on: boolean)
	page.shown = on
	ShopScene.run(page.scene, on)
end

-- The show for a purchase, if they are here to see it. Its button works from the start and nods twice as the item lands.
function ShopPage.cheer(page: Page, id: string)
	if not page.shown then
		return
	end
	ShopPage.pick(page, id)
	ShopScene.cheer(page.scene, id)
	for nod = 0, 1 do
		task.delay(ShopScene.LAND + 0.25 * nod, function()
			local pop = page.lockers[id].buy.holder:FindFirstChildOfClass("UIScale")
			if page.scene.bought == id and pop and not MenuMotion.reduced then
				pop.Scale = 1.1
				MenuMotion.to(pop, "Release", { Scale = 1 })
			end
		end)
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
