--!strict
-- The shop's room (#451): lockers on the cafeteria's counter and Capy at the bell, one Blender scene cut into layers
-- (ShopArt). Everything stands in scene units, x right and z up from the counter's foot (ShopModel.layout).
-- `step` puts every piece where it belongs `t` seconds after the page opened, so a step far along with nothing swaying
-- is the still picture Reduced Motion gets. Once the server says a purchase is theirs, `cheer` holds the item up for a
-- moment: only their eyes wait, every button works, and any press ends it.
-- Spec: tests/unit/client/ui/Shop/ShopScene.spec.luau

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Sfx = require(script.Parent.Parent.Parent.sfx.Sfx)
local LunchScene = require(script.Parent.Parent.MainMenu.LunchScene)
local MenuMotion = require(script.Parent.Parent.MainMenu.MenuMotion)
local UiKit = require(script.Parent.Parent.UiKit)
local ShopArt = require(script.Parent.ShopArt)
local ShopModel = require(script.Parent.ShopModel)

local ShopScene = {}

ShopScene.SIZE = Vector2.new(30, 17) -- the stage: x from -15 to 15, z from -4 to 13
local LEFT, HIGH = -15, 13

-- The opening: he taps the bell, the lockers pop open, the items jump up. All of it within a second.
local STILL = 60 -- s: long after everything has landed
local HIT = 0.06 -- s his hand lands on the bell, and stays there
local DING_TIME = 0.32
local DOOR_AT = { 0.08, 0.08, 0.14, 0.2 } -- s each of ShopArt.DOORS starts to open
local DOOR_TIME = 0.36
local ITEM_AT: { [string]: number } = { PopQuiz = 0.15, BigCheese = 0.21, Toasted = 0.27 }
local CALM: { [string]: number } = { PopQuiz = 5.2, BigCheese = 1.9, Toasted = 6.5 } -- how fast a jump dies down
local KERNEL_AT = 0.18
local KERNELS = 5

