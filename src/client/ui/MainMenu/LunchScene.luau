--!strict
-- The main menu's home screen (#52): a cafeteria serving line. The set, Capy, the lunch trays and the hanging mode
-- boards are renders of one Blender scene, cut into layers here and moved in code. Everything is placed in stage
-- units: 16 x 9 round the middle of the hatch, so one stage size fits any screen (MenuModel.stage).
-- `step` puts every moving piece where it belongs at a time, so stopping it (Reduced Motion) leaves a still picture.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local PacksArt = require(script.Parent.Parent.Packs.PacksArt)
local ShopArt = require(script.Parent.Parent.Shop.ShopArt)
local UiKit = require(script.Parent.Parent.UiKit)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local MenuIcons = require(script.Parent.MenuIcons)
local MenuModel = require(script.Parent.MenuModel)

local LunchScene = {}

LunchScene.SHEETS = {
	Set1 = "rbxassetid://96915905804208",
	Set2 = "rbxassetid://97583821738556",
	Set3 = "rbxassetid://122829025760471",
	Set4 = "rbxassetid://73311603795891",
	Set5 = "rbxassetid://135881244418389",
	Set6 = "rbxassetid://135296524130891",
	Sunburst = "rbxassetid://81492679456127",
	Trays = "rbxassetid://92033908203766",
	Glow = "rbxassetid://97123544933272",
	Food = "rbxassetid://99432796016348",
	Capy1 = "rbxassetid://115995966141110",
	Capy2 = "rbxassetid://122734833509806",
	Emblems = PacksArt.Emblems, -- the pack screen's own: its last picture is the foil pack
	Shop = ShopArt.SHEETS[ShopArt.TRAY.sheet],
} :: { [string]: string }

-- Each sprite: sheet, then x, y, width and height in the sheet's px, then its drawn width and height in stage units.
local SPRITES: { [string]: { any } } = {
	board = { "Trays", 2, 2, 288, 439, 2.59, 3.952 },
	bulbs1 = { "Trays", 732, 445, 282, 136, 2.539, 1.227 },
	bulbs2 = { "Trays", 349, 707, 282, 136, 2.539, 1.227 },
	trayPlay = { "Trays", 294, 2, 584, 320, 5.256, 2.878 },
	trayDeck = { "Trays", 2, 445, 372, 258, 3.352, 2.319 },
	traySkins = { "Trays", 378, 445, 350, 258, 3.148, 2.319 },
	trayPacks = { "Trays", 2, 707, 343, 258, 3.089, 2.319 },
	trayShop = {
		"Shop",
		ShopArt.TRAY.px.X,
		ShopArt.TRAY.px.Y,
		ShopArt.TRAY.size.X,
		ShopArt.TRAY.size.Y,
		3.089,
		2.319,
	},
	haloPlay = { "Glow", 2, 383, 514, 279, 5.434, 2.954 },
	haloDeck = { "Glow", 599, 2, 334, 226, 3.538, 2.395 },
	haloSkins = { "Glow", 520, 383, 318, 226, 3.36, 2.395 },
	haloPacks = { "Glow", 2, 666, 313, 226, 3.309, 2.395 },
	haloShop = { "Glow", 2, 666, 313, 226, 3.309, 2.395 }, -- PACKS' again
	starburst = { "Glow", 2, 2, 593, 377, 6.271, 3.986 },
	yapsalot = { "Food", 2, 2, 287, 363, 2.429, 3.072 },
	rizzler = { "Food", 293, 2, 286, 352, 2.421, 2.979 },
	target = { "Food", 583, 2, 190, 299, 1.608, 2.531 },
	milk = { "Food", 777, 2, 117, 194, 0.99, 1.642 },
	burger = { "Food", 2, 369, 196, 173, 1.659, 1.464 },
	jelly = { "Food", 202, 369, 188, 151, 1.591, 1.278 },
	steam = { "Food", 898, 2, 54, 135, 0.457, 1.143 },
	card = { "Food", 394, 369, 98, 133, 0.829, 1.126 },
	sandwich = { "Food", 616, 369, 173, 96, 1.464, 0.812 },
	pack = { "Emblems", 680, 340, 340, 340, 1.75, 1.75 },
	flame = { "Food", 956, 2, 56, 88, 0.474, 0.745 },
	pea = { "Food", 2, 546, 44, 46, 0.372, 0.389 },
}

local WALL = Color3.fromRGB(117, 215, 213) -- the set's own tile and counter colours, behind it while it loads
LunchScene.WALL = WALL
local COUNTER = Color3.fromRGB(66, 163, 253)
local STAGE = Vector2.new(16, 9)
local COUNTER_BACK = 0.714 -- y of the counter's far edge: Capy and friends stand behind it

