--!strict
-- Playing a card in first person (#138), pure: the off hand's pocket pull and each card's own hand and gun move.
-- Viewmodel samples this every frame of a play; the card art on the hand is CardFx's (feel), placed with
-- Viewmodel.socket("card").
--   * Timeline (Astra's pass 3 guide, 24 fps): the left hand lets go of the gun and drops into the pocket below the
--     screen (TIMES.pocket), rises in four frames with an overshoot (TIMES.up), holds the card face still for half a
--     second so the picture names the card (Zoey, Lucas), does that card's own move (MOVES) until TIMES.release,
--     drops below the edge again (TIMES.sunk) and slides back onto the gun by TIMES.done. A second card mid-play
--     carries on from where the hand is (replayFrom); a swap or the scope cuts the play short (cutTo).
--   * Only the off hand moves. The gun stays in the right hand with every normal motion, so fire, reload and aim
--     never wait for a card (Kai). Nothing here reads or blocks input.
--   * The hand is placed by screen position (NDC, -1..1, +y up) and depth, not by a fixed offset, so it lands on the
--     same spot at every field of view and screen shape, and the card stays out of the crosshair box (TTV). Hard sway
--     at the narrowest view on a 4:3 screen can still push a corner in for a moment (FOLLOW).
--   * Reduced motion drops the overshoot, the gun moves and the card's follow of the gun's sway. The hand moves stay:
--     they say which card went off (Vee).
-- Spec: tests/unit/client/vfx/Viewmodel/ViewmodelCard.spec.luau

local ViewmodelMath = require(script.Parent.ViewmodelMath)

type Pose = ViewmodelMath.Pose
type Key = ViewmodelMath.Key
type Ease = ViewmodelMath.Ease

local ViewmodelCard = {}

local FRAME = 1 / 24
local POCKET = 0.08 -- s: hand off the gun and down into the pocket
local UP = POCKET + 4 * FRAME -- the rise: Astra frames 1 to 4, settled on frame 5
local FACE = 0.5 -- s the card face is held still before its move
local MOVE = 0.55 -- s for the card's own move (Astra frames 8 to 21)
local SINK = 0.12 -- s for the empty hand to drop below the bottom edge after the release
local SLIDE = POCKET -- s from below the edge back onto the gun, the pocket move in reverse

-- Seconds from the call to `Viewmodel.playCard`. CardFx can start its own frames at `pocket` (Astra frame 1).
ViewmodelCard.TIMES = table.freeze({
	pocket = POCKET,
	up = UP,
	activate = UP + FACE,
	release = UP + FACE + MOVE,
	sunk = UP + FACE + MOVE + SINK,
	done = UP + FACE + MOVE + SINK + SLIDE,
})
local T = ViewmodelCard.TIMES

-- Where the card is held: the left of the screen, below the centre (NDC), `depth` studs in front of the camera
-- before Viewmodel.VIEW_SCALE. Higher than the bottom-left corner, so a phone's thumbstick doesn't cover it.
ViewmodelCard.HOLD = table.freeze({ x = -0.46, y = -0.34, depth = 1.45 })

-- The left arm while it holds the card: the hand upright with its palm to the camera, the forearm hanging down and
-- the elbow bent back toward the body. Used in place of the gun pose's wrist and elbow (ViewmodelArms.chain).
ViewmodelCard.WRIST = CFrame.Angles(math.rad(10), 0, math.rad(-8))
ViewmodelCard.ELBOW = CFrame.Angles(math.rad(-35), 0, math.rad(6))
-- The hand in camera axes: fingers up (+Y camera along the hand's -Y), palm toward the camera (hand +X to camera
-- +Z), so the card in its fingers faces you.
ViewmodelCard.HAND = CFrame.fromMatrix(Vector3.zero, Vector3.new(0, 0, 1), Vector3.new(0, -1, 0), Vector3.new(1, 0, 0))
-- Where the card sits on the hand, in the hand's own units (studs at the arms' built size, before scaling):
-- in front of the palm, up toward the fingers.
ViewmodelCard.CARD_ON_HAND = Vector3.new(0.25, -0.35, 0)
-- Studs: the card art these paths keep out of the crosshair box (CardFx's face). Bigger art needs new paths.
ViewmodelCard.CARD = Vector2.new(0.3, 0.42)

local function k(
	t: number,
	ease: Ease?,
	x: number?,
	y: number?,
	z: number?,
	pitch: number?,
	yaw: number?,
	roll: number?
): Key
	return table.freeze({ t = t, ease = ease, x = x, y = y, z = z, pitch = pitch, yaw = yaw, roll = roll })
end
local Q: Ease, C: Ease, L: Ease, S: Ease = "outQuad", "outCubic", "linear", "inOutQuad"
local I: Ease = "inQuad" -- into a hit: speeds up until it lands, then the next key rebounds

-- The pocket pull, in hold-relative units (x, y NDC; z studs, -z away from the camera; degrees). Astra's opening: corner of the card
-- above the bottom edge (frame 1), 20% tilted 24 degrees left (2), 65% at 16 (3), 108% turning its face to you (4),
-- 100% tilted 8 degrees left (5), held still (6).
local DROP = -0.95 -- NDC from the hold down to the pocket: below the bottom edge at any field of view
local RISE: { Key } = {
	k(0, nil, -0.04, DROP, 0, 0, 25, 30),
	k(FRAME, Q, -0.03, DROP * 0.8, 0, 0, 20, 24),
	k(2 * FRAME, C, -0.01, DROP * 0.35, 0, 0, 10, 16),
	k(3 * FRAME, Q, 0, DROP * -0.08, 0, 0, 0, 10),
	k(4 * FRAME, Q, 0, 0, 0, 0, 0, 8),
}
-- The way back down: the rise in reverse, accelerating out of view.
local SINK_KEYS: { Key } = { k(0, nil, 0, 0, 0, 0, 0, 8), k(SINK, "inQuad", -0.04, DROP, 0, 0, 25, 30) }

-- Writes the hand's offset from HOLD at `t` seconds into the play into `out` and returns how far the hand is off the
-- gun (0 on the gun, 1 at the card pose). `handAt` adds the card's own move (MOVES) on top.
function ViewmodelCard.pull(t: number, calm: boolean, out: Pose): number
	if t < 0 or t >= T.done then
		ViewmodelMath.clear(out)
		return 0
	end
	local weight = 1
	if t < POCKET then
		ViewmodelMath.sample(RISE, 0, out)
		weight = ViewmodelMath.ease("outQuad", t / POCKET)
	elseif t < UP then
		ViewmodelMath.sample(RISE, t - POCKET, out)
	elseif t < T.release then
		ViewmodelMath.sample(RISE, 4 * FRAME, out)
	elseif t < T.sunk then
		ViewmodelMath.sample(SINK_KEYS, t - T.release, out)
	else
		ViewmodelMath.sample(SINK_KEYS, SINK, out)
		weight = (1 - (t - T.sunk) / SLIDE) ^ 2 -- the pocket's outQuad in reverse: lands softly on the gun
	end
	if calm then
		out.y = math.min(out.y, 0)
	end
	return weight
end

-- How far right (NDC) a jump may still be pulling the hand when the new card shows (`socketUp`).
local CARRIED_RIGHT = 0.05

-- Whether a card sits in the hand: from Astra frame 4 (the face turned to you) until the hand lets go. `carriedX` is
-- what's left of a jump's carry (NDC): a card played while the hand is over at the gun (Bigger Mag) shows once the hand
-- is back on the left, or it would sweep through the crosshair box.
function ViewmodelCard.socketUp(t: number, carriedX: number?): boolean
	return t >= POCKET + 3 * FRAME and t < T.release and (carriedX or 0) <= CARRIED_RIGHT
end

local riseScratch = ViewmodelMath.newPose()

-- The time on the rise when the hand is `y` (NDC) below the hold, without the overshoot.
local function riseAt(y: number): number
	local best, bestGap = POCKET, math.huge
	for i = 0, 24 do
		local t = 3 * FRAME * i / 24
		ViewmodelMath.sample(RISE, t, riseScratch)
		local gap = math.abs(math.min(riseScratch.y, 0) - y)
		if gap < bestGap then
			best, bestGap = POCKET + t, gap
		end
	end
	return best
end

-- Where a new play starts when a card is played at time `t` of the current one (nil: no play running). Rising keeps
-- rising; a card already up holds the new card's face at once (after a swing to the gun, once `socketUp` says so); on the way back the hand rises again from about
-- where it is; after the end, a fresh play.
function ViewmodelCard.replayFrom(t: number?): number
	if t == nil or t < 0 or t >= T.done then
		return 0
	elseif t < UP then
		return t
	elseif t <= T.release then
		return T.up
	elseif t < T.sunk then
		ViewmodelMath.sample(SINK_KEYS, t - T.release, riseScratch)
		return riseAt(riseScratch.y)
	end
	local weight = (1 - (t - T.sunk) / SLIDE) ^ 2 -- sliding back: leave the gun again from the same spot
	return POCKET * (1 - math.sqrt(1 - weight))
end

-- Where a play running at `t` jumps when a swap or the scope cuts it short: onto the way back, from about where the
-- hand is, so it drops out of view and returns to the gun without a jump. A held card is let go at once.
function ViewmodelCard.cutTo(t: number): number
	if t < 0 or t >= T.release then
		return t
	elseif t >= UP then
		return T.release
	elseif t >= POCKET then
		ViewmodelMath.sample(RISE, t - POCKET, riseScratch)
		local sunk = math.sqrt(math.clamp(riseScratch.y / DROP, 0, 1)) -- the sink is inQuad from 0 to DROP
		return T.release + SINK * sunk
	end
	local weight = ViewmodelMath.ease("outQuad", t / POCKET) -- still leaving the gun: slide back onto it
	return T.sunk + SLIDE * (1 - math.sqrt(weight))
end

-- Whether a swap to `weapon` or the scope cuts a play of `cardId` short. A weapon card (#177, its id is the weapon's)
-- swaps to its own weapon as it goes off: that swap must not cut the play that shows it.
function ViewmodelCard.isCut(cardId: string?, weapon: string, swapping: boolean, scoped: boolean): boolean
	return scoped or (swapping and cardId ~= weapon)
end

-- The card whose move a cut at `t` carries on with: none (the shared move, which ends at rest) when the card's own
-- hadn't started, so the hand drops straight down instead of heading for where that move would have ended.
function ViewmodelCard.cutId(cardId: string?, t: number): string?
	return if t < T.activate then nil else cardId
end

-- A point at screen position (ndcX, ndcY), `depth` studs in front of a camera with vertical field of view `fovDeg`
-- and width / height `aspect`, in the camera's axes.
function ViewmodelCard.toCamera(ndcX: number, ndcY: number, depth: number, fovDeg: number, aspect: number): Vector3
	local tanY = math.tan(math.rad(fovDeg) / 2)
	return Vector3.new(ndcX * depth * tanY * aspect, ndcY * depth * tanY, -depth)
end

-- Where a pose from `handAt` puts the hand and the card in it, in the camera's axes. `viewScale` is how much nearer
-- (and smaller) the viewmodel is drawn, `armScale` the arms' drawn size.
function ViewmodelCard.place(
	pose: Pose,
	fovDeg: number,
	aspect: number,
	viewScale: number,
	armScale: number
): (CFrame, CFrame)
	local hold = ViewmodelCard.HOLD
	local depth = (hold.depth - pose.z) * viewScale -- -z is forward, as in the camera's axes
	local facing = CFrame.new(ViewmodelCard.toCamera(hold.x + pose.x, hold.y + pose.y, depth, fovDeg, aspect))
		* CFrame.Angles(math.rad(pose.pitch), math.rad(pose.yaw), math.rad(pose.roll))
	-- The card faces the camera (its -Z along the view, tilted with the hand), in the fingers.
	return facing * ViewmodelCard.HAND,
		facing * CFrame.new(ViewmodelCard.HAND:PointToWorldSpace(ViewmodelCard.CARD_ON_HAND * armScale))
end

export type Move = { hand: { Key }, gun: { Key } }

-- Each card's own move from TIMES.activate. `hand` is added to the held card's pose (NDC, studs with -z away from
-- the camera, degrees); `gun` to the weapon's ordinary motion (studs before VIEW_SCALE, degrees; inside ViewmodelMath's
-- phone-safe box). They play under CardFx's art for that card (vault: Design/Bonk Deck Card Effects, "Pass 3 plan,
-- version 2").
ViewmodelCard.MOVES = table.freeze({
	-- Card rips into lightning: the hand draws back, then whips the speed off to the left and rides it out. The gun
	-- snaps over with it (0.16 s).
	Zoomies = {
		hand = {
			k(0),
			k(0.065, Q, -0.01, -0.09, 0.14, 4, -5, -8),
			k(0.13, I, -0.18, 0.04, -0.28, 0, 12, 15),
			k(0.19, Q, -0.25, 0, -0.3, 0, 23, 33),
			k(0.3, L, -0.23, -0.02, -0.28, 0, 21, 28),
			k(0.5, S),
		},
		gun = {
			k(0),
			k(0.1, Q, -0.01, 0, 0.01, 0, 0.5, 4),
			k(0.16, I, 0.04, -0.01, 0, 0, -2.5, -13),
			k(0.24, Q, 0.02, 0, 0, 0, -1, -7),
			k(0.45, S),
		},
	},
	-- Gravity lets go: the hand sinks a little, floats up slowly with the card tilted back, hangs, and eases down. The
	-- gun drifts the other way and touches down (0.45 s).
	MoonShoes = {
		hand = {
			k(0),
			k(0.08, Q, 0, -0.09, 0, 8, 0, 4),
			k(0.28, S, -0.01, 0.18, 0, -22, 0, -8),
			k(0.42, S, -0.02, 0.21, 0, -18, 0, 0),
			k(0.55, S, 0, 0.02, 0, -4, 0, 0),
		},
		gun = {
			k(0),
			k(0.14, S, 0, -0.035, 0.01, -2.5, 0, 2),
			k(0.38, S, 0, 0.042, 0, 4, 0, 4),
			k(0.45, I, 0, -0.03, 0.01, -2.5, 0, -1),
			k(0.55, Q),
		},
	},
	-- Three slams down the left side at 0.05, 0.19 and 0.33 s (CardFx counts them on the card), each dropped from higher
	-- and landing lower than the last, with a rebound after each and a hold on the third. The gun dips on each.
	TripleJump = {
		hand = {
			k(0),
			k(0.02, Q, 0, 0.05, 0, -5),
			k(0.05, I, -0.02, -0.12, 0, 9),
			k(0.085, Q, -0.02, -0.02, 0, 0),
			k(0.135, Q, -0.02, 0.11, 0, -9),
			k(0.19, I, -0.03, -0.22, 0, 14, 0, 3),
			k(0.225, Q, -0.03, -0.1, 0, 4),
			k(0.275, Q, -0.03, 0.14, 0, -11),
			k(0.33, I, -0.04, -0.36, 0, 18, 0, 6),
			k(0.365, Q, -0.04, -0.27, 0, 9, 0, 3),
			k(0.41, Q, -0.04, -0.32, 0, 15, 0, 5),
			k(0.5, L, -0.04, -0.32, 0, 15, 0, 5),
		},
		gun = {
			k(0),
			k(0.02, Q, 0, 0.005),
			k(0.05, I, 0, -0.03, 0.015, -2.5),
			k(0.11, Q),
			k(0.15, Q, 0, 0.012, 0, 1),
			k(0.19, I, 0, -0.045, 0.02, -3.5),
			k(0.25, Q),
			k(0.29, Q, 0, 0.02, 0, 1.5),
			k(0.33, I, 0, -0.065, 0.03, -4.8),
			k(0.4, Q, 0, 0.01, 0, 1),
			k(0.5, Q),
		},
	},
	-- The card bites the hand: jaws open, snap shut (0.1 s) and squeeze, then the card crumples down out of sight and the
	-- hand follows the sweep along the bottom. The gun jolts as the red reaches it (0.28 s).
	VampireFangs = {
		hand = {
			k(0),
			k(0.05, Q, -0.01, 0.06, -0.08, -10, 0, 6),
			k(0.1, I, -0.02, -0.14, 0.05, 11, 0, -12),
			k(0.135, Q, -0.02, -0.07, 0, 5, 0, -6),
			k(0.19, Q, -0.02, -0.12, 0.03, 11, 0, -13),
			k(0.22, Q, -0.02, -0.09, 0, 6, 0, -8),
			k(0.29, I, 0, -0.3, 0.05, 18, 0, -6),
			k(0.45, Q, 0.1, -0.34, 0, 10, 0, 0),
		},
		gun = {
			k(0),
			k(0.22, Q),
			k(0.28, I, -0.02, 0.035, -0.02, 3.5, 0, 9),
			k(0.34, Q, 0.01, -0.02, 0.02, -2, 0, -5),
			k(0.41, Q, 0, 0.006, 0, 0.6, 0, 2),
			k(0.5, Q),
		},
	},
	-- The card catches fire: the hand flinches back from the heat, shakes it off hard and less each time, then lifts and
	-- flicks the ash down along the bottom (0.3 s). The gun shudders as the fire coils round it.
	ExtraCrispy = {
		hand = {
			k(0),
			k(0.05, C, -0.07, 0.05, 0.12, -8, 0, 13),
			k(0.09, S, 0, 0, 0.05, 0, 0, -10),
			k(0.13, S, -0.06, 0.03, 0.05, 0, 0, 9),
			k(0.17, S, 0, 0, 0.03, 0, 0, -7),
			k(0.24, Q, -0.03, 0.08, 0.05, -10, 0, 2),
			k(0.3, I, 0.02, -0.27, 0, 14, 0, -8),
			k(0.35, Q, 0.01, -0.2, 0, 10, 0, -5),
			k(0.45, Q, 0.01, -0.23, 0, 14, 0, -5),
		},
		gun = {
			k(0),
			k(0.26, Q),
			k(0.3, I, 0.01, 0.02, 0.03, 2.5, 0.8, 6),
			k(0.34, S, -0.01, -0.01, 0.01, -1.5, -0.8, -6),
			k(0.38, S, 0.008, 0.008, 0, 1, 0.5, 4),
			k(0.42, S, -0.005, 0, 0, 0, -0.3, -2),
			k(0.5, Q),
		},
	},
	-- Armour up: the hand dips, throws the forearm up across like a guard to show the plates, holds, then clanks in once
	-- hard (0.3 s) and springs back. The gun braces against it.
	ThiccSkin = {
		hand = {
			k(0),
			k(0.045, Q, 0, -0.12, 0, 5, 4, 4),
			k(0.13, Q, -0.1, 0.07, 0.06, 0, -8, -20),
			k(0.24, L, -0.1, 0.08, 0.06, 0, -8, -21),
			k(0.3, I, -0.13, -0.17, 0.18, 8, -10, -28),
			k(0.34, Q, -0.11, -0.03, 0.08, 0, -6, -18),
			k(0.38, Q, -0.11, -0.08, 0.1, 3, -7, -22),
			k(0.52, S),
		},
		gun = {
			k(0),
			k(0.12, C, -0.03, -0.015, 0.04, -1.5, 1, 5),
			k(0.25, L, -0.03, -0.015, 0.04, -1.5, 1, 5),
			k(0.3, I, -0.055, -0.03, 0.11, -3, 2, 11),
			k(0.36, Q, -0.01, 0, 0.02, 0.5, 0, 1),
			k(0.48, Q),
		},
	},
	-- The card rolls into a rocket while the wrist cocks back, the palm opens and throws it across at the gun
	-- (0.06 s on), then the empty hand whips back. The gun kicks up as the rocket seats (0.28 s).
	RocketNoodles = {
		hand = {
			k(0),
			k(0.045, C, -0.05, -0.14, 0.2, -10, -4, 14),
			k(0.09, I, 0.1, -0.1, -0.22, 8, -10, -10),
			k(0.15, Q, 0.34, -0.1, -0.3, 12, -20, -26),
			k(0.2, Q, 0.31, -0.13, -0.24, 8, -17, -20),
			k(0.3, S, 0.08, -0.17, 0.08, -6, -4, 6),
			k(0.45, S, 0.05, -0.12, 0, 0, 0, 0),
		},
		gun = {
			k(0),
			k(0.24, Q),
			k(0.28, I, 0.02, 0.043, 0.112, 4.8, -1.5, -7),
			k(0.35, Q, -0.006, -0.02, -0.02, -2, 0.4, 2),
			k(0.42, Q, 0, 0.005, 0, 0.6, 0, -0.5),
			k(0.5, Q),
		},
	},
	-- Clicks hammer the card (0.03, 0.15 and 0.27 s): each press punches it down and it springs back past the
	-- hold, the last one hardest, then it tilts away. The gun kicks like a trigger with each, then bursts (0.36 s).
	SpamClicker = {
		hand = {
			k(0),
			k(0.035, I, 0, -0.12, -0.14, -14, 0, 3),
			k(0.075, Q, 0, 0.05, 0.05, 6),
			k(0.11, Q, 0, 0.04, 0.04, 4),
			k(0.15, I, -0.02, -0.17, -0.18, -16, 0, 6),
			k(0.19, Q, -0.01, 0.06, 0.05, 6),
			k(0.225, Q, 0, 0.05, 0.05, 4),
			k(0.27, I, -0.02, -0.26, -0.24, -18, 0, -9),
			k(0.31, Q, -0.02, -0.1, 0, 2, 0, -4),
			k(0.42, Q, -0.02, -0.14, 0, 0, 0, -14),
		},
		gun = {
			k(0),
			k(0.035, I, 0, 0.012, 0.05, 2),
			k(0.09, Q),
			k(0.12, Q),
			k(0.15, I, 0, 0.012, 0.05, 2),
			k(0.21, Q),
			k(0.24, Q),
			k(0.27, I, 0, 0.018, 0.06, 2.5),
			k(0.32, Q),
			k(0.36, I, 0, 0.04, 0.11, 4.5, 0, 4),
			k(0.42, Q, 0, -0.01, 0, -1, 0, -1),
			k(0.5, Q),
		},
	},
	-- The card puffs into a magazine while the hand winds up low and left. Then a fast swing right along the bottom, in
	-- front of the gun, and a drive up into it (0.28 s) that bounces and holds; the hand lets go from there. The gun
	-- rolls its belly to the hand first, then jumps with the slam. The path stays under the crosshair box.
	BiggerMag = {
		hand = {
			k(0),
			k(0.05, Q, -0.01, 0.03, 0, 0, 0, -4),
			k(0.11, Q, -0.06, -0.16, 0.1, -6, 0, 4),
			k(0.165, S, 0.36, -0.42, 0.3, 0, 0, -6),
			k(0.22, Q, 0.62, -0.5, 0.35, 10, 0, -14),
			k(0.28, I, 0.66, -0.17, 0.3, -6, 0, -20),
			k(0.32, Q, 0.66, -0.28, 0.32, 2, 0, -15),
			k(0.42, Q, 0.66, -0.24, 0.32, 0, 0, -17),
			k(0.53, I, 0.55, -0.6, 0.2, 4, 0, -10),
		},
		gun = {
			k(0),
			k(0.21, S, -0.01, -0.02, 0, -2, 0, 11),
			k(0.24, L, -0.01, -0.02, 0, -2, 0, 11),
			k(0.28, I, 0, 0.044, -0.03, 4.8, 0, 3),
			k(0.35, Q, 0, -0.02, 0.02, -2, 0, -3),
			k(0.42, Q, 0, 0.005, 0, 0.6, 0, 1),
			k(0.5, Q),
		},
	},
	-- The peel is wound up over the shoulder and slapped down to the floor. The gun bobs with it.
	BananaDrop = {
		hand = {
			k(0),
			k(0.09, Q, 0, 0.12, 0.05, -12, 0, -4),
			k(0.18, I, -0.04, -0.24, 0.05, 20, 0, 12),
			k(0.23, Q, -0.05, -0.3, 0, 26, 0, 16),
			k(0.33, L, -0.05, -0.28, 0, 24, 0, 14),
			k(0.5, S),
		},
		gun = {
			k(0),
			k(0.1, Q, 0, 0.01, 0, 1, 0, -2),
			k(0.18, I, 0, -0.045, 0.01, -3.5, 0, 6),
			k(0.25, Q, 0, 0.012, 0, 1, 0, -1),
			k(0.36, Q),
		},
	},
	-- The card is reached out, slapped flat to the chest (0.17 s), squeezed, and pops back off it. The gun jumps with the
	-- pop.
	BubbleWrapArmor = {
		hand = {
			k(0),
			k(0.08, Q, -0.05, 0.07, -0.25, -8),
			k(0.17, I, -0.05, -0.18, 0.32, 12, 0, -2),
			k(0.22, L, -0.05, -0.2, 0.35, 14, 0, -3),
			k(0.27, C, -0.04, 0.06, -0.12, -6, 0, 10),
			k(0.33, Q, -0.02, -0.02, 0.03, 2, 0, -3),
			k(0.45, Q),
		},
		gun = {
			k(0),
			k(0.12, Q),
			k(0.17, I, -0.02, -0.02, 0.06, -2, 0, 4),
			k(0.22, L, -0.02, -0.02, 0.06, -2, 0, 4),
			k(0.26, C, 0.01, 0.04, -0.02, 4, 0, -7),
			k(0.33, Q, 0, -0.01, 0.01, -1, 0, 2),
			k(0.42, Q),
		},
	},
	-- A Curse: the card slips, is caught, slips again, then the hand draws back and flicks it at the Leader. The gun
	-- wobbles as if it slips too.
	ButterFingers = {
		hand = {
			k(0),
			k(0.065, I, -0.13, -0.22, 0, 0, 0, -20),
			k(0.12, Q, -0.07, 0.04, 0, 0, 0, 7),
			k(0.15, L, -0.07, 0.04, 0, 0, 0, 7),
			k(0.21, I, -0.11, -0.18, 0, 0, 0, -16),
			k(0.275, Q, -0.05, 0.03, 0.16, -10, 0, 4),
			k(0.345, I, 0, 0.02, -0.45, 14, -10, 0),
			k(0.4, Q, 0, 0, -0.5, 18, -12, 0),
			k(0.54, S),
		},
		gun = {
			k(0),
			k(0.07, I, 0.01, -0.02, 0, -1, 2, 9),
			k(0.14, S, -0.01, 0, 0, 0.5, -2, -9),
			k(0.2, S, 0.005, -0.01, 0, 0, 1, 5),
			k(0.31, Q),
			k(0.35, Q, 0, 0.01, 0.02, 1.5, 0, -3),
			k(0.45, Q),
		},
	},
	-- A Curse: a wind-up out to the left, then a sideways sauce throw across the front that sags at its end. The gun
	-- sways the other way.
	SauceTrail = {
		hand = {
			k(0),
			k(0.09, Q, -0.2, 0.03, 0.05, 0, -16, 18),
			k(0.19, I, -0.06, -0.07, -0.25, 8, 20, -16),
			k(0.26, Q, -0.08, -0.15, -0.28, 12, 26, -21),
			k(0.34, L, -0.08, -0.16, -0.26, 12, 24, -20),
			k(0.52, S),
		},
		gun = {
			k(0),
			k(0.1, Q, 0.015, 0, 0, 0, -0.5, 4),
			k(0.19, I, -0.04, 0, 0.01, 0, 2, -10),
			k(0.28, Q, 0.01, 0, 0, 0, -0.5, 3),
			k(0.42, Q),
		},
	},
	-- A card trick: a little toss, the card flips one way at the top, back the other, and lands in the fingers. The gun
	-- twirls with it.
	FastHands = {
		hand = {
			k(0),
			k(0.04, Q, -0.02, -0.06, 0, 0, 6, 6),
			k(0.14, Q, -0.06, 0.1, 0, 0, -26, -28),
			k(0.31, S, -0.02, 0.07, -0.05, 0, 26, 24),
			k(0.43, S, -0.01, -0.07, 0, 6, -8, -8),
			k(0.52, Q),
		},
		gun = {
			k(0),
			k(0.1, C, 0, 0.01, 0, 1, 0, -14),
			k(0.24, S, 0, 0, 0, 0, 0, 10),
			k(0.33, S, 0, 0, 0, 0, 0, -4),
			k(0.43, Q),
		},
	},
	-- The hand dips, sweeps up to the jaw line, strokes along it and holds there, proud. The gun tilts back with it.
	MewingStreak = {
		hand = {
			k(0),
			k(0.07, Q, -0.03, -0.1, 0, 6, 0, 6),
			k(0.17, C, -0.12, 0.17, 0.08, -8, 16, 16),
			k(0.31, S, -0.03, 0.13, 0.05, -8, -14, -8),
			k(0.4, L, -0.03, 0.13, 0.05, -8, -14, -8),
			k(0.54, S),
		},
		gun = {
			k(0),
			k(0.07, Q, 0, -0.012, 0, -1),
			k(0.18, C, 0, 0.025, 0.02, 3, 0, -10),
			k(0.4, L, 0, 0.025, 0.02, 3, 0, -10),
			k(0.54, S),
		},
	},
	-- The weapon card (#177) is a rubber chicken by the neck: a dip, two hard squeezes that wring it left and right, and a
	-- shake-off. The gun clucks back with a peck on each squeeze.
	ChickenBlaster = {
		hand = {
			k(0),
			k(0.05, Q, -0.02, 0.06, 0, -6, 0, 5),
			k(0.12, I, -0.05, -0.12, 0.12, 8, 14, 20),
			k(0.17, Q, -0.04, -0.03, 0.04, 0, 4, 6),
			k(0.24, I, -0.03, -0.17, 0.14, 10, -16, -20),
			k(0.29, Q, -0.04, -0.06, 0.04, 0, -4, -6),
			k(0.38, S, -0.04, 0.03, 0, -4, 0, 4),
			k(0.52, S),
		},
		gun = {
			k(0),
			k(0.08, Q),
			k(0.12, I, 0, 0.015, -0.03, -3, 0, -5),
			k(0.18, Q),
			k(0.2, L),
			k(0.24, I, 0, 0.02, -0.04, -4, 0, 6),
			k(0.31, Q, 0, -0.005, 0.01, 1, 0, -1),
			k(0.42, Q),
		},
	},
	-- The weapon card (#177) is a noodle pulled tight: a slow stretch back toward you while it tilts to aim, a held
	-- breath, and a snap forward (0.33 s) with a wobble. The gun steadies, then recoils like one long shot.
	NoodleSniper = {
		hand = {
			k(0),
			k(0.2, S, -0.1, -0.1, 0.3, 4, 12, 14),
			k(0.28, L, -0.11, -0.11, 0.32, 4, 13, 15),
			k(0.33, I, -0.02, -0.02, -0.5, -10, -8, -4),
			k(0.38, Q, -0.04, -0.05, -0.34, 4, 4, 5),
			k(0.43, Q, -0.03, -0.02, -0.42, -4, -2, 0),
			k(0.54, S),
		},
		gun = {
			k(0),
			k(0.2, S, -0.015, -0.01, 0.01, -0.6, 0, 3),
			k(0.29, L, -0.015, -0.01, 0.01, -0.6, 0, 3),
			k(0.33, I, 0, 0.035, 0.1, 4.6, 0, -2),
			k(0.42, Q, 0, -0.01, 0, -1, 0, 0),
			k(0.52, S),
		},
	},
	-- Any card without its own move (a new card before it gets one): a short push forward.
	Default = {
		hand = { k(0), k(0.05, Q, 0, -0.04, 0.1, -4), k(0.11, I, 0, 0.04, -0.25, 8), k(0.3, Q) },
		gun = { k(0), k(0.07, Q), k(0.11, I, 0, -0.015, 0.03, -1.5), k(0.22, Q) },
	},
}) :: { [string]: Move }

function ViewmodelCard.move(cardId: string?): Move
	return (cardId and ViewmodelCard.MOVES[cardId]) or ViewmodelCard.MOVES.Default
end

local moveScratch, turnScratch = ViewmodelMath.newPose(), ViewmodelMath.newPose()

-- Seconds the hand's turn trails its path through a move, so the wrist follows the arm instead of moving as one block.
local WRIST_LAG = 1 / 40

-- The hand's offset from HOLD at `t` seconds into a play of `cardId`: the pull plus the card's own hand move from
-- TIMES.activate. A move may end away from the hold: the hand drops out of view from where it ended (Astra frames 21
-- and 22, release and retract). Returns how far the hand is off the gun (as `pull`).
function ViewmodelCard.handAt(cardId: string?, t: number, calm: boolean, out: Pose): number
	local weight = ViewmodelCard.pull(t, calm, out)
	if t >= T.activate and t < T.sunk then
		local keys = ViewmodelCard.move(cardId).hand
		local at = t - T.activate
		local left = if t < T.release then 1 else 1 - ViewmodelMath.ease("inQuad", (t - T.release) / SINK)
		ViewmodelMath.sample(keys, math.min(at, MOVE), moveScratch)
		ViewmodelMath.sample(keys, math.min(at - WRIST_LAG, MOVE), turnScratch)
		moveScratch.pitch, moveScratch.yaw, moveScratch.roll = turnScratch.pitch, turnScratch.yaw, turnScratch.roll
		ViewmodelMath.add(out, moveScratch, left)
	end
	return weight
end

-- The card's gun move at `t` seconds into its play (rest outside the move).
function ViewmodelCard.gunAt(cardId: string?, t: number, out: Pose): Pose
	if t >= T.activate and t < T.done then
		return ViewmodelMath.sample(ViewmodelCard.move(cardId).gun, t - T.activate, out)
	end
	return ViewmodelMath.clear(out)
end

-- How much of the gun's idle, sway, walk bob and landing the held card takes on. Its studs are read as NDC: about half
-- the gun's motion up and down, most of it sideways on a wide screen. Degrees are the same. Zero under reduced motion,
-- as the gun's are.
ViewmodelCard.FOLLOW = 0.5

-- Seconds a cut or a replay takes to fade out what the jump in time dropped (`jump`).
ViewmodelCard.CARRY = 0.1

-- How much of a jump's carried difference is left `age` seconds after it: 1 at once, 0 from CARRY.
function ViewmodelCard.carry(age: number): number
	return 1 - ViewmodelMath.ease("inOutQuad", age / ViewmodelCard.CARRY)
end

local fromScratch, toScratch = ViewmodelMath.newPose(), ViewmodelMath.newPose()

-- When a play jumps from `t` of `fromId` to `t2` of `toId` (a cut or a replay), adds what the hand and the gun would
-- lose to `hand` and `gun`, which still hold the last jump's difference with `left` of it showing (`carry`). Add them
-- back scaled by `carry(age)` and nothing pops mid-move, however fast the jumps come.
function ViewmodelCard.jump(
	fromId: string?,
	t: number,
	toId: string?,
	t2: number,
	calm: boolean,
	left: number,
	hand: Pose,
	gun: Pose
)
	ViewmodelMath.add(hand, hand, left - 1)
	ViewmodelCard.handAt(fromId, t, calm, fromScratch)
	ViewmodelCard.handAt(toId, t2, calm, toScratch)
	ViewmodelMath.add(ViewmodelMath.add(hand, fromScratch), toScratch, -1)
	ViewmodelMath.add(gun, gun, left - 1)
	ViewmodelCard.gunAt(fromId, t, fromScratch)
	ViewmodelCard.gunAt(toId, t2, toScratch)
	ViewmodelMath.add(ViewmodelMath.add(gun, fromScratch), toScratch, -1)
end

-- A string that is the same for two moves only if every key is (the spec checks each card moves differently).
function ViewmodelCard.signature(move: Move): string
	local parts = {}
	for _, keys in { move.hand, move.gun } do
		for _, key in keys do
			table.insert(
				parts,
				`{key.t},{key.x or 0},{key.y or 0},{key.z or 0},{key.pitch or 0},{key.yaw or 0},{key.roll or 0}`
			)
		end
		table.insert(parts, "|")
	end
	return table.concat(parts, ";")
end

return ViewmodelCard
