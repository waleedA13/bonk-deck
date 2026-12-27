--!strict
-- Draws every shot from the gun to where it ended (#311): the gun's own food with a streak behind it, then the way it
-- lands (vfx/ShotLook has the sizes and times). Purely cosmetic: the shot has landed on the server already (#309), and
-- whether it did damage is HitLanded's to say.
-- Cheap: at most MAX shots at once, each two parts and three beams, kept and used again; one RenderStepped connection
-- that only lives while a shot shows. Reduced Motion: no bounce.
-- Spec: tests/unit/client/Weapons/ShotVisuals.spec.luau

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local vfx = script.Parent.Parent.vfx
local CombatFx = require(vfx.CombatFx)
local ShotLook = require(vfx.ShotLook)

local ShotVisuals = {}

ShotVisuals.MAX = 24 -- six players firing the fastest gun draw about 14; a flood drops the oldest

export type Spawn = {
	origin: Vector3,
	endPosition: Vector3,
	muzzle: Vector3?, -- your own shot: the drawn gun's muzzle. It starts there, so it doesn't cover the target (#178)
	weaponId: string?,
	hit: ShotLook.Hit?, -- what it ended on; nil is "None"
	normal: Vector3?, -- the wall's
	boosted: boolean?, -- the last noodle that does 2x damage
	size: number?, -- not used
}

-- Two parts, as the streak stays where the shot landed while the food bounces off.
type Rig = {
	food: BasePart,
	streak: BasePart,
	size: Vector3, -- the food's own
	back: Attachment,
	front: Attachment,
	beams: { Beam },
	free: { Rig }, -- the list it goes back to
}

type Shot = {
	rig: Rig,
	look: ShotLook.Look,
	from: Vector3,
	to: Vector3,
	normal: Vector3?,
	hit: ShotLook.Hit,
	own: boolean,
	big: number,
	age: number, -- seconds since it was drawn
}

local PARKED = CFrame.new(0, 10000, 0)
-- Ink edge, the gun's colour, white middle: how wide each is, as a share of the food's thickness. The white makes the
-- way it flew readable, the ink keeps it off the cream floor and the pink walls.
local LAYERS = { 1.09, 0.75, 0.34 }

local folder: Folder? = nil
local spare: { [any]: { Rig } } = {} -- by model, so a stand-in is never used once the real one is there
local live: { Shot } = {}
local connection: RBXScriptConnection? = nil

local function plain(part: BasePart, name: string): BasePart
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = PARKED
	return part
end

local function newRig(look: ShotLook.Look, mesh: Instance?, free: { Rig }, parent: Folder): Rig
	local food: BasePart
	if mesh and mesh:IsA("BasePart") then
		food = mesh:Clone()
	else
		food = Instance.new("Part")
		food.Size = look.size
		food.Color = look.color
		food.Material = Enum.Material.SmoothPlastic
	end
	plain(food, "Food")
	local streak = plain(Instance.new("Part"), "Streak")
	streak.Transparency = 1
	streak.Size = Vector3.one * 0.2
	local front = Instance.new("Attachment")
	front.Name = "Front"
	front.Parent = streak
	local back = Instance.new("Attachment")
	back.Name = "Back"
	back.Parent = streak
	local beams = {}
	for i, color in { UiStyle.Colors.Ink, look.color, UiStyle.Colors.Text } do
		local beam = Instance.new("Beam")
		beam.Attachment0 = front
		beam.Attachment1 = back
		beam.Color = ColorSequence.new(color)
		beam.Width1 = 0
		beam.FaceCamera = true
		beam.LightInfluence = 0
		beam.Segments = 1
		beam.ZOffset = i * 0.05
		beam.Parent = streak
		beams[i] = beam
	end
	food.Parent = parent
	streak.Parent = parent
	return { food = food, streak = streak, size = food.Size, back = back, front = front, beams = beams, free = free }
end

local function shotFolder(): Folder
	local current = folder
	if current and current.Parent then
		return current
	end
	ShotVisuals.reset()
	local created = Instance.new("Folder")
	created.Name = "ShotVisuals"
	created.Parent = Workspace
	folder = created
	return created
end

local function rigFor(look: ShotLook.Look): Rig
	local parent = shotFolder()
	local weapons = ReplicatedStorage:FindFirstChild("Weapons")
	local model = weapons and weapons:FindFirstChild(look.model)
	local mesh = model and model:FindFirstChild("Mesh")
	local key: any = mesh or look.model
	local free = spare[key]
	if free == nil then
		free = {}
		spare[key] = free
	end
	return table.remove(free) or newRig(look, mesh, free, parent)
end

local function remove(index: number)
	local shot = table.remove(live, index)
	if shot then
		shot.rig.food.CFrame = PARKED
		shot.rig.streak.CFrame = PARKED
		table.insert(shot.rig.free, shot.rig)
	end
end

-- Draws `shot` as it is now. Returns whether anything of it is left.
local function draw(shot: Shot, camera: Camera?, still: boolean): boolean
	local rig, look = shot.rig, shot.look
	local along = math.min(shot.age / ShotLook.FLIGHT, 1)
	local path = shot.to - shot.from
	local way = path.Unit
	local at = CFrame.lookAlong(shot.from + path * along, way)

	local viewY, perStud = 1, 0
	if camera then
		viewY = camera.ViewportSize.Y
		local depth = (at.Position - camera.CFrame.Position):Dot(camera.CFrame.LookVector)
		if depth > 0 then -- behind the camera nobody sees it
			perStud = viewY / (2 * depth * math.tan(math.rad(camera.FieldOfView) / 2))
		end
	end
	local fat = if perStud > 0 then ShotLook.fat(look, rig.size.Y, perStud, viewY, shot.own) else 1

	local pose = ShotLook.food(look, shot.age, shot.hit, still)
	if pose then
		local wide = pose.wide * pose.size * fat * shot.big
		-- Pulled long, but never shorter than its own shape: a far shot is drawn fat, and would be a ball.
		local long = if pose.long > 1 then math.max(pose.long * math.min(fat, 1), fat) else pose.long * fat
		rig.food.Size = rig.size * Vector3.new(wide, wide, long * pose.size * shot.big)
		local off = (shot.normal or -way) * pose.move.Z - at.RightVector * pose.move.X + Vector3.yAxis * pose.move.Y
		rig.food.CFrame = (at + off) * CFrame.Angles(pose.turn, 0, 0)
	else
		rig.food.CFrame = PARKED
	end

	local solid = ShotLook.streak(shot.age)
	if solid > 0 then
		rig.streak.CFrame = at
		local front = 0.3 * rig.size.Z * look.stretch * math.min(fat, 1) * shot.big
		local length = if perStud > 0 then ShotLook.STREAK * viewY / perStud else 0
		local back = math.min(front + length, path.Magnitude * along) -- never out of the back of the gun
		rig.front.Position = Vector3.new(0, 0, math.min(front, back))
		rig.back.Position = Vector3.new(0, 0, back)
		for i, beam in rig.beams do
			beam.Width0 = LAYERS[i] * rig.size.Y * fat * shot.big
			beam.Transparency = NumberSequence.new(1 - solid)
		end
	else
		rig.streak.CFrame = PARKED
	end
	return pose ~= nil or solid > 0
end

-- What it hit is right in front of the camera (it hit you, or you hug a wall): anything drawn there fills the screen.
local function inYourFace(shot: Shot, camera: Camera?): boolean
	return camera ~= nil and (shot.to - camera.CFrame.Position).Magnitude < CombatFx.MIN_CAMERA_DISTANCE
end

-- Moves every drawn shot on by `dt` seconds and puts away those that are over. Called every frame while there are any.
function ShotVisuals.update(dt: number)
	local camera = Workspace.CurrentCamera
	local still = GuiService.ReducedMotionEnabled
	for i = #live, 1, -1 do
		local shot = live[i]
		local flying = shot.age < ShotLook.FLIGHT
		shot.age += dt
		if flying and shot.age >= ShotLook.FLIGHT then
			if inYourFace(shot, camera) then
				shot.hit = "None"
			elseif shot.hit == "Wall" then
				CombatFx.playWall(
					shot.to,
					shot.normal or (shot.from - shot.to).Unit,
					shot.own,
					camera and camera.CFrame.Position
				)
			end
		end
		if not draw(shot, camera, still) then
			remove(i)
		end
	end
	if #live == 0 and connection then
		connection:Disconnect()
		connection = nil
	end
end

-- Draws one shot, from now on: a shot seen late still flies its whole way.
function ShotVisuals.spawn(s: Spawn)
	local from = s.muzzle or s.origin
	if (s.endPosition - from).Magnitude < 1e-3 then
		return
	end
	if #live >= ShotVisuals.MAX then
		remove(1)
	end
	local look = ShotLook.of(s.weaponId)
	local shot: Shot = {
		rig = rigFor(look),
		look = look,
		from = from,
		to = s.endPosition,
		normal = s.normal,
		hit = s.hit or "None",
		own = s.muzzle ~= nil,
		big = if s.boosted then ShotLook.BOOST else 1,
		age = 0,
	}
	table.insert(live, shot)
	draw(shot, Workspace.CurrentCamera, false)
	if not connection and RunService:IsClient() then -- CI runs the specs on a server, which has no RenderStepped
		connection = RunService.RenderStepped:Connect(ShotVisuals.update)
	end
end

-- Removes everything (specs).
function ShotVisuals.reset()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	table.clear(live)
	table.clear(spare)
	if folder then
		folder:Destroy()
		folder = nil
	end
end

return ShotVisuals