-- Capy's poses: nine per sheet, three a row. The first nine are the throw, the rest a look at each button.
local CAPY = { x = -1.862, y = -2.795, size = 3.504, cell = 341, pad = 1, art = 339 }
local THROW_AT = { 0, 0.85, 1.1, 1.35, 1.47, 1.58, 1.75, 2.05, 2.35 } -- s each throw pose starts
local THROW_END, THROW_EVERY, RELEASE, HOLD_FROM, FLIGHT = 2.6, 4, 1.47, 0.6, 1.15
local HANDS = { -- his right hand in the poses before the release
	Vector2.new(-1.471, -1.72),
	Vector2.new(-1.321, -1.793),
	Vector2.new(-1.257, -1.736),
	Vector2.new(-1.28, -1.758),
	Vector2.new(-1.415, -1.583),
}
local LOOK = {
	Deck = 10,
	Skins = 11,
	Packs = 12,
	Shop = 12, -- it stands beside PACKS
	Play = 13,
}
local LOOK_UP = 15 -- at a sign over him; the pose before it looks up to our left, the one after to our right

-- Each tray's tilt in degrees, and its icon and word, in stage units from its middle: x, y, width, height. The icon
-- stands over the word on the small trays, where CHARACTERS already takes the whole width, and before it on PLAY.
local TRAY_FACE: { [string]: { tilt: number, icon: MenuIcons.Name, at: { number }, word: { number } } } = {
	Deck = { tilt = -3, icon = "Cards", at = { 0, -0.3, 1.3, 1.3 }, word = { 0, 0.53, 2.68, 0.55 } },
	Skins = { tilt = 1, icon = "Characters", at = { 0, -0.3, 1.3, 1.3 }, word = { 0, 0.53, 2.7, 0.55 } },
	Packs = { tilt = -2, icon = "Packs", at = { 0, -0.4, 1.7, 1.7 }, word = { 0, 0.53, 2.47, 0.55 } },
	Shop = { tilt = 2, icon = "Store", at = { 0, -0.36, 1.5, 1.5 }, word = { 0, 0.53, 2.47, 0.55 } },
	Play = { tilt = 2, icon = "Play", at = { -1.6, -0.05, 1.5, 1.5 }, word = { 0.75, -0.05, 2.65, 1.35 } },
}

local POTS =
	{ Vector2.new(-3.577, -0.38), Vector2.new(-2.229, -0.55), Vector2.new(2.333, -0.9), Vector2.new(3.68, -0.38) }
local RAIL_GAP = 3.93 -- between the milk and sandwiches riding the counter's rail; it moves two gaps, then repeats
local CARD_X = { -4.3, -3.2, 3.3, 4.3, -3.8, 3.8 } -- clear of the hatch's sides, which would cut a card
local TARGETS = { Vector2.new(-3.7, 0.05), Vector2.new(3.7, 0.05), Vector2.new(2.15, -0.75), Vector2.new(-2.15, -0.75) }

type Sprite = { image: ImageLabel, w: number, h: number, space: Vector2 }
-- When it last turned on or off, how far in it was at that moment, and when it last turned on.
type Hover = { on: boolean, at: number, from: number, since: number }

local NO_HOVER: Hover = { on = false, at = -1e3, from = 0, since = -1e3 }

export type Button = {
	holder: Frame,
	button: TextButton,
	body: Frame,
	halo: Sprite?,
	extras: { Sprite },
	label: TextLabel,
	look: number, -- Capy's pose while it is hovered
	icon: ImageLabel?, -- a tray's own picture
}

export type Scene = {
	gui: ScreenGui,
	wall: Frame,
	stage: Frame,
	counter: Frame,
	images: { ImageLabel }, -- in the order worth loading them
	sunburst: ImageLabel,
	capy: { ImageLabel },
	rail: Frame,
	held: { Sprite },
	flyers: { [string]: { Sprite } },
	buttons: { [string]: Button },
	hovers: { [string]: Hover },
	hovered: string?,
	throwing: boolean, -- a wind-up nobody interrupted: only then does the food fly
	started: number,
	runner: RBXScriptConnection?,
}

local function frame(name: string, parent: Instance): Frame
	local new = Instance.new("Frame")
	new.Name = name
	new.BackgroundTransparency = 1
	new.BorderSizePixel = 0
	new.AnchorPoint = Vector2.new(0.5, 0.5)
	new.Active = false
	new.Parent = parent
	return new