-- The show, in s since the server's word. A key: when, how much, and a 1 when it speeds up towards that instead of
-- slowing down.
type Keys = { { number } }
ShopScene.LAND = 1.2 -- the item is back on its tray
ShopScene.DONE = 1.5
local LAND = ShopScene.LAND
local LIFT: Keys = { { 0.06, 0 }, { 0.2, 1.07 }, { 0.3, 1 }, { 1, 1 }, { LAND, 0, 1 } } -- from its locker to where it is held up
local TALL: Keys = {
	{ 0, 1 },
	{ 0.06, 0.86 },
	{ 0.12, 1.14 },
	{ 0.2, 1.02 },
	{ 0.3, 1 },
	{ 0.42, 1 },
	{ 0.47, 0.97 }, -- the stamp lands
	{ 0.53, 1 },
	{ 1, 1 },
	{ 1.1, 1.06 },
	{ LAND, 1.04 },
	{ 1.23, 0.88 },
	{ 1.29, 1.05 },
	{ 1.36, 1 },
}
local SPRING: Keys = { -- its tray, meanwhile
	{ 0, 1 },
	{ 0.06, 0.86 },
	{ 0.1, 1.25 },
	{ 0.17, 0.9 },
	{ 0.24, 1.08 },
	{ 0.32, 0.97 },
	{ 0.4, 1 },
	{ LAND, 1 },
	{ 1.23, 0.8 },
	{ 1.29, 1.08 },
	{ 1.36, 1 },
}
local TURN: { [string]: Keys } = { -- each in its own way, in degrees
	PopQuiz = { { 0, 0 }, { 0.06, 4 }, { 0.2, -9 }, { 0.3, -5 }, { 1, -5 }, { LAND, 0 } },
	BigCheese = { { 0, 0 }, { 0.23, -12 }, { 0.33, 6 }, { 0.43, -3 }, { 1, -3 }, { LAND, 0 } }, -- the mouse finds its balance
	Toasted = { { 0.2, 0 }, { 0.3, 9 }, { 0.42, -7 }, { 0.55, -4 }, { 1, -4 }, { LAND, 0 } }, -- straight up, then it rattles
}
local STARS = { -- the orange one behind, then the yellow one
	{
		grow = { { 0.1, 0 }, { 0.2, 1.06 }, { 0.3, 1 }, { 0.97, 1 }, { 1.12, 0, 1 } } :: Keys,
		size = 1.62,
		turn = 10,
		speed = -9,
		light = Color3.fromRGB(255, 150, 70),
		deep = Color3.fromRGB(255, 112, 25),
	},
	{
		grow = { { 0.15, 0 }, { 0.25, 1.05 }, { 0.33, 1 }, { 0.93, 1 }, { 1.07, 0, 1 } } :: Keys,
		size = 1.4,
		turn = -4,
		speed = 7,
		light = Color3.new(1, 1, 1),
		deep = Color3.fromRGB(255, 205, 60),
	},
}
local ASIDE: Keys = { { 0.18, 0 }, { 0.3, 1 }, { 0.86, 1 }, { 0.97, 0 } } -- the stars make room for the stamp
local STAMP: Keys = { { 0.4, 1.3 }, { 0.47, 0.93, 1 }, { 0.53, 1 }, { 0.9, 1 }, { 1, 0.85, 1 } } -- Capy punches it in
-- A picture is missing for a frame or two the first time it is drawn: Capy's next ones are drawn like this before their
-- turn, or he blinks.
local WAITING = 0.99
local FISTS: { { at: number, name: string, tall: number } } = {
	{ at = 0.34, name = "fistLow", tall = 0.95 },
	{ at = 0.38, name = "fistLow", tall = 1 },
	{ at = 0.42, name = "fistMid", tall = 1 },
	{ at = 0.47, name = "fistHigh", tall = 1.05 },
	{ at = 0.55, name = "fistHigh", tall = 1 },
	{ at = 0.72, name = "fistMid", tall = 0.98 },
	{ at = 0.8, name = "fistHigh", tall = 1.04 },
	{ at = 0.88, name = "fistHigh", tall = 1 },
	{ at = 1.02, name = "fistMid", tall = 1 },
	{ at = 1.1, name = "fistLow", tall = 0.97 },
	{ at = 1.18, name = "", tall = 1 }, -- his hand is back on the bell, and rings it
}
local BITS = { -- which way each flies, how far, how big
	{ 168, 6, 1.05 },
	{ 146, 6.9, 0.95 },
	{ 126, 6.2, 1.1 },
	{ 108, 6.8, 0.9 },
	{ 88, 6, 0.85 },
	{ 70, 6.7, 1 },
	{ 52, 6.2, 1.05 },
	{ 34, 6.8, 0.9 },
	{ 14, 6.4, 1.05 },
	{ 186, 5.4, 0.8 },
	{ 118, 4.6, 0.7 },
	{ 60, 4.8, 0.7 },
}
local BITS_AT, BITS_TIME = 0.2, 0.72
local REGROW: Keys = { { 1.28, 0 }, { 1.36, 1.15 }, { 1.4, 1 } } -- the loose popcorn, one after the other
local HELD_X, LOWEST, HIGHEST, ROOM = -1.91, 3.2, 9.8, 5.8 -- where an item is held up, and how much room it may take
local SKIPS = {
	[Enum.UserInputType.MouseButton1] = true,
	[Enum.UserInputType.Touch] = true,
	[Enum.UserInputType.Keyboard] = true,
	[Enum.UserInputType.Gamepad1] = true,
}

type Piece = { image: ImageLabel, cell: ShopArt.Cell, anchor: Vector2 }

export type Show = {
	behind: Frame, -- the held-up item stands between these two
	front: Frame,
	stars: { Piece },
	bits: { Piece },
	fists: { [string]: Piece },
	stamp: Frame,
	grow: UIScale,
	skip: RBXScriptConnection,
	heard: boolean, -- its sound has started
}

export type Scene = {
	window: Frame, -- as wide as the screen: the room ends there
	stage: Frame,
	poses: { Piece }, -- Capy: his hand over the bell, and on it
	bell: Piece,
	ding: Piece, -- the strokes round it as it rings
	doors: { { shut: Piece, leaf: Piece } },
	items: { [string]: Piece },
	trays: { [string]: Piece },
	kernels: { Piece },
	lamp: Piece,
	rim: Frame, -- round the picked item's locker
	rimLines: { UIStroke },
	picked: string,
	pickedAt: number, -- s after the page opened; before the show for the item picked from the start
	started: number,
	played: boolean, -- the opening, once a visit
	runner: RBXScriptConnection?,
	top: number, -- z the page icons reach down to
	bought: string?, -- the item the show is for, while it runs
	boughtAt: number, -- os.clock
	show: Show?,
}

