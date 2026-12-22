--!strict
-- The pack screen's 3D half (#111): the vending machine and the pack that flies out of it, each in a ViewportFrame
-- that fills the 1920 x 1080 stage. It tears open in the middle of the screen. Flat lit, because the drawing carries its own light. PacksScreen passes the
-- timeline's poses; this turns their design px into studs. Reduced motion: no sway, no chasing bulbs, no spin, no shaking.

local PacksArt = require(script.Parent.PacksArt)
local PacksModel = require(script.Parent.PacksModel)
local PacksTimeline = require(script.Parent.PacksTimeline)

local PacksMachine = {}

type Pose = PacksTimeline.Pose
type Poses = { [string]: Pose }
type Piece = { part: Part, mesh: SpecialMesh, at: Vector3 }

export type Machine = {
	view: ViewportFrame,
	flight: ViewportFrame,
	pieces: { [string]: Piece },
	hanging: { Piece },
	dropped: { Piece }, -- the pack and its outline, in the tray
	flying: { Piece },
	body: Piece, -- the flying pack once its top tears
	strip: Piece,
}

local STAGE = Vector2.new(1920, 1080)
local PX = 158 -- design px per stud, where the machine stands
local FEET = Vector2.new(490, 1035)
local FOV = 15 -- narrow, so the machine keeps its drawn shape off centre
local FACING = math.rad(29) -- shows the stickered side, as on the approved sheet
local TILT = math.rad(6)
local SWAY = math.rad(3)
local PACK_WIDTH = 2.53 -- studs, before scaling
local HANG_SCALE, TRAY_SCALE = 0.2, 0.27
local HANGING = {
	Vector3.new(-0.69, 3.2, 0.4),
	Vector3.new(-0.13, 3.2, 0.4),
	Vector3.new(0.43, 3.2, 0.4),
	Vector3.new(0.99, 3.2, 0.4),
}
local TRAY = Vector3.new(0, 1.24, 1)
local BULBS = { "BulbsA", "BulbsB" }
local PRESSED = Vector3.new(0, 0, -0.14)
local CREAM, UNLIT = Color3.new(1, 1, 1), 0.45
local TURN = CFrame.Angles(0, math.pi, 0) -- Studio imports the models facing away

-- Where the tray shows on the stage, for the 2D light on top of it.
PacksMachine.TRAY = Vector2.new(FEET.X + PX * 0.48, FEET.Y - PX * 1.1)

local function view(name: string, parent: Instance, z: number): ViewportFrame
	local frame = Instance.new("ViewportFrame")
	frame.Name = name
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(STAGE.X, STAGE.Y)
	frame.BackgroundTransparency = 1
	frame.Ambient = Color3.new(1, 1, 1)
	frame.LightColor = Color3.new(0, 0, 0)
	frame.Active = false
	frame.ZIndex = z
	local camera = Instance.new("Camera")
	camera.FieldOfView = FOV
	camera.CFrame = CFrame.new(0, 0, STAGE.Y / PX / 2 / math.tan(math.rad(FOV / 2)))
	camera.Parent = frame
	frame.CurrentCamera = camera
	frame.Parent = parent
	return frame
end

local function piece(name: string, parent: Instance, art: { mesh: string, at: Vector3, texture: string? }): Piece
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = Vector3.one
	part.Color = if art.texture then CREAM else Color3.new(0, 0, 0)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.MeshId = art.mesh
	mesh.TextureId = art.texture or ""
	mesh.Parent = part
	part.Parent = parent
	return { part = part, mesh = mesh, at = art.at }
end

local function packPieces(name: string, parent: Instance): { Piece }
	return { piece(name, parent, PacksArt.Pack), piece(`{name}Ink`, parent, PacksArt.PackInk) }
end

local function place(p: Piece, frame: CFrame, scale: Vector3)
	p.part.CFrame = frame * TURN
	p.mesh.Scale = scale
end

function PacksMachine.new(stage: Instance, machineZ: number, flightZ: number): Machine
	local main, flight = view("Machine", stage, machineZ), view("Flight", stage, flightZ)
	local pieces: { [string]: Piece } = {}
	for name, art in PacksArt.Machine :: any do
		pieces[name] = piece(name, main, art)
	end
	local hanging: { Piece } = {}
	for i = 1, #HANGING do
		table.insert(hanging, piece(`Pack{i}`, main, PacksArt.Pack)) -- their outline is in the texture
	end
	return {
		view = main,
		flight = flight,
		pieces = pieces,
		hanging = hanging,
		dropped = packPieces("Dropped", main),
		flying = packPieces("Flying", flight),
		body = piece("Body", flight, PacksArt.PackBody),
		strip = piece("Strip", flight, PacksArt.PackStrip),
	}
end

local function world(x: number, y: number): Vector3
	return Vector3.new((x - STAGE.X / 2) / PX, (STAGE.Y / 2 - y) / PX, 0)
end

