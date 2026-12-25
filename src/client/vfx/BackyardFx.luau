--!strict
-- The Backyard pieces' warnings and effects (#102). Draws only: every time and shape is the server's, nothing is sent.
--   TrampolineBounced -> a ring closes on the mat while it dips, then the mat springs back with a puff
--   SprinklerBurst    -> a blue ring whose white line runs outwards and reaches the edge at the burst, then water
--   GnomeFired        -> a pink wedge that fills away from the gnome until the spray, then foam. Tall cover shortens it,
--                        as it does the spray
--   `ReadyAt`         -> the gnome's `Plate` pulses while it works and is dark while it cools
-- Pink hurts, blue pushes. The warnings draw over everything, so they are see-through with a solid Ink rim and a solid
-- white line, like the food launcher's ring (#157).
-- Optional children the art model may have (HANDOFF §6): `Mat` on a trampoline (moves only if its CanCollide is off),
-- `Body` on the gnome (turns to its target).
-- Idle costs next to nothing: shapes are made once per piece, bursts are pooled, and the one Heartbeat connection lives
-- only while a piece acts. A ready plate's pulse is one tween.
-- Specs: tests/unit/client/vfx/BackyardFx.spec.luau, BackyardFxModel.spec.luau

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Sfx = require(script.Parent.Parent.sfx.Sfx)
local BackyardFxModel = require(script.Parent.BackyardFxModel)
local CombatFx = require(script.Parent.CombatFx)
local VfxBudget = require(script.Parent.VfxBudget)
local VfxPool = require(script.Parent.VfxPool)

local BackyardFx = {}

local WHITE = Color3.new(1, 1, 1)
local INK = UiStyle.Colors.Ink
local UP = Vector3.yAxis

BackyardFx.FOLDER_NAME = "BackyardFx"
BackyardFx.HURT = UiStyle.World.BerryMilk
BackyardFx.PUSH = UiStyle.World.SkyTable
BackyardFx.ON_TOP = true -- a bench or a bush must not hide a warning
BackyardFx.BASE_TRANSPARENCY = 0.7 -- the whole area, at once
BackyardFx.FILL_TRANSPARENCY = 0.5 -- the part that has filled
BackyardFx.RIM = 0.4 -- studs, inside the server's edge
BackyardFx.LINE = 0.18
BackyardFx.TURN_SECONDS = 0.3 -- the gnome's Body, to its target and back
BackyardFx.GNOME_SECONDS = 1.2 -- after the spray, until the Body is back
BackyardFx.LATE_SECONDS = 0.4 -- an act handled later than this gets no burst
BackyardFx.PULSE_SECONDS = 0.6
BackyardFx.NOZZLE = Vector3.new(0, 2.2, -1.6) -- from the gnome's base, -Z towards the target

type Shape = CylinderHandleAdornment
type Rig = { anchor: Part, shapes: { [string]: Shape }, lumps: { Part } }
type Act = {
	id: string,
	at: number, -- when the server acts
	ends: number,
	acted: boolean,
	committed: boolean, -- happens even if the round ends first
	warning: string?, -- the sound that plays until it acts. Cut by name: the map has one sprinkler and one gnome
	draw: (now: number) -> (),
	burst: () -> (),
	finish: () -> (), -- puts the art model's own parts back
}

local folder: Folder? = nil
local rigs: { [string]: Rig } = {}
local pools: { [string]: VfxPool.Pool } = {}
local acts: { [string]: Act } = {}
local plates: { [Instance]: () -> () } = {}
local stepping: RBXScriptConnection? = nil
local connections: { RBXScriptConnection } = {}

local function root(): Folder
	local current = folder
	if current and current.Parent then
		return current
	end
	local created = Instance.new("Folder")
	created.Name = BackyardFx.FOLDER_NAME
	created.Parent = Workspace
	folder = created
	return created
end

local function touch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

-- Reduced Motion. A field, so the spec can switch it on.
function BackyardFx.still(): boolean
	return GuiService.ReducedMotionEnabled
end

local function distanceTo(position: Vector3): number
	local camera = Workspace.CurrentCamera
	return if camera then (camera.CFrame.Position - position).Magnitude else 0
end

-- Shapes ------------------------------------------------------------------------------------------------------------

