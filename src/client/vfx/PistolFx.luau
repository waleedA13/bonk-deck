--!strict
-- The starter pistol's look (#178, client only): the smallest hit of the three weapons, agreed with feel on the issue.
--   hit:    a teal star and 2 chips where the shot landed (CombatFx.playHit sends pistol hits here)
--   muzzle: a small star, then a thin ring and 2 foam flecks, on the gun's own Muzzle attachment (your shots only)
--   dart:   the foam dart ShotVisuals flies, with one short ribbon behind it
-- The star, ring and chips are drawn in screen pixels, so a hit 130 studs away is as easy to see as one up close, on the
-- smallest phone too. Reduced Motion: one still star, no ring, chips or ribbon.
-- Cheap: small fixed pools, no particles, and one RenderStepped connection that only lives while something shows.
-- Spec: tests/unit/client/vfx/PistolFx.spec.luau

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local VfxBudget = require(script.Parent.VfxBudget)

local PistolFx = {}

PistolFx.WEAPON = "StarterPistol"
PistolFx.FOLDER_NAME = "BonkPistolFx"
PistolFx.TEAL = Color3.fromHex("#2EC4B6") -- the pistol's own slide colour (#176)

-- Pixels on an 844 x 390 phone; a taller screen draws them bigger by the same ratio (pixelScale).
local REFERENCE_HEIGHT = 390
PistolFx.HIT_SECONDS = 0.09
PistolFx.HIT_STAR = 14
PistolFx.CHIPS = 2
PistolFx.MUZZLE_STAR = 16
PistolFx.MUZZLE_STAR_SECONDS = 0.033
PistolFx.MUZZLE_SECONDS = 0.083
PistolFx.FLECKS = 2
PistolFx.HIT_POOL = 4 -- 3 shots a second at 90 ms each: four at once is a whole lobby of pistols
local MUZZLE_POOL = 1 -- only your own, and it is over long before your next shot
local MUZZLE_NEARER = 0.75 -- the pop is drawn at this share of the muzzle's distance (clearOfGun)
local CANVAS = 64 -- px, room for the ring and the flying chips

PistolFx.DART_SECONDS = 0.06 -- the ribbon's life
local DART_WIDTH = 0.3 -- studs: about 4 px at 20 studs on the phone
local DART_RIBBON = 2.3 -- studs: 32 px long at the same distance
local DART_SIZE = Vector3.new(0.37, 0.37, 1.15) -- #176's dart, for places without the model

export type Look = {
	star: number?, -- px across
	chips: number?, -- px from the middle
	ring: number?, -- px across
}

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

function PistolFx.isPistol(weaponId: any): boolean
	return weaponId == PistolFx.WEAPON
end

function PistolFx.pixelScale(viewportHeight: number): number
	return math.max(1, viewportHeight / REFERENCE_HEIGHT)
end

-- What a hit looks like `t` seconds in; nil once it is over.
function PistolFx.hitAt(t: number, still: boolean): Look?
	if t >= PistolFx.HIT_SECONDS then
		return nil
	end
	return { star = PistolFx.HIT_STAR, chips = if still then nil else lerp(10, 18, t / PistolFx.HIT_SECONDS) }
end

-- The same for the muzzle pop. Reduced Motion holds the star for the whole pop instead of a two-frame blink.
function PistolFx.muzzleAt(t: number, still: boolean): Look?
	if t >= PistolFx.MUZZLE_SECONDS then
		return nil
	elseif still or t < PistolFx.MUZZLE_STAR_SECONDS then
		return { star = PistolFx.MUZZLE_STAR }
	end
	local ringSeconds = PistolFx.MUZZLE_SECONDS - PistolFx.MUZZLE_STAR_SECONDS
	return { ring = lerp(12, 22, (t - PistolFx.MUZZLE_STAR_SECONDS) / ringSeconds) }
end

-- How far to move the pop toward the camera so the gun never covers it, for a muzzle at `at` in camera space: along the
-- line of sight, so it stays on the muzzle on screen. (AlwaysOnTop can't do it: the engine draws no always-on-top
-- billboard about a stud from the camera, checked in Studio 2026-12-23.)
function PistolFx.clearOfGun(at: Vector3): Vector3
	return at * (MUZZLE_NEARER - 1)
end

type Rig = {
	gui: BillboardGui,
	scale: UIScale,
	star: Frame,
	ring: Frame,
	bits: { Frame }, -- a hit's chips or a muzzle pop's flecks
	at: (number, boolean) -> Look?,
	startedAt: number,
	still: boolean,
}

local WHITE = UiStyle.Colors.Text
local folder: Folder? = nil
local hits: { Rig } = {}
local muzzles: { Rig } = {}
local anchors: { [Rig]: Part } = {}
local connection: RBXScriptConnection? = nil

