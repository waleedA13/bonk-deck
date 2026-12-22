--!strict
-- Headshot pop on the victim's head (#115): Astra's BONK! sticker slaps on above the Head part, and for the shooter
-- the damage number rises beside it. World space (a BillboardGui on the Head), so the shooter and anyone watching or
-- clipping it see it; the victim never does (HitFeel.plan). It never gives away a head behind cover: not AlwaysOnTop,
-- and nothing is drawn when a wall hides the head at the hit, because the sticker floats above the head and would
-- peek over that wall.
-- Cheap by construction: a fixed pool of POOL billboards (one image and one text label each, no particles), one per
-- target (a repeat restarts it), gone past MAX_DISTANCE. The sticker's on-screen height is set once per hit so it
-- reads from point blank to across the map (stickerHeight). Reduce Motion keeps the sticker, number, tints and fades
-- but drops every scale, rotation and rise.
-- Look and timing: ChatGPT 6.3 Astra's sheet, vault Design/Bonk Deck Headshot Feedback (I-115).md. Positions in the
-- sheet are in H (the sticker's resting height in px), positive y down, from the canvas origin.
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
-- Uploaded bonk_sticker.png id (white BONK! on a starburst, ink outline; 512x256). Empty: no sticker is drawn.
HeadshotFx.STICKER_IMAGE = "rbxassetid://99250917215176"
HeadshotFx.STICKER_STUDS = 1.5 -- the sticker's nominal height in the world (3 x 1.5 studs)
HeadshotFx.MIN_HEIGHT = 64 -- px: the sticker's on-screen height is clamped to this range
HeadshotFx.MAX_HEIGHT = 84
HeadshotFx.HEAD_GAP = 0.18 -- studs from the top of the head to the canvas origin
HeadshotFx.MAX_DISTANCE = 130 -- studs
HeadshotFx.INSIDE = 1.5 -- studs: a camera this close to the head is looking out of it
HeadshotFx.LIFE = 0.74 -- s, the sticker's whole cue (the number's is 0.66)
HeadshotFx.SHORT_SCREEN = 500 -- px: views shorter than this (phones) use the beside and badge layouts
HeadshotFx.RING_PX = 108 -- the shooter's headshot ring at rest (HitFeedback); the sticker rises clear of it
HeadshotFx.RING_REACH = 0.511 -- the ring picture's longest spike from its middle, as a share of its size
HeadshotFx.RING_GAP = 4 -- px kept free between the ring and the round timer
HeadshotFx.RING_MIN = 48 -- px: smaller than this the ring can't be read

-- The sticker's resting height in px for a head `depth` studs in front of a camera with a `viewportY` px tall view
-- and `fov` degrees of vertical field of view: STICKER_STUDS at its real projected size, clamped to MIN..MAX.
function HeadshotFx.stickerHeight(viewportY: number, depth: number, fov: number): number
	if not (depth > 0) or depth == math.huge then
		return HeadshotFx.MIN_HEIGHT
	end
	local perStud = viewportY / (2 * depth * math.tan(math.rad(fov) / 2))
	return math.clamp(
		math.floor(HeadshotFx.STICKER_STUDS * perStud + 0.5),
		HeadshotFx.MIN_HEIGHT,
		HeadshotFx.MAX_HEIGHT
	)
end

-- How far right of the head your own sticker's centre sits, in px, for a `viewportY` px tall view: 0 is over the
-- head. On a phone the round timer is right above the crosshair, so the sticker goes beside the ring instead.
function HeadshotFx.besideOffset(viewportY: number, h: number, mine: boolean, ringPop: number): number
	if not mine or viewportY >= HeadshotFx.SHORT_SCREEN then
		return 0
	end
	return HeadshotFx.RING_PX * ringPop / 2 + 6 + h
end

-- The shooter's ring for `room` px between the crosshair and the bottom of the round timer, and the weapon's `pop`:
-- its size, and the scales it starts and ends at. With room it pops in big like the X; on a phone it is smaller and
-- pops up from below its size instead, so its spikes never touch the timer.
function HeadshotFx.ringFit(room: number, pop: number): (number, number, number)
	local grow = 1.13
	if room - HeadshotFx.RING_GAP >= HeadshotFx.RING_REACH * HeadshotFx.RING_PX * math.max(pop, grow) then
		return HeadshotFx.RING_PX, pop, grow
	end
	-- 1.02: the pop's overshoot past its resting size
	local size = math.floor((room - HeadshotFx.RING_GAP) / (HeadshotFx.RING_REACH * 1.02))
	return math.clamp(size, HeadshotFx.RING_MIN, HeadshotFx.RING_PX), 0.8, 1