local function rigOf(id: string, cframe: CFrame): Rig
	local rig = rigs[id]
	if rig == nil then
		local anchor = Instance.new("Part")
		anchor.Name = id
		anchor.Anchored = true
		anchor.CanCollide, anchor.CanQuery, anchor.CanTouch, anchor.CastShadow = false, false, false, false
		anchor.Transparency = 1
		anchor.Size = Vector3.one * 0.2
		anchor.Parent = root()
		rig = { anchor = anchor, shapes = {}, lumps = {} }
		rigs[id] = rig
	end
	rig.anchor.CFrame = cframe
	return rig
end

-- One flat disc, ring or sector on the rig's floor. `from` and `to` are degrees to the right of the rig's front.
local function shape(rig: Rig, name: string, layer: number, color: Color3, from: number?, to: number?): Shape
	local s = rig.shapes[name]
	if not s then
		local created = Instance.new("CylinderHandleAdornment")
		created.Name = name
		created.Adornee = rig.anchor
		created.Height = 0.02
		created.ZIndex = layer
		created.AlwaysOnTop = BackyardFx.ON_TOP
		created.Parent = rig.anchor
		rig.shapes[name] = created
		s = created
	end
	local degrees = if from and to then to - from else 360
	s.Angle = degrees
	s.CFrame = CFrame.new(0, 0.04 + layer * 0.02, 0)
		* CFrame.Angles(0, if to then -math.rad(to) else 0, 0)
		* CFrame.Angles(-math.pi / 2, 0, 0)
		* CFrame.Angles(0, 0, math.pi / 2)
	s.Color3 = color
	s.Visible = true
	return s
end

local function band(s: Shape, radius: number, width: number, transparency: number)
	s.Radius = math.max(radius, 0.05)
	s.InnerRadius = math.max(s.Radius - width, 0)
	s.Transparency = transparency
end

local function clearFloor(rig: Rig)
	for _, s in rig.shapes do
		s.Visible = false
	end
end

local function hide(id: string)
	local rig = rigs[id]
	if rig then
		clearFloor(rig)
		for _, lump in rig.lumps do
			lump.Transparency = 1
		end
	end
end

-- Solid lump `i` of a rig (water, foam): a flat-coloured egg, pale and tinted in turn, stretched along `heading` as it
-- flies. Size 0 hides it.
local function lump(rig: Rig, i: number, color: Color3, position: Vector3, size: number, heading: Vector3?)
	local part = rig.lumps[i]
	if not part then
		local created = Instance.new("Part") -- a block with a sphere mesh: a Ball part can't be stretched
		created.Name = `Lump{i}`
		created.Material = Enum.Material.SmoothPlastic
		created.Anchored = true
		created.CanCollide, created.CanQuery, created.CanTouch, created.CastShadow = false, false, false, false
		created.Color = if i % 2 == 0 then color:Lerp(WHITE, 0.7) else color
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = created
		created.Parent = rig.anchor
		rig.lumps[i] = created
		part = created
	end
	part.Transparency = if size > 0.05 then 0 else 1
	size = math.max(size, 0.05)
	if heading and heading.Magnitude > 0.001 then
		part.Size = Vector3.new(size * 0.8, size * 0.8, size * 1.5)
		part.CFrame = CFrame.lookAlong(position, heading, if math.abs(heading.Unit.Y) > 0.99 then Vector3.xAxis else UP)
	else
		part.Size = Vector3.one * size
		part.CFrame = CFrame.new(position)
	end
end

-- Bursts ------------------------------------------------------------------------------------------------------------