local function shape(parent: Instance, name: string, size: UDim2, color: Color3, rotation: number, z: number): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(0.5, 0.5)
	f.Size = size
	f.Rotation = rotation
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.ZIndex = z
	f.Parent = parent
	return f
end

local function rounded(f: Frame): Frame
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = f
	return f
end

-- A four-pointed star, in teal with a smaller white one on top (`core`: how much of it is white). Each point tapers in
-- steps: length and width of every sliver, as shares of the star.
local TAPER = { { 1, 0.12 }, { 0.74, 0.22 }, { 0.5, 0.34 } }
local function buildStar(parent: Instance, core: number): Frame
	local star = shape(parent, "Star", UDim2.fromOffset(0, 0), WHITE, 0, 1)
	star.BackgroundTransparency = 1
	for z, layer in { { color = PistolFx.TEAL, by = 1 }, { color = WHITE, by = core } } do
		for _, step in TAPER do
			local long, thin = step[1] * layer.by, step[2] * layer.by
			rounded(shape(star, "Tall", UDim2.fromScale(thin, long), layer.color, 0, z))
			rounded(shape(star, "Wide", UDim2.fromScale(long, thin), layer.color, 0, z))
		end
	end
	return star
end

local function newRig(name: string, parent: Folder): Rig
	local muzzle = name == "Muzzle"
	local gui = Instance.new("BillboardGui")
	gui.Name = name
	gui.Enabled = false
	gui.LightInfluence = 0
	gui.MaxDistance = math.huge
	gui.ResetOnSpawn = false
	gui.AlwaysOnTop = false -- a hit hides behind walls like everything else
	gui.StudsOffset = Vector3.new(0, 0, 0.5) -- toward the camera, out of the body it hit (a muzzle pop: draw)
	local root = Instance.new("Frame")
	root.Name = "Root"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = UDim2.fromOffset(CANVAS, CANVAS)
	root.BackgroundTransparency = 1
	root.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = root

	local ring = rounded(shape(root, "Ring", UDim2.fromOffset(0, 0), WHITE, 0, 1))
	ring.BackgroundTransparency = 1
	local stroke = Instance.new("UIStroke")
	stroke.Color = PistolFx.TEAL
	stroke.Thickness = 1.5
	stroke.Parent = ring

	local bits = {}
	for i = 1, if muzzle then PistolFx.FLECKS else PistolFx.CHIPS do
		-- Chips fly out to the right like the sheet's; flecks go up and to the left, away from the crosshair's side.
		local angle = if muzzle then 200 + 40 * i else -65 + 45 * i
		local bit = shape(root, `Bit{i}`, UDim2.fromOffset(6, 3), if muzzle then WHITE else PistolFx.TEAL, angle, 2)
		if muzzle then
			rounded(bit)
			local edge = Instance.new("UIStroke")
			edge.Color = PistolFx.TEAL
			edge.Parent = bit
		end
		table.insert(bits, bit)
	end

	local rig: Rig = {
		gui = gui,
		scale = scale,
		star = buildStar(root, if muzzle then 0.7 else 0.45),
		ring = ring,
		bits = bits,
		at = if muzzle then PistolFx.muzzleAt else PistolFx.hitAt,
		startedAt = 0,
		still = false,
	}
	if not muzzle then
		local part = Instance.new("Part")
		part.Name = "HitAnchor"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1
		part.Size = Vector3.one * 0.2
		part.Parent = parent
		anchors[rig] = part
		gui.Adornee = part
	end
	gui.Parent = parent
	return rig
end

local function build()
	if folder and folder.Parent then
		return
	end
	PistolFx.reset()
	local created = Instance.new("Folder")
	created.Name = PistolFx.FOLDER_NAME
	for _ = 1, PistolFx.HIT_POOL do
		table.insert(hits, newRig("Hit", created))
	end
	for _ = 1, MUZZLE_POOL do
		table.insert(muzzles, newRig("Muzzle", created))
	end
	created.Parent = Workspace
	folder = created
end

local function draw(rig: Rig, frame: Look)
	local muzzle, camera = rig.gui.Adornee, Workspace.CurrentCamera
	if camera and muzzle and muzzle:IsA("Attachment") then
		rig.gui.StudsOffset = PistolFx.clearOfGun(camera.CFrame:PointToObjectSpace(muzzle.WorldPosition))
	end
	local star, ring = frame.star, frame.ring
	rig.star.Visible = star ~= nil
	if star then
		rig.star.Size = UDim2.fromOffset(star, star)
	end
	rig.ring.Visible = ring ~= nil
	if ring then
		rig.ring.Size = UDim2.fromOffset(ring, ring)
	end
	local out = frame.chips or (if ring then ring / 2 + 4 else nil)
	for _, bit in rig.bits do
		bit.Visible = out ~= nil
		if out then
			local angle = math.rad(bit.Rotation)
			bit.Position = UDim2.new(0.5, math.cos(angle) * out, 0.5, math.sin(angle) * out)
		end
	end
