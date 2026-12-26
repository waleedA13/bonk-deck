--!strict
-- Player animations on your own character (#158). Tracks you play on your own character's Animator replicate to
-- everyone, so this runs only for the local player; bots play the same set from the server (BotBody). Thin: which
-- clip plays when, and how, is AnimationRules; the ids are AnimationIds. No per-frame code.
--   Each spawn: the default Animate script's idle, walk, run, jump and fall ids become ours (changed in place on its
--     own Animation children: Animate restarts the clip on screen itself), and the one-shot clips (Land, fire,
--     reload, the four flinches, CardPlay) load once on the Animator. A slot whose id is still the "rbxassetid://0"
--     placeholder is skipped, so nothing changes before the group upload.
--   Land: Humanoid Freefall -> Landed after a fall long enough, at a ground speed slow enough, for
--     AnimationRules.shouldPlayLand (a running landing keeps the run's legs).
--   Fire: shotFired, called by BlasterController.tryFire right after it sends Remotes.Fire, so the recoil starts
--     with your shot and reaches everyone a round trip sooner than waiting for the server's `Ammo` attribute.
--   Reload: `ReloadEndsAt` in the future plays the weapon's reload at a speed that ends with the server's reload;
--     back to 0 (or another weapon's magazine) stops it. The round that empties the magazine starts the reload, so
--     a reload heard while that shot's fire clip still plays waits for it (AnimationRules.reloadDelay).
--   Flinch: HitLanded where you are the victim and it isn't a knockout. The server takes the health before it fires
--     HitLanded and sets `Ragdolled` after, so health at 0 here means a knockout; a ragdoll that follows cuts the
--     flinch anyway (below). The side comes from where the hit came from (HitLanded's `from`, else its `position`;
--     AnimationRules.hitSource) against your root.
--   CardPlay: at the draft's close (the reveal), never at your own pick, so nobody learns early who picked. The close
--     is the workspace `RoundPhase` attribute going Draft -> Round. Everyone respawns on their pads right after it
--     (RoundService), so the pose plays once on the body that spawns for that round, if you got a card that draft
--     (your own pick, heard at once, or your auto-pick, heard at the close). The card gate below.
--     A card played from the hand (#105, CardPlayed) is public as it is played, so its pose plays at once.
--   `Ragdolled` on the character: every playing track stops at once and the Animate script is disabled, so nothing
--     fights #12's ragdoll or starts again. A knocked-out character never gets up.
-- Spec: tests/unit/client/Animation/PlayerAnimations.spec.luau

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AnimationIds = require(ReplicatedStorage.Shared.Animation.AnimationIds)
local AnimationRules = require(ReplicatedStorage.Shared.Animation.AnimationRules)

type Slot = AnimationIds.Slot

local PlayerAnimations = {}

-- How long after the draft's close the card play pose may still start: covers the respawn (LoadCharacterAsync) and
-- an auto-pick heard just after the close, never a respawn in a later phase.
PlayerAnimations.CardWindowSeconds = 10
-- How long each spawn waits for the Humanoid, its Animator and the Animate script.
PlayerAnimations.WaitSeconds = 10

local PLACEHOLDER = AnimationIds.Placeholder

-- The default Animate script's values for each locomotion slot: StringValue folder, Animation child.
local ANIMATE: { { folder: string, child: string, slot: Slot } } = {
	{ folder = "idle", child = "Animation1", slot = "Idle" },
	{ folder = "idle", child = "Animation2", slot = "Idle" },
	{ folder = "walk", child = "WalkAnim", slot = "Walk" },
	{ folder = "run", child = "RunAnim", slot = "Run" },
	{ folder = "jump", child = "JumpAnim", slot = "Jump" },
	{ folder = "fall", child = "FallAnim", slot = "Fall" },
}

-- The clips we play ourselves; the rest belong to Animate.
local ONE_SHOTS: { Slot } = {
	"Land",
	"FireBlaster",
	"FireSniper",
	"ReloadBlaster",
	"ReloadSniper",
	"FlinchFront",
	"FlinchBack",
	"FlinchLeft",
	"FlinchRight",
	"CardPlay",
}

local RELOADS: { Slot } = { "ReloadBlaster", "ReloadSniper" }

local function finiteNumber(value: unknown): number?
	if typeof(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge then
		return value
	end
	return nil
end

-- Card gate ---------------------------------------------------------------------------------------------------------

export type CardGate = {
	phase: string?, -- the last `RoundPhase` seen
	live: boolean, -- a draft was seen opening, so own cards heard now are this draft's picks
	picked: boolean, -- you got a card this draft
	closedAt: number?, -- clock time the draft closed into a round
}

-- A gate starting from the phase already running (`RoundPhase` when this client starts; a draft already open then
-- wasn't seen opening).
function PlayerAnimations.newCardGate(phase: string?): CardGate
	return { phase = phase, live = false, picked = false, closedAt = nil }
end

-- The `RoundPhase` attribute changed to `phase` at clock time `now`.
function PlayerAnimations.cardPhase(gate: CardGate, phase: string?, now: number)
	if phase == gate.phase then
		return
	end
	local was = gate.phase
	gate.phase = phase
	if phase == "Draft" then
		gate.live, gate.picked, gate.closedAt = true, false, nil
	elseif was == "Draft" and phase == "Round" and gate.live then
		gate.live, gate.closedAt = false, now
	else
		-- no reveal (the match ended during the draft) or any other phase: nothing to play
		gate.live, gate.picked, gate.closedAt = false, false, nil
	end
end

-- CardPicked for yourself at clock time `now`: counts during a draft seen opening, or just after its close (the
-- auto-pick of a pick you left unused).
function PlayerAnimations.cardPick(gate: CardGate, now: number)
	local closedAt = gate.closedAt
	if
		(gate.live and gate.phase == "Draft")
		or (closedAt ~= nil and now - closedAt <= PlayerAnimations.CardWindowSeconds)
	then
		gate.picked = true
	end
end

-- Whether the card play pose is due on a body that spawned at clock time `spawnedAt` (nil: no body), at `now`.
-- True at most once per draft: it resets the gate. The caller checks the body can play it (alive, not ragdolled).
function PlayerAnimations.cardDue(gate: CardGate, spawnedAt: number?, now: number): boolean
	local closedAt = gate.closedAt
	if
		not gate.picked
		or closedAt == nil
		or spawnedAt == nil
		or spawnedAt < closedAt
		or now - closedAt > PlayerAnimations.CardWindowSeconds
	then
		return false
	end
	gate.picked, gate.closedAt = false, nil
	return true
end

-- The character's tracks ------------------------------------------------------------------------------------------

type Rig = {
	character: Model,
	humanoid: Humanoid,
	animator: Animator,
	animate: Instance?,
	tracks: { [Slot]: AnimationTrack },
	spawnedAt: number,
	fireEndsAt: number, -- clock time the last fire clip ends
	pendingReload: thread?, -- a reload waiting for the fire clip (syncReload)
	cleanup: { RBXScriptConnection | Instance },
	gone: boolean,
}

local localPlayer = Players.LocalPlayer
local rig: Rig? = nil
local cardGate: CardGate = PlayerAnimations.newCardGate(nil)
local started = false

local function realId(slot: Slot): string?
	local id = AnimationIds.Slots[slot].id
	return if id ~= PLACEHOLDER then id else nil
end

local function canPlay(r: Rig): boolean
	return not r.gone and r.humanoid.Health > 0 and r.character:GetAttribute("Ragdolled") ~= true
end

local function cancelPendingReload(r: Rig)
	local thread = r.pendingReload
	r.pendingReload = nil
	if thread and coroutine.status(thread) == "suspended" then
		task.cancel(thread)
	end
end

local function stop(r: Rig, slot: Slot)
	if table.find(RELOADS, slot) then
		cancelPendingReload(r) -- a reload stopped while it waits for the fire clip never starts
	end
	local track = r.tracks[slot]
	if track and track.IsPlaying then
		track:Stop(AnimationRules.Playback[slot].fadeOut)
	end
end

-- True when the clip started.
local function play(r: Rig, slot: Slot, speed: number?): boolean
	local track = r.tracks[slot]
	if not track or not canPlay(r) then
		return false
	end
	for _, other: Slot in AnimationRules.stopsOnStart(slot) do
		stop(r, other)
	end
	track:Play(AnimationRules.Playback[slot].fadeIn, 1, speed or 1)
	return true
end

-- A track's length, or the slot table's while the asset hasn't loaded (Length 0).
local function lengthOf(track: AnimationTrack, slot: Slot): number
	return if track.Length > 0 then track.Length else AnimationRules.Playback[slot].length or 1
end

local function tryCardPlay()
	local r = rig
	if r and canPlay(r) and PlayerAnimations.cardDue(cardGate, r.spawnedAt, os.clock()) then
		play(r, "CardPlay")
	end
end

-- The `Weapon` attribute (a weapon id), nil when unset.
local function heldWeapon(): string?
	local weapon = localPlayer:GetAttribute("Weapon")
	return if typeof(weapon) == "string" then weapon else nil
end

-- Follows `ReloadEndsAt`. A reload heard while a fire clip still plays (the last round's shot) waits for it, then
-- comes back here with `afterFire` and plays at a speed against the reload time left at that moment.
local function syncReload(r: Rig, afterFire: boolean?)
	cancelPendingReload(r)
	local endsAt = finiteNumber(localPlayer:GetAttribute("ReloadEndsAt")) or 0
	local remaining = endsAt - workspace:GetServerTimeNow()
	local slot: Slot? = if endsAt > 0 and remaining > 0 then AnimationRules.reloadSlot(heldWeapon()) else nil
	for _, reload: Slot in RELOADS do
		if reload ~= slot then
			stop(r, reload)
		end
	end
	local track = if slot then r.tracks[slot] else nil
	if not slot or not track then
		return
	end
	local delay = if afterFire then 0 else AnimationRules.reloadDelay(r.fireEndsAt - os.clock())
	if delay > 0 then
		r.pendingReload = task.delay(delay, function()
			r.pendingReload = nil
			if not r.gone then
				syncReload(r, true)
			end
		end)
		return
	end
	play(r, slot, AnimationRules.reloadSpeed(lengthOf(track, slot), remaining))
end

local function ragdolled(r: Rig)
	local animate = r.animate
	if animate and animate:IsA("BaseScript") then
		animate.Enabled = false -- first, so it can't start a track again
	end
	for _, track in r.animator:GetPlayingAnimationTracks() do
		track:Stop(AnimationRules.RagdollStopFade)
	end
end

local function release(r: Rig)
	if r.gone then
		return
	end
	r.gone = true
	cancelPendingReload(r)
	for _, item in r.cleanup do
		if typeof(item) == "RBXScriptConnection" then
			item:Disconnect()
		else
			item:Destroy()
		end
	end
	table.clear(r.cleanup)
	table.clear(r.tracks)
	if rig == r then
		rig = nil
	end
end

local function loadTracks(r: Rig)
	for _, slot: Slot in ONE_SHOTS do
		local id = realId(slot)
		if id then
			local animation = Instance.new("Animation")
			animation.Name = slot
			animation.AnimationId = id
			table.insert(r.cleanup, animation)
			local track = r.animator:LoadAnimation(animation)
			local rules = AnimationRules.Playback[slot]
			track.Priority = rules.priority
			track.Looped = rules.looped
			r.tracks[slot] = track
		end
	end
end

-- Swaps the default Animate ids for ours on its own Animation children (Roblox's documented way to replace default
-- animations). Its tracks are left alone: the default Animate rebuilds a set from each child's Changed and restarts
-- the clip on screen when that clip's id changed, so the idle switches at once; stopping its tracks here would leave
-- it holding a stopped track (the bind pose). It is not restarted either: a restarted Animate stops and destroys
-- every playing track on the Animator, ours included.
local function replaceAnimate(r: Rig, animate: Instance)
	for _, entry in ANIMATE do
		local id = realId(entry.slot)
		local folder = if id then animate:WaitForChild(entry.folder, PlayerAnimations.WaitSeconds) else nil
		local animation = if folder then folder:FindFirstChild(entry.child) else nil
		if r.gone then
			return
		end
		if id and animation and animation:IsA("Animation") and animation.AnimationId ~= id then
			animation.AnimationId = id
		end
	end
end

local function connect(r: Rig)
	local character, humanoid = r.character, r.humanoid
	local fallStart: number? = nil
	local function add(connection: RBXScriptConnection)
		table.insert(r.cleanup, connection)
	end

	add(humanoid.StateChanged:Connect(function(old, new)
		if new == Enum.HumanoidStateType.Freefall then
			fallStart = os.clock()
		elseif new == Enum.HumanoidStateType.Landed and old == Enum.HumanoidStateType.Freefall and fallStart then
			local root = r.character:FindFirstChild("HumanoidRootPart")
			local speed = if root and root:IsA("BasePart")
				then AnimationRules.groundSpeed(root.AssemblyLinearVelocity)
				else 0
			if AnimationRules.shouldPlayLand(os.clock() - fallStart, speed) then
				play(r, "Land")
			end
			fallStart = nil
		else
			fallStart = nil
		end
	end))

	add(localPlayer:GetAttributeChangedSignal("ReloadEndsAt"):Connect(function()
		syncReload(r)
	end))

	add(character:GetAttributeChangedSignal("Ragdolled"):Connect(function()
		if character:GetAttribute("Ragdolled") == true then
			ragdolled(r)
		end
	end))
	if character:GetAttribute("Ragdolled") == true then
		ragdolled(r)
	end
end

local function onCharacterAdded(character: Model)
	if rig then
		release(rig)
	end
	local spawnedAt = os.clock()
	local humanoid = character:WaitForChild("Humanoid", PlayerAnimations.WaitSeconds)
	local animator = if humanoid then humanoid:WaitForChild("Animator", PlayerAnimations.WaitSeconds) else nil
	if
		not humanoid
		or not humanoid:IsA("Humanoid")
		or not animator
		or not animator:IsA("Animator")
		or localPlayer.Character ~= character
		or rig ~= nil
	then
		return
	end
	local r: Rig = {
		character = character,
		humanoid = humanoid,
		animator = animator,
		animate = nil,
		tracks = {},
		spawnedAt = spawnedAt,
		fireEndsAt = -math.huge,
		pendingReload = nil,
		cleanup = {},
		gone = false,
	}
	rig = r
	table.insert(
		r.cleanup,
		character.AncestryChanged:Connect(function()
			if not character:IsDescendantOf(workspace) then
				release(r)
			end
		end)
	)
	loadTracks(r)
	connect(r)
	tryCardPlay()
	local animate = character:WaitForChild("Animate", PlayerAnimations.WaitSeconds)
	if animate and not r.gone then
		r.animate = animate
		if character:GetAttribute("Ragdolled") == true then
			ragdolled(r)
		else
			replaceAnimate(r, animate)
		end
	end
end

local function onHitLanded(payload: unknown)
	local r = rig
	if not r or typeof(payload) ~= "table" then
		return
	end
	local hit = payload :: { [string]: unknown }
	local source = AnimationRules.hitSource(hit.from, hit.position)
	if hit.victim ~= localPlayer.UserId or not source then
		return
	end
	local root = r.character:FindFirstChild("HumanoidRootPart")
	local ragdoll = r.character:GetAttribute("Ragdolled") == true
	if not root or not root:IsA("BasePart") then
		return
	end
	if AnimationRules.shouldFlinch(r.humanoid.Health <= 0, ragdoll) then
		play(r, AnimationRules.flinchSlot(root.CFrame, source))
	end
end

-- Whether a CardPicked or CardPlayed payload is about the player `userId`.
function PlayerAnimations.isOwnCard(payload: unknown, userId: number): boolean
	return typeof(payload) == "table" and (payload :: { [string]: unknown }).playerId == userId
end

local function onCardPicked(payload: unknown)
	if PlayerAnimations.isOwnCard(payload, localPlayer.UserId) then
		PlayerAnimations.cardPick(cardGate, os.clock())
		tryCardPlay()
	end
end

local function onCardPlayed(payload: unknown)
	local r = rig
	if r and PlayerAnimations.isOwnCard(payload, localPlayer.UserId) then
		play(r, "CardPlay")
	end
end

-- Your own shot just went to the server (BlasterController.tryFire, right after Remotes.Fire): plays `weaponId`'s
-- fire clip. Nothing without a loaded character, on a ragdoll or a dead one, or for an unknown weapon. A shot the
-- server then rejects still recoiled; it is rare (the client paces shots the server's way) and only a look.
function PlayerAnimations.shotFired(weaponId: string)
	local r = rig
	local slot: Slot? = AnimationRules.fireSlot(weaponId)
	if not r or not slot or not canPlay(r) then
		return
	end
	local track = r.tracks[slot]
	if track and play(r, slot) then
		r.fireEndsAt = os.clock() + lengthOf(track, slot)
	end
end

function PlayerAnimations.start()
	if started or not RunService:IsClient() then
		return
	end
	started = true
	local Remotes = require(ReplicatedStorage.Shared.Remotes)
	local phase = workspace:GetAttribute("RoundPhase")
	cardGate = PlayerAnimations.newCardGate(if typeof(phase) == "string" then phase else nil)
	workspace:GetAttributeChangedSignal("RoundPhase"):Connect(function()
		local now = workspace:GetAttribute("RoundPhase")
		PlayerAnimations.cardPhase(cardGate, if typeof(now) == "string" then now else nil, os.clock())
	end)
	Remotes.CardPicked.OnClientEvent:Connect(onCardPicked)
	Remotes.CardPlayed.OnClientEvent:Connect(onCardPlayed)
	Remotes.HitLanded.OnClientEvent:Connect(onHitLanded)
	localPlayer.CharacterRemoving:Connect(function(character: Model)
		local r = rig
		if r and r.character == character then
			release(r)
		end
	end)
	localPlayer.CharacterAdded:Connect(onCharacterAdded)
	if localPlayer.Character then
		task.spawn(onCharacterAdded, localPlayer.Character)
	end
end

return PlayerAnimations