local function emitter(attachment: Attachment, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = CombatFx.SOFT_SPRITE
	e.LightEmission = 0
	e.LightInfluence = 0
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = attachment
	return e
end

local BUILD: { [string]: (Attachment) -> { [string]: ParticleEmitter } } = {
	Trampoline = function(attachment)
		return {
			Puff = emitter(attachment, {
				Color = ColorSequence.new(WHITE, BackyardFx.PUSH:Lerp(WHITE, 0.5)),
				Size = NumberSequence.new(0.7, 1.6),
				Transparency = NumberSequence.new(0.15, 1),
				Lifetime = NumberRange.new(0.3, 0.45),
				Speed = NumberRange.new(12, 18),
				Drag = 4,
				SpreadAngle = Vector2.new(80, 80),
				Rotation = NumberRange.new(0, 360),
			}),
		}
	end,
	Sprinkler = function(attachment)
		return {
			Spray = emitter(attachment, {
				Color = ColorSequence.new(WHITE, BackyardFx.PUSH),
				Size = NumberSequence.new(0.5, 0.2),
				Transparency = NumberSequence.new(0, 0.6),
				Lifetime = NumberRange.new(0.35, 0.5),
				Speed = NumberRange.new(14, 22),
				Acceleration = Vector3.new(0, -50, 0),
				SpreadAngle = Vector2.new(50, 50),
			}),
		}
	end,
}

local POOL_SIZE = { Trampoline = 2, Sprinkler = 1 }

-- Whether a burst at `position` is drawn. Reduced Motion keeps the flash and drops everything that flies.
local function flies(position: Vector3, important: boolean): boolean
	if BackyardFx.still() then
		return false
	end
	return (VfxBudget.decide(distanceTo(position), important, VfxBudget.quality(touch())))
end

local function emit(kind: string, name: string, position: Vector3, count: number)
	local pool = pools[kind]
	if pool == nil then
		pool = VfxPool.new(`{kind}Burst`, POOL_SIZE[kind], BUILD[kind], root())
		pools[kind] = pool
	end
	local rig = VfxPool.acquire(pool, os.clock(), 0.7, true)
	if rig then
		rig.part.CFrame = CFrame.new(position)
		rig.emitters[name]:Emit(count)
	end
end

local function sound(name: string, position: Vector3)
	local volume = BackyardFxModel.loudness(distanceTo(position))
	if volume > 0 then
		Sfx.play(name, volume)
	end
end

-- Acts --------------------------------------------------------------------------------------------------------------

local function silence(act: Act)
	if act.warning then
		Sfx.cut(act.warning)
	end
end

local function drop(act: Act)
	act.finish()
	hide(act.id)
	if acts[act.id] == act then
		acts[act.id] = nil
	end
end

-- Draws every piece at server time `now`. Public for the spec.
function BackyardFx.step(now: number)
	for _, act in acts do
		if not act.acted and now >= act.at then
			act.acted = true
			silence(act) -- it began as late as its event came, so it can still be playing
			if now - act.at <= BackyardFx.LATE_SECONDS then
				act.burst()
			end
		end
		if now >= act.ends then
			drop(act)
		else
			act.draw(now)
		end
	end
	if next(acts) == nil and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

local function begin(act: Act, now: number)
	local before = acts[act.id]
	if before then
		if before.committed and not before.acted and now - before.at <= BackyardFx.LATE_SECONDS then
			before.burst() -- a second player on the mat: the first still flies, so their puff comes a moment early
		end
		before.finish()
		hide(act.id) -- a client that froze in the splash still has its water in the air
	end
	acts[act.id] = act
	act.draw(now)
	if stepping == nil and RunService:IsClient() then
		stepping = RunService.Heartbeat:Connect(function()
			BackyardFx.step(Workspace:GetServerTimeNow())
		end)
	end
end

local function find(kind: string, id: string): Instance?
	for _, instance in CollectionService:GetTagged("Interactive") do
		if instance.Name == id and instance:GetAttribute("Kind") == kind and instance:IsDescendantOf(Workspace) then
			return instance
		end
	end
	return nil
end

-- The middle of a piece's highest point, as the server measures it (BackyardService).
local function topOf(instance: Instance): Vector3?
	local parts: { Instance } = if instance:IsA("Model") then instance:GetDescendants() else { instance }
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, part in parts do
		if part:IsA("BasePart") then
			local cf, half = part.CFrame, part.Size / 2
			local world = cf.RightVector:Abs() * half.X + cf.UpVector:Abs() * half.Y + cf.LookVector:Abs() * half.Z
			low, high = low:Min(part.Position - world), high:Max(part.Position + world)
		end
	end
	if low.X > high.X then
		return nil
	end
	return Vector3.new((low.X + high.X) / 2, high.Y, (low.Z + high.Z) / 2)
end

local function nothing() end

function BackyardFx.onTrampoline(payload: Types.TrampolineBouncedPayload, now: number)
	local before = acts[payload.pieceId]
	if before then
		before.finish() -- the mat back at rest before it is measured
	end
	local instance = find("Trampoline", payload.pieceId)
	local top = instance and topOf(instance)
	if not instance or not top then
		return
	end
	local id, from, at = payload.pieceId, payload.steppedAt, payload.launchesAt
	local mat = instance:FindFirstChild("Mat")
	local moving = if mat and mat:IsA("BasePart") and not mat.CanCollide then mat else nil
	local rest = if moving then moving.CFrame else CFrame.identity
	local rig = rigOf(id, CFrame.new(top))
	local radius = Config.Trampoline.PadRadius
	local calm = if BackyardFx.still() then 0.25 else 1
	local mine = RunService:IsClient() and payload.combatantId == Players.LocalPlayer.UserId
	begin({
		id = id,
		at = at,
		ends = at + BackyardFxModel.SPRING_SECONDS,
		acted = false,
		committed = true, -- the server throws a dip that has begun, whatever the round does
		draw = function(t)
			if moving then
				moving.CFrame = rest + UP * BackyardFxModel.matOffset(from, at, t) * calm
			end
			local pop = BackyardFxModel.pop(at, t)
			local line = shape(rig, "Line", 2, WHITE)
			if t < at then
				band(shape(rig, "Rim", 1, INK), radius, BackyardFx.RIM, 0)
				band(line, radius * (1 - BackyardFxModel.progress(from, at, t)), BackyardFx.LINE * 2, 0)
			else
				shape(rig, "Rim", 1, INK).Visible = false
				band(line, radius * (1.4 - 0.4 * pop), BackyardFx.LINE * 2, 1 - pop)
				line.Visible = pop > 0
			end
		end,
		burst = function()
			sound("TrampolineBoing", top)
			if flies(top, mine) then
				emit("Trampoline", "Puff", top, BackyardFxModel.counts(touch()).Puff)
			end
		end,
		finish = if moving
			then function()
				moving.CFrame = rest
			end
			else nothing,
	}, now)
end

function BackyardFx.onSprinkler(payload: Types.SprinklerBurstPayload, now: number)
	local centre, radius, at = payload.centre, payload.radius, payload.burstsAt
	local from = at - Config.Sprinkler.WarnSeconds
	local rig = rigOf(payload.pieceId, CFrame.new(centre))
	local drops = 0 -- solid lumps in the air, from the burst on
	local function near(): boolean
		return distanceTo(centre) <= Config.Sprinkler.EffectRange
	end
	begin({
		id = payload.pieceId,
		at = at,
		ends = at + BackyardFxModel.SPLASH_SECONDS,
		acted = false,
		committed = false,
		warning = "SprinklerHiss",
		draw = function(t)
			if not near() then
				hide(payload.pieceId)
				return
			end
			local pop = BackyardFxModel.pop(at, t)
			local fade = if t < at then 0 else 1 - pop
			local reach = radius * BackyardFxModel.progress(from, at, t)
			local flash = BackyardFx.PUSH:Lerp(WHITE, pop)
			if t >= at and pop == 0 then
				clearFloor(rig)
			else
				band(
					shape(rig, "Base", 0, BackyardFx.PUSH:Lerp(WHITE, 0.5)),
					radius,
					radius,
					math.max(BackyardFx.BASE_TRANSPARENCY, fade)
				)
				band(shape(rig, "Fill", 1, flash), reach, reach, math.max(BackyardFx.FILL_TRANSPARENCY, fade))
				band(shape(rig, "Rim", 2, INK), radius, BackyardFx.RIM, fade)
				band(shape(rig, "Line", 3, WHITE), reach, BackyardFx.LINE, fade)
			end
			for i = 1, drops do
				local k = BackyardFxModel.progress(at, at + BackyardFxModel.SPLASH_SECONDS, t)
				local offset, size = BackyardFxModel.drop(i, drops, radius, k)
				local ahead = BackyardFxModel.drop(i, drops, radius, k + 0.02)
				lump(rig, i, BackyardFx.PUSH, centre + offset, size, ahead - offset)
			end
		end,
		burst = function()
			if not near() then
				return
			end
			sound("SprinklerBurst", centre)
			if flies(centre, false) then
				local counts = BackyardFxModel.counts(touch())
				drops = counts.Drops
				emit("Sprinkler", "Spray", centre + UP, counts.Spray)
			end
		end,
		finish = nothing,
	}, now)
	if now < at and near() then
		sound("SprinklerHiss", centre)
	end
end

-- How far the spray gets at `degrees` right of `aim`: the server's own check (level, at SightHeight, past bodies).
local function reachOf(aim: CFrame, range: number): (number) -> number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params.IgnoreWater = true
	local ignore: { Instance } = { root() }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local bots = Workspace:FindFirstChild("Bots")
	if bots then
		table.insert(ignore, bots)
	end
	params.FilterDescendantsInstances = ignore
	local from = aim.Position + UP * Config.GnomeTurret.SightHeight
	return function(degrees)
		local direction = (aim * CFrame.Angles(0, -math.rad(degrees), 0)).LookVector
		local hit = Workspace:Raycast(from, direction * range, params)
		return if hit then hit.Distance else range
	end
end

-- Turns the art model's `Body` (its front is the nozzle's side) about its own middle. Returns how to set and undo it.
local function turner(instance: Instance?, direction: Vector3): ((number) -> (), () -> ())
	local child = instance and instance:FindFirstChild("Body")
	local middle: Vector3
	if child and child:IsA("Model") then
		middle = child:GetBoundingBox().Position
	elseif child and child:IsA("BasePart") then
		middle = child.Position
	else
		return function() end, nothing
	end
	local body = child :: PVInstance
	local rest = body:GetPivot()
	local front = rest.LookVector
	local yaw = math.atan2(front.Z * direction.X - front.X * direction.Z, front.X * direction.X + front.Z * direction.Z)
	return function(share)
		body:PivotTo(CFrame.new(middle) * CFrame.Angles(0, yaw * share, 0) * CFrame.new(-middle) * rest)
	end, function()
		body:PivotTo(rest)
	end
