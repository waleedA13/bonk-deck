--!strict
-- The pack screen's 3D half (#111): the vending machine and the pack that flies out of it, each in a ViewportFrame that
-- fills the 1920 x 1080 stage. It tears open in the middle of the screen, and its torn-off strip flies on in a frame that
-- covers the whole screen. Flat lit, because the drawing carries its own light; the shards of a Goated reveal are lit
-- from one side, so their facets show.
-- PacksScreen passes the timeline's poses; this turns their design px into studs. Reduced motion: no sway, no chasing bulbs, no spin, no shaking.

local PacksArt = require(script.Parent.PacksArt)
local PacksModel = require(script.Parent.PacksModel)
local PacksTimeline = require(script.Parent.PacksTimeline)

local PacksMachine = {}

type Pose = PacksTimeline.Pose
type Poses = { [string]: Pose }
type Piece = { part: Part, mesh: SpecialMesh, at: Vector3 }
type Shard = { top: BasePart, tip: BasePart }

export type Machine = {
	view: ViewportFrame,
	flight: ViewportFrame,
	loose: ViewportFrame, -- the strip, once it is torn off
	pieces: { [string]: Piece },
	hanging: { Piece },
	dropped: { Piece }, -- the pack and its outline, in the tray
	flying: { Piece },
	body: Piece, -- the flying pack once its top tears
	strip: Piece,
	burst: ViewportFrame,
	shards: { Shard },
}

local STAGE = Vector2.new(1920, 1080)
local PX = 146 -- design px per stud, where the machine stands. Its own frame cuts off a bigger one
-- In stages, for what flies out of the stage: a phone or a tablet shows more than that, and a frame cuts off the rest. Not
-- for the pack: a bigger frame may be drawn less sharp.
local WIDE = Vector2.new(1.75, 1.5)
local FEET = Vector2.new(490, 963)
local FOV = 15 -- narrow, so the machine keeps its drawn shape off centre
local FACING = math.rad(29) -- shows the stickered side, as on the approved sheet
local TILT = math.rad(6)
local SWAY = math.rad(3)
local PACK_WIDTH = 2.53 -- studs, before scaling
local SEAM = 1.39 -- from the middle of the pack up to where it tears
local TORN, HELD = Vector2.new(960, 560), 1.31 -- where the pack is held as it tears, and its scale there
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
local SHARDS = 14
local GOLD = Color3.fromHex("#FFC83D")
local SPARE = Vector3.new(0.97, 2.4, -1.75) -- behind the cabinet, seen from the camera
local TURN = CFrame.Angles(0, math.pi, 0) -- Studio imports the models facing away

-- Where the tray shows on the stage, for the 2D light on top of it.
PacksMachine.TRAY = Vector2.new(FEET.X + PX * 0.48, FEET.Y - PX * 1.1)

-- `reach` is its size in stages. The camera opens up with its height, so the scale stays the same.
local function view(name: string, parent: Instance, z: number, reach: Vector2): ViewportFrame
	local frame = Instance.new("ViewportFrame")
	frame.Name = name
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(STAGE.X * reach.X, STAGE.Y * reach.Y)
	frame.BackgroundTransparency = 1
	frame.Ambient = Color3.new(1, 1, 1)
	frame.LightColor = Color3.new(0, 0, 0)
	frame.Active = false
	frame.ZIndex = z
	local camera = Instance.new("Camera")
	local slope = math.tan(math.rad(FOV / 2))
	camera.FieldOfView = 2 * math.deg(math.atan(slope * reach.Y))
	camera.CFrame = CFrame.new(0, 0, STAGE.Y / PX / 2 / slope)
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

-- A splinter of crystal: two corner wedges, base to base.
local function shard(parent: Instance): Shard
	local function half(): BasePart
		local part = Instance.new("CornerWedgePart")
		part.Anchored = true
		part.Material = Enum.Material.SmoothPlastic
		part.Parent = parent
		return part
	end
	return { top = half(), tip = half() }
end

