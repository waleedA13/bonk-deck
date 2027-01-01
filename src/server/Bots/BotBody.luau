--!strict
-- A bot's body (#22): one of our skins (#430, BotSkins picks it), or a default R15 rig in its own colours where the
-- place has none, in `workspace.Bots`, with the attributes clients read (#19): `BotId` (its combatant id, the
-- `victim` / `attacker` in Remotes.Knockout), `DisplayName` and `InRound`.
-- The server owns its physics, and plays the player animation set itself (#158; a LocalScript Animate never runs
-- in a model no player owns): idle, walk or run by speed, jump, fall and land from the Humanoid's states, fire and
-- reload from the combat attributes BotService passes on (`BotBody.attributeChanged`; a reload that starts with the
-- last round's shot waits for its fire clip), and a flinch toward the side a weapon hit came from (`BotBody.hit`,
-- from CombatService.onHit; storm damage doesn't flinch). Rules, priorities and fades are AnimationRules';
-- ids are AnimationIds'. A slot whose id is still the placeholder plays nothing, or on the plain body the default
-- Animate clip of the same kind (idle, walk, run, jump, fall). No card play pose and no dodge: bots never dodge, and
-- their picks are only revealed to clients. When `Ragdolled` turns true every track stops at once so nothing fights
-- the ragdoll. An AlignOrientation named `BotFacing` on the root turns it toward a target while it walks (setting the
-- root's CFrame every frame would stop the walk); its attachment is `BotFacingAttachment`.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimationIds = require(ReplicatedStorage.Shared.Animation.AnimationIds)
local AnimationRules = require(ReplicatedStorage.Shared.Animation.AnimationRules)

type Slot = AnimationIds.Slot

local BotBody = {}

-- Flat, bright body colours (no red, which reads as damage), one per bot slot.
local COLOURS = {
	Color3.fromRGB(255, 196, 61),
	Color3.fromRGB(80, 170, 255),
	Color3.fromRGB(150, 110, 255),
	Color3.fromRGB(70, 200, 140),
	Color3.fromRGB(255, 140, 200),
	Color3.fromRGB(255, 150, 70),
}

-- AnimationIds' id for a slot that isn't uploaded yet.
local PLACEHOLDER = AnimationIds.Placeholder
-- The default Animate script's clip for each slot it has one for: the fallback while the slot's id is a placeholder.
local DEFAULT_CLIPS: { [string]: string } = table.freeze({
	Idle = "idle",
	Walk = "walk",
	Run = "run",
	Jump = "jump",
	Fall = "fall",
})
local MOVING = 0.5 -- studs/s: slower than this stands still
-- studs/s: walk below, run from here up (bots move at WalkSpeed 16, CharacterMovement.BaseWalkSpeed)
local RUN_FROM = 12
-- studs/s each locomotion clip matches at speed 1, as in the default Animate (walk at half a run): the track speed
-- follows the body's speed within PACE_LIMITS so the feet don't slide. Tune in Studio once the pack clips are up.
local WALK_PACE = 8
local RUN_PACE = 16
local PACE_LIMITS = NumberRange.new(0.5, 1.5)
-- The track speed moves in steps this size, so a running bot only replicates a new speed when it really changes
-- (a speed change from the server also overrides a client's hit-stop freeze of the track).
local PACE_STEP = 0.05
local WALK: Slot = "Walk"
local JUMP: Slot = "Jump"
local LOCOMOTION: { Slot } = table.freeze({ "Walk", "Run" } :: { Slot })
local RELOADS: { Slot } = table.freeze({ "ReloadBlaster", "ReloadSniper" } :: { Slot })

-- One bot body's animation state, keyed by bot id in `bodies` (the newest body wins; a replaced one drops out when
-- it is destroyed).
type Body = {
	model: Model,
	root: BasePart,
	animator: Animator,
	tracks: { [Slot]: AnimationTrack },
	ragdolled: boolean,
	speed: number, -- the last Humanoid.Running speed
	airborneSince: number?, -- os.clock() when it left the ground, nil on the ground
	-- the combat attributes as last seen (BotService passes every publish on, changed or not)
	weapon: string?,
	ammo: number?,
	reloadEndsAt: number,
	weaponChanged: boolean, -- the Weapon changed in this publish (before its Ammo)
	fireEndsAt: number, -- os.clock() the last fire clip ends
	pendingReload: thread?, -- a reload waiting for the fire clip (syncReload)
	connections: { RBXScriptConnection },
}

local bodies: { [number]: Body } = {}

-- Combat attributes that clients draw on other people's characters (#138, #205, #207). On a player they are on the
-- Player; a bot has none, so they go on its model.
local MODEL_SIGNALS: { [string]: boolean } = { Healing = true, Shield = true, UnderdogBonus = true }
-- The gun in its hands and the reload, on the model too for whoever watches the bot (#265). Not among the signals
-- above: the bot's own fire and reload clips follow them as well.
local WATCHED: { [string]: boolean } = { Weapon = true, ReloadEndsAt = true, ReloadTime = true }

local template: Model? = nil
local building = false
local folder: Folder? = nil

local function botsFolder(): Folder
	local existing = folder
	if existing and existing.Parent then
		return existing
	end
	local found = workspace:FindFirstChild("Bots")
	local made: Folder = if found and found:IsA("Folder") then found else Instance.new("Folder")
	made.Name = "Bots"
	made.Parent = workspace
	folder = made
	return made
end

-- A `BotAnimations` folder with one Animation per slot, named by slot: the uploaded id, or while that is a placeholder
-- the default clip out of `animateScript`, if there is one.
local function newClips(animateScript: Instance?): Folder
	local animations = Instance.new("Folder")
	animations.Name = "BotAnimations"
	for _, slot: Slot in AnimationIds.Order do
		local id = AnimationIds.Slots[slot].id
		local animation: Animation? = nil
		if id ~= PLACEHOLDER then
			local uploaded = Instance.new("Animation")
			uploaded.AnimationId = id
			animation = uploaded
		else
			local default = DEFAULT_CLIPS[slot]
			local holder = if default and animateScript then animateScript:FindFirstChild(default) else nil
			local found = holder and holder:FindFirstChildOfClass("Animation")
			animation = if found then found:Clone() else nil
		end
		if animation then
			animation.Name = slot
			animation.Parent = animations
		end
	end
	return animations
end

-- The rig every plain body is cloned from, built once (it yields to load the default avatar); spawns that ask while it
-- builds wait for it. Its Animate LocalScript, which never runs in a model no player owns, goes for our clips.
local function getTemplate(): Model?
	while building do
		task.wait()
	end
	if template then
		return template
	end
	building = true
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
	end)
	building = false
	if not ok or model == nil then
		warn(`[Bots] couldn't build the bot rig: {model}`)
		return nil
	end
	-- no health regeneration (GDD), like players (CombatService drops theirs)
	local regen = model:FindFirstChild("Health")
	if regen then
		regen:Destroy()
	end
	local animateScript = model:FindFirstChild("Animate")
	newClips(animateScript).Parent = model
	if animateScript then
		animateScript:Destroy()
	end
	template = model
	return model
end

local function playing(body: Body, slot: Slot): boolean
	local track = body.tracks[slot]
	return if track then track.IsPlaying else false
end

local function cancelPendingReload(body: Body)
	local thread = body.pendingReload
	body.pendingReload = nil
	if thread and coroutine.status(thread) == "suspended" then
		task.cancel(thread)
	end
end

local function stop(body: Body, slot: Slot)
	if table.find(RELOADS, slot) then
		cancelPendingReload(body) -- a reload stopped while it waits for the fire clip never starts
	end
	local track = body.tracks[slot]
	if track and track.IsPlaying then
		track:Stop(AnimationRules.Playback[slot].fadeOut)
	end
end

-- Starts `slot` (at `speed`, 1 by default), first stopping what it overrides. Nothing plays on a ragdoll. True when
-- the clip started.
local function play(body: Body, slot: Slot, speed: number?): boolean
	local track = body.tracks[slot]
	if body.ragdolled or not track then
		return false
	end
	for _, other: Slot in AnimationRules.stopsOnStart(slot) do
		stop(body, other)
	end
	track:Play(AnimationRules.Playback[slot].fadeIn, 1, speed or 1)
	return true
end

local function finite(x: number): boolean
	return x == x and x ~= math.huge and x ~= -math.huge
end

-- The speed for a walk or run track whose clip matches `pace` studs/s at speed 1, for a body moving at `speed`:
-- clamped to PACE_LIMITS and rounded to PACE_STEP (1 for a broken number). `current` is the playing track's Speed,
-- nil when the clip is just starting; nil back when the track is already on that step, so nothing is set.
function BotBody.locomotionSpeed(speed: number, pace: number, current: number?): number?
	local ratio = speed / pace
	local wanted = if finite(ratio) and pace > 0
		then math.round(math.clamp(ratio, PACE_LIMITS.Min, PACE_LIMITS.Max) / PACE_STEP) * PACE_STEP
		else 1
	-- half a step: two speeds on the grid can be a hair under a whole step apart in floating point
	if current and math.abs(wanted - current) < PACE_STEP / 2 then
		return nil
	end
	return wanted
end

-- Walk or run by the last Running speed, on the ground only.
local function locomote(body: Body)
	if body.ragdolled or body.airborneSince then
		return
	end
	local speed = body.speed
	local want: Slot? = if speed <= MOVING then nil elseif speed < RUN_FROM then "Walk" else "Run"
	if want == "Walk" and not body.tracks[WALK] then
		want = "Run"
	end
	for _, slot: Slot in LOCOMOTION do
		if slot ~= want then
			stop(body, slot)
		end
	end
	local track = if want then body.tracks[want] else nil
	if not want or not track then
		return
	end
	local pace = if want == "Walk" then WALK_PACE else RUN_PACE
	if not track.IsPlaying then
		play(body, want, BotBody.locomotionSpeed(speed, pace, nil))
		return
	end
	local adjusted = BotBody.locomotionSpeed(speed, pace, track.Speed)
	if adjusted then
		track:AdjustSpeed(adjusted)
	end
end

local function leaveGround(body: Body)
	if not body.airborneSince then
		body.airborneSince = os.clock()
	end
	for _, slot: Slot in LOCOMOTION do
		stop(body, slot)
	end
end

local function onState(body: Body, state: Enum.HumanoidStateType)
	if state == Enum.HumanoidStateType.Jumping then
		leaveGround(body)
		play(body, "Jump")
	elseif state == Enum.HumanoidStateType.Freefall then
		leaveGround(body)
		if not playing(body, "Jump") then
			play(body, "Fall")
		end
	elseif
		state == Enum.HumanoidStateType.Landed
		or state == Enum.HumanoidStateType.Running
		or state == Enum.HumanoidStateType.RunningNoPhysics
	then
		local since = body.airborneSince
		if not since then
			return
		end
		body.airborneSince = nil
		stop(body, "Jump")
		stop(body, "Fall")
		if
			AnimationRules.shouldPlayLand(
				os.clock() - since,
				AnimationRules.groundSpeed(body.root.AssemblyLinearVelocity)
			)
		then
			play(body, "Land")
		end
		locomote(body)
	end
end

local function onRagdolled(body: Body)
	local ragdolled = body.model:GetAttribute("Ragdolled") == true
	if ragdolled == body.ragdolled then
		return
	end
	body.ragdolled = ragdolled
	if ragdolled then
		cancelPendingReload(body)
		for _, track in body.animator:GetPlayingAnimationTracks() do
			track:Stop(AnimationRules.RagdollStopFade)
		end
	else
		play(body, "Idle")
		locomote(body)
	end
end

local function serverNow(): number
	return workspace:GetServerTimeNow()
end

-- Follows the last ReloadEndsAt. A reload heard while a fire clip still plays (the last round's shot) waits for it,
-- then comes back here with `afterFire` and plays at a speed against the reload time left at that moment.
local function syncReload(body: Body, afterFire: boolean?)
	cancelPendingReload(body)
	local remaining = body.reloadEndsAt - serverNow()
	local slot: Slot? = AnimationRules.reloadSlot(body.weapon)
	for _, other: Slot in RELOADS do
		if other ~= slot or remaining <= 0 then
			stop(body, other)
		end
	end
	local track = if slot then body.tracks[slot] else nil
	if not slot or not track or remaining <= 0 then
		return
	end
	local length = AnimationRules.Playback[slot].length :: number
	if track.IsPlaying then
		-- the reload was stretched or shortened mid-way (a curse change): finish the rest of the clip on time
		track:AdjustSpeed(AnimationRules.reloadSpeed(length - track.TimePosition, remaining))
		return
	end
	local delay = if afterFire then 0 else AnimationRules.reloadDelay(body.fireEndsAt - os.clock())
	if delay > 0 then
		body.pendingReload = task.delay(delay, function()
			body.pendingReload = nil
			syncReload(body, true)
		end)
		return
	end
	play(body, slot, AnimationRules.reloadSpeed(length, remaining))
end

local function onAttribute(body: Body, name: string, value: any)
	if WATCHED[name] then
		body.model:SetAttribute(name, value)
	end
	if MODEL_SIGNALS[name] then
		body.model:SetAttribute(name, value)
	elseif name == "Weapon" then
		local weapon = if typeof(value) == "string" then value else nil
		if weapon ~= body.weapon then
			body.weapon = weapon
			body.weaponChanged = true
			-- the Ammo of the same publish comes right after; this only clears a Weapon with no Ammo after it
			task.defer(function()
				body.weaponChanged = false
			end)
		end
	elseif name == "Ammo" then
		local ammo = if typeof(value) == "number" then value else nil
		local wasReloading = body.reloadEndsAt > serverNow()
		local shot = AnimationRules.isAmmoShot(body.ammo, ammo, wasReloading, body.weaponChanged)
		body.ammo = ammo
		body.weaponChanged = false
		local slot: Slot? = if shot then AnimationRules.fireSlot(body.weapon) else nil
		if slot and play(body, slot) then
			body.fireEndsAt = os.clock() + (AnimationRules.Playback[slot].length or 0)
		end
	elseif name == "ReloadEndsAt" then
		local endsAt = if typeof(value) == "number" then value else 0
		if endsAt == body.reloadEndsAt then
			return
		end
		body.reloadEndsAt = endsAt
		syncReload(body)
	end
end

-- Loads every slot's track once for this body and plays them from the server as it moves, fights and falls.
local function animate(id: number, model: Model, humanoid: Humanoid, root: BasePart)
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = humanoid
	local animations = model:FindFirstChild("BotAnimations")
	local tracks: { [Slot]: AnimationTrack } = {}
	for _, slot: Slot in AnimationIds.Order do
		local animation = animations and animations:FindFirstChild(slot)
		if animation and animation:IsA("Animation") then
			local ok, track = pcall(animator.LoadAnimation, animator, animation)
			if ok and track then
				local rules = AnimationRules.Playback[slot]
				track.Priority = rules.priority
				track.Looped = rules.looped
				tracks[slot] = track
			end
		end
	end
	local body: Body = {
		model = model,
		root = root,
		animator = animator,
		tracks = tracks,
		ragdolled = false,
		speed = 0,
		airborneSince = nil,
		weapon = nil,
		ammo = nil,
		reloadEndsAt = 0,
		weaponChanged = false,
		fireEndsAt = -math.huge,
		pendingReload = nil,
		connections = {},
	}
	bodies[id] = body
	local connections = body.connections
	table.insert(
		connections,
		humanoid.Running:Connect(function(speed: number)
			body.speed = speed
			locomote(body)
		end)
	)
	table.insert(
		connections,
		humanoid.StateChanged:Connect(function(_old: Enum.HumanoidStateType, new: Enum.HumanoidStateType)
			onState(body, new)
		end)
	)
	table.insert(
		connections,
		model:GetAttributeChangedSignal("Ragdolled"):Connect(function()
			onRagdolled(body)
		end)
	)
	local jump = tracks[JUMP]
	if jump then
		-- a jump that ends in the air hands over to the fall
		table.insert(
			connections,
			jump.Stopped:Connect(function()
				if body.airborneSince and humanoid:GetState() == Enum.HumanoidStateType.Freefall then
					play(body, "Fall")
				end
			end)
		)
	end
	table.insert(
		connections,
		model.Destroying:Once(function()
			cancelPendingReload(body)
			for _, connection in connections do
				connection:Disconnect()
			end
			table.clear(connections)
			if bodies[id] == body then
				bodies[id] = nil
			end
		end)
	)
	play(body, "Idle")
end

-- A new body for bot `id` standing at `at`, parented to workspace.Bots. `skin`: a copy of one of our skins, to be the
-- body; without it, the plain rig in the slot's colour, which yields the first time. nil if that couldn't be built.
function BotBody.new(id: number, name: string, slot: number, at: CFrame, skin: Model?): Model?
	local model: Model
	if skin then
		model = skin
		newClips(nil).Parent = model
	else
		local base = getTemplate()
		if not base then
			return nil
		end
		model = base:Clone()
		local colour = COLOURS[(slot - 1) % #COLOURS + 1]
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
				part.Color = colour
			end
		end
	end
	model.Name = name
	model:SetAttribute("BotId", id)
	model:SetAttribute("DisplayName", name)
	model:SetAttribute("InRound", false)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		model:Destroy()
		return nil
	end
	humanoid.DisplayName = name
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	model:PivotTo(at)
	model.Parent = botsFolder()
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		model:Destroy()
		return nil
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "BotFacingAttachment"
	attachment.Parent = root
	local align = Instance.new("AlignOrientation")
	align.Name = "BotFacing"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.MaxTorque = 1e6
	align.Responsiveness = 35
	align.Enabled = false
	align.Parent = root
	-- the server moves it; no client gets its physics. pcall: this throws once Server Authority is on (week 2)
	pcall(root.SetNetworkOwner, root, nil)
	animate(id, model, humanoid, root)
	return model
end

local function warnFailure(err: any)
	warn(`[Bots] bot animation update failed: {err}`)
end

-- BotService passes on every combat attribute it publishes to bot `id` (its stand-in shooter's SetAttribute): an
-- Ammo drop that is a shot plays the weapon's fire clip, a ReloadEndsAt in the future plays its reload timed to end
-- with it. The card signals in MODEL_SIGNALS go on the model. Never throws into the combat path that called it.
function BotBody.attributeChanged(id: number, name: string, value: any)
	local body = bodies[id]
	if not body then
		return
	end
	xpcall(onAttribute, warnFailure, body, name, value)
end

local function onHit(body: Body, from: Vector3, lethal: boolean)
	if AnimationRules.shouldFlinch(lethal, body.ragdolled) then
		play(body, AnimationRules.flinchSlot(body.root.CFrame, from))
	end
end

-- A hit on bot `id` that came from `from` (the shot's muzzle or a hazard's ring centre; CombatService.onHit, before
-- the clients hear of it, so their hit-stop freezes this flinch too): flinches toward that side, unless it knocked
-- out (the ragdoll takes over) or the body is already a ragdoll. Nothing for an id with no body. Never throws.
function BotBody.hit(id: number, from: Vector3, lethal: boolean)
	local body = bodies[id]
	if not body then
		return
	end
	xpcall(onHit, warnFailure, body, from, lethal)
end

-- For the Studio check and specs: forget the cached rig.
function BotBody.reset()
	if template then
		template:Destroy()
	end
	template = nil
end

return table.freeze(BotBody)