end

function BackyardFx.onGnome(payload: Types.GnomeFiredPayload, now: number)
	local before = acts[payload.pieceId]
	if before then
		before.finish()
	end
	local origin, from, at = payload.origin, payload.steppedAt, payload.spraysAt
	local aim = CFrame.lookAlong(origin, payload.direction)
	local rig = rigOf(payload.pieceId, aim)
	local slices = BackyardFxModel.slices(payload.range, payload.degrees, reachOf(aim, payload.range))
	local turn, undo = turner(find("GnomeTurret", payload.pieceId), payload.direction)
	local ends = at + BackyardFx.GNOME_SECONDS
	local perSlice = 0 -- foam lumps in each slice, from the spray on
	begin({
		id = payload.pieceId,
		at = at,
		ends = ends,
		acted = false,
		committed = false,
		warning = "GnomeLock",
		draw = function(t)
			local out = BackyardFxModel.progress(from, from + BackyardFx.TURN_SECONDS, t)
			local back = BackyardFxModel.progress(ends - BackyardFx.TURN_SECONDS, ends, t)
			turn(math.min(out, 1 - back))
			local progress = BackyardFxModel.progress(from, at, t)
			local bubble = if t < at then BackyardFxModel.bubble(progress) else 0
			lump(rig, 1, BackyardFx.HURT, aim:PointToWorldSpace(BackyardFx.NOZZLE), bubble)
			local k = BackyardFxModel.progress(at, at + BackyardFxModel.FOAM_SECONDS, t)
			for i, slice in slices do
				local along = aim * CFrame.Angles(0, -math.rad((slice.from + slice.to) / 2), 0)
				for n = 1, perSlice do
					local distance, height, size = BackyardFxModel.foam(n, perSlice, slice.length, k)
					local position = along:PointToWorldSpace(Vector3.new(0, height, -distance))
					lump(rig, 1 + (i - 1) * perSlice + n, BackyardFx.HURT, position, size)
				end
			end
			local pop = BackyardFxModel.pop(at, t)
			if t >= at and pop == 0 then
				clearFloor(rig)
				return
			end
			local fade = if t < at then 0 else 1 - pop
			for i, slice in slices do
				local length = slice.length
				local reach = length * progress
				local base = shape(rig, `Base{i}`, 0, BackyardFx.HURT:Lerp(WHITE, 0.5), slice.from, slice.to)
				band(base, length, length, math.max(BackyardFx.BASE_TRANSPARENCY, fade))
				local fill = shape(rig, `Fill{i}`, 1, BackyardFx.HURT:Lerp(WHITE, pop), slice.from, slice.to)
				band(fill, reach, reach, math.max(BackyardFx.FILL_TRANSPARENCY, fade))
				band(shape(rig, `Rim{i}`, 2, INK, slice.from, slice.to), length, BackyardFx.RIM, fade)
				band(shape(rig, `Line{i}`, 3, WHITE, slice.from, slice.to), reach, BackyardFx.LINE, fade)
			end
			-- The two straight sides: slivers half a degree wide.
			local first, last = slices[1], slices[#slices]
			local left = shape(rig, "Left", 2, INK, first.from, first.from + 0.5)
			band(left, first.length, first.length, fade)
			local right = shape(rig, "Right", 2, INK, last.to - 0.5, last.to)
			band(right, last.length, last.length, fade)
		end,
		burst = function()
			sound("GnomeSpray", origin)
			if flies(origin, false) then
				perSlice = BackyardFxModel.counts(touch()).FoamPerSlice
			end
		end,
		finish = undo,
	}, now)
	if now < at then
		sound("GnomeLock", origin)
	end
end

-- The round is over: the server drops a warning that hasn't acted yet, so show no act. One that was due by `now` stays:
-- it is on screen already, and it may be what ended the round.
function BackyardFx.onRoundState(payload: { phase: string }, now: number)
	if payload.phase == "Round" then
		return
	end
	for _, act in table.clone(acts) do
		if not act.committed and now < act.at then
			drop(act)
			silence(act)
		end
	end
end

-- The gnome's plate --------------------------------------------------------------------------------------------------

-- Public for the spec.
function BackyardFx.attachPlate(instance: Instance)
	if plates[instance] or instance:GetAttribute("Kind") ~= "GnomeTurret" then
		return
	end
	local token = 0
	local tween: Tween? = nil
	local plate: BasePart? = nil
	local color = WHITE
	local function clear()
		token += 1
		if tween then
			tween:Cancel()
			tween = nil
		end
		if plate then
			plate.Color = color
		end
	end
	local function refresh()
		clear()
		if plate == nil then
			local child = instance:FindFirstChild("Plate")
			if not child or not child:IsA("BasePart") then
				return
			end
			plate, color = child, child.Color
		end
		local now = Workspace:GetServerTimeNow()
		local readyAt = instance:GetAttribute("ReadyAt")
		local state = BackyardFxModel.plate(readyAt, now)
		local target = plate :: BasePart
		if state == "Ready" then
			local calm = if BackyardFx.still() then 0.25 else 1
			local info =
				TweenInfo.new(BackyardFx.PULSE_SECONDS, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
			local pulse = TweenService:Create(target, info, { Color = color:Lerp(WHITE, 0.6 * calm) })
			tween = pulse
			pulse:Play()
		elseif state == "Cooling" then
			target.Color = color:Lerp(INK, 0.55)
			local mine = token
			task.delay((readyAt :: number) - now, function()
				if token == mine then
					refresh()
				end
			end)
		end
	end
	local changed = instance:GetAttributeChangedSignal("ReadyAt"):Connect(refresh)
	-- With streaming the plate can arrive after its gnome, or leave and come back.
	local added = instance.ChildAdded:Connect(function(child)
		if child.Name == "Plate" then
			if child ~= plate then
				clear()
				plate = nil
			end
			refresh()
		end
	end)
	plates[instance] = function()
		changed:Disconnect()
		added:Disconnect()
		clear()
	end
	refresh()
end

local function detachPlate(instance: Instance)
	local undo = plates[instance]
	if undo then
		plates[instance] = nil
		undo()
	end
end

function BackyardFx.start()
	if #connections > 0 then
		return
	end
	local Remotes = require(ReplicatedStorage.Shared.Remotes)
	connections = {
		Remotes.TrampolineBounced.OnClientEvent:Connect(function(payload)
			BackyardFx.onTrampoline(payload, Workspace:GetServerTimeNow())
		end),
		Remotes.SprinklerBurst.OnClientEvent:Connect(function(payload)
			BackyardFx.onSprinkler(payload, Workspace:GetServerTimeNow())
		end),
		Remotes.GnomeFired.OnClientEvent:Connect(function(payload)
			BackyardFx.onGnome(payload, Workspace:GetServerTimeNow())
		end),
		Remotes.RoundState.OnClientEvent:Connect(function(payload)
			BackyardFx.onRoundState(payload, Workspace:GetServerTimeNow())
		end),
		CollectionService:GetInstanceAddedSignal("Interactive"):Connect(BackyardFx.attachPlate),
		CollectionService:GetInstanceRemovedSignal("Interactive"):Connect(detachPlate),
	}
	for _, instance in CollectionService:GetTagged("Interactive") do
		BackyardFx.attachPlate(instance)
	end
end

function BackyardFx.stop()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
	for _, act in table.clone(acts) do
		drop(act)
	end
	for instance in table.clone(plates) do
		detachPlate(instance)
	end
	for _, pool in pools do
		VfxPool.destroy(pool)
	end
	table.clear(pools)
	table.clear(rigs)
	if folder then
		folder:Destroy()
		folder = nil
	end
end

return BackyardFx
