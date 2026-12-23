--!strict
-- The held weapon in first person (#82): our starter pistol (#177; a stand-in until #176's model lands), Chicken
-- Blaster or Noodle Sniper held by the player's own arms, low and right of the crosshair, moving with the curves in
-- ViewmodelMath (idle, sway, walk bob, landing, kick, reload, swap, dodge, scope tuck, 2x glow).
--   * One model per weapon, cloned once from ReplicatedStorage.Weapons the first time it's held, then reused.
--   * Lives under the camera, local only. Every part is anchored, shadowless and out of collisions and queries.
--   * Drawn at VIEW_SCALE: half the distance and half the size gives the same picture with half the wall poke-through.
--   * Hidden when knocked out, ragdolled, spectating (#19), in the draft or at match end, or out of first person.
--   * Roblox's reduced motion setting turns off the idle, sway, bob, landing and dodge motion; kick, reload, swap and
--     scope stay.
-- Shots: FxController.shotFired calls `shot`, which starts the kick and says where the muzzle is for the puff.
-- Pure motion and its spec: ViewmodelMath.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local StandInPistol = require(script.Parent.Parent.Parent.Weapons.StandInPistol)
local ViewmodelArms = require(script.Parent.ViewmodelArms)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local ViewmodelMath = require(script.Parent.ViewmodelMath)

type Pose = ViewmodelMath.Pose

local Viewmodel = {}

Viewmodel.BIND_NAME = "BonkViewmodel"
Viewmodel.VIEW_SCALE = 0.5
Viewmodel.MODEL_SCALE = 0.34 -- the approved mock's size (about a 1-stud gun at 1.6 studs)
Viewmodel.ARMS_SIZE = 1.5 -- arms vs the weapon: at the weapon's own scale they stop short of the screen's edge
Viewmodel.GLOW_SIZE = 1.1 -- the 2x bulb, in the gun's own units
Viewmodel.GLOW_LIGHT_RANGE = 1.2 -- studs at view scale: lights the gun, not the room
Viewmodel.FIRST_PERSON_DISTANCE = 1.5 -- studs from the head; further means a third-person test camera
-- The approved rest pose (Rivals-like): studs right, down and forward of the camera, then pitch, yaw, roll.
Viewmodel.REST = table.freeze({
	StarterPistol = Vector3.new(0.7, -0.76, -1.5), -- #177: the small gun sits a touch closer
	ChickenBlaster = Vector3.new(0.74, -0.8, -1.6),
	NoodleSniper = Vector3.new(0.72, -0.76, -1.6),
}) :: { [string]: Vector3 }
local REST_ROTATION = CFrame.Angles(0, 0, math.rad(-4))
	* CFrame.Angles(0, math.rad(13), 0)
	* CFrame.Angles(math.rad(7), 0, 0)

type Held = {
	model: Model,
	gunParts: { BasePart },
	parts: { BasePart }, -- the gun's and the arms' (the scope fade writes all of them)
	arms: Model?,
	armsOf: Model?, -- the skin model or character the arms were copied from
	muzzle: Attachment?,
	glow: Part,
	light: PointLight,
	id: string,
}

local held: { [string]: Held } = {}
local shown: Held? = nil -- the model drawn this frame
local hiddenFade = -1 -- the LocalTransparencyModifier last written to the shown model

-- Motion state (all reused; nothing is allocated per frame but CFrames).
local state = {
	weapon = nil :: string?,
	swapFrom = nil :: string?,
	swapAt = -math.huge,
	kickAt = -math.huge,
	kickBoosted = false,
	boostSpent = false, -- the 2x shot left; the glow waits for the server's Ammo to catch up
	reloadStart = 0,
	reloadEnd = 0,
	dodgeAt = -math.huge,
	dodgeSide = 0,
	landAt = -math.huge,
	landScale = 0,
	fallSpeed = 0,
	bobPhase = 0,
	bobWeight = 0,
	scope = 0,
	glow = 0,
	lastLook = nil :: Vector3?,
}
local layer: { [string]: number } = { idle = 1, sway = 1, bob = 1, landing = 1 }
local swayPos, swayVel, swayTarget = ViewmodelMath.newPose(), ViewmodelMath.newPose(), ViewmodelMath.newPose()
local ordinary, extra, scratch = ViewmodelMath.newPose(), ViewmodelMath.newPose(), ViewmodelMath.newPose()
local FIELDS = { "x", "y", "z", "pitch", "yaw", "roll" }

local function build(id: string): Held?
	local folder = ReplicatedStorage:FindFirstChild("Weapons")
	local source = folder and folder:FindFirstChild(id)
	local model: Model
	if source and source:IsA("Model") then
		model = source:Clone()
	elseif id == WeaponConfig.DefaultWeaponId then
		model = StandInPistol.model() -- #177: until #176's pistol is in ReplicatedStorage.Weapons
	else
		return nil
	end
	model.Name = "Viewmodel_" .. id
	model:ScaleTo(model:GetScale() * Viewmodel.MODEL_SCALE * Viewmodel.VIEW_SCALE)
	local parts: { BasePart } = {}
	local muzzle: Attachment? = nil
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.CastShadow = false
			d.Massless = true
			table.insert(parts, d)
		elseif d:IsA("Attachment") and d.Name == "Muzzle" then
			muzzle = d
		elseif d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		end
	end
	-- The 2x glow: a soft bulb and a small light on the noodle's tip, off until the last noodle is loaded.
	local glow = Instance.new("Part")
	glow.Name = "NoodleGlow"
	glow.Shape = Enum.PartType.Ball
	glow.Material = Enum.Material.Neon
	glow.Color = UiStyle.Colors.Action
	glow.Size = Vector3.one * Viewmodel.GLOW_SIZE * Viewmodel.MODEL_SCALE * Viewmodel.VIEW_SCALE
	glow.Transparency = 1
	glow.Anchored, glow.CanCollide, glow.CanTouch, glow.CanQuery, glow.CastShadow = true, false, false, false, false
	glow.CFrame = if muzzle then muzzle.WorldCFrame else model:GetPivot()
	glow.Parent = model
	local light = Instance.new("PointLight")
	light.Color = UiStyle.Colors.Action
	light.Range = Viewmodel.GLOW_LIGHT_RANGE
	light.Enabled = false
	light.Parent = glow
	return {
		model = model,
		gunParts = parts,
		parts = parts,
		arms = nil,
		armsOf = nil,
		muzzle = muzzle,
		glow = glow,
		light = light,
		id = id,
	}
end

-- Whose arms hold the weapon: the picked skin's (#30: player attribute `EquippedSkin`, models in
-- ReplicatedStorage.Skins), so they match the character you chose even before the server dresses your body in it;
-- otherwise your own character's (your Roblox look).
local function armsSource(player: Player): Model?
	local id = player:GetAttribute("EquippedSkin")
	local skins = ReplicatedStorage:FindFirstChild("Skins")
	local skin = typeof(id) == "string" and skins and skins:FindFirstChild(id)
	if skin and skin:IsA("Model") and skin:FindFirstChild("RightHand") then
		return skin
	end
	return player.Character
end

-- Puts those arms on `h` (again after a respawn, a new look or a new skin). Without arms the gun shows alone.
local function dress(h: Held, source: Model?)
	h.armsOf = source
	if h.arms then
		h.arms:Destroy()
		h.arms = nil
	end
	h.parts = h.gunParts
	local pose = ViewmodelArms.POSES[h.id] or ViewmodelArms.POSES[WeaponConfig.DefaultWeaponId]
	local arms = source and ViewmodelArms.build(source, pose, Viewmodel.ARMS_SIZE)
	local character = Players.LocalPlayer.Character
	if not arms and character and source ~= character then
		arms = ViewmodelArms.build(character, pose, Viewmodel.ARMS_SIZE) -- a skin missing an arm part
	end
	if not arms then
		h.armsOf = nil -- the arm parts may not have loaded yet (fresh spawn): try again next frame
		return
	end
	arms:ScaleTo(arms:GetScale() * Viewmodel.MODEL_SCALE * Viewmodel.VIEW_SCALE) -- ScaleTo is absolute: keep ARMS_SIZE
	arms:PivotTo(h.model:GetPivot())
	arms.Parent = h.model
	h.arms = arms
	local parts = table.clone(h.gunParts)
	for _, d in arms:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	h.parts = parts
	hiddenFade = -1 -- rewrite the fade onto the new parts
end

local function get(id: string): Held?
	local h = held[id]
	if h == nil then
		local made = build(id)
		if made then
			held[id] = made
		end
		return made
	end
	return h
end

local function show(h: Held?, camera: Camera)
	if shown == h then
		return
	end
	if shown then
		shown.model.Parent = nil
	end
	shown = h
	hiddenFade = -1
	if h then
		h.model.Parent = camera
	end
end

local function now(): number
	return Workspace:GetServerTimeNow()
end

-- The held gun's muzzle, or nil when no gun shows (or a scope covers it).
function Viewmodel.muzzle(): Attachment?
	local h = shown
	return if h and h.model.Parent and state.scope < 0.5 then h.muzzle else nil
end

-- The local player fired. Starts the kick and returns where the muzzle is (for the puff), or nil when no gun shows.
function Viewmodel.shot(boosted: boolean): Vector3?
	state.kickAt = os.clock()
	state.kickBoosted = boosted
	state.boostSpent = state.boostSpent or boosted
	local muzzle = Viewmodel.muzzle()
	return if muzzle then muzzle.WorldPosition else nil
end

local function boostedNow(player: Player): boolean
	local id = state.weapon
	local config = id and WeaponConfig.Weapons[id]
	return config ~= nil and ViewmodelMath.boosted(player:GetAttribute("Ammo"), config.lastShotMultiplier)
end
Viewmodel.boostedNow = boostedNow

local seen: ViewmodelMath.Visibility = {
	alive = false,
	ragdolled = false,
	ownCamera = false,
	firstPerson = false,
	phase = nil,
	inRound = nil,
}
local function isVisible(player: Player, camera: Camera): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local head = character and character:FindFirstChild("Head")
	local eye = camera.CFrame.Position
	seen.alive = humanoid ~= nil and humanoid.Health > 0
	seen.ragdolled = character ~= nil and character:GetAttribute("Ragdolled") == true
	seen.ownCamera = humanoid ~= nil and camera.CameraSubject == humanoid
	-- Near the head, or zoomed onto the camera's focus: a taller skin can put the head further from the eye.
	seen.firstPerson = (camera.Focus.Position - eye).Magnitude < Viewmodel.FIRST_PERSON_DISTANCE
		or head ~= nil
			and head:IsA("BasePart")
			and (eye - head.Position).Magnitude < Viewmodel.FIRST_PERSON_DISTANCE
	seen.phase = Workspace:GetAttribute("RoundPhase") :: string?
	seen.inRound = player:GetAttribute("InRound") :: boolean?
	return ViewmodelMath.visible(seen)
end

local function approach(current: number, target: number, rate: number): number
	if current < target then
		return math.min(current + rate, target)
	end
	return math.max(current - rate, target)
end

-- How the camera turned since last frame, in degrees right and up, scaled to the sway window.
local function turn(camera: Camera, dt: number): (number, number)
	local look = camera.CFrame.LookVector
	local last = state.lastLook
	state.lastLook = look
	if last == nil or dt <= 0 then
		return 0, 0
	end
	local yaw = math.atan2(-look.X, -look.Z) - math.atan2(-last.X, -last.Z)
	if yaw > math.pi then
		yaw -= 2 * math.pi
	elseif yaw < -math.pi then
		yaw += 2 * math.pi
	end
	local pitch = math.asin(math.clamp(look.Y, -1, 1)) - math.asin(math.clamp(last.Y, -1, 1))
	local k = ViewmodelMath.SWAY_WINDOW / dt
	return -math.deg(yaw) * k, math.deg(pitch) * k
end

local function step(dt: number)
	local camera = Workspace.CurrentCamera
	local player = Players.LocalPlayer
	if not camera then
		return
	end
	local id = state.weapon
	if not id or not isVisible(player, camera) then
		show(nil, camera)
		state.lastLook = nil
		state.fallSpeed = 0 -- a knockout in mid-air must not dip the gun on respawn
		return
	end
	local clock = os.clock()
	local serverNow = now()
	local tune = ViewmodelMath.tuning(id)
	local calm = GuiService.ReducedMotionEnabled

	-- Which weapon shows: the old one for the first half of a swap, then the new one.
	local swapT = clock - state.swapAt
	local swapping = swapT < WeaponConfig.SwapSeconds
	local drawId = if swapping and swapT < ViewmodelMath.SWAP_CHANGE and state.swapFrom then state.swapFrom else id
	local h = get(drawId)
	local source = if h then armsSource(player) else nil
	if h and h.armsOf ~= source then
		dress(h, source)
	end
	show(h, camera)
	if not h then
		return
	end
	local drawTune = ViewmodelMath.tuning(drawId)

	-- Scope (Sniper): tuck away while the camera is zoomed to the scope.
	local scopeFov = WeaponConfig.Weapons[id] and WeaponConfig.Weapons[id].scopeFieldOfView
	local scoped = scopeFov ~= nil and math.abs(camera.FieldOfView - scopeFov) < 0.5
	state.scope = approach(
		state.scope,
		if scoped then 1 else 0,
		dt / (if scoped then ViewmodelMath.SCOPE_IN else ViewmodelMath.SCOPE_OUT)
	)

	-- The motion state picks how much of the always-on layers to keep.
	local kickKeys = if state.kickBoosted then drawTune.kickBoosted else drawTune.kick
	local kickT = clock - state.kickAt
	local dodgeT = clock - state.dodgeAt
	local reloadAlpha = ViewmodelMath.reloadAlpha(serverNow, state.reloadStart, state.reloadEnd)
	local mode = if state.scope > 0
		then "scoped"
		elseif swapping then "swapping"
		elseif dodgeT < tune.dodge[#tune.dodge].t then "dodging"
		elseif reloadAlpha then "reloading"
		elseif kickT < kickKeys[#kickKeys].t then "firing"
		else "normal"
	local target = ViewmodelMath.LAYERS[mode]
	local rate = dt / ViewmodelMath.BLEND_SECONDS
	for name, value: number in target :: any do
		layer[name] = approach(layer[name], if calm then 0 else value, rate)
	end

	-- Always-on layers.
	ViewmodelMath.clear(ordinary)
	ViewmodelMath.add(ordinary, ViewmodelMath.idle(drawTune, clock, scratch), layer.idle)

	local h2, v2 = turn(camera, dt)
	ViewmodelMath.swayTarget(drawTune, h2, v2, swayTarget)
	for _, f in FIELDS do
		local x, v = ViewmodelMath.spring(
			(swayPos :: any)[f],
			(swayVel :: any)[f],
			(swayTarget :: any)[f],
			drawTune.sway.hz,
			drawTune.sway.zeta,
			dt
		);
		(swayPos :: any)[f] = x;
		(swayVel :: any)[f] = v
	end
	ViewmodelMath.add(ordinary, swayPos, layer.sway)

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	if humanoid and root then
		local velocity = root.AssemblyLinearVelocity
		local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
		local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		local want = if grounded then math.clamp(speed / ViewmodelMath.FULL_WALK_SPEED, 0, 1) else 0
		local blend = if want > state.bobWeight then drawTune.bob.blendIn else drawTune.bob.blendOut
		state.bobWeight = approach(state.bobWeight, want, dt / blend)
		if state.bobWeight > 0 then
			state.bobPhase = (state.bobPhase + 2 * math.pi * drawTune.bob.hz * dt) % (2 * math.pi)
		end
		if not grounded then
			state.fallSpeed = math.max(state.fallSpeed, -velocity.Y)
		elseif state.fallSpeed > 0 then
			state.landAt = clock
			state.landScale = math.clamp(state.fallSpeed / ViewmodelMath.LANDING_FULL_SPEED, 0, 1)
			state.fallSpeed = 0
		end
	end
	ViewmodelMath.add(ordinary, ViewmodelMath.bob(drawTune, state.bobPhase, state.bobWeight, scratch), layer.bob)
	ViewmodelMath.add(
		ordinary,
		ViewmodelMath.sample(drawTune.landing, clock - state.landAt, scratch),
		layer.landing * state.landScale
	)

	-- One-shot motions.
	if drawId == id then
		ViewmodelMath.add(ordinary, ViewmodelMath.sample(kickKeys, kickT, scratch))
	end
	if not calm then
		ViewmodelMath.add(ordinary, ViewmodelMath.dodge(drawTune, dodgeT, state.dodgeSide, scratch))
	end
	ViewmodelMath.limit(drawTune, ordinary)

	-- State motions that lower the gun on purpose (not limited).
	ViewmodelMath.clear(extra)
	if reloadAlpha and drawId == id then
		ViewmodelMath.add(extra, ViewmodelMath.sample(drawTune.reload, reloadAlpha, scratch))
	end
	if swapping then
		local keys = if drawId == id then drawTune.swapIn else drawTune.swapOut
		ViewmodelMath.add(extra, ViewmodelMath.sample(keys, swapT, scratch))
	end
	local fade = ViewmodelMath.scope(state.scope, scratch)
	ViewmodelMath.add(extra, scratch)
	ViewmodelMath.add(ordinary, extra)

	local rest = Viewmodel.REST[drawId] or Viewmodel.REST[WeaponConfig.DefaultWeaponId]
	local offset = (rest + Vector3.new(ordinary.x, ordinary.y, ordinary.z)) * Viewmodel.VIEW_SCALE
	local rotation = CFrame.Angles(math.rad(ordinary.pitch), math.rad(ordinary.yaw), math.rad(ordinary.roll))
	h.model:PivotTo(camera.CFrame * CFrame.new(offset) * rotation * REST_ROTATION)

	if math.abs(fade - hiddenFade) > 0.01 then
		hiddenFade = fade
		for _, part in h.parts do
			part.LocalTransparencyModifier = fade
		end
	end

	-- The 2x last-noodle glow: pulses twice a second (steady under reduced motion), fades with the scope tuck.
	local glowing = drawId == id and not state.boostSpent and boostedNow(player)
	state.glow = approach(state.glow, if glowing then 1 else 0, dt / (if glowing then 0.12 else 0.08))
	if state.glow > 0 and fade < 1 then
		local brightness = (if calm then 1 else ViewmodelMath.glow(clock)) * state.glow * (1 - fade)
		h.glow.Transparency = 1 - 0.55 * brightness
		h.light.Brightness = 2 * brightness
		h.light.Enabled = true
	elseif h.light.Enabled then
		h.glow.Transparency = 1
		h.light.Enabled = false
	end
end

-- Whether the weapon is on screen this frame (the weapon strip shows with it).
function Viewmodel.isShown(): boolean
	return shown ~= nil
end

local started = false

-- `dodged` is Remotes.Dodged. Call once from the client entry point.
function Viewmodel.start(dodged: RemoteEvent)
	if started then
		return
	end
	started = true
	local player = Players.LocalPlayer

	local function onWeapon()
		local id = player:GetAttribute("Weapon")
		if typeof(id) ~= "string" or id == state.weapon then
			return
		end
		if state.weapon ~= nil then
			state.swapFrom = state.weapon
			state.swapAt = os.clock()
		end
		state.weapon = id
		task.defer(get, id) -- clone ahead of the first frame that needs it
	end
	player:GetAttributeChangedSignal("Weapon"):Connect(onWeapon)
	player:GetAttributeChangedSignal("Ammo"):Connect(function()
		state.boostSpent = false
	end)
	-- The shirt and skin arrive after the character spawns: copy the arms again once they have.
	-- shortcut: a look changed later in the same life (no such feature at launch) keeps the old arms until respawn.
	player.CharacterAppearanceLoaded:Connect(function()
		for _, h in held do
			h.armsOf = nil
		end
	end)
	onWeapon()

	local reloadStarts: { [number]: number } = {}
	player:GetAttributeChangedSignal("ReloadEndsAt"):Connect(function()
		local endsAt = player:GetAttribute("ReloadEndsAt")
		local t = now()
		if typeof(endsAt) == "number" and endsAt > t then
			state.reloadStart, state.reloadEnd = ViewmodelMath.reloadStart(reloadStarts, endsAt, t), endsAt
		else
			state.reloadEnd = 0
		end
	end)

	dodged.OnClientEvent:Connect(function(payload: any)
		if typeof(payload) ~= "table" or payload.combatantId ~= player.UserId then
			return
		end
		local camera = Workspace.CurrentCamera
		local direction = payload.direction
		if not camera or typeof(direction) ~= "Vector3" or direction.Magnitude < 1e-3 then
			return
		end
		local side = camera.CFrame.RightVector:Dot(direction.Unit)
		state.dodgeSide = if math.abs(side) < 0.3 then 0 else math.sign(side)
		state.dodgeAt = os.clock()
	end)

	-- Last of the camera binds, so the gun is placed from the final view and rolls with it (#165). Binds at the same
	-- priority have no promised order (at Camera + 3 the hit shake, bound later, ran after this and the gun wobbled
	-- against the screen), so every bind that moves the camera sits below this one. Render binds in src/client:
	--   Camera       Roblox's camera module
	--   Camera + 1   BonkAim (AimController: scales a touch or gamepad turn), BananaPeelSpin (SpinController: the
	--                banana spin's turn; BonkAim skips the frames a spin holds), SpawnFacing's hold (a few frames
	--                at a spawn), Spectate (Scriptable camera only; the others act on Custom), HudController
	--                (reads the camera for the storm arrow only)
	--   Camera + 2   DodgeLean's camera roll (BonkDodgeRoll)
	--   Camera + 3   HitFeedback's shake roll (BonkHitShake)
	--   Camera + 4   this viewmodel (reads the camera, moves only the gun)
	--   Camera + 10  the menus' free mouse (MouseBehavior and MouseIconEnabled, no camera)
	--   Input + 1    TouchControls' jump button (no camera)
	-- RenderStepped listeners (BlasterController, ShotVisuals, Knockout, CardIcons and others) are not ordered
	-- by this list.
	RunService:BindToRenderStep(Viewmodel.BIND_NAME, Enum.RenderPriority.Camera.Value + 4, step)
end

return Viewmodel