function PacksMachine.new(stage: Instance, machineZ: number, flightZ: number): Machine
	local main, flight = view("Machine", stage, machineZ, Vector2.one), view("Flight", stage, flightZ, Vector2.one)
	local loose = view("Loose", stage, flightZ, WIDE)
	loose.Visible = false
	local pieces: { [string]: Piece } = {}
	for name, art in PacksArt.Machine :: any do
		pieces[name] = piece(name, main, art)
	end
	local hanging: { Piece } = {}
	for i = 1, #HANGING do
		table.insert(hanging, piece(`Pack{i}`, main, PacksArt.Pack)) -- their outline is in the texture
	end
	-- A mesh loads only once it is drawn, and its picture only as sharp as it is drawn large, so the first torn pack of a
	-- session came late: these two wait behind the cabinet and move with it.
	for _, art in { PacksArt.PackBody, PacksArt.PackStrip } do
		local spare = piece("Spare", main, art)
		spare.at = SPARE
		pieces[art.mesh] = spare
	end
	local burst = view("Shards", stage, flightZ, WIDE)
	burst.Ambient = Color3.fromRGB(95, 85, 125)
	burst.LightColor = Color3.fromRGB(255, 245, 225)
	burst.LightDirection = Vector3.new(0.5, -0.8, -0.6)
	burst.Visible = false
	local shards: { Shard } = {}
	for _ = 1, SHARDS do
		table.insert(shards, shard(burst))
	end
	return {
		view = main,
		flight = flight,
		loose = loose,
		burst = burst,
		shards = shards,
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
	local fly: Pose?, strip: Pose? = poses.PackFly, poses.Strip
	-- Past 46 px the strip is torn off and flies away. Reduced motion: it is just gone.
	local off = strip ~= nil and strip.x > 46
	machine.flight.Visible = fly ~= nil
	machine.loose.Visible = off and not reducedMotion
	-- Both halves go to the wide frame then: a tablet shows more below the stage too.
	local home = if machine.loose.Visible then machine.loose else machine.flight
	machine.strip.part.Parent, machine.body.part.Parent = home, home
	machine.strip.part.Transparency = if strip and not (reducedMotion and off) then 0 else 1
	local hold, scale = CFrame.new(world(TORN.X, TORN.Y)), Vector3.one * HELD -- the strip hangs on this
	local torn = strip ~= nil or poses.Spread1 ~= nil
	for _, p in machine.flying do
		p.part.Transparency = if fly and not torn then 0 else 1
	end
	machine.body.part.Transparency = if fly and torn then 0 else 1
	if fly then
		-- Squashed, the pack holds on to its seam, where the light comes out. Reduced motion keeps its shape.
		local even = math.sqrt(fly.sx * fly.sy)
		local sx, sy = fly.sx, fly.sy
		if reducedMotion then
			sx, sy = even, even
		end
		local far = math.clamp((sx - 1) / 1.36, 0, 1)
		local at = PacksMachine.TRAY + Vector2.new(fly.x, fly.y)
		local wide = math.max(TRAY_SCALE, TRAY_SCALE + (168 * sx / PX / PACK_WIDTH - TRAY_SCALE) * far)
		local turn = if reducedMotion then 0 else far * 2 * math.pi
		local charge: Pose? = poses.Charge
		local shake = if charge and not reducedMotion then charge.sx else 0
		local frame = CFrame.new(world(at.X + math.sin(t * 71) * 15 * shake, at.Y + math.sin(t * 53) * 9 * shake))
			* CFrame.Angles(0, 0, math.sin(t * 61) * 0.08 * shake - math.rad(fly.rotation))
			* CFrame.Angles(0, FACING * (1 - far) + turn, 0)
			* CFrame.new(0, SEAM * wide * (even - sy) / sx, 0)
		local size = Vector3.new(wide, wide * sy / sx, wide)
		machine.flight.ImageTransparency = fly.transparency
		for _, p in machine.flying do
			place(p, frame, size)
		end
		place(machine.body, frame * CFrame.new(machine.body.at * size), size)
		if not off then
			hold, scale = frame, size
		end
	end
	if strip then
		place(
			machine.strip,
			hold
				* CFrame.new(machine.strip.at * scale + Vector3.new(strip.x, -strip.y, 0) / PX)
				* CFrame.Angles(0, 0, -math.rad(strip.rotation)),
			scale * strip.sx
		)
	end
end

-- The solid shards of a Goated reveal: they rise from the floor while the card charges, hang still with it, then fly
-- out from behind it when it lands. None with reduced motion.
function PacksMachine.drawShards(machine: Machine, poses: Poses, accent: Color3, reducedMotion: boolean)
	local rise: Pose? = poses.Rise
	local pose: Pose? = poses.Shards or rise
	machine.burst.Visible = pose ~= nil and not reducedMotion
	if pose == nil or reducedMotion then
		return
	end
	for index, splinter in machine.shards do
		local i = index - 1
		local shown = i < pose.count
		splinter.top.Transparency = if shown then 0 else 1
		splinter.tip.Transparency = splinter.top.Transparency
		if shown then
			local a, b = (i * 0.618) % 1, (i * 0.414 + 0.2) % 1
			local side = if i % 2 == 0 then 1 else -1
			local near = i % 5 == 0 -- a few pass close to the player
			local x, y, size, spin
			if rise then
				x, y = side * (390 + 330 * a), 640 - (260 + 620 * b) * pose.sx
				size, spin = (0.34 + 0.2 * b) * math.min(1, 3 * pose.sx), pose.sx * 1.6
			else
				local angle = 2 * math.pi * (i + 0.35 * a) / pose.count
				local far = 190 + (520 + 420 * b) * pose.sx
				x, y = math.cos(angle) * far * 1.25, math.sin(angle) * far * 0.8 + 210 * pose.u * pose.u
				size, spin = (0.42 + 0.35 * a) * (1 - pose.u ^ 4), 1.6 + pose.sx * (3 + 2 * a)
			end
			if near then
				size *= if rise then 1.7 else 1 + 1.3 * pose.sx
			end
			size = math.max(size * 158 / PX, 0.02) -- the sizes above were picked at 158 px per stud
			local frame = CFrame.new(world(STAGE.X / 2 + x, 549 + y))
				* CFrame.Angles(i * 1.9 + spin, i * 2.6 + spin * 0.7, side * (0.35 + 0.5 * a))
			local wide = Vector3.new(0.42, 0, 0.34) * size
			splinter.top.Size = wide + Vector3.new(0, size, 0)
			splinter.top.CFrame = frame * CFrame.new(0, size / 2, 0)
			splinter.tip.Size = wide + Vector3.new(0, size * 0.55, 0)
			splinter.tip.CFrame = frame * CFrame.new(0, -size * 0.275, 0) * CFrame.Angles(math.pi, 0, 0)
			local color = if i % 3 == 1 then GOLD else accent:Lerp(CREAM, 0.25 * b)
			splinter.top.Color, splinter.tip.Color = color, color
		end
	end
end

-- Everything here that has to download, for PreloadAsync.
function PacksMachine.instances(machine: Machine): { Instance }
	return { machine.view, machine.flight }
end

return PacksMachine
