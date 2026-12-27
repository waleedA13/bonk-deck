--!strict
-- Headshot feedback on the victim's head (#115): hot sparks shoot up off it (CombatFx's Headshot recipe) for the shooter
-- and anyone watching or clipping it, and the shooter's damage number pops beside it, yellow. The victim never sees
-- either (HitFeel.plan). A body hit shows its number in the same place, smaller and white (#311). Nothing is drawn on a
-- head a wall hides at the hit, so it never gives away who is behind cover: a body hit's number then stays where it landed.
-- Sized once per hit to read from point blank to across the map without filling the screen (sparkScale, MIN_TEXT to
-- MAX_TEXT). The numbers are a fixed pool of POOL billboards, one per target (a repeat restarts it). Reduce Motion: one
-- still star instead of the sparks, and a number that only fades.
-- Look: vault Design/Bonk Deck Headshot Feedback (I-115).md.
-- Spec: tests/unit/client/vfx/HeadshotFx.spec.luau

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local CombatFx = require(script.Parent.CombatFx)

local HeadshotFx = {}

HeadshotFx.FOLDER_NAME = "BonkHeadshotFx"
HeadshotFx.POOL = 3 -- billboards; a fourth target at once takes the oldest one's
HeadshotFx.MIN_TEXT = 35 -- px: the number's height on screen is clamped to this range
HeadshotFx.MAX_TEXT = 45
HeadshotFx.BODY_TEXT = 0.7 -- times that for a body hit's number (#311)
HeadshotFx.MAX_DISTANCE = 220 -- studs, as far as the longest gun reaches
HeadshotFx.INSIDE = 1.5 -- studs: a camera this close to the head is looking out of it
HeadshotFx.SHORT_SCREEN = 500 -- px: views shorter than this (phones) get the wide sparks and the badge's own place
HeadshotFx.LIFE = 0.66 -- s, the number's whole cue
-- How far the longest spark may reach on screen, as a share of the view's height. The least, before SPARK_SIZE, is for
-- your own hits, so they show past the X from across the map.
HeadshotFx.SPARK_SIZE = 1.5 -- times life size: compared in Studio at 15, 40 and 107 studs, life size looked thin
HeadshotFx.SPARK_MAX = 0.32
HeadshotFx.SPARK_MIN = 0.165
HeadshotFx.SPARK_MIN_PX = 80 -- the least stops growing here: the X is no bigger on a tall screen
-- On a short screen (seen on the Galaxy A06): the sparks above were as big at 35 studs as at 12 and hid the target.
HeadshotFx.SHORT_SPARK_SIZE = 1.2
HeadshotFx.SHORT_SPARK_MIN = 0.12

-- Pixels a stud covers `depth` studs in front of the camera.
local function pxPerStud(viewportY: number, depth: number, fov: number): number
	return viewportY / (2 * depth * math.tan(math.rad(fov) / 2))
end

-- How many times bigger than life to draw the sparks, so they never fill the screen up close and, for your own hits
-- (`mine`), always show from across the map. In between, and for hits you only watch, they are SPARK_SIZE (or
-- SHORT_SPARK_SIZE).
function HeadshotFx.sparkScale(viewportY: number, depth: number, fov: number, mine: boolean): number
	if not (depth > 0 and viewportY > 0) or depth == math.huge then
		return 1
	end
	local px = CombatFx.SPARK_REACH * pxPerStud(viewportY, depth, fov)
	local short = viewportY < HeadshotFx.SHORT_SCREEN
	local size = if short then HeadshotFx.SHORT_SPARK_SIZE else HeadshotFx.SPARK_SIZE
	local share = if short then HeadshotFx.SHORT_SPARK_MIN else HeadshotFx.SPARK_MIN
	local least = if mine then math.min(share * viewportY, HeadshotFx.SPARK_MIN_PX) else 0
	return math.min(math.max(px, least) * size, HeadshotFx.SPARK_MAX * viewportY) / px
end

type Slot = {
	gui: BillboardGui,
	spot: Attachment, -- where the head was last seen, or a body hit landed
	number: TextLabel,
	numberScale: UIScale,
	numberStroke: UIStroke,
	target: Model?,
	token: number,
	tweens: { Tween },
	usedAt: number,
}

local slots: { Slot } = {}
local folder: Folder? = nil

local function newSlot(parent: Folder, i: number): Slot
	local gui = Instance.new("BillboardGui")
	gui.Name = `Headshot{i}`
	-- In the world, the held gun and any cover beside the target hid the number. It stops where the head was last seen, so
	-- it gives nobody behind solid cover away. (Studio's captures leave out what is drawn on top.)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.ClipsDescendants = false
	gui.MaxDistance = HeadshotFx.MAX_DISTANCE
	gui.ResetOnSpawn = false
	gui.Enabled = false

	local number = Instance.new("TextLabel")
	number.Name = "Number"
	number.BackgroundTransparency = 1
	number.AnchorPoint = Vector2.new(0.5, 0.5)
	number.FontFace = UiStyle.Font
	number.TextScaled = false
	number.TextWrapped = false
	number.AutoLocalize = false -- a number reads in any language (Lucas)
	local stroke = Instance.new("UIStroke")
	stroke.Color = UiStyle.Colors.Ink
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = number
	local numberScale = Instance.new("UIScale")
	numberScale.Parent = number
	number.Parent = gui

	local spot = Instance.new("Attachment")
	spot.Name = `HeadshotSpot{i}`
	spot.Parent = Workspace.Terrain
	gui.Adornee = spot

	gui.Parent = parent
	return {
		gui = gui,
		spot = spot,
		number = number,
		numberScale = numberScale,
		numberStroke = stroke,
		target = nil,
		token = 0,
		tweens = {},
		usedAt = -math.huge,
	}
end

local function pool(): { Slot }
	local f = folder
	if f and f.Parent and #slots == HeadshotFx.POOL then
		return slots
	end
	HeadshotFx.reset()
	local made = Instance.new("Folder")
	made.Name = HeadshotFx.FOLDER_NAME
	made.Parent = Workspace
	folder = made
	for i = 1, HeadshotFx.POOL do
		table.insert(slots, newSlot(made, i))
	end
	return slots
end

-- The slot already on `character` (a repeat restarts it), else the one used longest ago.
local function slotFor(character: Model): Slot
	local oldest: Slot? = nil
	for _, slot in pool() do
		if slot.target == character then
			return slot
		end
		if oldest == nil or slot.usedAt < oldest.usedAt then
			oldest = slot
		end
	end
	return oldest :: Slot
end

type Step = {
	at: number,
	length: number,
	style: Enum.EasingStyle,
	direction: Enum.EasingDirection,
	goal: { [string]: any },
}

-- Plays `steps` on `instance` at their start times, unless the slot has moved on to a newer hit.
local function run(slot: Slot, token: number, instance: Instance, steps: { Step })
	for _, step in steps do
		task.delay(step.at, function()
			if slot.token == token then
				local info = TweenInfo.new(step.length, step.style, step.direction)
				local tween = TweenService:Create(instance, info, step.goal)
				table.insert(slot.tweens, tween)
				tween:Play()
			end
		end)
	end
end

-- Whether the head shouldn't be decorated: the camera is inside it (you are spectating that player, so the effect
-- would sit in your face), or anything solid but a fighter stands in between.
local function hidden(camera: Camera, at: Vector3, character: Model): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params:AddToFilter(character)
	local bots = Workspace:FindFirstChild("Bots")
	if bots then
		params:AddToFilter(bots)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			params:AddToFilter(player.Character)
		end
	end
	local from = camera.CFrame.Position
	if (at - from).Magnitude < HeadshotFx.INSIDE then
		return true
	end
	return Workspace:Raycast(from, at - from, params) ~= nil
end

local S, D = Enum.EasingStyle, Enum.EasingDirection

-- Where the number stands: how many px right of the head's middle it starts, and how many text heights below that middle
-- it settles. `head`: the head's width and `reach`: the longest spark's, in px. `wide`: the sparks fly out to the sides
-- (short screens). It starts past them there, under the player row and over the held gun.
function HeadshotFx.numberSpot(head: number, reach: number, wide: boolean): (number, number)
	local edge = math.max(head / 2, 26)
	if wide then
		return math.max(edge, reach) + 8, 0.4
	end
	return edge + 8, 0
end

-- Pops `number`, the shooter's damage text, just right of `character`'s Head. `body`: not a headshot,
-- which landed at `landed`. Returns whether it shows.
function HeadshotFx.number(character: Model, number: string, body: boolean?, landed: Vector3?): boolean
	local head = character:FindFirstChild("Head")
	local camera = Workspace.CurrentCamera
	if not (head and head:IsA("BasePart")) or camera == nil then
		return false
	end
	-- On a phone a body hit's number stands as high as the hit: beside the head it would be behind the player row.
	local top = if body and landed and camera.ViewportSize.Y < HeadshotFx.SHORT_SCREEN then landed.Y else math.huge
	local function beside(): Vector3
		local at = head.Position
		return Vector3.new(at.X, math.min(at.Y, top), at.Z)
	end
	local position = beside()
	if hidden(camera, head.Position, character) then
		if not (body and landed) or hidden(camera, landed, character) then
			return false
		end
		position = landed
	end
	local away = position - camera.CFrame.Position
	local depth = away:Dot(camera.CFrame.LookVector)
	if depth <= 0 or away.Magnitude > HeadshotFx.MAX_DISTANCE then
		return false
	end
	local still = GuiService.ReducedMotionEnabled
	local perStud = pxPerStud(camera.ViewportSize.Y, depth, camera.FieldOfView)
	local size = math.clamp(math.floor(0.8 * perStud + 0.5), HeadshotFx.MIN_TEXT, HeadshotFx.MAX_TEXT)
	if body then
		size = math.floor(HeadshotFx.BODY_TEXT * size)
	end

	local slot = slotFor(character)
	slot.token += 1
	slot.target = character
	slot.usedAt = os.clock()
	local token = slot.token
	-- A running exit would fade out the new number too: it overwrites the values set below.
	for _, tween in slot.tweens do
		tween:Cancel()
	end
	table.clear(slot.tweens)

	local label = slot.number
	local stroke = if size < 41 then 3 else 4
	label.Text = number
	label.TextSize = size
	label.TextTransparency = 0
	label.TextColor3 = if body then UiStyle.Colors.Text else UiStyle.Colors.Action
	slot.numberStroke.Thickness = stroke
	slot.numberStroke.Transparency = 0
	local width = TextService:GetTextSize(number, size, Enum.Font.FredokaOne, Vector2.new(1000, 1000)).X
		+ 2 * stroke
		+ 4
	label.Size = UDim2.fromOffset(width, size + 2 * stroke)
	-- Clear of the drawn head (after any Melon Head growth) and of the X on it, also at the number's biggest pop.
	local height = camera.ViewportSize.Y
	local reach = HeadshotFx.sparkScale(height, depth, camera.FieldOfView, true) * CombatFx.SPARK_REACH * perStud
	local wide = not body and not still and height < HeadshotFx.SHORT_SCREEN -- a body hit has no sparks
	local start, low = HeadshotFx.numberSpot(head.Size.X * perStud, reach, wide)
	local x = start + 1.12 * width / 2
	local function at(y: number): UDim2
		return UDim2.new(0.5, x, 0.5, (y + low) * size)
	end
	slot.gui.Size = UDim2.fromOffset(2 * (x + width), 4 * size)

	if still then
		label.Position = at(0)
		slot.numberScale.Scale = 1
	else
		label.Position = at(0.4)
		slot.numberScale.Scale = 0.8
		run(slot, token, label, {
			{ at = 0, length = 0.08, style = S.Quad, direction = D.Out, goal = { Position = at(0.1) } },
			{ at = 0.08, length = 0.08, style = S.Sine, direction = D.Out, goal = { Position = at(0) } },
			{ at = 0.16, length = 0.34, style = S.Linear, direction = D.In, goal = { Position = at(-0.4) } },
			{ at = 0.5, length = 0.16, style = S.Quad, direction = D.In, goal = { Position = at(-0.55) } },
		})
		run(slot, token, slot.numberScale, {
			{ at = 0, length = 0.08, style = S.Quad, direction = D.Out, goal = { Scale = 1.12 } },
			{ at = 0.08, length = 0.08, style = S.Sine, direction = D.Out, goal = { Scale = 1 } },
		})
	end
	run(slot, token, label, {
		{ at = 0.5, length = 0.16, style = S.Quad, direction = D.In, goal = { TextTransparency = 1 } },
	})
	run(slot, token, slot.numberStroke, {
		{ at = 0.5, length = 0.16, style = S.Quad, direction = D.In, goal = { Transparency = 1 } },
	})

	slot.spot.WorldPosition = position
	slot.gui.Enabled = true
	task.spawn(function()
		while slot.token == token and slot.gui.Enabled and not hidden(camera, head.Position, character) do
			slot.spot.WorldPosition = beside()
			task.wait()
		end
	end)
	task.delay(HeadshotFx.LIFE, function()
		if slot.token == token then
			slot.gui.Enabled = false
			slot.target = nil
		end
	end)
	return true
end

-- Shoots the sparks (CombatFx's Headshot recipe) up off `character`'s Head, for the shooter (`mine`) and onlookers. Never
-- for a head behind cover: they would give away where a player hides. Returns whether they played.
function HeadshotFx.sparks(character: Model, mine: boolean): boolean
	local head = character:FindFirstChild("Head")
	local camera = Workspace.CurrentCamera
	if not (head and head:IsA("BasePart")) or camera == nil or hidden(camera, head.Position, character) then
		return false
	end
	local from = camera.CFrame.Position
	local depth = (head.Position - from):Dot(camera.CFrame.LookVector)
	local height = camera.ViewportSize.Y
	local scale = HeadshotFx.sparkScale(height, depth, camera.FieldOfView, mine)
	local top = head.Position + Vector3.new(0, 0.4 * head.Size.Y, 0) -- just under the crown, so the star overlaps it
	local wide = height < HeadshotFx.SHORT_SCREEN
	return CombatFx.playHeadshot(top, mine, from, GuiService.ReducedMotionEnabled, scale, wide)
end

function HeadshotFx.reset()
	local f = folder
	if f then
		f:Destroy()
	end
	folder = nil
	for _, slot in slots do
		slot.token += 1 -- ends its loop
		slot.spot:Destroy()
	end
	table.clear(slots)
end

return HeadshotFx