-- The stage's share of a spot in scene units.
local function spot(x: number, z: number): UDim2
	return UDim2.fromScale((x - LEFT) / ShopScene.SIZE.X, (HIGH - z) / ShopScene.SIZE.Y)
end

local function plain(name: string, stage: Frame, color: Color3, high: number, low: number)
	local strip = Instance.new("Frame")
	strip.Name = name
	strip.BorderSizePixel = 0
	strip.BackgroundColor3 = color
	strip.Active = false
	strip.AnchorPoint = Vector2.new(0.5, 0)
	strip.Position = spot(0, high)
	strip.Size = UDim2.fromScale(2, (high - low) / ShopScene.SIZE.Y)
	strip.Parent = stage
end

-- A picture hung by `anchor`, the point it swings or squashes round.
local function piece(stage: Frame, name: string, anchor: Vector2?): Piece
	local cell, hung = ShopArt.CELLS[name] or ShopArt.SHOW[name], anchor or Vector2.new(0.5, 0.5)
	local image = Instance.new("ImageLabel")
	image.Name = name
	image.BackgroundTransparency = 1
	image.Image = ShopArt.SHEETS[cell.sheet] or LunchScene.SHEETS[cell.sheet]
	image.ImageRectOffset, image.ImageRectSize = cell.px, cell.size
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Active = false
	image.Parent = stage
	return { image = image, cell = cell, anchor = hung }
end

-- Draws it `dx`, `dz` units from its place, `wide` and `tall` times its size. Turned edge on, it is gone.
local function draw(p: Piece, dx: number, dz: number, wide: number, tall: number, degrees: number?)
	local cell, r = p.cell, math.rad(degrees or 0)
	local ax, ay = p.anchor.X - 0.5, p.anchor.Y - 0.5
	-- Roblox turns a picture round its middle, so that goes where the turn round the anchor takes it.
	local mx, mz = -ax * cell.w * wide, ay * cell.h * tall
	p.image.Visible = wide > 0.02 and tall > 0.02
	p.image.Position = spot(
		cell.x + ax * cell.w + dx + mx * math.cos(r) + mz * math.sin(r),
		cell.z - ay * cell.h + dz + mz * math.cos(r) - mx * math.sin(r)
	)
	p.image.Size = UDim2.fromScale(cell.w * wide / ShopScene.SIZE.X, cell.h * tall / ShopScene.SIZE.Y)
	p.image.Rotation = degrees or 0
end