end

-- Puts `object` at (x, y) units from the middle of a parent that is `space` units big.
local function put(object: GuiObject, space: Vector2, x: number, y: number, w: number, h: number)
	object.Position = UDim2.fromScale(0.5 + x / space.X, 0.5 + y / space.Y)
	object.Size = UDim2.fromScale(w / space.X, h / space.Y)
end

local function sprite(name: string, parent: Instance, space: Vector2): Sprite
	local def = SPRITES[name]
	local image = Instance.new("ImageLabel")
	image.Name = name
	image.BackgroundTransparency = 1
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Image = LunchScene.SHEETS[def[1]]
	image.ImageRectOffset = Vector2.new(def[2], def[3])
	image.ImageRectSize = Vector2.new(def[4], def[5])
	image.Active = false
	image.Parent = parent
	return { image = image, w = def[6], h = def[7], space = space }
end

-- Draws a sprite at a scale; too small to see hides it.
local function draw(s: Sprite, x: number, y: number, scale: number, degrees: number?, tall: number?)
	s.image.Visible = scale > 0.02
	if s.image.Visible then
		put(s.image, s.space, x, y, s.w * scale, s.h * scale * (tall or 1))
		s.image.Rotation = degrees or 0
	end
end

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- How far a hover has sprung in (0 to about 1.2, settling at 1), and the seconds since it began. It always moves on
-- from where it was, so a quick brush never flashes and a fade keeps its effect running.
function LunchScene.spring(hover: Hover, now: number): (number, number)
	local t = now - hover.at
	if hover.on then
		return 1 - (1 - hover.from) * math.exp(-9 * t) * math.cos(15 * t), now - hover.since
	end
	return hover.from * math.clamp(1 - t / 0.22, 0, 1), now - hover.since
end