end

type Slot = {
	gui: BillboardGui,
	sticker: ImageLabel,
	stickerScale: UIScale,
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
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.ClipsDescendants = false
	gui.MaxDistance = HeadshotFx.MAX_DISTANCE
	gui.ResetOnSpawn = false
	gui.Enabled = false

	local sticker = Instance.new("ImageLabel")
	sticker.Name = "Sticker"
	sticker.BackgroundTransparency = 1
	sticker.AnchorPoint = Vector2.new(0.5, 0.5)
	sticker.Image = HeadshotFx.STICKER_IMAGE
	sticker.ImageColor3 = UiStyle.Colors.Text -- white keeps the art's own white, grey and ink
	local stickerScale = Instance.new("UIScale")
	stickerScale.Parent = sticker
	sticker.Parent = gui

	local number = Instance.new("TextLabel")
	number.Name = "Number"
	number.BackgroundTransparency = 1
	number.AnchorPoint = Vector2.new(0.5, 0.5)
	number.FontFace = UiStyle.Font
	number.TextColor3 = UiStyle.Colors.Action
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

	gui.Parent = parent
	return {
		gui = gui,
		sticker = sticker,
		stickerScale = stickerScale,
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
-- shortcut: checked at the hit only, so a target who ducks after it keeps the sticker for up to LIFE; check again
-- while it shows if players use that.
local function hidden(camera: Camera, head: BasePart, character: Model): boolean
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
	if (head.Position - from).Magnitude < HeadshotFx.INSIDE then
		return true
	end
	return Workspace:Raycast(from, head.Position - from, params) ~= nil
end

local S, D = Enum.EasingStyle, Enum.EasingDirection

-- Pops BONK! (and `number`, the shooter's damage text) above `character`'s Head. `mine`: the local player landed
-- it, so the sticker rises clear of their own headshot ring. Returns false when nothing was drawn.
function HeadshotFx.play(character: Model, number: string?, mine: boolean, ringPop: number?): boolean
	local head = character:FindFirstChild("Head")
	local camera = Workspace.CurrentCamera
	if HeadshotFx.STICKER_IMAGE == "" or not (head and head:IsA("BasePart")) or camera == nil then
		return false
	end
	local depth = (head.Position - camera.CFrame.Position):Dot(camera.CFrame.LookVector)
	local distance = (head.Position - camera.CFrame.Position).Magnitude
	if depth <= 0 or distance > HeadshotFx.MAX_DISTANCE then
		return false -- behind the camera or out of range: nobody would see it
	end
	if hidden(camera, head, character) then
		return false
	end
	local still = GuiService.ReducedMotionEnabled
	local viewportY = camera.ViewportSize.Y
	local h = HeadshotFx.stickerHeight(viewportY, depth, camera.FieldOfView)
	local perStud = viewportY / (2 * depth * math.tan(math.rad(camera.FieldOfView) / 2))
	local top = head.Size.Y / 2 + HeadshotFx.HEAD_GAP -- the drawn head, after any Melon Head growth

	local slot = slotFor(character)
	slot.token += 1
	slot.target = character
	slot.usedAt = os.clock()
	local token = slot.token
	-- A running exit would fade out the new sticker too: it overwrites the values set below.
	for _, tween in slot.tweens do
		tween:Cancel()
	end
	table.clear(slot.tweens)
	local gui = slot.gui
	gui.Adornee = head
	gui.StudsOffsetWorldSpace = Vector3.new(0, top, 0)
	gui.Size = UDim2.fromOffset(12 * h, 4 * h) -- room for the sticker and number beside the ring
	-- The shooter's ring sits on the crosshair, right over a head they just hit: lift the pair above it.
	local pop = if still then 1 else (ringPop or 1)
	local beside = HeadshotFx.besideOffset(viewportY, h, mine, pop)
	local lift = if mine and beside == 0 then math.max(0, HeadshotFx.RING_PX * pop / 2 + 6 - top * perStud) else 0
	local ox, oy = 6 * h + beside, 2 * h - lift
	local function at(x: number, y: number): UDim2
		return UDim2.fromOffset(ox + x, oy + y * h)
	end

	local sticker = slot.sticker
	sticker.Size = UDim2.fromOffset(2 * h, h)
	sticker.Position = at(0, -0.74)
	sticker.ImageTransparency = 0
	sticker.Rotation = if still then 0 else -8
	slot.stickerScale.Scale = if still then 1 else 0.68
	local exit: { [string]: any } = { ImageTransparency = 1 }
	if not still then
		exit.Rotation = 3
		exit.Position = at(0, -0.86)
		run(slot, token, sticker, {
			{ at = 0, length = 0.09, style = S.Cubic, direction = D.Out, goal = { Rotation = 4 } },
			{ at = 0.09, length = 0.07, style = S.Sine, direction = D.InOut, goal = { Rotation = -3 } },
			{ at = 0.16, length = 0.07, style = S.Sine, direction = D.Out, goal = { Rotation = 0 } },
		})
		run(slot, token, slot.stickerScale, {
			{ at = 0, length = 0.09, style = S.Cubic, direction = D.Out, goal = { Scale = 1.12 } },
			{ at = 0.09, length = 0.07, style = S.Sine, direction = D.InOut, goal = { Scale = 0.98 } },
			{ at = 0.16, length = 0.07, style = S.Sine, direction = D.Out, goal = { Scale = 1 } },
			{ at = 0.59, length = 0.15, style = S.Quad, direction = D.In, goal = { Scale = 0.86 } },
		})
	end
	run(slot, token, sticker, { { at = 0.59, length = 0.15, style = S.Quad, direction = D.In, goal = exit } })

	local label = slot.number
	label.Visible = number ~= nil
	if number then
		local stroke = if h < 76 then 3 else 4
		local size = math.floor(0.54 * h + 0.5)
		label.Text = number
		label.TextSize = size
		label.TextTransparency = 0
		slot.numberStroke.Thickness = stroke
		slot.numberStroke.Transparency = 0
		local width = TextService:GetTextSize(number, size, Enum.Font.FredokaOne, Vector2.new(1000, 1000)).X
			+ 2 * stroke
			+ 4
		label.Size = UDim2.fromOffset(width, size + 2 * stroke)
		-- Right of the sticker, with a gap that holds at both labels' biggest pop.
		local x = 1.22 * h + 6 + 1.12 * width / 2
		local fade = { TextTransparency = 1 }
		if still then
			label.Position = at(x, -0.74)
			slot.numberScale.Scale = 1
		else
			label.Position = at(x, -0.2)
			slot.numberScale.Scale = 0.8
			run(slot, token, label, {
				{ at = 0, length = 0.08, style = S.Quad, direction = D.Out, goal = { Position = at(x, -0.47) } },
				{ at = 0.08, length = 0.08, style = S.Sine, direction = D.Out, goal = { Position = at(x, -0.59) } },
				{ at = 0.16, length = 0.34, style = S.Linear, direction = D.In, goal = { Position = at(x, -0.9) } },
				{ at = 0.5, length = 0.16, style = S.Quad, direction = D.In, goal = { Position = at(x, -1.04) } },
			})
			run(slot, token, slot.numberScale, {
				{ at = 0, length = 0.08, style = S.Quad, direction = D.Out, goal = { Scale = 1.12 } },
				{ at = 0.08, length = 0.08, style = S.Sine, direction = D.Out, goal = { Scale = 1 } },
			})
		end
		run(slot, token, label, { { at = 0.5, length = 0.16, style = S.Quad, direction = D.In, goal = fade } })
		run(slot, token, slot.numberStroke, {
			{ at = 0.5, length = 0.16, style = S.Quad, direction = D.In, goal = { Transparency = 1 } },
		})
	end

	gui.Enabled = true
	task.delay(HeadshotFx.LIFE, function()
		if slot.token == token then
			gui.Enabled = false
			slot.target = nil
		end
	end)
	return true
end

-- The big burst behind `character`'s Head (CombatFx's Headshot recipe), for the shooter (`mine`) and onlookers.
-- Never for a head behind cover: it is wide enough to show round the edge. An onlooker's burst more than 60 degrees
-- off the view is skipped: nobody sees it, and it would use up the flash limit your own next headshot needs.
-- Returns whether it played.
function HeadshotFx.burst(character: Model, mine: boolean): boolean
	local head = character:FindFirstChild("Head")
	local camera = Workspace.CurrentCamera
	if not (head and head:IsA("BasePart")) or camera == nil or hidden(camera, head, character) then
		return false
	end
	if not mine and (head.Position - camera.CFrame.Position).Unit:Dot(camera.CFrame.LookVector) < 0.5 then
		return false
	end
	return CombatFx.playHeadshot(head.Position, mine, camera.CFrame.Position, GuiService.ReducedMotionEnabled)
end

function HeadshotFx.reset()
	local f = folder
	if f then
		f:Destroy()
	end
	folder = nil
	table.clear(slots)
end

return HeadshotFx