function ShopScene.new(parent: Frame): Scene
	local window = Instance.new("Frame")
	window.Name = "Window"
	window.BackgroundTransparency = 1
	window.ClipsDescendants = true
	window.Active = false
	window.Parent = parent
	local stage = Instance.new("Frame")
	stage.Name = "Room"
	stage.BackgroundTransparency = 1
	stage.Active = false
	stage.Parent = window
	plain("Wall", stage, ShopArt.WALL, 30, 0)
	plain("Counter", stage, ShopArt.COUNTER, 0, -20)
	for i = 1, 2 do
		draw(piece(stage, `back{i}`), 0, 0, 1, 1)
	end

	local items: { [string]: Piece }, trays: { [string]: Piece } = {}, {}
	for _, item in ShopModel.ITEMS do
		trays[item.id] = piece(stage, `tray{item.id}`, Vector2.new(0.5, 1))
		items[item.id] = piece(stage, `item{item.id}`, Vector2.new(0.5, 1))
	end
	local doors = {}
	for i, door in ShopArt.DOORS do
		local hinge = if door.hinge == "Left" then 0 else 1
		doors[i] = {
			shut = piece(stage, `shut{door.name}`, Vector2.new(hinge, 0.5)),
			leaf = piece(stage, `leaf{door.name}`, Vector2.new(1 - hinge, 0.5)), -- opened, it hangs on the other side
		}
	end
	local rim = Instance.new("Frame") -- after the doors: it runs over their edges, all the way round
	rim.Name = "Picked"
	rim.BackgroundTransparency = 1
	rim.Active = false
	rim.Parent = stage
	local rimLines = {}
	for i, color in { UiStyle.Colors.Ink, UiStyle.Colors.Action } do -- the ink first, wider, so it shows on both sides
		local line = Instance.new("Frame")
		line.Name = "Line"
		line.BackgroundTransparency = 1
		line.Size = UDim2.fromScale(1, 1)
		line.Active = false
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0.07, 0)
		round.Parent = line
		local stroke = Instance.new("UIStroke")
		stroke.Color = color
		stroke.Parent = line
		line.Parent = rim
		rimLines[i] = stroke
	end

	local lamp = piece(stage, "lamp", Vector2.new(0.5, 0))
	local bell, ding = piece(stage, "bell", Vector2.new(0.5, 1)), piece(stage, "ding", Vector2.new(0.5, 1))
	local poses, kernels = {}, {}
	for i = 1, 2 do
		poses[i] = piece(stage, `pose{i}`, Vector2.new(0.5, 1))
	end
	for i = 1, KERNELS do
		kernels[i] = piece(stage, `kernel{i}`)
	end

	local scene: Scene = {
		window = window,
		stage = stage,
		poses = poses,
		bell = bell,
		ding = ding,
		doors = doors,
		items = items,
		trays = trays,
		kernels = kernels,
		lamp = lamp,
		rim = rim,
		rimLines = rimLines,
		picked = "",
		pickedAt = 0,
		started = os.clock(),
		played = false,
		runner = nil,
		top = HIGHEST,
		bought = nil,
		boughtAt = 0,
		show = nil,
	}
	ShopScene.pick(scene, ShopModel.ITEMS[1].id)
	ShopScene.step(scene, STILL, true)
	local images = {}
	for _, image in stage:GetChildren() do
		if image:IsA("ImageLabel") then
			table.insert(images, image)
		end
	end
	task.spawn(function()
		ContentProvider:PreloadAsync(images)
	end)
	return scene
end

-- `lamp`: a phone's page icons hang where the lamp does. `page` is the safe area, `edge` what the screen has beside it.
function ShopScene.fit(scene: Scene, at: ShopModel.Layout, lamp: boolean, page: Vector2, edge: number)
	local unit = at.unit
	scene.top = at.top
	scene.window.Position = UDim2.fromOffset(-edge, -page.Y) -- far past the screen's top and foot: only its sides matter
	scene.window.Size = UDim2.fromOffset(page.X + 2 * edge, 3 * page.Y)
	scene.stage.Position = UDim2.fromOffset(edge + at.origin.X + LEFT * unit, page.Y + at.origin.Y - HIGH * unit)
	scene.stage.Size = UDim2.fromOffset(ShopScene.SIZE.X * unit, ShopScene.SIZE.Y * unit)
	scene.lamp.image.ImageTransparency = if lamp then 0 else 1
	scene.rimLines[1].Thickness, scene.rimLines[2].Thickness = 0.24 * unit, 0.14 * unit
end

-- From 0 to 1: slowly off, a little past it, and back.
local function overshoot(u: number): number
	local s = math.clamp(u, 0, 1)
	local v = s * s * (3 - 2 * s) - 1
	return 1 + 2.7 * v * v * v + 1.7 * v * v
end

local function drawDoor(door: { shut: Piece, leaf: Piece }, turn: number)
	draw(door.shut, 0, 0, 1 - turn / 0.6, 1)
	draw(door.leaf, 0, 0, (turn - 0.5) / 0.5, 1)
end

local function along(keys: Keys, t: number): number
	local last = keys[1]
	for _, key in keys do
		if t < key[1] then
			local u = math.clamp((t - last[1]) / math.max(key[1] - last[1], 0.001), 0, 1)
			return last[2] + (key[2] - last[2]) * (if key[3] then u * u else 1 - (1 - u) ^ 2)
		end
		last = key
	end
	return last[2]
end

-- All of the sticker: Reduced Motion's stamp only fades.
local function fade(sticker: Frame, clear: number)
	for _, part in sticker:GetDescendants() do
		if part:IsA("UIStroke") then
			part.Transparency = clear
		elseif part:IsA("TextLabel") then
			part.TextTransparency = clear
		elseif part:IsA("Frame") then
			part.BackgroundTransparency = clear
		end
	end
