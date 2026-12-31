--!strict
-- The shop's room (#451): lockers on the cafeteria's counter and Capy at the bell, one Blender scene cut into layers
-- (ShopArt). Everything stands in scene units, x right and z up from the counter's foot (ShopModel.layout).
-- `step` puts every piece where it belongs `t` seconds after the page opened, so a step far along with nothing swaying
-- is the still picture Reduced Motion gets.
-- Spec: tests/unit/client/ui/Shop/ShopScene.spec.luau

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local MenuMotion = require(script.Parent.Parent.MainMenu.MenuMotion)
local ShopArt = require(script.Parent.ShopArt)
local ShopModel = require(script.Parent.ShopModel)

local ShopScene = {}

ShopScene.SIZE = Vector2.new(30, 17) -- the stage: x from -15 to 15, z from -4 to 13
local LEFT, HIGH = -15, 13

-- The opening: he taps the bell, the lockers pop open, the items jump up. All of it within a second.
local STILL = 60 -- s: long after everything has landed
local HIT = 0.06 -- s his hand lands on the bell, and stays there
local DING_END = 0.38
local DOOR_AT = { 0.08, 0.08, 0.14, 0.2 } -- s each of ShopArt.DOORS starts to open
local DOOR_TIME = 0.36
local ITEM_AT: { [string]: number } = { PopQuiz = 0.15, BigCheese = 0.21, Toasted = 0.27 }
local CALM: { [string]: number } = { PopQuiz = 4.5, BigCheese = 1.9, Toasted = 4.5 } -- how fast a jump dies down
local KERNEL_AT = 0.18
local KERNELS = 5

type Piece = { image: ImageLabel, cell: ShopArt.Cell, anchor: Vector2 }

export type Scene = {
	window: Frame, -- as wide as the screen: the room ends there
	stage: Frame,
	poses: { Piece }, -- Capy: his hand over the bell, and on it
	bell: Piece,
	ding: Piece, -- the strokes round it as it rings
	doors: { { shut: Piece, leaf: Piece } },
	items: { [string]: Piece },
	kernels: { Piece },
	lamp: Piece,
	rim: Frame, -- round the picked item's locker
	rimLines: { UIStroke },
	picked: string,
	pickedAt: number, -- s after the page opened; before the show for the item picked from the start
	started: number,
	played: boolean, -- the opening, once a visit
	runner: RBXScriptConnection?,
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
	local cell, hung = ShopArt.CELLS[name], anchor or Vector2.new(0.5, 0.5)
	local image = Instance.new("ImageLabel")
	image.Name = name
	image.BackgroundTransparency = 1
	image.Image = ShopArt.SHEETS[cell.sheet]
	image.ImageRectOffset, image.ImageRectSize = cell.px, cell.size
	image.AnchorPoint = hung
	image.Active = false
	image.Parent = stage
	return { image = image, cell = cell, anchor = hung }
end

-- Draws it `dx`, `dz` units from its place, `wide` and `tall` times its size. Turned edge on, it is gone.
local function draw(p: Piece, dx: number, dz: number, wide: number, tall: number, degrees: number?)
	local cell = p.cell
	p.image.Visible = wide > 0.02 and tall > 0.02
	p.image.Position = spot(cell.x + (p.anchor.X - 0.5) * cell.w + dx, cell.z - (p.anchor.Y - 0.5) * cell.h + dz)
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

	local items: { [string]: Piece } = {}
	for _, item in ShopModel.ITEMS do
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
		kernels = kernels,
		lamp = lamp,
		rim = rim,
		rimLines = rimLines,
		picked = "",
		pickedAt = 0,
		started = os.clock(),
		played = false,
		runner = nil,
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

-- Everything `t` seconds after the page opened. `still`: nothing sways.
function ShopScene.step(scene: Scene, t: number, still: boolean)
	local function sway(seconds: number, shift: number): number
		return if still then 0 else math.sin(t * 2 * math.pi / seconds + shift)
	end

	local pose = if t < HIT then 1 else 2
	for i, p in scene.poses do
		draw(p, 0, 0, 1, 1 + 0.006 * sway(2.6, 0))
		p.image.Visible = i == pose
	end
	local rung = math.max(t - HIT, 0)
	local ring = if rung > 0 then math.exp(-7 * rung) * math.cos(42 * rung) else 0
	draw(scene.bell, 0, 0, 1 + 0.05 * ring, 1 - 0.07 * ring)
	local ding = if rung > 0 and t < DING_END then 0.7 + 0.3 * math.min(rung / 0.1, 1) else 0
	draw(scene.ding, 0, 0, ding, ding)
	for i, door in scene.doors do
		drawDoor(door, overshoot((t - DOOR_AT[i]) / DOOR_TIME))
	end
	for id, p in scene.items do -- each sits on a spring: pressed down behind its door, it jumps up and settles
		local from = if id == scene.picked then math.max(ITEM_AT[id], scene.pickedAt) else ITEM_AT[id]
		local u = math.max(t - from, 0) / 0.2
		local tall = 1 - 0.3 * math.exp(-CALM[id] * u) * math.cos(5.2 * u) + 0.01 * sway(2.8, #id)
		draw(p, 0, 0, 1 + (1 - tall) * 0.35, tall, 1.5 * sway(4.4, #id))
	end
	local bucket = scene.items.PopQuiz.cell
	local from = if scene.picked == "PopQuiz" then math.max(KERNEL_AT, scene.pickedAt) else KERNEL_AT
	for i, p in scene.kernels do -- out of the bucket, up over their places and down to them
		local u = math.clamp((t - from - 0.03 * i) / 0.42, 0, 1)
		local left = (1 - u) ^ 3
		local dx, dz = (bucket.x - p.cell.x) * left, (bucket.z - p.cell.z) * left
		local size = math.min(1, u * 2)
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

-- Where the page's clock starts as it opens: at the bell the first time, after the opening from then on.
function ShopScene.start(scene: Scene): number
	local t = if scene.played then STILL else 0
	scene.played = true
	return t
end

-- Keeps the room alive while the page shows, or stops it. Under Reduced Motion the lockers just stand open.
function ShopScene.run(scene: Scene, on: boolean)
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
	scene.runner = RunService.RenderStepped:Connect(function()
		ShopScene.step(scene, os.clock() - scene.started, false)
	end)
end

return ShopScene