-- One moment. `accent` tints the bulbs while they climb to the best card; `t` is the time on screen.
function PacksMachine.draw(machine: Machine, poses: Poses, accent: Color3, t: number, reducedMotion: boolean)
	local root: Pose? = poses.MachineRoot
	local shown = poses.Cabinet ~= nil
	machine.view.Visible = shown
	if shown then
		local sway = if reducedMotion then 0 else math.sin(t * 1.3) * SWAY
		local size, feet, lean = Vector3.one, FEET, 0
		machine.view.ImageTransparency = if root then root.transparency else 0
		if root and not reducedMotion then
			size = Vector3.new(root.sx, root.sy, root.sx)
			feet += Vector2.new(root.x, root.y)
			lean = -math.rad(root.rotation)
		end
		local base = CFrame.new(world(feet.X, feet.Y))
			* CFrame.Angles(0, 0, lean)
			* CFrame.Angles(TILT, 0, 0)
			* CFrame.Angles(0, FACING + sway, 0)

		local pressed = poses.ButtonDown ~= nil
		for name, p in machine.pieces do
			local at = p.at + (if pressed and (name == "Button" or name == "ButtonInk") then PRESSED else Vector3.zero)
			place(p, base * CFrame.new(at * size), size)
		end

		local bulbs: Pose? = poses.Bulbs
		local color = PacksModel.tint(bulbs and bulbs.tint, accent)
		local chase = math.floor(t / (if root then 0.18 else 0.45)) % 2 == 0
		for i, name in BULBS do
			local k = if reducedMotion or chase == (i == 1) then 1 else UNLIT
			machine.pieces[name].mesh.VertexColor = Vector3.new(color.R, color.G, color.B) * k
		end

		local hangs: { Pose? } = { poses.PackL, poses.PackC, poses.PackR, poses.PackR }
		for i, p in machine.hanging do
			local pose: Pose? = hangs[i]
			if pose and pose.transparency < 0.9 then
				local swing = if reducedMotion then 0 else math.sin(t * 2.1 + i * 1.7) * 0.04
				local at = HANGING[i] - Vector3.new(0, 4 * pose.y / PX, 0) -- the sold one drops out of sight
				place(p, base * CFrame.new(at * size) * CFrame.Angles(0, 0, swing), size * HANG_SCALE)
				p.part.Transparency = 0
			else
				p.part.Transparency = 1
			end
		end

		local drop: Pose? = poses.PackDrop
		for _, p in machine.dropped do
			p.part.Transparency = if drop and drop.transparency < 0.5 then 0 else 1
			if drop then
				local at = TRAY - Vector3.new(0, drop.y / PX, 0)
				place(
					p,
					base * CFrame.new(at * size) * CFrame.Angles(0, 0, -math.rad(drop.rotation)),
					Vector3.new(drop.sx, drop.sy, drop.sx) * TRAY_SCALE
				)
			end
		end
	end

	-- Out of the tray and up to the player, one full turn on the way, then torn open.
	local fly: Pose? = poses.PackFly
	machine.flight.Visible = fly ~= nil
	if fly then
		local far = math.clamp((fly.sx - 1) / 1.36, 0, 1)
		local at = PacksMachine.TRAY + Vector2.new(fly.x, fly.y)
		local wide = math.max(TRAY_SCALE, TRAY_SCALE + (168 * fly.sx / PX / PACK_WIDTH - TRAY_SCALE) * far)
		local turn = if reducedMotion then 0 else far * 2 * math.pi
		local charge: Pose?, strip: Pose? = poses.Charge, poses.Strip
		local shake = if charge and not reducedMotion then charge.sx else 0
		local frame = CFrame.new(world(at.X + math.sin(t * 71) * 7 * shake, at.Y + math.sin(t * 53) * 4 * shake))
			* CFrame.Angles(0, 0, math.sin(t * 61) * 0.045 * shake - math.rad(fly.rotation))
			* CFrame.Angles(0, FACING * (1 - far) + turn, 0)
		local size = Vector3.new(wide, wide * fly.sy / fly.sx, wide)
		local torn = strip ~= nil or poses.Spread1 ~= nil
		machine.flight.ImageTransparency = fly.transparency
		for _, p in machine.flying do
			p.part.Transparency = if torn then 1 else 0
			place(p, frame, size)
		end
		machine.body.part.Transparency = if torn then 0 else 1
		place(machine.body, frame * CFrame.new(machine.body.at * size), size)
		machine.strip.part.Transparency = if strip then 0 else 1
		if strip then
			local spin = if reducedMotion then math.min(strip.rotation, 24) else strip.rotation
			place(
				machine.strip,
				frame
					* CFrame.new(machine.strip.at * size + Vector3.new(strip.x, -strip.y, 0) / PX)
					* CFrame.Angles(0, 0, -math.rad(spin)),
				size * strip.sx
			)
		end
	end
end

-- Everything here that has to download, for PreloadAsync.
function PacksMachine.instances(machine: Machine): { Instance }
	return { machine.view, machine.flight }
end

return PacksMachine