end

-- Moves everything showing to `now` (os.clock) and stops the loop once nothing is left.
function PistolFx.step(now: number)
	local busy = false
	for _, pool in { hits, muzzles } do
		for _, rig in pool do
			if rig.gui.Enabled then
				local frame = rig.at(now - rig.startedAt, rig.still)
				if frame then
					draw(rig, frame)
					busy = true
				else
					rig.gui.Enabled = false
				end
			end
		end
	end
	if not busy and connection then
		connection:Disconnect()
		connection = nil
	end
end

local function play(pool: { Rig }, important: boolean, adornee: Attachment?): Rig?
	local chosen: Rig? = nil
	local oldest = pool[1]
	for _, rig in pool do
		if not rig.gui.Enabled then
			chosen = rig
			break
		elseif rig.startedAt < oldest.startedAt then
			oldest = rig
		end
	end
	local rig = chosen or (if important then oldest else nil)
	if rig == nil then
		return nil
	end
	local camera = Workspace.CurrentCamera
	local by = PistolFx.pixelScale(if camera then camera.ViewportSize.Y else REFERENCE_HEIGHT)
	rig.scale.Scale = by
	rig.gui.Size = UDim2.fromOffset(CANVAS * by, CANVAS * by)
	rig.startedAt = os.clock()
	rig.still = GuiService.ReducedMotionEnabled
	if adornee then
		rig.gui.Adornee = adornee
	end
	draw(rig, rig.at(0, rig.still) :: Look)
	rig.gui.Enabled = true
	if not connection and RunService:IsClient() then -- CI runs the specs on a server, which has no RenderStepped
		connection = RunService.RenderStepped:Connect(function()
			PistolFx.step(os.clock())
		end)
	end
	return rig
end

-- A pistol hit at `position`. `important`: you landed it or took it, so it always shows. Returns whether it played.
function PistolFx.hit(position: Vector3, important: boolean, cameraPosition: Vector3?): boolean
	local distance = if cameraPosition then (cameraPosition - position).Magnitude else nil
	if not VfxBudget.decide(distance, important, VfxBudget.QUALITY) then
		return false
	end
	build()
	local rig = play(hits, important)
	if rig == nil then
		return false
	end
	anchors[rig].CFrame = CFrame.new(position)
	return true
end

-- Your own shot's pop, on the held gun's `muzzle`; nothing when no gun shows.
function PistolFx.muzzle(muzzle: Attachment?)
	if muzzle == nil then
		return
	end
	build()
	play(muzzles, true, muzzle)
end

-- A new dart for ShotVisuals to fly along its -Z (the caller owns it). `still` (Reduced Motion): no ribbon.
function PistolFx.dart(still: boolean): BasePart
	local weapons = ReplicatedStorage:FindFirstChild("Weapons")
	local model = weapons and weapons:FindFirstChild("ProjectileDart")
	local mesh = model and model:FindFirstChild("Mesh")
	local dart: BasePart
	if mesh and mesh:IsA("BasePart") then
		dart = mesh:Clone()
	else
		dart = Instance.new("Part")
		dart.Size = DART_SIZE
		dart.Color = PistolFx.TEAL
		dart.Material = Enum.Material.SmoothPlastic
	end
	dart.Name = "Dart"
	dart.Anchored = true
	dart.CanCollide = false
	dart.CanQuery = false
	dart.CanTouch = false
	dart.CastShadow = false
	if not still then
		local ends = {}
		for i, x in { -DART_WIDTH / 2, DART_WIDTH / 2 } do
			local attachment = Instance.new("Attachment")
			attachment.Name = `Ribbon{i}`
			attachment.Position = Vector3.new(x, 0, dart.Size.Z / 2)
			attachment.Parent = dart
			ends[i] = attachment
		end
		local ribbon = Instance.new("Trail")
		ribbon.Name = "Ribbon"
		ribbon.Attachment0 = ends[1]
		ribbon.Attachment1 = ends[2]
		ribbon.Lifetime = PistolFx.DART_SECONDS
		ribbon.MaxLength = DART_RIBBON -- at 140 studs a second the lifetime alone would draw 8 studs
		ribbon.FaceCamera = true
		ribbon.LightInfluence = 0
		ribbon.Color = ColorSequence.new(WHITE, PistolFx.TEAL)
		ribbon.WidthScale = NumberSequence.new(1, 0)
		ribbon.Transparency = NumberSequence.new(0, 0.4)
		ribbon.Parent = dart
	end
	return dart
end

-- Removes everything (FxController.stop and specs).
function PistolFx.reset()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	table.clear(hits)
	table.clear(muzzles)
	table.clear(anchors)
	if folder then
		folder:Destroy()
		folder = nil
	end
end

return PistolFx
