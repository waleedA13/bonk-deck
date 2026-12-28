--!strict
-- Draws every shot from the gun to where it ended (#311): the gun's own food with a streak behind it, then the way it
-- lands (vfx/ShotLook has the sizes and times). Purely cosmetic: the shot has landed on the server already (#309), and
-- whether it did damage is HitLanded's to say.
-- A shot that turns off walls (#206, Bouncy Bullets) is drawn as the straight stretches the server sent, one after the
-- other, each in the time of a straight shot: all of it in that time would be a frame or two per stretch on a phone.
-- Cheap: at most MAX shots at once, each two parts and three beams, kept and used again; one RenderStepped connection
-- that only lives while a shot shows. Reduced Motion: no bounce.
-- Spec: tests/unit/client/Weapons/ShotVisuals.spec.luau

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Types = require(ReplicatedStorage.Shared.Types)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local vfx = script.Parent.Parent.vfx
local CombatFx = require(vfx.CombatFx)
local ShotLook = require(vfx.ShotLook)

local ShotVisuals = {}

ShotVisuals.MAX = 24 -- six players firing the fastest gun draw about 14, or 20 when every shot turns twice; a flood drops the oldest

export type Spawn = {
	origin: Vector3,
	endPosition: Vector3,
	muzzle: Vector3?, -- your own shot: the drawn gun's muzzle. It starts there, so it doesn't cover the target (#178)
	weaponId: string?,
	hit: ShotLook.Hit?, -- what it ended on; nil is "None"
	normal: Vector3?, -- the wall's
	radius: number?, -- a shot the server sent: where its middle stopped is this far off what it hit
	boosted: boolean?, -- the last noodle that does 2x damage
	bounces: { Types.ShotBounce }?, -- its turns off walls on the way to `endPosition`, as the server sent them (#206)
	id: number?, -- your own shot's `shotId`, for `turned`; nil for everyone else's
}

-- Two parts, as the streak never tumbles with the food.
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
	mark: Vector3, -- where it touched what it hit
	rest: Spawn?, -- it turns off this wall: what it does from there
	id: number?,
	own: boolean, -- out of the eyes this camera looks through: yours, or those of the player you watch
	big: number,
	age: number, -- seconds since it was first seen
	seen: boolean,
	gone: boolean, -- it flew on, or landed right in front of the camera: only its streak is left, shrinking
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
		beam.Transparency = NumberSequence.new(0) -- the engine's own start is half clear
		beam.FaceCamera = true
		beam.LightInfluence = 0
		beam.Segments = 1
		beam.ZOffset = i * 0.05
		beam.Parent = streak
		beams[i] = beam
	end
	food.Parent = parent
	streak.Parent = parent
	return {
		food = food,
		streak = streak,
		size = food.Size,
		back = back,
		front = front,
		beams = beams,
		free = free,
	}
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
	local landed = shot.age >= ShotLook.FLIGHT
	local path = shot.to - shot.from
	local way, far = path.Unit, path.Magnitude
	local flown = if landed then far else far * shot.age / ShotLook.FLIGHT -- studs
	local at = CFrame.lookAlong(shot.from + way * flown, way)

	local viewY, perStud = 1, 0
	if camera then
		viewY = camera.ViewportSize.Y
		local depth = (at.Position - camera.CFrame.Position):Dot(camera.CFrame.LookVector)
		if depth > 0 then
			perStud = viewY / (2 * depth * math.tan(math.rad(camera.FieldOfView) / 2))
		end
	end
	local function fatness(own: boolean, grow: number): number
		return if perStud > 0 then ShotLook.fat(look, rig.size.Y, perStud, viewY, own, grow) else 1
	end

	local front = 0 -- studs behind `at`: the streak's wide end, inside the food while there is one
	local pose = if shot.gone then nil else ShotLook.food(look, shot.age, shot.hit, still)
	-- Behind the camera none is drawn: a long one would reach past your eyes.
	if pose and perStud > 0 then
		-- Once it bounces it is no fatter than your own: a far chicken would cover the player it hit.
		local fat = fatness(shot.own or landed, shot.big * pose.wide)
		local plump = fat / pose.wide -- without the squash
		-- Pulled long in flight, but never shorter than its own shape: a far shot is drawn fat, and would be a ball.
		local long = if pose.long >= look.stretch
			then math.max(pose.long * math.min(plump, shot.big), plump)
			else pose.long * plump
		long = ShotLook.short(rig.size.Z * long, perStud, viewY) -- studs
		rig.food.Size = Vector3.new(rig.size.X * fat, rig.size.Y * fat, long) * pose.size
		local up = pose.move.Y
		if shot.normal and shot.normal.Y > 0.7 then
			up = math.max(up, 0) -- it lies on a floor
		end
		-- Its back end starts at the muzzle and its nose stops at what it hit: half of a long one would stick out behind
		-- the gun, and through the target.
		local first = math.min(long / 2, far)
		local ahead = math.clamp(flown, first, math.max(first, far - long / 2)) - flown
		front = 0.3 * long - ahead
		local off = (shot.normal or -way) * pose.move.Z - at.RightVector * pose.move.X + Vector3.yAxis * up
		rig.food.CFrame = (at + way * ahead + off) * CFrame.Angles(pose.turn, 0, 0)
	else
		rig.food.CFrame = PARKED
	end

	local left = ShotLook.streak(shot.age)
	if left > 0 then
		rig.streak.CFrame = at
		local fat = fatness(shot.own, shot.big) * left
		local length = if perStud > 0 then ShotLook.STREAK * viewY / perStud * left else 0
		local back = math.min(front + length, flown) -- never out of the back of the gun
		rig.front.Position = Vector3.new(0, 0, math.min(front, back))
		rig.back.Position = Vector3.new(0, 0, back)
		for i, beam in rig.beams do
			beam.Width0 = LAYERS[i] * rig.size.Y * fat
		end
	else
		rig.streak.CFrame = PARKED
	end
	return pose ~= nil or left > 0
end

-- What it hit is right in front of the camera (it hit you, or you hug a wall): anything drawn there fills the screen.
local function inYourFace(shot: Shot, camera: Camera?): boolean
	return camera ~= nil and (shot.to - camera.CFrame.Position).Magnitude < CombatFx.MIN_CAMERA_DISTANCE
end

local function puff(mark: Vector3, normal: Vector3, own: boolean, camera: Camera?)
	CombatFx.playWall(mark, normal, own, camera and camera.CFrame.Position, camera and camera.FieldOfView)
end

-- What `s` does after its next turn.
local function afterTurn(s: Spawn, bounces: { Types.ShotBounce }): Spawn
	local rest = table.clone(s)
	rest.origin = bounces[1].position
	rest.muzzle = nil
	rest.bounces = table.move(bounces, 2, #bounces, 1, {})
	return rest
end

-- Draws one straight stretch of a shot: up to its next turn, or to its end. After a turn, `own` is what it was before,
-- and `late` is how long ago it turned.
local function stretch(s: Spawn, own: boolean?, late: number?)
	local camera = Workspace.CurrentCamera
	local bounces = s.bounces
	local turn = if bounces then bounces[1] else nil
	local rest = if bounces and turn then afterTurn(s, bounces) else nil
	local hit: ShotLook.Hit = if turn then "Wall" else s.hit or "None"
	local normal = if turn then turn.normal else s.normal
	local from = s.muzzle or s.origin
	local to = if turn then turn.position else s.endPosition
	local path = to - from
	local mine = if own == nil then s.muzzle ~= nil else own
	local shows = path.Magnitude >= 1e-3
	if shows and s.radius and not turn and hit ~= "None" then
		to += (if normal then -normal else path.Unit) * s.radius
		path = to - from
	end
	if shows and camera and own == nil then
		local eye = camera.CFrame.Position
		-- No muzzle, but out of these eyes: you look through the scope, or watch this player.
		if
			not mine
			and (from - eye).Magnitude < CombatFx.MIN_CAMERA_DISTANCE
			and (from - eye):Dot(camera.CFrame.LookVector) > 0 -- else it is from someone right behind you
			and path:Dot(camera.CFrame.LookVector) > 0
		then
			mine = true
			from = CombatFx.gunSpot(eye, path.Unit)
			path = to - from
		end
		if mine and path:Dot(to - eye) <= 0 then
			shows = false -- a wall nearer than the gun is long: it would fly back at you
		end
	end
	if not shows then
		if turn and rest then
			puff(turn.mark, turn.normal, mine, camera)
			stretch(rest, mine)
		end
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
		to = to,
		normal = normal,
		hit = hit,
		mark = if turn then turn.mark else to,
		rest = rest,
		id = s.id,
		own = mine,
		big = if s.boosted then ShotLook.BOOST else 1,
		age = late or 0,
		seen = late ~= nil,
		gone = false,
	}
	table.insert(live, shot)
	draw(shot, camera, false)
end

-- Moves every drawn shot on by `dt` seconds and puts away those that are over. Called every frame while there are any.
function ShotVisuals.update(dt: number)
	local camera = Workspace.CurrentCamera
	local still = GuiService.ReducedMotionEnabled
	local turning: { Shot } = {}
	for i = #live, 1, -1 do
		local shot = live[i]
		local flying = shot.age < ShotLook.FLIGHT
		if shot.seen then
			shot.age += dt
		end
		shot.seen = true -- its first frame shows the start: that part says who shot
		if flying and shot.age >= ShotLook.FLIGHT then
			local close = inYourFace(shot, camera)
			if shot.hit == "Wall" and not close then
				puff(shot.mark, shot.normal or (shot.from - shot.to).Unit, shot.own, camera)
			end
			shot.gone = close or shot.rest ~= nil
			if shot.rest then
				table.insert(turning, shot)
			end
		end
		if not draw(shot, camera, still) then
			remove(i)
		end
	end
	for _, shot in turning do
		-- Never so late that a slow frame swallows the stretch.
		stretch(shot.rest :: Spawn, shot.own, math.min(shot.age - ShotLook.FLIGHT, ShotLook.FLIGHT / 2))
	end
	if #live == 0 and connection then
		connection:Disconnect()
		connection = nil
	end
end

local function run()
	-- CI runs the specs on a server, which has no RenderStepped.
	if #live > 0 and not connection and RunService:IsClient() then
		connection = RunService.RenderStepped:Connect(ShotVisuals.update)
	end
end

-- Draws one shot, from now on: a shot seen late still flies its whole way.
function ShotVisuals.spawn(s: Spawn)
	stretch(s)
	run()
end

-- Your own shot `s.id`, once the server says that it turned (#206). You saw its first stretch as you fired, so this
-- draws what comes after: as soon as that one lands, or now.
function ShotVisuals.turned(s: Spawn)
	local bounces = s.bounces
	local turn = if bounces then bounces[1] else nil
	if not bounces or not turn then
		return
	end
	local rest = afterTurn(s, bounces)
	for _, shot in live do
		if shot.id ~= s.id then
			continue
		end
		if shot.age < ShotLook.FLIGHT then
			-- You saw a thin line fly, and the server the whole projectile, so it may have turned somewhere else.
			if (turn.position - shot.from):Dot(shot.to - shot.from) > 0 then
				shot.to, shot.mark, shot.normal, shot.hit = turn.position, turn.mark, turn.normal, "Wall"
			end
			shot.rest = rest
			return
		end
		shot.gone = true -- it doesn't drop off the wall
		if shot.hit ~= "Wall" then
			puff(turn.mark, turn.normal, true, Workspace.CurrentCamera)
		end
	end
	stretch(rest, true)
	run()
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