function LunchScene.new(gui: ScreenGui): Scene
	local wall = frame("Wall", gui)
	wall.BackgroundColor3 = WALL
	wall.BackgroundTransparency = 0
	wall.AnchorPoint = Vector2.zero
	wall.Size = UDim2.fromScale(1, 1)
	local counter = frame("Counter", gui)
	counter.BackgroundColor3 = COUNTER
	counter.BackgroundTransparency = 0
	counter.AnchorPoint = Vector2.zero
	counter.Size = UDim2.fromScale(1, 1)
	local stage = frame("Stage", gui)

	local images: { ImageLabel } = {}
	local function picture(name: string, sheet: string): ImageLabel
		local image = Instance.new("ImageLabel")
		image.Name = name
		image.BackgroundTransparency = 1
		image.AnchorPoint = Vector2.new(0.5, 0.5)
		image.Image = LunchScene.SHEETS[sheet]
		image.Active = false
		image.Parent = stage
		table.insert(images, image)
		return image
	end
	-- What shows only later: the trays and the capybara's second pose. A picture blinks in the first time it is drawn,
	-- so these are drawn from the start, small, behind the sunburst.
	for _, sheet in { "Trays", "Glow", "Capy2" } do
		put(picture(sheet, sheet), STAGE, 0, -1, 1, 1)
	end
	local sunburst = picture("Sunburst", "Sunburst")
	put(sunburst, STAGE, 0, -1.096, 12.002, 12.002)
	-- Its corners turn further than the wall's pictures reach: on a screen that shows more, these cover them.
	local function cover(name: string, color: Color3, y: number)
		local strip = frame(name, stage)
		strip.BackgroundColor3 = color
		strip.BackgroundTransparency = 0
		put(strip, STAGE, 0, y, 26, 3)
	end
	cover("WallTop", WALL, -8.35)
	cover("CounterEnd", COUNTER, 7.1)
	local tileW, tileH = 26 / 3, 745 / (3072 / 26)
	for i = 0, 5 do
		-- a hair bigger than its share, so no gap shows between two pictures
		local x, y = -13 + tileW * (i % 3 + 0.5), -6.9 + tileH * (i // 3 + 0.5)
		put(picture(`Set{i + 1}`, `Set{i + 1}`), STAGE, x, y, tileW + 0.02, tileH + 0.02)
	end

	-- What moves inside the hatch is cut off at its frame. `inside` keeps stage units.
	local hatch = frame("Hatch", stage)
	hatch.ClipsDescendants = true
	local hatchTop = -2.62
	local hatchSize = Vector2.new(10.2, COUNTER_BACK - hatchTop)
	local hatchY = (COUNTER_BACK + hatchTop) / 2
	put(hatch, STAGE, 0, hatchY, hatchSize.X, hatchSize.Y)
	local inside = frame("Inside", hatch)
	put(inside, hatchSize, 0, -hatchY, STAGE.X, STAGE.Y)

	local flyers: { [string]: { Sprite } } = {}
	local function many(key: string, parent: Instance, names: { string }, count: number)
		flyers[key] = {}
		for i = 1, count do
			flyers[key][i] = sprite(names[(i - 1) % #names + 1], parent, STAGE)
		end
	end
	many("steam", inside, { "steam" }, 4)
	many("flames", inside, { "flame" }, 12)
	many("targets", inside, { "target" }, 4)
	many("cards", inside, { "card" }, 6)
	many("peas", inside, { "pea" }, 5)
	many("cross", inside, { "jelly", "burger" }, 2)
	many("fight", inside, { "burger", "pea", "jelly", "pea", "milk", "pea", "sandwich", "pea" }, 14)
	many("friends", inside, { "yapsalot", "rizzler" }, 2)

	local capy = {}
	for i = 1, 2 do
		local pose = picture("Capy", `Capy{i}`)
		pose.AnchorPoint = Vector2.new(0.5, 1)
		pose.ImageRectSize = Vector2.new(CAPY.art, CAPY.art)
		capy[i] = pose
	end

	local rail = frame("Rail", stage)
	for i = 0, 9 do
		local milk = i % 2 == 0
		local item = sprite(if milk then "milk" else "sandwich", rail, STAGE)
		local scale = if milk then 0.7 else 0.82
		draw(item, -22 + RAIL_GAP * i, 0.95 - item.h * scale / 2, scale, 0)
	end
	local held = { sprite("burger", stage, STAGE), sprite("milk", stage, STAGE) }
	table.insert(images, held[1].image)

	return {
		gui = gui,
		wall = wall,
		stage = stage,
		counter = counter,
		images = images,
		sunburst = sunburst,
		capy = capy,
		rail = rail,
		held = held,
		flyers = flyers,
		buttons = {},
		hovers = {},
		hovered = nil,
		throwing = false,
		started = os.clock(),
		runner = nil,
	}
end

-- Fits the stage: `unit` px a stage unit, `centre` in the full-screen gui's px.
function LunchScene.fit(scene: Scene, centre: Vector2, unit: number)
	scene.stage.Position = UDim2.fromOffset(centre.X, centre.Y)
	scene.stage.Size = UDim2.fromOffset(STAGE.X * unit, STAGE.Y * unit)
	scene.counter.Position = UDim2.fromOffset(0, centre.Y + unit)
end

local function hover(scene: Scene, name: string, on: boolean)
	local state = scene.hovers[name]
	if state.on == on then
		return
	end
	local now = os.clock()
	state.from = LunchScene.spring(state, now)
	state.on, state.at = on, now
	if on then
		state.since = now
		scene.hovered = name
	elseif scene.hovered == name then
		scene.hovered = nil
	end
	if not scene.runner then
		LunchScene.step(scene, scene.started) -- not moving (Reduced Motion): show the picked state at once
	end
end

-- Lets go of every button. A page sliding away or a menu closing under the pointer may never send its MouseLeave.
function LunchScene.clearHovers(scene: Scene)
	for name in scene.hovers do
		scene.hovers[name] = table.clone(NO_HOVER)
	end
	scene.hovered = nil
	LunchScene.step(scene, if scene.runner then os.clock() else scene.started)
end

LunchScene.SHOW_SECONDS = 2.5 -- long enough for the slowest show: the practice targets drop in and get hit

-- Plays `name`'s whole show, however short the tap; another tap starts it over.
function LunchScene.tap(scene: Scene, name: string)
	hover(scene, name, false)
	hover(scene, name, true)
	local since = scene.hovers[name].since
	task.delay(LunchScene.SHOW_SECONDS, function()
		if scene.hovers[name].since == since then -- not tapped again, and the page didn't let go of it
			hover(scene, name, false)
		end
	end)
end

-- `name` plays its hover while a pointer, a finger or a gamepad's selection is on `area`. A tap does nothing else on a
-- `sign`, so there it plays the whole show.
local function watch(scene: Scene, name: string, area: GuiObject, sign: boolean?)
	local function enter()
		hover(scene, name, true)
	end
	local function leave()
		hover(scene, name, false)
	end
	area.MouseEnter:Connect(function()
		if UserInputService:GetLastInputType() ~= Enum.UserInputType.Touch then -- a tap can send this after it ended
			enter()
		end
	end)
	area.SelectionGained:Connect(enter)
	area.MouseLeave:Connect(function()
		if not sign or UserInputService:GetLastInputType() ~= Enum.UserInputType.Touch then -- a tap can send this too
			leave()
		end
	end)
	area.SelectionLost:Connect(leave)
	area.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType ~= Enum.UserInputType.Touch then
			return
		elseif sign then
			LunchScene.tap(scene, name)
		else
			enter()
		end
	end)
	area.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch and not sign then
			leave() -- a finger never hovers
		end
	end)
end

-- The picture never moves its own tap area: only `body` does, so a lifted tray can't slip out from under a pointer.
local function newButton(scene: Scene, name: string, parent: Instance, rect: MenuModel.Units, space: Vector2): Button
	local holder = frame(name, parent)
	put(holder, STAGE, rect.x, rect.y, space.X, space.Y)
	local body = frame("Body", holder)
	put(body, space, 0, 0, space.X, space.Y)
	local button = Instance.new("TextButton")
	button.Name = "Button"
	button.Text = ""
	button.BackgroundTransparency = 1
	button.AutoButtonColor = false
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	put(button, space, 0, rect.hitY, rect.hitW, rect.hitH)
	local quiet = Instance.new("Frame") -- the halo shows a gamepad's choice, not the engine's box
	quiet.BackgroundTransparency = 1
	button.SelectionImageObject = quiet
	quiet.Parent = button
	local label = UiKit.label("Word", body, 130)
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	local limit = label:FindFirstChildOfClass("UITextSizeConstraint")
	if limit then
		limit.MinTextSize = MenuModel.SMALL_TEXT
	end
	local entry: Button =
		{ holder = holder, button = button, body = body, halo = nil, extras = {}, label = label, look = LOOK[name] }
	scene.buttons[name] = entry
	scene.hovers[name] = table.clone(NO_HOVER)
	watch(scene, name, button)
	button.Parent = holder
	return entry
end

-- Puts the trays where MenuModel.trays says, each as much bigger as its tap area.
function LunchScene.placeTrays(scene: Scene, rects: { [string]: MenuModel.Units })
	for name, rect in rects do
		local art, grow = SPRITES[`tray{name}`], rect.hitW / MenuModel.tray(name).hitW
		put(scene.buttons[name].holder, STAGE, rect.x, rect.y, art[6] * grow, art[7] * grow)
	end
end

-- A grey tray over `body`'s own. A picture's colour can only be darkened, so the grey is the tray's white halo, painted:
-- the rim, and the well inside it. Only the handle still shows from the tray under it.
local function greyOut(name: string, body: Frame, space: Vector2)
	local Colors = UiStyle.Colors
	for i, color in { Colors.Disabled:Lerp(Colors.DisabledText, 0.65), Colors.Disabled } do
		local grey = sprite(`halo{name}`, body, space)
		grey.image.Name = "Grey"
		grey.image.ImageColor3 = color
		draw(grey, 0, -0.07, if i == 1 then 0.93 else 0.76)
	end
end

-- One lunch tray button. `parent` is a frame fitted to the stage. A `soon` tray is grey, with a padlock and no show.
function LunchScene.tray(scene: Scene, parent: Instance, name: string, text: string, soon: boolean?): Button
	local rect = MenuModel.tray(name)
	local art = SPRITES[`tray{name}`]
	local space = Vector2.new(art[6], art[7])
	local entry = newButton(scene, name, parent, rect, space)
	local body = entry.body
	local function extra(sprite_: string)
		table.insert(entry.extras, sprite(sprite_, body, space))
	end
	-- Behind the tray, in drawing order: what pops out of it.
	if soon then
		entry.label.TextColor3 = UiStyle.Colors.DisabledText
	elseif name == "Deck" then
		for _ = 1, 5 do
			extra("card")
		end
	elseif name == "Packs" then
		for _ = 1, 6 do
			extra("card")
		end
		extra("pack")
	elseif name == "Play" then
		extra("starburst")
	end
	local shadow = sprite(`tray{name}`, body, space)
	shadow.image.Name = "Shadow"
	shadow.image.ImageColor3 = UiStyle.Colors.Ink
	shadow.image.ImageTransparency = 0.72
	draw(shadow, 0.05, 0.14, 1)
	local halo = sprite(`halo{name}`, body, space)
	entry.halo = halo
	local tray = sprite(`tray{name}`, body, space)
	draw(tray, 0, 0, 1)
	if soon then
		tray.image.ImageColor3 = Color3.fromRGB(100, 235, 150) -- takes the pink out of the handle
		greyOut(name, body, space)
	end
	table.insert(scene.images, 1, shadow.image) -- the buttons load before the set
	table.insert(scene.images, halo.image)
	local face = TRAY_FACE[name]
	local icon = MenuIcons.add(body, if soon then "Locked" else face.icon)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.SizeConstraint = Enum.SizeConstraint.RelativeXY -- stage units are square already
	if name == "Play" then -- the green arrow gets lost on the green tray, so it lies on a white plate
		local plate = frame("Plate", body)
		plate.BackgroundColor3 = UiStyle.Colors.Text
		plate.BackgroundTransparency = 0
		put(plate, space, face.at[1], face.at[2], face.at[3], face.at[4])
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0.5, 0)
		round.Parent = plate
		local rim = Instance.new("UIStroke")
		rim.Color = UiStyle.Colors.Ink
		rim.Thickness = UiStyle.Outline.Ui
		rim.Parent = plate
		icon.Parent = plate
		icon.Position = UDim2.fromScale(0.53, 0.5) -- an arrow's weight sits left of its middle
		icon.Size = UDim2.fromScale(0.72, 0.72)
	else
		put(icon, space, face.at[1], face.at[2], face.at[3], face.at[4])
	end
	table.insert(scene.images, icon)
	entry.icon = icon
	entry.label.Text = text
	entry.label.Parent = nil
	entry.label.Parent = body -- over the art
	put(entry.label, space, face.word[1], face.word[2], face.word[3], face.word[4])
	return entry
