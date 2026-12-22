--!strict
-- Food launcher pictures and sounds (#157). Draws only: every time comes from the server (`LauncherFired`, the
-- launcher's `ReadyAt` attribute) and LauncherFxModel turns it into what to show; nothing here is sent or judged.
--   Station (per launcher, from `ReadyAt` and `PlatePosition`): ready = plate raised and pulsing, jelly on the arm;
--     cooling = plate sunk and dim, a new jelly rising as the meter; off = sunk, dim, no jelly.
--   Launch (per `LauncherFired`): the jelly shakes and the arm cranks, the landing ring fills inward until
--     `landsAt`, one jelly wobbles along the arc with its shadow growing in the ring, then the ring goes and the jelly
--     bursts into LauncherGoo's blast and thick splat.
-- Works on the map's stand-ins; when the art model (#156) has `Plate`, `Arm` or `Jelly` children those are moved
-- instead. Idle costs nothing: the ready pulse and the meter are engine tweens, and the one Heartbeat connection
-- lives only while a launch is on screen. No lights; particles are Emit bursts (LauncherFxModel.particles).
-- Each sound has a picture: crank = shaking arm, thump = puff, whistle = falling jelly and shadow, splat = splat.
-- Specs: tests/unit/client/vfx/LauncherFxModel.spec.luau, LauncherFx.spec.luau

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Sfx = require(script.Parent.Parent.sfx.Sfx)
local CombatFx = require(script.Parent.CombatFx)
local LauncherFxModel = require(script.Parent.LauncherFxModel)
local LauncherGoo = require(script.Parent.LauncherGoo)
local LauncherGooModel = require(script.Parent.LauncherGooModel)
local VfxBudget = require(script.Parent.VfxBudget)
local VfxPool = require(script.Parent.VfxPool)

local LauncherFx = {}

local FOOD = Config.FoodLauncher
local UP = Vector3.yAxis

LauncherFx.FOLDER_NAME = "LauncherFx"
LauncherFx.TAG = "Interactive"
-- One colour for the plate, jelly, ring and splat (vault Signature Colour Language). Not Danger (the storm wall)
-- and not Curse; the Ink rim keeps it readable on the cream floor and the blue tables.
LauncherFx.COLOR = UiStyle.World.BerryMilk
LauncherFx.PALE = UiStyle.World.BerryMilk:Lerp(Color3.new(1, 1, 1), 0.65) -- the part of the ring not filled yet
LauncherFx.EDGE = 0.06 -- the Ink rim's share of the ring's diameter; its outer edge is the server's radius
-- The warning draws over everything, so it is see-through: players and weapons inside it stay visible. The solid Ink
-- rim and the solid white line round the open middle carry the size and the timing on light and dark floors.
LauncherFx.FILL_TRANSPARENCY = 0.45
LauncherFx.HOLE_TRANSPARENCY = 0.65
LauncherFx.SHADOW_TRANSPARENCY = 0.5
LauncherFx.LINE_PIXELS = 10 -- of the 512 across the ring
LauncherFx.SHADOW = 0.5 -- the shadow's share of the ring's diameter when the jelly lands
LauncherFx.JELLY_SIZE = 3 -- studs, the stand-in jelly
-- Art made for this issue (vault Design/Bonk Deck Food Launcher Feel (I-157)). Until it is in the place the
-- built-in ball is used, so nothing breaks before the upload.
LauncherFx.JELLY_PREFAB = "ProjectileJelly" -- a Model in ReplicatedStorage.Weapons with one MeshPart `Mesh`, as the other projectiles
LauncherFx.Images = {
	-- White sprites already uploaded for ShieldPopFx (LihFolk Asset Pack, licensed), tinted here.
	Spark = "rbxassetid://78038376839634", -- spark_streak
	Flash = "rbxassetid://71753601202378", -- flash_hot
}
LauncherFx.PLATE_RISE = 0.3 -- studs the plate stands proud while ready
LauncherFx.CRANK_DEGREES = 50 -- how far the art model's Arm leans back at the end of the wind-up
LauncherFx.SHAKE_STUDS = 0.15 -- the jelly's shake at the end of the wind-up (less under Reduced Motion)
LauncherFx.PULSE_SECONDS = 0.6
LauncherFx.LATE_SECONDS = 0.3 -- a landing handled later than this shows only the splat on the floor

type Station = {
	instance: Instance,
	plate: BasePart,
	plateColor: Color3,
	plateSunk: CFrame,
	jelly: BasePart,
	jellyCFrame: CFrame,
	jellySize: Vector3,
	arm: PVInstance?,
	armPivot: CFrame,
	restore: { () -> () }, -- puts the art model's own parts back
	tweens: { Tween },
	token: number,
	connections: { RBXScriptConnection },
}

type Rig = {
	ring: Part,
	hole: Frame,
	shadow: Frame,
	jelly: BasePart,
	jellySize: Vector3,
	goo: LauncherGoo.Goo,
}

type Launch = {
	payload: Types.LauncherFiredPayload,
	rig: Rig,
	fired: boolean,
	landed: boolean,
}

local folder: Folder? = nil
local bursts: VfxPool.Pool? = nil
local stations: { [Instance]: Station } = {}
local rigs: { [string]: Rig } = {}
local launches: { [string]: Launch } = {}
local stepping: RBXScriptConnection? = nil
local connections: { RBXScriptConnection } = {}

local function root(): Folder
	local f = folder
	if f and f.Parent then
		return f
	end
	local created = Instance.new("Folder")
	created.Name = LauncherFx.FOLDER_NAME
	created.Parent = Workspace
	folder = created
	return created
end

local function prop(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
end

-- One jelly: the art mesh when the place has it, else a ball.
local function newJelly(name: string): BasePart
	local weapons = ReplicatedStorage:FindFirstChild("Weapons")
	local prefab = weapons and weapons:FindFirstChild(LauncherFx.JELLY_PREFAB)
	local jelly: BasePart
	local mesh = prefab and prefab:FindFirstChild("Mesh")
	if mesh and mesh:IsA("BasePart") then
		jelly = mesh:Clone()
		prop(jelly)
	else
		local ball = Instance.new("Part")
		prop(ball)
		local round = Instance.new("SpecialMesh") -- a Ball part can't be squashed
		round.MeshType = Enum.MeshType.Sphere
		round.Parent = ball
		ball.Reflectance = LauncherGoo.SHINE
		ball.Color = LauncherFx.COLOR
		ball.Size = Vector3.one * LauncherFx.JELLY_SIZE
		jelly = ball
	end
	jelly.Name = name
	return jelly
end

local function disc(name: string, color: Color3, parent: Instance): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = color
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = frame
	frame.Parent = parent
	return frame
end

local function dropCount(): number
	local _, _, _, drops = LauncherFxModel.particles(UserInputService.PreferredInput == Enum.PreferredInput.Touch)
	return drops
end

local function newRig(id: string): Rig
	local ring = Instance.new("Part")
	ring.Name = `Ring{id}`
	prop(ring)
	ring.Transparency = 1 -- the part only carries the picture on its top face
	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Right -- the part's X axis is laid along the floor normal (as CurseFx's splats)
	surface.LightInfluence = 0
	surface.AlwaysOnTop = true -- a table at the landing must not hide the warning (the user's pick, #157)
	surface.CanvasSize = Vector2.new(512, 512)
	surface.Parent = ring
	local inner = 1 - LauncherFx.EDGE
	local fill = disc("Fill", LauncherFx.COLOR, surface)
	fill.Size = UDim2.fromScale(inner, inner)
	fill.BackgroundTransparency = LauncherFx.FILL_TRANSPARENCY
	local edge = Instance.new("UIStroke")
	edge.Name = "Edge"
	edge.Color = UiStyle.Colors.Ink
	edge.Thickness = surface.CanvasSize.X * LauncherFx.EDGE / 2 -- out to the canvas edge: the server's radius
	edge.Parent = fill
	local shadow = disc("Shadow", UiStyle.Colors.Ink, surface)
	shadow.BackgroundTransparency = LauncherFx.SHADOW_TRANSPARENCY
	local hole = disc("Hole", LauncherFx.PALE, surface) -- over the shadow, so its line shows to the end
	hole.BackgroundTransparency = LauncherFx.HOLE_TRANSPARENCY
	hole.ZIndex = 2
	local line = Instance.new("UIStroke")
	line.Name = "Line"
	line.Color = Color3.new(1, 1, 1)
	line.Thickness = LauncherFx.LINE_PIXELS
	line.Parent = hole
	local jelly = newJelly(`Jelly{id}`)
	ring.Parent = root()
	return {
		ring = ring,
		hole = hole,
		shadow = shadow,
		jelly = jelly,
		jellySize = jelly.Size,
		goo = LauncherGoo.new(`Goo{id}`, LauncherFx.COLOR, dropCount()),
	}
end

local function burstPool(): VfxPool.Pool
	local pool = bursts
	if pool == nil then
		local made = VfxPool.new("LauncherBurst", 2, function(attachment: Attachment)
			local function make(name: string, props: { [string]: any }): ParticleEmitter
				local e = Instance.new("ParticleEmitter")
				e.Name = name
				e.Texture = CombatFx.SOFT_SPRITE
				e.LightEmission = 0
				e.LightInfluence = 0
				for key, value in props do
					(e :: any)[key] = value
				end
				e.Parent = attachment
				return e
			end
			return {
				Puff = make("Puff", {
					Color = ColorSequence.new(Color3.new(1, 1, 1), LauncherFx.PALE),
					Size = NumberSequence.new(1.4, 0),
					Lifetime = NumberRange.new(0.3, 0.5),
					Speed = NumberRange.new(6, 10),
					SpreadAngle = Vector2.new(180, 180),
					Drag = 4,
				}),
				Splat = make("Splat", {
					Color = ColorSequence.new(LauncherFx.PALE, LauncherFx.COLOR),
					Size = NumberSequence.new(1.6, 0.4), -- fine spray round the solid lumps
					Transparency = NumberSequence.new(0.35, 1),
					Lifetime = NumberRange.new(0.3, 0.5),
					Speed = NumberRange.new(10, 15), -- times its life: inside the server's 8 stud ring
					SpreadAngle = Vector2.new(70, 70),
					Acceleration = Vector3.new(0, -40, 0),
				}),
				Spark = make("Spark", {
					Texture = LauncherFx.Images.Spark,
					Color = ColorSequence.new(Color3.new(1, 1, 1), LauncherFx.COLOR),
					Size = NumberSequence.new(1.6, 0.3),
					LightEmission = 0.6,
					Lifetime = NumberRange.new(0.12, 0.22),
					Speed = NumberRange.new(36, 48), -- with its drag: inside the ring too
					SpreadAngle = Vector2.new(75, 75),
					Drag = 5,
					Orientation = Enum.ParticleOrientation.VelocityParallel,
				}),
				Flash = make("Flash", {
					Texture = LauncherFx.Images.Flash,
					Color = ColorSequence.new(Color3.new(1, 1, 1), LauncherFx.PALE),
					Size = NumberSequence.new(9, 4),
					LightEmission = 0.6,
					Lifetime = NumberRange.new(0.09),
					Speed = NumberRange.new(0),
					ZOffset = 1,
				}),
			}
		end, root())
		bursts = made
		return made
	end
	return pool
end

local function burst(position: Vector3, counts: { [string]: number })
	local camera = Workspace.CurrentCamera
	local distance = if camera then (camera.CFrame.Position - position).Magnitude else nil
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	if not VfxBudget.decide(distance, false, VfxBudget.quality(touch)) then
		return
	end
	local rig = VfxPool.acquire(burstPool(), os.clock(), 1, true)
	if rig then
		rig.part.CFrame = CFrame.new(position)
		for emitter, count in counts do
			rig.emitters[emitter]:Emit(count)
		end
	end
end

local function sound(name: string, position: Vector3)
	if not RunService:IsClient() then
		return -- Sfx needs the local player; the specs run on the server
	end
	local camera = Workspace.CurrentCamera
	Sfx.play(name, LauncherFxModel.loudness(if camera then (camera.CFrame.Position - position).Magnitude else 0))
end

local function stationOf(launcherId: string): Station?
	for instance, station in stations do
		if instance.Name == launcherId then
			return station
		end
	end
	return nil
end

-- Sets a station to what `ReadyAt` says now. Tweens do the moving, so nothing runs per frame while idle.
local function refresh(station: Station)
	for _, tween in station.tweens do
		tween:Cancel()
	end
	table.clear(station.tweens)
	station.token += 1
	local token = station.token
	local function play(target: Instance, info: TweenInfo, goal: { [string]: any })
		local tween = TweenService:Create(target, info, goal)
		table.insert(station.tweens, tween)
		tween:Play()
	end

	local now = Workspace:GetServerTimeNow()
	local readyAt = station.instance:GetAttribute("ReadyAt")
	local state = LauncherFxModel.plate(readyAt, now)
	local motion = LauncherFxModel.motion(GuiService.ReducedMotionEnabled)
	local dim = station.plateColor:Lerp(UiStyle.Colors.Ink, 0.55)
	local drop = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	if state == "Ready" then
		-- Two tweens on one property cancel each other: the raise moves the plate, the pulse alone owns its colour.
		station.plate.Color = station.plateColor
		play(station.plate, drop, { CFrame = station.plateSunk + UP * LauncherFx.PLATE_RISE })
		play(
			station.plate,
			TweenInfo.new(
				LauncherFx.PULSE_SECONDS,
				Enum.EasingStyle.Sine,
				Enum.EasingDirection.InOut,
				-1,
				true,
				drop.Time
			),
			{ Color = station.plateColor:Lerp(Color3.new(1, 1, 1), 0.6 * motion) }
		)
	else
		play(station.plate, drop, { CFrame = station.plateSunk, Color = dim })
	end

	local jelly = station.jelly
	local launch = launches[station.instance.Name]
	if state == "Ready" or (launch ~= nil and not launch.fired) then
		-- Loaded: also through the wind-up, when `ReadyAt` already points at the next jelly.
		jelly.Transparency = 0
		jelly.Size = station.jellySize
		jelly.CFrame = station.jellyCFrame
	elseif state == "Cooling" then
		-- The next jelly grows up out of the launcher: its size is the cooldown meter.
		local meter = LauncherFxModel.meter(readyAt :: number, now, FOOD.CooldownSeconds)
		local scale = 0.2 + 0.8 * meter
		local left = math.max((readyAt :: number) - now, 0.05)
		jelly.Transparency = 0
		jelly.Size = station.jellySize * scale
		jelly.CFrame = station.jellyCFrame - UP * station.jellySize.Y * (1 - scale)
		play(jelly, TweenInfo.new(left, Enum.EasingStyle.Linear), {
			Size = station.jellySize,
			CFrame = station.jellyCFrame,
		})
		task.delay(left, function()
			if station.token == token then
				refresh(station)
			end
		end)
	else
		jelly.Transparency = 1
	end
end

local function top(instance: Instance): Vector3
	if instance:IsA("Model") then
		local cframe, size = instance:GetBoundingBox()
		return cframe.Position + UP * size.Y / 2
	elseif instance:IsA("BasePart") then
		return instance.Position + UP * instance.Size.Y / 2
	end
	return Vector3.zero
end

local function detach(instance: Instance)
	local station = stations[instance]
	if station == nil then
		return
	end
	stations[instance] = nil
	station.token += 1
	for _, tween in station.tweens do
		tween:Cancel()
	end
	for _, c in station.connections do
		c:Disconnect()
	end
	for _, undo in station.restore do
		undo()
	end
end

local function hide(rig: Rig)
	rig.ring.Parent = nil
	rig.jelly.Parent = nil
	rig.goo.folder.Parent = nil
end

-- `ReadyAt` 0 = the round is over and the server dropped the launch: nobody gets hit, so show no hit. A splat that
-- already landed stays.
local function cancel(station: Station)
	local id = station.instance.Name
	local launch = launches[id]
	if station.instance:GetAttribute("ReadyAt") ~= 0 or launch == nil or launch.landed then
		return
	end
	if Workspace:GetServerTimeNow() >= launch.payload.landsAt then
		return -- this hit ended the round: `ReadyAt` 0 can arrive before the frame that draws the splat
	end
	hide(launch.rig)
	launches[id] = nil
	local arm = station.arm
	if arm then
		arm:PivotTo(station.armPivot)
	end
end

local function attach(instance: Instance)
	if stations[instance] or instance:GetAttribute("Kind") ~= "FoodLauncher" then
		return
	end
	local restore: { () -> () } = {}
	-- An art part keeps its place and look for when the round or the effect ends; a stand-in is just removed.
	local function borrow(part: BasePart)
		local cframe, size, color, transparency = part.CFrame, part.Size, part.Color, part.Transparency
		table.insert(restore, function()
			part.CFrame, part.Size, part.Color, part.Transparency = cframe, size, color, transparency
		end)
	end
	local function standIn(name: string): Part
		local part = Instance.new("Part")
		part.Name = `{name}{instance.Name}`
		prop(part)
		part.Color = LauncherFx.COLOR
		part.Parent = root()
		table.insert(restore, function()
			part:Destroy()
		end)
		return part
	end

	local plate: BasePart
	local plateSunk: CFrame
	local artPlate = instance:FindFirstChild("Plate")
	if artPlate and artPlate:IsA("BasePart") then
		borrow(artPlate)
		plate, plateSunk = artPlate, artPlate.CFrame -- authored flush with the floor (HANDOFF §6)
	else
		local position = instance:GetAttribute("PlatePosition")
		local made = standIn("Plate")
		made.Shape = Enum.PartType.Cylinder
		made.Size = Vector3.new(0.3, FOOD.PlateRadius * 2, FOOD.PlateRadius * 2) -- the server's real plate
		plate = made
		plateSunk = CFrame.new((if typeof(position) == "Vector3" then position else top(instance)) + UP * 0.05)
			* CFrame.Angles(0, 0, math.rad(90))
		made.CFrame = plateSunk
		-- The server sets PlatePosition at the map's first round start; until then nobody knows where the plate is.
		made.Transparency = if typeof(position) == "Vector3" then 0 else 1
	end

	local jelly: BasePart
	local artJelly = instance:FindFirstChild("Jelly", true)
	if artJelly and artJelly:IsA("BasePart") then
		borrow(artJelly)
		jelly = artJelly
	else
		local made = newJelly(`Jelly{instance.Name}`)
		made.CFrame = CFrame.new(top(instance) + UP * made.Size.Y / 2)
		made.Parent = root()
		table.insert(restore, function()
			made:Destroy()
		end)
		jelly = made
	end

	local arm = instance:FindFirstChild("Arm", true)
	local armPivot = CFrame.identity
	if arm and arm:IsA("PVInstance") then
		local pv = arm
		armPivot = pv:GetPivot()
		table.insert(restore, function()
			pv:PivotTo(armPivot)
		end)
	end

	local station: Station = {
		instance = instance,
		plate = plate,
		plateColor = plate.Color,
		plateSunk = plateSunk,
		jelly = jelly,
		jellyCFrame = jelly.CFrame,
		jellySize = jelly.Size,
		arm = if arm and arm:IsA("PVInstance") then arm else nil,
		armPivot = armPivot,
		restore = restore,
		tweens = {},
		token = 0,
		connections = {},
	}
	stations[instance] = station
	table.insert(
		station.connections,
		instance:GetAttributeChangedSignal("ReadyAt"):Connect(function()
			cancel(station)
			refresh(station)
		end)
	)
	-- The server sets PlatePosition at each round start: rebuild so the stand-in plate sits where it checks.
	table.insert(
		station.connections,
		instance:GetAttributeChangedSignal("PlatePosition"):Connect(function()
			detach(instance)
			attach(instance)
		end)
	)
	refresh(station)
end

-- The jelly leaves: the arm snaps back, the station goes to its cooldown look, the flying jelly appears.
local function fire(launch: Launch, quiet: boolean)
	launch.fired = true
	local payload = launch.payload
	local station = stationOf(payload.launcherId)
	if station then
		local arm = station.arm
		if arm then
			arm:PivotTo(station.armPivot)
		end
		refresh(station)
	end
	if not quiet then
		launch.rig.jelly.Parent = root()
		launch.rig.goo.folder.Parent = root()
		local puff = LauncherFxModel.particles(UserInputService.PreferredInput == Enum.PreferredInput.Touch)
		burst(payload.origin, { Puff = puff })
		sound("LauncherThump", payload.origin)
		sound("LauncherWhistle", payload.landing)
	end
end

local function land(launch: Launch, now: number)
	if not launch.fired then
		fire(launch, true) -- handled after the launch: no puff, no thump
	end
	launch.landed = true
	local rig = launch.rig
	rig.jelly.Parent = nil
	rig.ring.Parent = nil -- the warning is over; the goo is real parts, so unlike the ring it never draws through a player
	LauncherGoo.clear(rig.goo)
	rig.goo.folder.Parent = root()
	if now - launch.payload.landsAt > LauncherFx.LATE_SECONDS then
		return -- a burst and a splat sound now would claim a hit that is long over
	end
	local _, splat, sparks = LauncherFxModel.particles(UserInputService.PreferredInput == Enum.PreferredInput.Touch)
	burst(launch.payload.landing + UP, {
		Splat = splat,
		Spark = sparks,
		Flash = if GuiService.ReducedMotionEnabled then 0 else LauncherFxModel.FLASH_PARTICLES,
	})
	sound("LauncherSplat", launch.payload.landing)
end

local function draw(id: string, launch: Launch, now: number)
	local payload, rig = launch.payload, launch.rig
	local phase = LauncherFxModel.phase(payload, now, FOOD.SplatSeconds)
	if phase == "Done" then
		launches[id] = nil
		if not launch.fired then
			fire(launch, true) -- a client that froze through the launch: put the station right
		end
		hide(rig)
		return
	end
	if phase == "Splat" then
		if not launch.landed then
			land(launch, now)
		end
		LauncherGoo.splat(
			rig.goo,
			-- Turned by the landing time, so two splats in a row don't look the same and every client agrees.
			CFrame.new(payload.landing) * CFrame.Angles(0, payload.landsAt * 2.4 % (math.pi * 2), 0),
			now - payload.landsAt,
			LauncherFxModel.splatAlpha(payload, now, FOOD.SplatSeconds),
			payload.radius,
			LauncherFxModel.motion(GuiService.ReducedMotionEnabled)
		)
		return
	end
	local inner = 1 - LauncherFx.EDGE
	local open = inner * (1 - LauncherFxModel.ringFill(payload, now))
	rig.hole.Size = UDim2.fromScale(open, open)
	if phase == "WindUp" then
		local station = stationOf(payload.launcherId)
		if station then
			local crank = LauncherFxModel.windUp(payload, now)
			local motion = LauncherFxModel.motion(GuiService.ReducedMotionEnabled)
			local shake = math.sin(now * 55) * LauncherFx.SHAKE_STUDS * crank * motion
			local arm = station.arm
			if arm then
				arm:PivotTo(station.armPivot * CFrame.Angles(math.rad(-LauncherFx.CRANK_DEGREES * crank), 0, 0))
			end
			station.jelly.CFrame = station.jellyCFrame + Vector3.new(shake, -0.4 * crank, 0)
			-- Pressed flat while the arm cranks back; it springs up as it leaves.
			local press = crank * motion
			station.jelly.Size = station.jellySize * Vector3.new(1 + 0.12 * press, 1 - 0.2 * press, 1 + 0.12 * press)
		end
		return
	end
	if not launch.fired then
		fire(launch, false)
	end
	local t = LauncherFxModel.flight(payload, now)
	local cframe, scale =
		LauncherGooModel.flight(payload, t, FOOD.ArcApexStuds, LauncherFxModel.motion(GuiService.ReducedMotionEnabled))
	rig.jelly.CFrame = cframe
	rig.jelly.Size = rig.jellySize * scale
	LauncherGoo.flight(rig.goo, payload, now - payload.firesAt, t, FOOD.ArcApexStuds)
	local shadow = inner * LauncherFx.SHADOW * t
	rig.shadow.Size = UDim2.fromScale(shadow, shadow)
end

-- Draws every live launch at server time `now`; stops the Heartbeat when none is left. Public for the spec.
function LauncherFx.step(now: number)
	for id, launch in launches do
		draw(id, launch, now)
	end
	if next(launches) == nil and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

-- LauncherFired. `now` is the server clock (the spec passes its own). Returns whether a launch started.
function LauncherFx.onFired(payload: any, now: number?): boolean
	if not LauncherFxModel.valid(payload) then
		return false
	end
	local at = now or Workspace:GetServerTimeNow()
	local phase = LauncherFxModel.phase(payload, at, FOOD.SplatSeconds)
	if phase == "Done" then
		return false
	end
	local id: string = payload.launcherId
	local rig = rigs[id]
	if rig == nil or #rig.goo.drops ~= dropCount() then -- none yet, or the player switched between touch and mouse
		if rig then
			hide(rig)
		end
		rig = newRig(id)
		rigs[id] = rig
	end
	-- The ring is exactly the server's ring: `radius` on the floor plane round `landing`.
	rig.ring.Size = Vector3.new(0.08, payload.radius * 2, payload.radius * 2)
	rig.ring.CFrame = CFrame.new(payload.landing + UP * 0.06) * CFrame.Angles(0, 0, math.rad(90))
	rig.ring.Parent = root()
	rig.jelly.Parent = nil
	rig.goo.folder.Parent = nil
	LauncherGoo.clear(rig.goo)
	rig.shadow.Size = UDim2.fromScale(0, 0)
	launches[id] = { payload = payload, rig = rig, fired = false, landed = false }
	local station = stationOf(id)
	if station then
		refresh(station) -- keeps the jelly on the arm through the wind-up
	end
	if phase == "WindUp" then
		sound("LauncherCrank", payload.origin)
	end
	LauncherFx.step(at)
	if next(launches) ~= nil and stepping == nil and now == nil then
		stepping = RunService.Heartbeat:Connect(function()
			LauncherFx.step(Workspace:GetServerTimeNow())
		end)
	end
	return true
end

-- The live rig of a launcher, for the spec.
function LauncherFx.rigOf(launcherId: string): { ring: Part, hole: Frame, shadow: Frame, jelly: BasePart }?
	return if launches[launcherId] then rigs[launcherId] else nil
end

function LauncherFx.start()
	if #connections > 0 then
		return
	end
	connections = {
		CollectionService:GetInstanceAddedSignal(LauncherFx.TAG):Connect(attach),
		CollectionService:GetInstanceRemovedSignal(LauncherFx.TAG):Connect(detach),
		GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(function()
			for _, station in stations do
				refresh(station)
			end
		end),
	}
	for _, instance in CollectionService:GetTagged(LauncherFx.TAG) do
		attach(instance)
	end
end

function LauncherFx.stop()
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
	for instance in table.clone(stations) do
		detach(instance)
	end
	table.clear(launches)
	table.clear(rigs)
	local pool = bursts
	if pool then
		VfxPool.destroy(pool)
		bursts = nil
	end
	local f = folder
	if f then
		f:Destroy()
		folder = nil
	end
end

return LauncherFx
