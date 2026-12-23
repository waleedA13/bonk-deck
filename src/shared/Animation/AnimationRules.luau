--!strict
-- Player animations (#158): how each slot plays (priority, loop, fades, which part of the body it moves) and the
-- pure decisions around it: which clip a weapon fires and reloads with, how fast a reload plays, which way a hit
-- flinches, when an Ammo drop is a shot, what a new clip stops, how long a reload waits for the fire clip and when a
-- landing shows. No services and no
-- instances, so both the client (your own character) and the server (bots) use it; that is why it lives in shared.
-- Ids and their sources are in AnimationIds. Feel only: no clip moves a hit zone (the head stays within
-- MaxHeadOffset of rest, inside the server's head zone, CombatConfig.HeadOffset and HeadRadius).
-- Spec: tests/unit/shared/Animation/AnimationRules.spec.luau

local AnimationIds = require(script.Parent.AnimationIds)

type Slot = AnimationIds.Slot

local AnimationRules = {}

-- The most any of our clips may move the head from its rest pose, in studs (the server head zone is a 0.6 sphere
-- centred 1.65 above the root).
AnimationRules.MaxHeadOffset = 0.2
-- A fall shorter than this (a step or a curb) lands without the Land clip.
AnimationRules.LandMinFallSeconds = 0.25
-- A landing faster than this along the ground (studs/s) skips the Land clip: it keys the legs at Action, so on a
-- running landing the feet would freeze in the squash while the body slides on. Walk speed is 16.
AnimationRules.LandMaxGroundSpeed = 4
-- Fade time for every track when the character's `Ragdolled` attribute turns true: cut at once, so nothing fights
-- the ragdoll.
AnimationRules.RagdollStopFade = 0
-- Reload clip speed limits: a reload joined near its end or stretched by a card still plays sensibly.
AnimationRules.MinReloadSpeed = 0.25
AnimationRules.MaxReloadSpeed = 4

-- "full": whole body. "upper": waist up (clips key only the upper body joints). "legs": hips and legs only.
-- "neck": Waist and Neck only.
export type Layer = "full" | "upper" | "legs" | "neck"

export type Playback = {
	priority: Enum.AnimationPriority,
	looped: boolean,
	fadeIn: number, -- s, passed to Play
	fadeOut: number, -- s, passed to Stop
	layer: Layer,
	length: number?, -- s at speed 1: the clip's authored length
}

local P = Enum.AnimationPriority

local function playback(
	priority: Enum.AnimationPriority,
	looped: boolean,
	fadeIn: number,
	fadeOut: number,
	layer: Layer,
	length: number
): Playback
	return table.freeze({
		priority = priority,
		looped = looped,
		fadeIn = fadeIn,
		fadeOut = fadeOut,
		layer = layer,
		length = length,
	})
end

AnimationRules.Playback = table.freeze({
	Idle = playback(P.Idle, true, 0.2, 0.2, "full", 4.0),
	Walk = playback(P.Movement, true, 0.15, 0.15, "full", 0.8),
	Run = playback(P.Movement, true, 0.15, 0.15, "full", 0.5333),
	Jump = playback(P.Movement, false, 0.1, 0.1, "full", 1.1333),
	Fall = playback(P.Movement, true, 0.2, 0.2, "full", 0.5),
	Land = playback(P.Action, false, 0.05, 0.15, "legs", 0.22),
	FireBlaster = playback(P.Action2, false, 0, 0.1, "upper", 0.36),
	FireSniper = playback(P.Action2, false, 0, 0.15, "upper", 0.35),
	-- Reloads play at reloadSpeed(length, seconds left) so the clip ends with the server's reload.
	ReloadBlaster = playback(P.Action3, false, 0.1, 0.15, "upper", 1.6),
	ReloadSniper = playback(P.Action3, false, 0.1, 0.15, "upper", 2.2),
	-- A flinch is named for the side the hit came FROM: FlinchFront recoils backward, FlinchLeft leans right.
	FlinchFront = playback(P.Action4, false, 0, 0.15, "neck", 0.28),
	FlinchBack = playback(P.Action4, false, 0, 0.15, "neck", 0.28),
	FlinchLeft = playback(P.Action4, false, 0, 0.15, "neck", 0.28),
	FlinchRight = playback(P.Action4, false, 0, 0.15, "neck", 0.28),
	-- Plays at the draft's close (the reveal), never at your own pick: 0.1 s anticipation, 0.25 hold, 0.15 recover.
	CardPlay = playback(P.Action4, false, 0.05, 0.15, "upper", 0.55),
} :: { [Slot]: Playback })

-- #177: the starter pistol borrows the Blaster's fire and reload clips (a short toy gun held the same way) until it
-- gets its own.
local FIRE: { [string]: Slot } = table.freeze({
	StarterPistol = "FireBlaster" :: Slot,
	ChickenBlaster = "FireBlaster" :: Slot,
	NoodleSniper = "FireSniper" :: Slot,
})

local RELOAD: { [string]: Slot } = table.freeze({
	StarterPistol = "ReloadBlaster" :: Slot,
	ChickenBlaster = "ReloadBlaster" :: Slot,
	NoodleSniper = "ReloadSniper" :: Slot,
})

local NONE: { Slot } = table.freeze({})
local STOPS: { [Slot]: { Slot } } = table.freeze({
	CardPlay = table.freeze({ "FireBlaster", "FireSniper", "ReloadBlaster", "ReloadSniper" } :: { Slot }),
} :: { [Slot]: { Slot } })

-- The longest fire clip, the most a reload ever waits for one (reloadDelay).
local LONGEST_FIRE = math.max(
	AnimationRules.Playback["FireBlaster" :: Slot].length or 0,
	AnimationRules.Playback["FireSniper" :: Slot].length or 0
)

local function finite(x: number): boolean
	return x == x and x ~= math.huge and x ~= -math.huge
end

-- The fire clip for a weapon id (the `Weapon` attribute), nil for an unknown one.
function AnimationRules.fireSlot(weaponId: string?): Slot?
	return if weaponId then FIRE[weaponId] else nil
end

-- The reload clip for a weapon id, nil for an unknown one.
function AnimationRules.reloadSlot(weaponId: string?): Slot?
	return if weaponId then RELOAD[weaponId] else nil
end

-- Track speed so a clip of `clipLength` seconds ends when the reload does (`remainingSeconds`, from ReloadEndsAt
-- minus the server time). 1 when nothing is left or a number is broken; otherwise clamped to the speed limits.
function AnimationRules.reloadSpeed(clipLength: number, remainingSeconds: number): number
	if not finite(clipLength) or clipLength <= 0 or not finite(remainingSeconds) or remainingSeconds <= 0 then
		return 1
	end
	return math.clamp(clipLength / remainingSeconds, AnimationRules.MinReloadSpeed, AnimationRules.MaxReloadSpeed)
end

-- Which flinch a hit plays: the side `from` (the attacker's or the hit's position) is on, relative to where the
-- victim's root faces, on the flat ground plane. The nearer axis wins; front and back win an exact tie. A zero or
-- broken direction plays FlinchFront.
function AnimationRules.flinchSlot(rootCFrame: CFrame, from: Vector3): Slot
	local offset = from - rootCFrame.Position
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local look = rootCFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	-- `not (m > eps)` is also true for NaN.
	if not (flat.Magnitude > 1e-6) or not finite(flat.Magnitude) or not (flatLook.Magnitude > 1e-6) then
		return "FlinchFront"
	end
	local forward = flatLook.Unit
	local right = forward:Cross(Vector3.yAxis)
	local ahead = flat:Dot(forward)
	local side = flat:Dot(right)
	if math.abs(ahead) >= math.abs(side) then
		return if ahead >= 0 then "FlinchFront" else "FlinchBack"
	end
	return if side > 0 then "FlinchRight" else "FlinchLeft"
end

-- A hit flinches only when it doesn't knock out and the body isn't already a ragdoll.
function AnimationRules.shouldFlinch(isKnockout: boolean, ragdolled: boolean): boolean
	return not isKnockout and not ragdolled
end

-- Whether a change of the `Ammo` attribute from `oldAmmo` to `newAmmo` was an accepted shot: a drop of exactly one
-- round, since Magazine.tryUse spends one per shot for every weapon. Not a shot: a refill, a drop of more than one
-- (CombatService.setBuild trimming a magazine above a smaller card build's size, such as Bigger Mag's 15 back to 12
-- at DraftService.reset), a drop from a weapon switch (`weaponChanged`, the `Weapon` attribute changed in the same
-- update) or one while a reload was already running before this change (`wasReloading`). The shot that empties the
-- magazine also starts the reload, so pass the reload state from before the change.
function AnimationRules.isAmmoShot(
	oldAmmo: number?,
	newAmmo: number?,
	wasReloading: boolean,
	weaponChanged: boolean
): boolean
	if oldAmmo == nil or newAmmo == nil or not finite(oldAmmo) or not finite(newAmmo) then
		return false
	end
	return not wasReloading and not weaponChanged and oldAmmo - newAmmo == 1
end

-- The slots to stop when `slot` starts: the card play pose stops fire and reload. The list is frozen; empty for
-- every other slot. A reload never stops fire: the round that empties the magazine starts the reload with the same
-- update, so the reload waits for that shot's fire clip instead (reloadDelay).
function AnimationRules.stopsOnStart(slot: Slot): { Slot }
	return STOPS[slot] or NONE
end

-- Seconds a reload clip waits before it starts, given `fireRemainingSeconds` of a fire clip still playing (its end
-- time minus now; 0 or less when none is): the reload plays after the recoil, never over it. 0 for a broken number,
-- and never more than the longest fire clip. Once the wait is over, play the reload at
-- reloadSpeed(length, ReloadEndsAt minus the server time at that moment), so it still ends with the server's reload.
function AnimationRules.reloadDelay(fireRemainingSeconds: number): number
	if not finite(fireRemainingSeconds) or fireRemainingSeconds <= 0 then
		return 0
	end
	return math.min(fireRemainingSeconds, LONGEST_FIRE)
end

-- Whether a landing after `fallSeconds` in the air, moving at `groundSpeed` studs/s along the ground, plays the
-- Land clip: not after a step, not while running on (the run's legs carry the landing), not on a broken number.
function AnimationRules.shouldPlayLand(fallSeconds: number, groundSpeed: number): boolean
	return finite(fallSeconds)
		and fallSeconds >= AnimationRules.LandMinFallSeconds
		and finite(groundSpeed)
		and groundSpeed >= 0
		and groundSpeed <= AnimationRules.LandMaxGroundSpeed
end

-- Along-the-ground speed of a velocity, for shouldPlayLand.
function AnimationRules.groundSpeed(velocity: Vector3): number
	return Vector3.new(velocity.X, 0, velocity.Z).Magnitude
end

-- Where a HitLanded came from, for flinchSlot: its `from` (the shot's muzzle or a hazard's landing ring centre,
-- #158) when it is a finite Vector3, else its `position` (where it landed) when that is, else nil. `from` is the
-- better side: `position` is checked where the victim was a rewind ago, so a moving victim's own step would pick
-- the side.
function AnimationRules.hitSource(from: unknown, position: unknown): Vector3?
	for _, v in { from, position } do
		if typeof(v) == "Vector3" and finite(v.X) and finite(v.Y) and finite(v.Z) then
			return v
		end
	end
	return nil
end

return AnimationRules
