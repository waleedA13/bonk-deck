--!strict
-- The arms and gun of the fighter you watch (#265), in first person. Spectate hides their body, or you would look out of
-- the inside of their head, and that took their hands and their gun too.
--   * Viewmodel draws the local player and nobody else. This is a second, much smaller one from the same parts:
--     ViewmodelArms copies their arms, ViewmodelMath has the kick and the swap. Only the state is here.
--   * It shows what every client is told anyway, no remote of its own: the attribute `Weapon` and the shots (ShotFired).
--     It is on the Player, and for a bot on its body once the server writes it there (#430). Until then a bot's gun is
--     the one it last shot with, and before its first shot the starter pistol.
--   * The small version: arms, gun, a kick per shot and the gun change. No reload, run, muzzle pop or scope (#265).
--   * The gun hangs in a folder of its own: CardPieceFx.gun takes the first Model under the camera for the gun in your
--     hands, and would dress this one in your cards.
-- Spectate calls `draw` every frame at Viewmodel's place in the render order: after everything that moves the camera.
-- Spec: tests/unit/client/Camera/SpectateHands.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Types = require(ReplicatedStorage.Shared.Types)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local StandInPistol = require(script.Parent.Parent.Weapons.StandInPistol)
local viewmodel = script.Parent.Parent.vfx.Viewmodel
local Viewmodel = require(viewmodel.Viewmodel)
local ViewmodelArms = require(viewmodel.ViewmodelArms)
local ViewmodelLook = require(viewmodel.ViewmodelLook)
local ViewmodelMath = require(viewmodel.ViewmodelMath)

local SpectateHands = {}

local SCALE = Viewmodel.MODEL_SCALE * Viewmodel.VIEW_SCALE -- the gun model's own studs to studs as drawn
local SKIN_HAND = 0.55 -- studs across, just over the widest of our skins' (0.53)
local SHOT_WITH = "SpectateShotWith" -- on a body, on this client only: the gun of its last shot
local STILL = ViewmodelMath.newPose() -- the gun at rest, for the swap

type Hands = {
	id: string, -- the gun
	holder: Folder, -- what goes under the camera
	model: Model, -- the gun, with the arms in it
}

local hands: Hands? = nil
local watched: Model? = nil
local weapon = WeaponConfig.DefaultWeaponId :: string
local swap = ViewmodelMath.newSwap()
local kickAt, kickBoosted = -math.huge, false
local pose, scratch = ViewmodelMath.newPose(), ViewmodelMath.newPose()

-- Takes the hands away and forgets whose they were.
function SpectateHands.clear()
	if not watched then
		return
	end
	if hands then
		hands.holder:Destroy()
		hands = nil
	end
	watched = nil
	swap = ViewmodelMath.newSwap()
	kickAt = -math.huge
end

-- Nil while an arm part is still loading: the next frame tries again.
local function build(body: Model, id: string): Hands?
	local at = ViewmodelArms.POSES[id] or ViewmodelArms.POSES[WeaponConfig.DefaultWeaponId]
	local arms = ViewmodelArms.build(body, at, Viewmodel.ARMS_SIZE)
	if not arms then
		return nil
	end
	-- A bot's plain body has arms twice as thick as a skin's, and they hid the gun. Thinner, not shorter: their ends
	-- would show.
	local thin = SKIN_HAND * Viewmodel.ARMS_SIZE / (arms:FindFirstChild("RightHand") :: BasePart).Size.X
	for _, part in arms:GetChildren() do
		if thin < 1 and part:IsA("BasePart") then
			local sleeve = part:IsA("Part") and part.Shape == Enum.PartType.Cylinder -- runs along X, a limb along Y
			part.Size *= if sleeve then Vector3.new(1, thin, thin) else Vector3.new(thin, 1, thin)
		end
	end
	local weapons = ReplicatedStorage:FindFirstChild("Weapons")
	local source = weapons and weapons:FindFirstChild(id)
	local model = if source and source:IsA("Model") then source:Clone() else StandInPistol.model()
	model.Name = "Hands_" .. id
	model:ScaleTo(model:GetScale() * SCALE)
	ViewmodelLook.paint(model, id, SCALE)
	arms:ScaleTo(arms:GetScale() * SCALE)
	arms:PivotTo(model:GetPivot())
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
	local holder = Instance.new("Folder")
	holder.Name = "SpectateHands"
	model.Parent = holder
	return { id = id, holder = holder, model = model }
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

-- One frame at `clock` (os.clock) of the hands of `body`. `signals` carries their attributes: the Player, or a bot's body.
-- Without them, or while that fighter is down, no hands show.
function SpectateHands.draw(camera: Camera, clock: number, body: Model?, signals: Instance?)
	if not body or not signals or not isUp(body, signals) then
		SpectateHands.clear()
		return
	end
	local told = signals:GetAttribute("Weapon")
	local held = if type(told) == "string"
		then told
		else (body:GetAttribute(SHOT_WITH) :: string?) or WeaponConfig.DefaultWeaponId
	if body ~= watched then
		SpectateHands.clear()
		watched, weapon = body, held
	elseif held ~= weapon then
		weapon = held
		if told then -- known by a shot: too late to swap first
			ViewmodelMath.swapStart(swap, clock)
		end
	end
	local id = ViewmodelMath.swapGun(swap, clock, held, hands and hands.id)
	if not hands or hands.id ~= id then
		if hands then
			hands.holder:Destroy()
		end
		hands = build(body, id)
	end
	local h = hands
	if not h then
		return
	end

	local tune = ViewmodelMath.tuning(id)
	ViewmodelMath.sample(if kickBoosted then tune.kickBoosted else tune.kick, clock - kickAt, pose)
	ViewmodelMath.add(pose, ViewmodelMath.swapPose(swap, tune, clock, STILL, scratch))
	local rest = Viewmodel.REST[id] or Viewmodel.REST[WeaponConfig.DefaultWeaponId]
	h.model:PivotTo(
		camera.CFrame
			* CFrame.new((rest + Vector3.new(pose.x, pose.y, pose.z)) * Viewmodel.VIEW_SCALE)
			* CFrame.Angles(math.rad(pose.pitch), math.rad(pose.yaw), math.rad(pose.roll))
			* Viewmodel.REST_ROTATION
	)
	if h.holder.Parent ~= camera then
		h.holder.Parent = camera
	end
end

-- The server accepted a shot by the fighter in `body`: the hands you watch kick.
function SpectateHands.shot(shot: Types.ShotFiredPayload, body: Model?, clock: number)
	if not body or not WeaponConfig.Weapons[shot.weaponId] then
		return
	end
	body:SetAttribute(SHOT_WITH, shot.weaponId)
	if body == watched then
		kickAt, kickBoosted = clock, shot.boosted == true
	end
end

return SpectateHands