end

-- The stamp's middle, and its size: 1 is 4.6 units wide.
local function stampAt(show: Show, x: number, z: number, size: number, degrees: number)
	show.stamp.Position = spot(x, z)
	show.stamp.Size = UDim2.fromScale(4.6 * size / ShopScene.SIZE.X, 1.5 * size / ShopScene.SIZE.Y)
	show.stamp.Rotation = degrees
end

-- The held-up item with everything round it, `s` seconds after the server's word.
local function drawShow(scene: Scene, show: Show, p: Piece, s: number)
	local cell, tray = p.cell, scene.trays[scene.bought :: string].cell
	local high = math.min(scene.top, HIGHEST)
	local room = math.min(high - LOWEST, ROOM)
	local part = room / ROOM
	local lift, tall = along(LIFT, s), along(TALL, s)
	local big = 1 + (room / math.max(cell.w, cell.h) - 1) * lift
	local foot = cell.z - cell.h / 2
	local ride = (foot - tray.z + tray.h / 2) * (along(SPRING, s) - 1) * (1 - lift)
	local dx = (HELD_X - cell.x) * lift
	local dz = (high - room / 2 - room / math.max(cell.w, cell.h) * cell.h / 2 - foot) * lift + ride
	draw(p, dx, dz, big * (1 + (1 - tall) * 0.6), big * tall, along(TURN[scene.bought :: string], s))
	p.image.ZIndex = 3

	local x, z = cell.x + dx, foot + dz + big * cell.h / 2
	for i, star in show.stars do
		local look = STARS[i]
		local size = along(look.grow, s) * look.size * part
		draw(star, x + 0.75 * part * along(ASIDE, s), z, size, size, look.turn + look.speed * s)
	end
	local u = math.clamp((s - BITS_AT) / BITS_TIME, 0, 1)
	for i, bit in show.bits do
		local way, far = math.rad(BITS[i][1]), BITS[i][2] * part
		local size = if u > 0 and u < 1 then BITS[i][3] * part else 0
		local fall = 1.15 * u * u * (if math.sin(way) > 0 then 1 else 0.5)
		draw(
			bit,
			x - bit.cell.x + far * math.cos(way) * (0.35 + 0.65 * (1 - (1 - u) ^ 2)),
			z - bit.cell.z + far * (math.sin(way) * (0.35 + 1.15 * u) - fall),
			size,
			size,
			(if i % 2 == 0 then -260 else 260) * u + i * 40
		)
		bit.image.ImageTransparency = 1 - math.min(1, (1 - u) / 0.16)
	end
	show.stamp.Visible = s >= STAMP[1][1] and s < STAMP[#STAMP][1]
	show.grow.Scale = along(STAMP, s)
	fade(show.stamp, 1 - math.clamp((1 - s) / 0.06, 0, 1))
	local far = math.clamp(1 - (s - STAMP[1][1]) / 0.07, 0, 1) -- from his fist to its place
	stampAt(show, HELD_X + 0.75 + 0.68 * room + 2.6 * far, high - 0.78 * room + 1.7 * far, 1.14 * part, -7 - 14 * far)
end

-- Everything `t` seconds after the page opened, and `s` after the server's word while the show runs. `still`: nothing
-- sways or jumps at a pick.
function ShopScene.step(scene: Scene, t: number, still: boolean, s: number?)
	local show = if s then scene.show else nil
	if show and s and not show.heard and s >= LIFT[1][1] then
		show.heard = true
		Sfx.play("ShopBought") -- timed from the jump; a skip doesn't cut it
	end
	if show and s and MenuMotion.reduced then
		show.stamp.Visible = true
		fade(show.stamp, 1 - math.clamp(math.min((s - 0.32) / 0.15, (ShopScene.DONE - s) / 0.25), 0, 1))
		show = nil -- the room itself stands still
	end
	local now = if show and s then s else -1
	local pickedAt = if still then 0 else scene.pickedAt
	local function sway(seconds: number, shift: number): number
		return if still then 0 else math.sin(t * 2 * math.pi / seconds + shift)
	end

	local pose, fist, tall = if t < HIT then 1 else 2, "", 1
	for _, key in FISTS do
		if now >= key.at then
			fist, tall = key.name, key.tall
		end
	end
	local breath = 1 + 0.006 * sway(2.6, 0)
	for i, p in scene.poses do
		draw(p, 0, 0, 1, breath)
		p.image.Visible = i >= pose and fist == ""
		p.image.ImageTransparency = if i == pose then 0 else WAITING
	end
	if show then
		for name, p in show.fists do
			draw(p, 0, 0, 1 + (1 - tall) * 0.6, tall * breath)
			p.image.ImageTransparency = if name == fist then 0 else WAITING
		end
	end
	local rung = math.max(if show then now - LAND else t - HIT, 0)
	local ring = if rung > 0 then math.exp(-7 * rung) * math.cos(42 * rung) else 0
	draw(scene.bell, 0, 0, 1 + 0.05 * ring, 1 - 0.07 * ring)
	local ding = if rung > 0 and rung < DING_TIME then 0.7 + 0.3 * math.min(rung / 0.1, 1) else 0
	draw(scene.ding, 0, 0, ding, ding)
	for i, door in scene.doors do
		drawDoor(door, overshoot((t - DOOR_AT[i]) / DOOR_TIME))
	end
	for id, p in scene.items do -- each sits on a spring: pressed down behind its door, it jumps up and settles
		local tray = scene.trays[id]
		if show and id == scene.bought then
			drawShow(scene, show, p, now)
			draw(tray, 0, 0, 1, along(SPRING, now))
			continue
		end
		local from = if id == scene.picked then math.max(ITEM_AT[id], pickedAt) else ITEM_AT[id]
		local u = math.max(t - from, 0) / 0.2
		local spring = 1 - 0.3 * math.exp(-CALM[id] * u) * math.cos(5.2 * u) + 0.01 * sway(2.8, #id)
		local ride = (p.cell.z - p.cell.h / 2 - tray.cell.z + tray.cell.h / 2) * (spring - 1)
		draw(p, 0, ride, 1 + (1 - spring) * 0.35, spring, 1.5 * sway(4.4, #id))
		draw(tray, 0, 0, 1, spring)
		p.image.ZIndex = 1
	end
	local bucket = scene.items.PopQuiz.cell
	local from = if scene.picked == "PopQuiz" then math.max(KERNEL_AT, pickedAt) else KERNEL_AT
	for i, p in scene.kernels do -- out of the bucket, up over their places and down to them
		local u = math.clamp((t - from - 0.03 * i) / 0.42, 0, 1)
		local left = (1 - u) ^ 3
		local dx, dz = (bucket.x - p.cell.x) * left, (bucket.z - p.cell.z) * left
		local size = math.min(1, u * 2)
		if show and scene.bought == "PopQuiz" and table.find(ShopArt.BITS.PopQuiz, p.image.Name) then
			-- The ones that fly are gone as the bucket jumps, and back once it has landed.
			size = if now < 1 then math.max(0, 1 - now / 0.05) else along(REGROW, now - 0.02 * i)
		end
		draw(
			p,
			dx,
			dz + 0.5 * math.sin(math.pi * u) + 0.07 * sway(3, i * 1.7),
			size,
			size,
			left * 280 + 8 * sway(4.8, i)
		)
	end
	local swing = math.max(t - DOOR_AT[1], 0)
	draw(scene.lamp, 0, 0, 1, 1, 6 * math.exp(-4.4 * swing) * math.sin(swing * 2 * math.pi / 0.62))
end

-- Marks the item's locker and lets it jump once more.
function ShopScene.pick(scene: Scene, id: string)
	scene.picked = id
	scene.pickedAt = os.clock() - scene.started
	for i, item in ShopModel.ITEMS do
		if item.id == id then
			local left, high, w, h = ShopModel.locker(i)
			scene.rim.Position = spot(left, high)
			scene.rim.Size = UDim2.fromScale(w / ShopScene.SIZE.X, h / ShopScene.SIZE.Y)
		end
	end
end

-- Ends the show, if one runs, with everything back in its place.
function ShopScene.hush(scene: Scene)
	local show = scene.show
	if not show then
		return
	end
	show.skip:Disconnect()
	show.behind:Destroy()
	show.front:Destroy()
	scene.show, scene.bought = nil, nil
	ShopScene.step(scene, STILL, true)
	if MenuMotion.reduced and scene.runner then -- it ran for the stamp alone
		scene.runner:Disconnect()
		scene.runner = nil
	end
end

local function frame(scene: Scene, t: number, still: boolean)
	local s = if scene.show then os.clock() - scene.boughtAt else nil
	if s and s >= ShopScene.DONE then
		ShopScene.hush(scene)
		s = nil
	end
	ShopScene.step(scene, t, still, s)
end

-- The item is theirs: the show runs once, over the room, until it is done or they press anything.
function ShopScene.cheer(scene: Scene, id: string)
	ShopScene.hush(scene)
	local function layer(name: string, z: number): Frame
		local holder = Instance.new("Frame")
		holder.Name = name
		holder.BackgroundTransparency = 1
		holder.Active = false
		holder.Size = UDim2.fromScale(1, 1)
		holder.ZIndex = z
		holder.Parent = scene.stage
		return holder
	end
	local behind, front = layer("Behind", 2), layer("Front", 4)
	local face, stamp = UiKit.sticker("Stamp", front, UiStyle.Menu.Paint.Green.lip)
	stamp.AnchorPoint = Vector2.new(0.5, 0.5)
	stamp.Visible = false
	local word = UiKit.label("Word", face, 100)
	word.AnchorPoint, word.Position = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
	word.Size = UDim2.fromScale(0.88, 0.94)
	word.Text = "YOURS!"
	local grow = Instance.new("UIScale")
	grow.Parent = stamp
	local show: Show = {
		behind = behind,
		front = front,
		stars = {},
		bits = {},
		fists = {},
		stamp = stamp,
		grow = grow,
		skip = UserInputService.InputBegan:Connect(function(input: InputObject)
			if SKIPS[input.UserInputType] then
				ShopScene.hush(scene)
			end
		end),
		heard = false,
	}
	if MenuMotion.reduced then
		for i, item in ShopModel.ITEMS do
			if item.id == id then -- over the locker's upper edge: it leaves the item's face free
				local left, high, w = ShopModel.locker(i)
				stampAt(show, left + w / 2, high - 0.5, 0.8, -7)
			end
		end
	else
		for i, look in STARS do
			local star = piece(behind, "star")
			local shade = Instance.new("UIGradient")
			shade.Color = ColorSequence.new(look.light, look.deep)
			shade.Rotation = 90
			shade.Parent = star.image
			show.stars[i] = star
		end
		local names = ShopArt.BITS[id]
		for i in BITS do
			show.bits[i] = piece(behind, names[(i - 1) % #names + 1])
		end
		for _, name in { "fistLow", "fistMid", "fistHigh" } do
			show.fists[name] = piece(behind, name, Vector2.new(0.5, 1))
		end
	end
	scene.show, scene.bought, scene.boughtAt = show, id, os.clock()
	if not scene.runner and RunService:IsClient() then -- Reduced Motion has none
		scene.runner = RunService.RenderStepped:Connect(function()
			frame(scene, STILL, true)
		end)
	end
end

-- Where the page's clock starts as it opens: at the bell the first time, after the opening from then on.
function ShopScene.start(scene: Scene): number
	local t = if scene.played then STILL else 0
	scene.played = true
	return t
end

-- Keeps the room alive while the page shows, or stops it. Under Reduced Motion the lockers just stand open.
function ShopScene.run(scene: Scene, on: boolean)
	ShopScene.hush(scene)
	if scene.runner then
		scene.runner:Disconnect()
		scene.runner = nil
	end
	if not on then
		return
	elseif MenuMotion.reduced or not RunService:IsClient() then -- RenderStepped only exists there; specs run on a server
		scene.pickedAt = 0
		ShopScene.step(scene, STILL, true)
		return
	end
	local t = ShopScene.start(scene)
	scene.started, scene.pickedAt = os.clock() - t, 0
	ShopScene.step(scene, t, false)
	local rings = t < HIT -- the opening, once a visit
	scene.runner = RunService.RenderStepped:Connect(function()
		local now = os.clock() - scene.started
		if rings and now >= HIT then
			rings = false
			Sfx.play("ShopBell") -- the frame his hand lands on the bell
		end
		frame(scene, now, false)
	end)
end

return ShopScene