end

-- A page's title on a board like the modes' (#451), behind the words. `hang` puts its plate, `wide` across, round `at`.
function LunchScene.sign(page: Instance): ImageLabel
	local image = sprite("board", page, STAGE).image
	image.Name = "Sign"
	image.ZIndex = 0
	return image
end

function LunchScene.hang(image: ImageLabel, at: Vector2, wide: number)
	local unit = wide / 2.38
	image.Size = UDim2.fromOffset(2.59 * unit, 3.952 * unit)
	image.Position = UDim2.fromOffset(at.X, at.Y - 1.32 * unit) -- the plate hangs under the chains
end

-- One hanging board, an open game mode; `sign` is where it hangs and how big (MenuModel.signs). A sign, not a button: a
-- pointer or a tap sets off its show, but only PLAY starts a mode. It swings from its chains, so its holder's middle is
-- where they hang from.
function LunchScene.board(
	scene: Scene,
	parent: Instance,
	id: string,
	text: string,
	sign: { x: number, grow: number }
): Button
	local rect = MenuModel.BOARDS[id]
	local space = Vector2.new(2.59, 4.2)
	local entry = newButton(scene, id, parent, rect, space)
	put(entry.holder, STAGE, sign.x, rect.y, space.X * sign.grow, space.Y * sign.grow)
	entry.look = LOOK_UP + math.sign(sign.x)
	draw(sprite("board", entry.body, space), 0, 0.04, 1)
	for i = 1, 2 do
		entry.extras[i] = sprite(`bulbs{i}`, entry.body, space)
	end
	entry.label.Text = text
	entry.label.TextWrapped = true
	entry.label.Parent = nil
	entry.label.Parent = entry.body
	put(entry.label, space, 0, rect.hitY, 2.12, 0.95)
	entry.button:Destroy()
	local area = frame("Area", entry.holder) -- not an Interactable = false button: that one gets no MouseEnter
	put(area, space, 0, rect.hitY, rect.hitW, rect.hitH)
	watch(scene, id, area, true)
	entry.button = area :: any
	return entry
end

local function arc(p: number): number
	return 4 * p * (1 - p)
end

local function stepButtons(scene: Scene, now: number, t: number)
	for name, entry in scene.buttons do
		local k, u = LunchScene.spring(scene.hovers[name], now)
		local halo = entry.halo
		if halo then
			entry.body.Position = UDim2.fromScale(0.5, 0.5 - 0.2 * k / halo.space.Y)
			entry.body.Rotation = TRAY_FACE[name].tilt + math.deg(0.025 * math.sin(u * 6)) * k
			draw(halo, 0, 0, if k > 0.3 then 0.98 + 0.02 * k else 0)
		else
			-- boards: always a slow swing; the bulbs take turns, and chase while one is hovered
			local swing = 0.02 * math.sin(math.pi * t / 2 + entry.holder.Position.X.Scale * 20)
				+ 0.12 * k * math.exp(-1.6 * u) * math.sin(11 * u)
			entry.body.Rotation = math.deg(swing)
			for i, bulbs in entry.extras do
				local lit = math.floor(if k > 0.3 then u * 6 else t * 1.2) % 2 == i - 1
				draw(bulbs, 0, MenuModel.BOARDS[name].hitY, if lit then 1 else 0)
			end
		end
		if name == "Deck" then
			for i, card in entry.extras do
				local a = (i - 3) * 0.3 * k
				draw(
					card,
					math.sin(a) * 2.1,
					-0.75 - 0.85 * k + 0.12 * math.abs(i - 3),
					1.15 * math.min(k, 1),
					math.deg(a)
				)
			end
		elseif name == "Play" then
			draw(entry.extras[1], 0, 0, k * (1 + 0.04 * math.sin(u * 14)), math.deg(0.1 * math.sin(u * 5)))
		elseif name == "Packs" then
			-- a pack pops up behind the tray and rattles as the cards fly out of it
			local top = -0.2 - 1.25 * math.min(k, 1.1)
			for i = 1, 6 do
				local q = u - 0.4 - i * 0.07
				q = if q > 0 then q % 0.95 / 0.95 else 0
				local size = if q > 0 then 0.6 * (1 - q ^ 4) * math.min(k, 1) else 0
				draw(
					entry.extras[i],
					(i - 3.5) * 0.7 * q,
					top - 0.3 - 1.4 * arc(q) * (1 - 0.3 * q),
					size,
					u * 200 + i * 60
				)
			end
			draw(entry.extras[7], 0, top, math.min(k, 1), 5 * math.sin(u * 14))
			local own = entry.icon :: ImageLabel
			own.ImageTransparency = math.clamp(k, 0, 1) -- the tray's own pack is the one that jumped
		elseif name == "Shop" then
			local at, bag = TRAY_FACE.Shop.at, entry.icon :: ImageLabel -- the bag hops out of the tray and wiggles
			local size = 1 + 0.25 * k
			put(bag, (entry.halo :: Sprite).space, at[1], at[2] - 0.45 * k, at[3] * size, at[4] * size)
			bag.Rotation = 7 * k * math.sin(u * 9)
		end
	end
end

local function stepCapy(scene: Scene, t: number)
	local p = t % THROW_EVERY
	local pose = 1
	if scene.hovered then
		pose = scene.buttons[scene.hovered].look
	elseif p < THROW_END then
		for i, from in THROW_AT do
			if p >= from then
				pose = i
			end
		end
	elseif p > 2.9 then
		pose = if p < 3.4 then 17 else 18 -- a glance each way between throws
	end
	local sheet, cell = (pose - 1) // 9 + 1, (pose - 1) % 9
	local breath = 1 + 0.012 * math.sin(t * math.pi)
	for i, image in scene.capy do
		image.Visible = i == sheet
		image.ImageRectOffset = Vector2.new(cell % 3, cell // 3) * CAPY.cell + Vector2.one * CAPY.pad
		image.Position = UDim2.fromScale(0.5 + (CAPY.x + CAPY.size / 2) / STAGE.X, 0.5 + COUNTER_BACK / STAGE.Y)
		image.Size = UDim2.fromScale(CAPY.size / STAGE.X, CAPY.size * breath / STAGE.Y)
	end
	-- What he throws: in his hand, then lobbed over the counter at the player. Burger to the left, milk to the right.
	local turn = math.floor(t / THROW_EVERY) % 2 + 1
	draw(scene.held[3 - turn], 0, 0, 0)
	local item = scene.held[turn]
	if p > HOLD_FROM and p < RELEASE and not scene.hovered then
		scene.throwing = true
		local hand = HANDS[math.min(pose, #HANDS)]
		draw(item, hand.X, hand.Y - 0.12, 0.66 * smooth((p - HOLD_FROM) * 6), 10) -- under a big sign
	elseif p >= RELEASE and p < RELEASE + FLIGHT and scene.throwing then
		local q = (p - RELEASE) / FLIGHT
		local side = if turn == 1 then -1 else 1
		local hand = HANDS[#HANDS]
		draw(
			item,
			hand.X + (side * 6 - hand.X) * q,
			hand.Y - 0.12 + 9 * q * q - 0.3 * arc(q), -- down behind the trays, clear of the logo, badge and SETTINGS
			0.66 + 1.6 * q * q,
			side * 420 * q
		)
	else
		scene.throwing = false
		draw(item, 0, 0, 0)
	end
end

local function stepHatch(scene: Scene, now: number, t: number)
	local fly = scene.flyers
	for i, steam in fly.steam do
		local p = (t * 0.375 + i * 0.27) % 1
		draw(steam, POTS[i].X, POTS[i].Y - 0.2 - 0.9 * p, math.sin(math.pi * p) ^ 0.6)
	end
	for i, card in fly.cards do
		local p = (t / 8 + i / 6) % 1
		local spin = if i % 2 == 0 then 1 else -1
		local x = CARD_X[i] + 0.4 * math.sin(p * 4 * math.pi)
		draw(card, x, 0.8 - 3.4 * p, 0.6 * smooth(p * 7) * smooth((1 - p) * 7), spin * 360 * p)
	end
	for i, pea in fly.peas do
		local p = (t / (2.2 + 0.3 * i) + i * 0.37) % 1
		local side = if i % 2 == 0 then 1 else -1
		draw(pea, side * (5.4 - 10.8 * p), 0.1 - (0.9 + 0.25 * i) * arc(p), 0.75)
	end
	for i, item in fly.cross do
		local p = ((t - 2.4 - 3.9 * (i - 1)) % 8) / 2.5
		local side = if i == 1 then 1 else -1
		draw(item, side * (6 - 12 * p), -0.5 - 1.1 * arc(math.min(p, 1)), if p < 1 then 0.72 else 0, side * -220 * p)
	end

	local k, u = LunchScene.spring(scene.hovers.WarmUp or NO_HOVER, now)
	for i, flame in fly.flames do
		local pot = POTS[(i - 1) // 3 + 1]
		local tall = 1 + 0.28 * math.sin(u * 19 + i * 1.7)
		local size = 1.1 * k
		draw(
			flame,
			pot.X + ((i - 1) % 3 - 1) * 0.36,
			0.34 - flame.h * size * tall / 2,
			size,
			math.deg(0.14 * math.sin(u * 13 + i * 2)),
			tall
		)
	end
	k, u = LunchScene.spring(scene.hovers.CafeteriaClash or NO_HOVER, now)
	for i, food in fly.fight do
		local a = math.pi * ((i * 5) % 14 + 0.5) / 14
		local q = u - 0.03 * (i % 6)
		q = if q > 0 then q % 1.15 / 1.15 else 0
		local size = smooth(q * 7) * smooth((1 - q) * 6) * math.min(k, 1)
		draw(food, math.cos(a) * 7 * q, 0.2 - math.sin(a) * 4.4 * q + 1.1 * q * q, 0.75 * size, q * 290 + i * 57)
	end
	k, u = LunchScene.spring(scene.hovers.PracticeRange or NO_HOVER, now)
	for i, target in fly.targets do
		local spot = TARGETS[i]
		local hit = math.max(0, u - 0.7 - 0.25 * i)
		local swing = math.cos(1.2 * math.exp(-3.2 * hit) * math.sin(hit * 15)) -- knocked back: it looks shorter
		draw(target, spot.X, spot.Y + 3 * (1 - k), if k > 0 then 0.85 else 0, 3 * math.sin(u * 5 + i), swing)
	end
	k, u = LunchScene.spring(scene.hovers.Skins or NO_HOVER, now)
	for i, friend in fly.friends do
		local side = if i == 1 then -1 else 1
		draw(friend, side * 2.95, -0.62 + 3.3 * (1 - k), if k > 0 then 1 else 0, 3 * math.sin(u * 6 + i))
	end
end

-- Puts everything where it belongs at `now` (os.clock seconds).
function LunchScene.step(scene: Scene, now: number)
	local t = math.max(0, now - scene.started)
	if not scene.runner then
		now = os.clock() + 0.6 -- a still picture shows a hover as it looks once it has settled
	end
	scene.sunburst.Rotation = 30 * (t % 8) / 8 -- twelve rays: a twelfth of a turn looks the same again
	scene.rail.Position = UDim2.fromScale(0.5 + 2 * RAIL_GAP * (t % 8) / 8 / STAGE.X, 0.5)
	scene.rail.Size = UDim2.fromScale(1, 1)
	stepCapy(scene, t)
	stepHatch(scene, now, t)
	stepButtons(scene, now, t)
end

-- Starts or stops the movement; stopped, the scene is a still picture and hovers show at once.
function LunchScene.run(scene: Scene, on: boolean)
	if on == (scene.runner ~= nil) then
		return
	end
	if on and RunService:IsClient() then -- RenderStepped only exists there; specs run on a server
		scene.runner = RunService.RenderStepped:Connect(function()
			LunchScene.step(scene, os.clock())
		end)
	elseif scene.runner then
		scene.runner:Disconnect()
		scene.runner = nil
		LunchScene.step(scene, scene.started) -- the still picture, not whatever was in the air
	end
end

return LunchScene
