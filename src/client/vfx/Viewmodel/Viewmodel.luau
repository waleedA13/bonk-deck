--!strict
-- The held weapon in first person (#82): our starter pistol (#177; a stand-in until #176's model lands), Chicken
-- Blaster or Noodle Sniper held by the player's own arms, low and right of the crosshair, moving with the curves in
-- ViewmodelMath (idle, sway, landing, kick, swap, dodge, scope tuck, 2x glow), ViewmodelRun and ViewmodelReload.
--   * One model per weapon, cloned once from ReplicatedStorage.Weapons the first time it's held, then reused.
--   * Lives under the camera, local only. Every part is anchored, shadowless and out of collisions and queries.
--   * Drawn at VIEW_SCALE: half the distance and half the size gives the same picture with half the wall poke-through.
--   * Hidden when knocked out, ragdolled, spectating (#19), in the draft or at match end, or out of first person.
--   * Roblox's reduced motion setting turns off the idle, sway, run, landing and dodge motion; kick, swap and scope stay,
--     and a reload keeps its hand but moves less and tosses nothing.
-- Dodges (#296): DodgeController calls `dodge` on the press, so ping never delays the gun.
-- Shots: FxController.shotFired calls `shot`, which starts the kick and says where the muzzle is for the puff.
-- Reloads: the off hand fetches the ammo and brings it to the gun (ViewmodelReload has the motion, ReloadPlay says how
-- much of it plays, ReloadProps makes the things). A card play or a swap takes the hand away from it.
-- Cards (#138): `playCard` pulls the card out of the pocket with the off hand, shows its face, slams it onto the gun or
-- plays that card's own hand and gun move, and puts the hand back (ViewmodelCard). Only the off hand moves, so firing never waits. `socket` and
-- `socketCFrame` say where the card, hands, forearm, magazine and gun are, for CardFx's art.
-- Finish: ViewmodelLook paints gloss and soft shade on the gun.
-- Pure motion and its specs: ViewmodelMath, ViewmodelRun, ViewmodelReload, ReloadPlay, ViewmodelCard.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local StandInPistol = require(script.Parent.Parent.Parent.Weapons.StandInPistol)
local ReloadPlay = require(script.Parent.ReloadPlay)
local ReloadProps = require(script.Parent.ReloadProps)
local ViewmodelArms = require(script.Parent.ViewmodelArms)
local ViewmodelCard = require(script.Parent.ViewmodelCard)
local ViewmodelLook = require(script.Parent.ViewmodelLook)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local ViewmodelMath = require(script.Parent.ViewmodelMath)
local ViewmodelReload = require(script.Parent.ViewmodelReload)
local ViewmodelRun = require(script.Parent.ViewmodelRun)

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
Viewmodel.REST_ROTATION = CFrame.Angles(0, 0, math.rad(-4))
	* CFrame.Angles(0, math.rad(13), 0)
	* CFrame.Angles(math.rad(7), 0, 0)

local GUN_SCALE = Viewmodel.MODEL_SCALE * Viewmodel.VIEW_SCALE -- the weapon model's own studs to studs as drawn

-- The off arm's three parts and where they sit on the gun, relative to the model's pivot (restored after a card or a
-- reload). `grip` is where the hand part holds things, `half` half its width in the gun's own units.
type OffArm = {
	hand: BasePart,
	lower: BasePart,
	upper: BasePart,
	sleeve: BasePart,
	hold: { CFrame },
	grip: CFrame,
	half: number,
	moved: boolean,
}

-- What a reload brings, takes out or covers up, made once with the gun.
type Things = {
	props: { [string]: ReloadProps.Prop }, -- `ammo`, `old` (what flies out first) and `cover`, as far as it has them
	bits: { Part },
	out: boolean, -- some of it is in the world
}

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
	off: OffArm?,
	rest: { CFrame }, -- each of `gunParts` relative to the model's pivot
	tossed: CFrame?, -- where that pivot really is while a toss turns the gun's own parts inside the hands
	things: Things,
	paint: ViewmodelLook.Paint?, -- gloss and shade on the gun
	magazine: CFrame, -- relative to the model's pivot: under the gun's middle, or its `Magazine` attachment
	back: CFrame, -- relative to the model's pivot: the gun's rear end, or its `Back` attachment
}

local held: { [string]: Held } = {}
local shown: Held? = nil -- the model drawn this frame
local hiddenFade = -1 -- the LocalTransparencyModifier last written to the shown model

-- Motion state (all reused; nothing is allocated per frame but CFrames).
local state = {
	weapon = nil :: string?,
	kickAt = -math.huge,
	kickBoosted = false,
	boostSpent = false, -- the 2x shot left; the glow waits for the server's Ammo to catch up
	reloadStart = 0,
	reloadEnd = 0,
	reloadAgain = false, -- the gun was put away in the middle of this reload
	dodgeAt = -math.huge,
	dodgeSide = 0, -- how far the dash goes to the right and ahead (ViewmodelMath.dashParts)
	dodgeAhead = 0,
	dodgeKeep = 1, -- how much of the dodge shows (ViewmodelMath.dodgeKeep), blended
	landAt = -math.huge,
	landScale = 0,
	fallSpeed = 0,
	scope = 0,
	fieldOfView = 70, -- the player's own setting: the camera's, but not while it is zoomed to the scope
	glow = 0,
	lastLook = nil :: Vector3?,
	cardId = nil :: string?, -- the card being played (#138)
	cardAt = -math.huge,
	gunMoveId = nil :: string?, -- a card's gun motion on its own (gunMotion)
	gunMoveAt = -math.huge,
}
local cardPose = ViewmodelMath.newPose()
-- What a cut or a replay dropped from the hand and the gun, faded out over ViewmodelCard.CARRY from carryAt.
local carryHand, carryGun = ViewmodelMath.newPose(), ViewmodelMath.newPose()
local carryAt = -math.huge
local follow = ViewmodelMath.newPose() -- the gun's idle, sway, run and landing this frame, for the held card
local cardSocket: CFrame? = nil -- where the card sits this frame, while one is in the hand
local layer: { [string]: number } = { idle = 1, sway = 1, stride = 1, landing = 1 }
local swayPos, swayVel, swayTarget = ViewmodelMath.newPose(), ViewmodelMath.newPose(), ViewmodelMath.newPose()
local ordinary, scratch = ViewmodelMath.newPose(), ViewmodelMath.newPose()
local swap = ViewmodelMath.newSwap()
local run = ViewmodelRun.new()
local walk: ViewmodelRun.Now = {
	time = 0,
	dt = 0,
	side = 0,
	ahead = 0,
	grounded = true,
	dashing = false,
	busy = false,
	soft = 1,
	calm = false,
}
local play = ReloadPlay.new()
local playNow: ReloadPlay.Now =
	{ id = "", dt = 0, alpha = nil, seconds = 0, free = true, again = false, changed = false }
local reloadPose = ViewmodelMath.newPose()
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
	-- Card mark sockets (#138): the weapon's own `Magazine` and `Back` attachments, else from its bounds.
	local pivot = model:GetPivot()
	local rest: { CFrame } = {}
	for i, part in parts do
		rest[i] = pivot:ToObjectSpace(part.CFrame)
	end
	local box, size = model:GetBoundingBox()
	local centre = pivot:ToObjectSpace(box).Position
	local function socketFrom(name: string, fallback: Vector3): CFrame
		local a = model:FindFirstChild(name, true)
		if a and a:IsA("Attachment") then
			return pivot:ToObjectSpace(a.WorldCFrame)
		end
		return CFrame.new(fallback)
	end
	local magazine = socketFrom("Magazine", centre - Vector3.new(0, size.Y / 2, 0))
	local back = socketFrom("Back", centre + Vector3.new(0, 0, size.Z / 2))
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
	local reload = ViewmodelReload.of(id)
	local props: { [string]: ReloadProps.Prop } = {}
	if reload.ammo then
		props.ammo = ReloadProps.ammo(reload.ammo.model)
	end
	if reload.old then
		props.old = ReloadProps.ammo(reload.old.model)
	end
	if reload.cover then
		props.cover = ReloadProps.cover()
	end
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
		off = nil,
		rest = rest,
		tossed = nil,
		things = {
			props = props,
			bits = ReloadProps.bits(ViewmodelReload.bitCount(reload)),
			out = false,
		},
		paint = ViewmodelLook.paint(model, id, GUN_SCALE),
		magazine = magazine,
		back = back,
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
	h.off = nil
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
	local pivot = h.model:GetPivot()
	local hand, lower, upper =
		arms:FindFirstChild("LeftHand"), arms:FindFirstChild("LeftLowerArm"), arms:FindFirstChild("LeftUpperArm")
	local sleeve = arms:FindFirstChild("LeftSleeve") :: BasePart
	if hand and lower and upper and hand:IsA("BasePart") and lower:IsA("BasePart") and upper:IsA("BasePart") then
		h.off = {
			hand = hand,
			lower = lower,
			upper = upper,
			sleeve = sleeve,
			hold = {
				pivot:ToObjectSpace(hand.CFrame),
				pivot:ToObjectSpace(lower.CFrame),
				pivot:ToObjectSpace(upper.CFrame),
			},
			grip = ViewmodelArms.grip(hand, "Left"),
			half = hand.Size.X / 2 / GUN_SCALE,
			moved = false,
		}
	end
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

-- Puts the gun's own parts back into the hands after a toss. The model's pivot hangs on them, so this comes first.
local function settle(h: Held)
	local pivot = h.tossed
	if pivot then
		h.tossed = nil
		for i, part in h.gunParts do
			part.CFrame = pivot * h.rest[i]
		end
	end
end

-- Takes a reload's things out of the world; they are kept for the next one.
local function clearThings(things: Things)
	if not things.out then
		return
	end
	things.out = false
	for _, prop in things.props do
		ReloadProps.hide(prop)
	end
	for _, bit in things.bits do
		bit.Parent = nil
	end
end

-- Puts the off hand back on the gun after a card play (#138) or a reload, relative to wherever the gun is now.
local function restoreOff(h: Held)
	local off = h.off
	if off and off.moved then
		local pivot = h.model:GetPivot()
		off.hand.CFrame, off.lower.CFrame, off.upper.CFrame =
			pivot * off.hold[1], pivot * off.hold[2], pivot * off.hold[3]
		off.sleeve.CFrame = ViewmodelArms.sleeveAt(off.upper, off.sleeve, "Left")
		off.moved = false
	end
end

local function show(h: Held?, camera: Camera)
	if shown == h then
		return
	end
	if shown then
		restoreOff(shown) -- a swap or a hide in the middle of a card play or a reload
		clearThings(shown.things)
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
	ViewmodelRun.shot(run, state.weapon, state.kickAt)
	local muzzle = Viewmodel.muzzle()
	return if muzzle then muzzle.WorldPosition else nil
end

-- The local player dodged along `direction` (level, length 1): starts the gun's motion for that way.
function Viewmodel.dodge(direction: Vector3)
	local camera = Workspace.CurrentCamera
	if camera then
		state.dodgeSide, state.dodgeAhead = ViewmodelMath.dashParts(camera.CFrame.RightVector, direction)
		state.dodgeAt = os.clock()
		state.dodgeKeep = 1
		ViewmodelRun.up(run, state.dodgeAt + ViewmodelMath.DODGE_SECONDS)
	end
end

-- How far the scope is up, 0 to 1 (the dodge's view tilt gives way to it).
function Viewmodel.scopeAmount(): number
	return state.scope
end

local function boostedNow(player: Player): boolean
	local id = state.weapon
	local config = id and WeaponConfig.Weapons[id]
	return config ~= nil
		and ViewmodelMath.boosted(
			player:GetAttribute("Ammo"),
			config.lastShotMultiplier,
			player:GetAttribute("ReloadEndsAt")
		)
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

local CARD_SCALE = Viewmodel.ARMS_SIZE * GUN_SCALE -- the arms' drawn size

local drawnRest = Viewmodel.REST[WeaponConfig.DefaultWeaponId] -- of the gun on screen

-- The pivot of the gun on screen in the camera's axes, `p` off its rest pose.
local function pivotOf(p: Pose): CFrame
	return CFrame.new((drawnRest + Vector3.new(p.x, p.y, p.z)) * Viewmodel.VIEW_SCALE)
		* CFrame.Angles(math.rad(p.pitch), math.rad(p.yaw), math.rad(p.roll))
		* Viewmodel.REST_ROTATION
end

local atPose = ViewmodelMath.newPose()

-- The same pivot where its reload has the gun at key time `t`: what flies off a hit starts there.
local function pivotAt(t: number): CFrame
	ViewmodelReload.gun(play.reload, t, false, atPose)
	atPose.y -= ViewmodelReload.low(play.id, t, state.fieldOfView)
	return pivotOf(atPose)
end

local function aspectOf(camera: Camera): number
	local viewport = camera.ViewportSize
	return if viewport.Y > 0 then viewport.X / viewport.Y else 16 / 9
end

local function onTouch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

local look: ViewmodelReload.Look = {
	pivot = CFrame.identity,
	scale = GUN_SCALE,
	viewScale = Viewmodel.VIEW_SCALE,
	hold = CFrame.identity,
	wrist = CFrame.identity,
	grip = CFrame.identity,
	halfHand = 0,
	fieldOfView = 70,
	aspect = 16 / 9,
	touch = false,
}
-- Where a reload has the off hand this frame, in the camera's axes (nil: it doesn't), and the bends that go with it.
local reloadHand = { at = nil :: CFrame?, wrist = CFrame.identity, elbow = CFrame.identity }

local function leftHold(h: Held): ViewmodelArms.Side
	return (ViewmodelArms.POSES[h.id] or ViewmodelArms.POSES[WeaponConfig.DefaultWeaponId]).Left
end

local function findReloadHand(h: Held, camera: Camera, pivot: CFrame, calm: boolean)
	local off = h.off
	if not off or play.hand <= 0 then
		reloadHand.at = nil
		return
	end
	local side = leftHold(h)
	look.pivot, look.hold, look.wrist = pivot, off.hold[1], side.wrist
	look.grip, look.halfHand = off.grip, off.half
	look.fieldOfView, look.aspect, look.touch = camera.FieldOfView, aspectOf(camera), onTouch()
	local at, wrist, away = ViewmodelReload.handAt(play.reload, play.t, look, play.hand, calm)
	reloadHand.at, reloadHand.wrist = at, wrist
	-- A straight arm off the gun: it heads down out of the view, so its open end never shows
	reloadHand.elbow = side.elbow:Lerp(CFrame.identity, away)
end

-- The off hand: on the gun, at a reload's work (`reloadHand`), or with a card (#138), `t` seconds in, which takes it from
-- either. The card's hand blends from there to the card pose (ViewmodelCard), held at a screen position so it lands on
-- the same spot at any field of view. The rest of the arm hangs off the hand (ViewmodelArms.chain). Also sets where the
-- card is for `socket("card")`.
local function poseOffHand(h: Held, camera: Camera, t: number, calm: boolean)
	local times = ViewmodelCard.TIMES
	local cardUp = t >= 0 and t < times.done
	if not cardUp then
		cardSocket = nil
		if not reloadHand.at then
			restoreOff(h)
			return
		end
	end
	local off = h.off
	local handAt = if reloadHand.at then camera.CFrame * reloadHand.at else CFrame.identity
	if off and not reloadHand.at then
		handAt = h.model:GetPivot() * off.hold[1]
	end
	local weight = 0
	if cardUp then
		weight = ViewmodelCard.handAt(state.cardId, t, calm, cardPose)
		local left = ViewmodelCard.carry(os.clock() - carryAt)
		ViewmodelMath.add(cardPose, carryHand, left)
		ViewmodelMath.add(cardPose, follow, ViewmodelCard.FOLLOW) -- the body's motion, so the card isn't pinned to the glass
		if onTouch() then
			cardPose.x += ViewmodelCard.TOUCH.x
			cardPose.y += ViewmodelCard.TOUCH.y
		end
		local onCard = camera.CFrame
			* ViewmodelCard.place(cardPose, camera.FieldOfView, aspectOf(camera), Viewmodel.VIEW_SCALE)
		if off then
			local resting = camera.CFrame * pivotOf(ViewmodelMath.ZERO)
			handAt = ViewmodelCard.blend(handAt, resting * off.hold[1], onCard, weight, leftHold(h).lean)
		else
			handAt = onCard
		end
		-- In the fingers all the way, the swing onto the gun too
		cardSocket = if weight > 0 and ViewmodelCard.socketUp(t, carryHand, left)
			then ViewmodelCard.cardOn(handAt, CARD_SCALE)
			else nil
	end
	if not off then
		return -- no arms yet: the card still has its place
	end
	local side = leftHold(h)
	local wrist, elbow = side.wrist, side.elbow
	if reloadHand.at then
		wrist, elbow = reloadHand.wrist, reloadHand.elbow
	end
	local lowerAt, upperAt = ViewmodelArms.chain(
		off.hand,
		off.lower,
		off.upper,
		"Left",
		handAt,
		wrist:Lerp(ViewmodelCard.WRIST, weight),
		elbow:Lerp(ViewmodelCard.ELBOW, weight)
	)
	off.hand.CFrame, off.lower.CFrame, off.upper.CFrame = handAt, lowerAt, upperAt
	off.sleeve.CFrame = ViewmodelArms.sleeveAt(off.upper, off.sleeve, "Left")
	off.moved = true
end

local function put(prop: ReloadProps.Prop?, camera: Camera, at: CFrame?, size: number, fade: number)
	if not prop then
		return
	end
	if at and size > 0 then
		ReloadProps.place(prop, camera.CFrame * at, size, camera, fade)
	else
		ReloadProps.hide(prop)
	end
end

-- A reload's things: the ammo in the hand, in the air or on the gun, what flies out first, the empty window, the crumbs.
-- They go away with the hand.
local function drawThings(h: Held, camera: Camera, pivot: CFrame, fade: number, calm: boolean)
	local things, reload, t, weight = h.things, play.reload, play.t, play.hand
	local hand = reloadHand.at
	if not hand or fade >= 1 then
		clearThings(things)
		return
	end
	things.out = true
	local low = ViewmodelReload.low(h.id, t, state.fieldOfView)
	local at, size = ViewmodelReload.ammoAt(reload, t, look, hand, weight, calm, low, pivotOf, play.letGo)
	put(things.props.ammo, camera, at, size * GUN_SCALE, fade)
	at, size = nil, 0
	if not calm then
		at, size = ViewmodelReload.oldAt(reload, play.at, play.seconds, GUN_SCALE, pivotAt)
	end
	put(things.props.old, camera, at, size * weight * GUN_SCALE, fade)
	local window = pivot * CFrame.new(ViewmodelReload.COVER_AT * GUN_SCALE)
	put(things.props.cover, camera, window, ViewmodelReload.cover(reload, t) * weight * GUN_SCALE, fade)
	for i, bit in things.bits do
		local bitAt: CFrame?, width: number, color: ViewmodelReload.BitColor = nil, 0, "corn"
		if weight >= 1 and not calm then
			bitAt, width, color = ViewmodelReload.bitAt(reload, i, play.at, play.seconds, GUN_SCALE, pivotAt)
		end
		if bitAt then
			bit.Size = Vector3.new(width, 0.8 * width, width)
			bit.CFrame = camera.CFrame * bitAt
			bit.LocalTransparencyModifier = fade
			if not bit.Parent then
				bit.Color = ReloadProps.BIT_COLORS[color]
				bit.Parent = camera
			end
		elseif bit.Parent then
			bit.Parent = nil
		end
	end
end

-- Throws the gun inside the hands: only its own parts turn, until `settle` puts them back.
local function toss(h: Held, calm: boolean)
	local thrown = if play.hand > 0
		then ViewmodelReload.tossAt(play.reload, play.t, play.hand, calm, play.letGo)
		else nil
	if not thrown then
		return
	end
	local pivot = h.model:GetPivot()
	h.tossed = pivot
	local at = pivot * (thrown.Rotation + thrown.Position * GUN_SCALE)
	for i, part in h.gunParts do
		part.CFrame = at * h.rest[i]
	end
end

local function step(dt: number)
	local camera = Workspace.CurrentCamera
	local player = Players.LocalPlayer
	if not camera then
		return
	end
	local id = state.weapon
	if shown then
		settle(shown)
	end
	if not id or not isVisible(player, camera) then
		show(nil, camera)
		cardSocket = nil
		state.cardAt = -math.huge -- no card play carries over a knockout or a menu
		state.lastLook = nil
		state.fallSpeed = 0 -- a knockout in mid-air must not dip the gun on respawn
		ViewmodelRun.rest(run)
		ReloadPlay.rest(play)
		return
	end
	local clock = os.clock()
	local serverNow = now()
	local calm = GuiService.ReducedMotionEnabled

	-- Which weapon shows: for the first half of a swap the one that was on screen, then the held one.
	local swapping = clock - swap.at < WeaponConfig.SwapSeconds
	local drawId = ViewmodelMath.swapGun(swap, clock, id, shown and shown.id)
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
	drawnRest = Viewmodel.REST[drawId] or Viewmodel.REST[WeaponConfig.DefaultWeaponId]

	-- Scope (Sniper): tuck away while the camera is zoomed to the scope.
	local scopeFov = WeaponConfig.Weapons[id] and WeaponConfig.Weapons[id].scopeFieldOfView
	local scoped = scopeFov ~= nil and math.abs(camera.FieldOfView - scopeFov) < 0.5
	state.scope = approach(
		state.scope,
		if scoped then 1 else 0,
		dt / (if scoped then ViewmodelMath.SCOPE_IN else ViewmodelMath.SCOPE_OUT)
	)
	if not scoped then
		state.fieldOfView = camera.FieldOfView
	end

	-- The motion state picks how much of the always-on layers to keep.
	local kickKeys = if state.kickBoosted then drawTune.kickBoosted else drawTune.kick
	local kickT = clock - state.kickAt
	local dodgeT = clock - state.dodgeAt
	local reloadAlpha = ViewmodelMath.reloadAlpha(serverNow, state.reloadStart, state.reloadEnd)
	local mode = if state.scope > 0
		then "scoped"
		elseif swapping then "swapping"
		elseif dodgeT < ViewmodelMath.DODGE_SECONDS then "dodging"
		elseif reloadAlpha then "reloading"
		elseif kickT < kickKeys[#kickKeys].t then "firing"
		else "normal"
	-- A swap or the scope cuts a card play short: the hand lets go, drops out of view and goes back to the gun.
	if ViewmodelCard.isCut(state.cardId, id, swapping, scoped) then
		local t = clock - state.cardAt
		local cut = ViewmodelCard.cutTo(t, state.cardId)
		if cut ~= t then
			local cutId = ViewmodelCard.cutId(state.cardId, t)
			local left = ViewmodelCard.carry(clock - carryAt)
			ViewmodelCard.jump(state.cardId, t, cutId, cut, calm, left, carryHand, carryGun)
			carryAt = clock
			state.cardId = cutId
			state.cardAt = clock - cut
		end
	end
	local cardT = clock - state.cardAt
	local cardUp = cardT >= 0 and cardT < ViewmodelCard.TIMES.done

	-- How much of the reload plays. A gun on its way down has let go of its own.
	playNow.id, playNow.dt = drawId, dt
	playNow.alpha = if swap.awayAt then nil else reloadAlpha
	playNow.seconds = state.reloadEnd - state.reloadStart
	playNow.free, playNow.again = not cardUp, state.reloadAgain
	playNow.changed = h.model:GetAttribute("CardChanged") ~= nil -- CardGunFx: what it adds must not go round in a toss
	ReloadPlay.step(play, playNow)
	ReloadPlay.pose(play, calm, state.fieldOfView, reloadPose)

	local target = ViewmodelMath.LAYERS[mode]
	local rate = dt / ViewmodelMath.BLEND_SECONDS
	for name, value in layer do
		layer[name] = approach(value, if calm then 0 else (target :: any)[name], rate)
	end

	-- Always-on layers.
	ViewmodelMath.clear(ordinary)
	ViewmodelMath.add(ordinary, ViewmodelMath.idle(drawTune, clock, scratch), layer.idle * (1 - 0.7 * run.weight))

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
	walk.side, walk.ahead, walk.grounded = 0, 0, true
	if humanoid and root then
		local velocity = root.AssemblyLinearVelocity
		local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
		walk.grounded = grounded
		if humanoid.MoveDirection.Magnitude > 0 then -- sliding on after a dodge or a push is no walk
			local level = Vector3.new(velocity.X, 0, velocity.Z)
			walk.side, walk.ahead = ViewmodelMath.dashParts(camera.CFrame.RightVector, level)
		end
		if not grounded then
			state.fallSpeed = math.max(state.fallSpeed, -velocity.Y)
		elseif state.fallSpeed > 0 then
			state.landAt = clock
			state.landScale = math.clamp(state.fallSpeed / ViewmodelMath.LANDING_FULL_SPEED, 0, 1)
			state.fallSpeed = 0
		end
	end
	walk.time, walk.dt, walk.calm = clock, dt, calm
	walk.dashing = dodgeT < ViewmodelRun.DASH_SETTLE
	walk.busy = cardUp or not (mode == "normal" or mode == "firing")
	walk.soft = target.run
	if reloadAlpha then
		ViewmodelRun.up(run, clock + ViewmodelRun.UP_AFTER_RELOAD)
	end
	ViewmodelRun.step(run, walk)
	ViewmodelMath.add(ordinary, ViewmodelRun.motion(run, drawId, layer.stride, scratch))
	ViewmodelMath.add(
		ordinary,
		ViewmodelMath.sample(drawTune.landing, clock - state.landAt, scratch),
		layer.landing * state.landScale
	)
	ViewmodelMath.add(ViewmodelMath.clear(follow), ordinary)

	-- One-shot motions. A swap doesn't cut the kick short: it plays on while the gun goes down.
	ViewmodelMath.add(ordinary, ViewmodelMath.sample(kickKeys, kickT, scratch))
	if not calm then
		if dodgeT < ViewmodelMath.DODGE_SECONDS then
			local keep = ViewmodelMath.dodgeKeep(state.kickAt > state.dodgeAt, reloadAlpha ~= nil)
			state.dodgeKeep = approach(state.dodgeKeep, keep, rate)
			ViewmodelMath.dodge(drawTune, dodgeT, state.dodgeSide, state.dodgeAhead, scratch)
			ViewmodelMath.add(ordinary, scratch, state.dodgeKeep)
		end
		-- A card's gun move (#138): from its play's activation, or on its own (gunMotion). Inside the limit box.
		ViewmodelMath.add(ordinary, ViewmodelCard.gunAt(state.cardId, cardT, scratch))
		ViewmodelMath.add(ordinary, carryGun, ViewmodelCard.carry(clock - carryAt))
		local moveT = clock - state.gunMoveAt
		if moveT >= 0 and moveT < 1 then
			ViewmodelMath.add(ordinary, ViewmodelMath.sample(ViewmodelCard.move(state.gunMoveId).gun, moveT, scratch))
		end
	end
	ViewmodelMath.limit(drawTune, ordinary)

	-- State motions that lower the gun on purpose (not limited).
	ViewmodelMath.add(ordinary, ViewmodelRun.carry(run, drawId, scratch))
	ordinary.y -= ViewmodelReload.wide(state.fieldOfView) * ViewmodelReload.WIDE.run * ViewmodelRun.weight(run)
	ViewmodelMath.add(ordinary, ViewmodelMath.swapPose(swap, drawTune, clock, reloadPose, scratch))
	local fade = ViewmodelMath.scope(state.scope, scratch)
	ViewmodelMath.add(ordinary, scratch)

	local pivot = pivotOf(ordinary)
	h.model:PivotTo(camera.CFrame * pivot)
	findReloadHand(h, camera, pivot, calm)
	poseOffHand(h, camera, cardT, calm)
	drawThings(h, camera, pivot, fade, calm)
	toss(h, calm)

	if math.abs(fade - hiddenFade) > 0.01 then
		hiddenFade = fade
		for _, part in h.parts do
			part.LocalTransparencyModifier = fade
		end
	end
	if h.paint then
		ViewmodelLook.update(h.paint, fade)
	end

	-- The 2x last-noodle glow: pulses twice a second (steady under reduced motion), fades with the scope tuck. Off while
	-- a gun is put away, also when it is the one picked again.
	local glowing = not swap.awayAt and not state.boostSpent and boostedNow(player)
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

-- Plays a card in first person (#138): the off hand pulls `cardId` out of the pocket, shows its face, does that card's
-- hand and gun move (ViewmodelCard.MOVES) and goes back to the gun. Call it the moment the card is played on this
-- client, not after a server reply, so ping never delays it. Firing, aiming and reloading carry on throughout. A
-- swap or the scope cuts the play short, and none plays while the weapon is hidden (draft, knocked out): the
-- "card" socket is nil then, so play the art without the hand.
-- Returns the timeline in seconds into the play; `cardTime()` right after the call says where the play starts (zero
-- unless a card was already up). CardFx times its card from `activate`, and from `activate` + SLAM.hit for one that slams.
function Viewmodel.playCard(cardId: string): typeof(ViewmodelCard.TIMES)
	-- A card played during another one carries on from where the hand is (ViewmodelCard.replayFrom), and what the
	-- jump drops from the old card's move fades out (ViewmodelCard.jump).
	local clock = os.clock()
	local t = Viewmodel.cardTime()
	local from = ViewmodelCard.replayFrom(t, state.cardId)
	if t then
		local calm, left = GuiService.ReducedMotionEnabled, ViewmodelCard.carry(clock - carryAt)
		ViewmodelCard.jump(state.cardId, t, cardId, from, calm, left, carryHand, carryGun)
		carryAt = clock
	end
	state.cardId = cardId
	state.cardAt = clock - from
	return ViewmodelCard.TIMES
end

-- Plays only a card's short gun move now (for example Bigger Mag's slam at the end of a reload while it's held).
function Viewmodel.gunMotion(cardId: string)
	state.gunMoveId = cardId
	state.gunMoveAt = os.clock()
end

-- Seconds into the card play running now, or nil.
function Viewmodel.cardTime(): number?
	local t = os.clock() - state.cardAt
	return if t >= 0 and t < ViewmodelCard.TIMES.done then t else nil
end

local SOCKET_PARTS = table.freeze({
	off_hand = "LeftHand",
	wrist = "RightHand",
	forearm = "LeftLowerArm",
	gun_forearm = "RightLowerArm",
}) :: { [string]: string }

-- Where a socket of the shown weapon is this frame, for card art (#138), all read-only:
--   "card"        the card in the off hand: only while one is held during `playCard` and not scoped. While it is
--                 shown its -Z points along the view (away from the player), so a part's Back face is the side the
--                 player sees; the slam turns it with the hand, about 77 degrees by the time it breaks
--   "off_hand", "forearm"     the left hand and forearm (on the barrel, or holding the card)
--   "wrist", "gun_forearm"    the right hand and forearm on the grip
--   "gun_muzzle", "gun_body", "magazine", "gun_back"   the weapon's muzzle, pivot, under its middle and rear end
-- Nil while the weapon is hidden (knocked out, draft, spectating), when the part is missing, or for "card" when no
-- card is up. Lasting marks pinned here move with every gun motion. They are written in the BIND_NAME render step
-- (Camera + 4): read them from a later binding (Camera + 5 or after), or the art trails the hand by a frame.
function Viewmodel.socketCFrame(name: string): CFrame?
	local h = shown
	if h == nil then
		return nil
	end
	if name == "card" then
		return cardSocket
	elseif name == "gun_muzzle" then
		return if h.muzzle then h.muzzle.WorldCFrame else nil
	elseif name == "gun_body" then
		return h.model:GetPivot()
	elseif name == "magazine" then
		return h.model:GetPivot() * h.magazine
	elseif name == "gun_back" then
		return h.model:GetPivot() * h.back
	end
	local partName = SOCKET_PARTS[name]
	local part = if partName and h.arms then h.arms:FindFirstChild(partName) else nil
	return if part and part:IsA("BasePart") then part.CFrame else nil
end

-- The position of `socketCFrame(name)`.
function Viewmodel.socket(name: string): Vector3?
	local cf = Viewmodel.socketCFrame(name)
	return if cf then cf.Position else nil
end

-- Whether the weapon is on screen this frame (the weapon strip shows with it).
function Viewmodel.isShown(): boolean
	return shown ~= nil
end

local started = false

-- Call once from the client entry point.
function Viewmodel.start()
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
			ViewmodelMath.swapStart(swap, os.clock())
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
			state.reloadAgain = reloadStarts[endsAt] ~= nil
			state.reloadStart, state.reloadEnd = ViewmodelMath.reloadStart(reloadStarts, endsAt, t), endsAt
		else
			state.reloadEnd = 0
		end
	end)

	-- Last of the camera binds, so the gun is placed from the final view and rolls with it (#165). Binds at the same
	-- priority have no promised order (at Camera + 3 the hit shake, bound later, ran after this and the gun wobbled
	-- against the screen), so every bind that moves the camera sits below this one. Render binds in src/client:
	--   Camera       Roblox's camera module
	--   Camera + 1   BonkAim (AimController: scales a touch or gamepad turn), BananaPeelSpin (SpinController: the
	--                banana spin's turn; BonkAim skips the frames a spin holds), SpawnFacing's hold (a few frames
	--                at a spawn), Spectate (Scriptable camera only; the others act on Custom), HudController
	--                (draws the HUD and eases the storm wall, no camera)
	--   Camera + 2   DodgeLean's camera roll (BonkDodgeRoll)
	--   Camera + 3   HitFeedback's shake roll (BonkHitShake)
	--   Camera + 4   this viewmodel (reads the camera, moves only the gun)
	--   Camera + 5   CardFx's card in the hand (calls the hit off when a swap or the scope takes the card away)
	--   Camera + 6   CardPieceFx and CardGunFx (draw on the gun and the hand, after that)
	--   Camera + 10  the menus' free mouse (MouseBehavior and MouseIconEnabled, no camera)
	--   Input + 1    TouchControls' jump button (no camera)
	-- RenderStepped listeners (BlasterController, ShotVisuals, Knockout, CardIcons and others) are not ordered
	-- by this list.
	RunService:BindToRenderStep(Viewmodel.BIND_NAME, Enum.RenderPriority.Camera.Value + 4, step)
end

return Viewmodel
