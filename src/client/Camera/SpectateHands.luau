--!strict
-- The arms and gun of the fighter you watch (#28), in first person and moving like your own. Spectate hides their body, or
-- you would look out of the inside of their head, and that took their hands and their gun too.
--   * Viewmodel draws the local player and nobody else. This is a second, smaller one from the same parts: ViewmodelArms
--     copies their arms, ViewmodelMath, ViewmodelRun, ViewmodelReload and ReloadPlay move them. Only the state is here.
--   * It shows what every client is told anyway, no remote of its own: the Player attributes `Weapon`, `ReloadEndsAt` and
--     `ReloadTime`, and the shots (ShotFired). A bot has no such attributes: its gun is the one it last shot with, the
--     starter pistol until then, and its reloads don't show.
--   * Left out: sway, landing, dodge, the scope, a card play, and a reload's toss and crumbs.
--   * Reduced Motion, as in Viewmodel: no idle and no run, a smaller reload.
-- Spectate calls `draw` every frame at Viewmodel's place in the render order: after everything that moves the camera.
-- Spec: tests/unit/client/Camera/SpectateHands.spec.luau

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Types = require(ReplicatedStorage.Shared.Types)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local StandInPistol = require(script.Parent.Parent.Weapons.StandInPistol)
local vfx = script.Parent.Parent.vfx
local CombatFx = require(vfx.CombatFx)
local PistolFx = require(vfx.PistolFx)
local ReloadPlay = require(vfx.Viewmodel.ReloadPlay)
local ReloadProps = require(vfx.Viewmodel.ReloadProps)
local Viewmodel = require(vfx.Viewmodel.Viewmodel)
local ViewmodelArms = require(vfx.Viewmodel.ViewmodelArms)
local ViewmodelLook = require(vfx.Viewmodel.ViewmodelLook)
local ViewmodelMath = require(vfx.Viewmodel.ViewmodelMath)
local ViewmodelReload = require(vfx.Viewmodel.ViewmodelReload)
local ViewmodelRun = require(vfx.Viewmodel.ViewmodelRun)

local SpectateHands = {}

local SCALE = Viewmodel.MODEL_SCALE * Viewmodel.VIEW_SCALE -- the gun model's own studs to studs as drawn
local AIR_SPEED = 12 -- studs/s up or down that is no slope: the engine doesn't say whether another body is on the ground

type Hands = {
	id: string, -- the gun
	model: Model, -- the gun, with the arms and a reload's things in it
	muzzle: Attachment?,
	hand: BasePart, -- the off hand and the rest of its arm
	lower: BasePart,
	upper: BasePart,
	side: ViewmodelArms.Side,
	ammo: ReloadProps.Prop?,
	cover: ReloadProps.Prop?,
}

local hands: Hands? = nil
local watched: Model? = nil
local weapon = WeaponConfig.DefaultWeaponId :: string
local rest = Viewmodel.REST[weapon]
local swap = ViewmodelMath.newSwap()
local run = ViewmodelRun.new()
local play = ReloadPlay.new()
local reloadStart, reloadEnd = 0, 0
local kickAt, kickBoosted = -math.huge, false
local pose, scratch, reloadPose = ViewmodelMath.newPose(), ViewmodelMath.newPose(), ViewmodelMath.newPose()

local look: ViewmodelReload.Look = {
	pivot = CFrame.identity,
	scale = SCALE,
	viewScale = Viewmodel.VIEW_SCALE,
	hold = CFrame.identity,
	wrist = CFrame.identity,
	grip = CFrame.identity,
	halfHand = 0,
	fieldOfView = 70,
	aspect = 16 / 9,
	touch = false, -- there is no weapon bar to keep clear of
}

-- Takes the hands away and forgets whose they were.
function SpectateHands.clear()
	if hands then
		hands.model:Destroy()
		hands = nil
	end
	watched = nil
	swap = ViewmodelMath.newSwap()
	run = ViewmodelRun.new()
	play = ReloadPlay.new()
	reloadStart, reloadEnd = 0, 0
	kickAt = -math.huge
end

-- Nil while an arm part is still loading: the next frame tries again.
local function build(body: Model, id: string): Hands?
	local at = ViewmodelArms.POSES[id] or ViewmodelArms.POSES[WeaponConfig.DefaultWeaponId]
	local arms = ViewmodelArms.build(body, at, Viewmodel.ARMS_SIZE)
	if not arms then
		return nil
	end
	local weapons = ReplicatedStorage:FindFirstChild("Weapons")
	local source = weapons and weapons:FindFirstChild(id)
	local model = if source and source:IsA("Model") then source:Clone() else StandInPistol.model()
	model.Name = "Hands_" .. id
	model:ScaleTo(model:GetScale() * SCALE)
	ViewmodelLook.paint(model, id, SCALE)
	arms:ScaleTo(arms:GetScale() * SCALE)
	arms:PivotTo(model:GetPivot())
	local hand = arms:FindFirstChild("LeftHand") :: BasePart
	look.hold = model:GetPivot():ToObjectSpace(hand.CFrame)
	look.wrist, look.grip = at.Left.wrist, ViewmodelArms.grip(hand, "Left")
	look.halfHand = hand.Size.X / 2 / SCALE
	arms.Parent = model
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanTouch = false
			item.CanQuery = false
			item.CastShadow = false
			item.LocalTransparencyModifier = 0 -- copied from a hidden body
		elseif item:IsA("Decal") then
			item.LocalTransparencyModifier = 0
		end
	end
	local muzzle = model:FindFirstChild("Muzzle", true)
	local reload = ViewmodelReload.of(id)
	return {
		id = id,
		model = model,
		muzzle = if muzzle and muzzle:IsA("Attachment") then muzzle else nil,
		hand = hand,
		lower = arms:FindFirstChild("LeftLowerArm") :: BasePart,
		upper = arms:FindFirstChild("LeftUpperArm") :: BasePart,
		side = at.Left,
		ammo = if reload.ammo then ReloadProps.ammo(reload.ammo.model) else nil,
		cover = if reload.cover then ReloadProps.cover() else nil,
	}
end

-- The gun's pivot in the camera's axes, `p` off its rest pose.
local function pivotOf(p: ViewmodelMath.Pose): CFrame
	return CFrame.new((rest + Vector3.new(p.x, p.y, p.z)) * Viewmodel.VIEW_SCALE)
		* CFrame.Angles(math.rad(p.pitch), math.rad(p.yaw), math.rad(p.roll))
		* Viewmodel.REST_ROTATION
end

local function put(h: Hands, prop: ReloadProps.Prop?, at: CFrame?, size: number)
	if prop and at and size > 0 then
		ReloadProps.place(prop, at, size * SCALE, h.model)
	elseif prop then
		ReloadProps.hide(prop)
	end
end

-- The off hand, on the gun or at a reload's work, with what it brings.
local function poseOffHand(h: Hands, camera: Camera, calm: boolean)
	local reload, t, weight = play.reload, play.t, play.hand
	local at, wrist, away = ViewmodelReload.handAt(reload, t, look, weight, calm)
	h.hand.CFrame = camera.CFrame * at
	h.lower.CFrame, h.upper.CFrame = ViewmodelArms.chain(
		h.hand,
		h.lower,
		h.upper,
		"Left",
		h.hand.CFrame,
		wrist,
		h.side.elbow:Lerp(CFrame.identity, away) -- as in Viewmodel: a straight arm off the gun hides its open end
	)
	local low = ViewmodelReload.low(h.id, t, look.fieldOfView)
	local ammoAt, size = ViewmodelReload.ammoAt(reload, t, look, at, weight, calm, low, pivotOf, play.letGo)
	put(h, h.ammo, if ammoAt then camera.CFrame * ammoAt else nil, size)
	local window = camera.CFrame * look.pivot * CFrame.new(ViewmodelReload.COVER_AT * SCALE)
	put(h, h.cover, window, ViewmodelReload.cover(reload, t) * weight)
end

local function isUp(body: Model, signals: Instance): boolean
	local humanoid = body:FindFirstChildOfClass("Humanoid")
	return ViewmodelMath.visible({
		alive = humanoid ~= nil and humanoid.Health > 0,
		ragdolled = body:GetAttribute("Ragdolled") == true,
		ownCamera = true,
		firstPerson = true,
		phase = Workspace:GetAttribute("RoundPhase") :: string?,
		inRound = signals:GetAttribute("InRound") :: boolean?,
	})
end

local function number(value: unknown): number
	return if type(value) == "number" then value else 0
end

-- One frame at `clock` (os.clock) of the hands of `body`. `signals` carries their attributes: the Player, or a bot's body.
-- Without them, or while that fighter is down, no hands show.
function SpectateHands.draw(camera: Camera, dt: number, clock: number, body: Model?, signals: Instance?)
	if not body or not signals or not isUp(body, signals) then
		SpectateHands.clear()
		return
	end
	local told = signals:GetAttribute("Weapon")
	local held = if type(told) == "string" then told else WeaponConfig.DefaultWeaponId
	if body ~= watched then
		SpectateHands.clear()
		watched, weapon = body, held
	elseif held ~= weapon then
		weapon = held
		if signals ~= body then -- a bot's change is known by its shot: too late to swap first
			ViewmodelMath.swapStart(swap, clock)
		end
	end
	local id = ViewmodelMath.swapGun(swap, clock, held, hands and hands.id)
	if not hands or hands.id ~= id then
		if hands then
			hands.model:Destroy()
		end
		hands = build(body, id)
	end
	local h = hands
	if not h then
		return
	end
	rest = Viewmodel.REST[id] or Viewmodel.REST[WeaponConfig.DefaultWeaponId]
	local calm = GuiService.ReducedMotionEnabled
	local tune = ViewmodelMath.tuning(id)
	local viewport = camera.ViewportSize
	look.fieldOfView = camera.FieldOfView
	look.aspect = if viewport.Y > 0 then viewport.X / viewport.Y else 16 / 9

	-- The reload: only its end is sent. The start is `ReloadTime` before that, so one you join half way is half way.
	local now, endsAt = Workspace:GetServerTimeNow(), number(signals:GetAttribute("ReloadEndsAt"))
	if endsAt ~= reloadEnd then
		reloadStart, reloadEnd = math.min(now, endsAt - number(signals:GetAttribute("ReloadTime"))), endsAt
	end
	local alpha = if swap.awayAt then nil else ViewmodelMath.reloadAlpha(now, reloadStart, reloadEnd)
	ReloadPlay.step(play, {
		id = id,
		dt = dt,
		alpha = alpha,
		seconds = reloadEnd - reloadStart,
		free = true,
		again = false,
		changed = true, -- leaves out the toss
	})

	local root = body:FindFirstChild("HumanoidRootPart")
	local velocity = if root and root:IsA("BasePart") then root.AssemblyLinearVelocity else Vector3.zero
	local side, ahead = ViewmodelMath.dashParts(camera.CFrame.RightVector, velocity)
	local swapping = clock - swap.at < WeaponConfig.SwapSeconds
	ViewmodelRun.step(run, {
		time = clock,
		dt = dt,
		side = side,
		ahead = ahead,
		grounded = math.abs(velocity.Y) < AIR_SPEED,
		dashing = false,
		busy = swapping or alpha ~= nil,
		soft = if swapping then 0 elseif alpha then ViewmodelMath.LAYERS.reloading.run else 1,
		calm = calm,
	})

	ViewmodelMath.clear(pose)
	if not calm then
		ViewmodelMath.add(pose, ViewmodelMath.idle(tune, clock, scratch), 1 - 0.7 * run.weight)
	end
	ViewmodelMath.add(pose, ViewmodelRun.motion(run, id, 1, scratch))
	local kick = if kickBoosted then tune.kickBoosted else tune.kick
	ViewmodelMath.add(pose, ViewmodelMath.sample(kick, clock - kickAt, scratch))
	ViewmodelMath.limit(tune, pose)
	ViewmodelMath.add(pose, ViewmodelRun.carry(run, id, scratch))
	ReloadPlay.pose(play, calm, look.fieldOfView, reloadPose)
	ViewmodelMath.add(pose, ViewmodelMath.swapPose(swap, tune, clock, reloadPose, scratch))

	look.pivot = pivotOf(pose)
	h.model:PivotTo(camera.CFrame * look.pivot)
	poseOffHand(h, camera, calm)
	if h.model.Parent ~= camera then
		h.model.Parent = camera
	end
end

-- The server accepted a shot by the fighter in `body`: the hands you watch kick, with the puff at their muzzle.
function SpectateHands.shot(camera: Camera, shot: Types.ShotFiredPayload, body: Model?, clock: number)
	if not body or not WeaponConfig.Weapons[shot.weaponId] then
		return
	end
	if shot.attacker < 0 then
		body:SetAttribute("Weapon", shot.weaponId) -- on this client only: nothing else tells what a bot holds
	end
	if body ~= watched then
		return
	end
	kickAt, kickBoosted = clock, shot.boosted == true
	ViewmodelRun.shot(run, shot.weaponId, clock)
	local muzzle = if hands and hands.id == shot.weaponId then hands.muzzle else nil
	if not muzzle then
		return
	elseif PistolFx.isPistol(shot.weaponId) then
		PistolFx.muzzle(muzzle)
	else
		local eye = camera.CFrame.Position
		CombatFx.playShot(shot, true, eye, muzzle.WorldPosition, kickBoosted, camera.FieldOfView)
	end
end

return SpectateHands
