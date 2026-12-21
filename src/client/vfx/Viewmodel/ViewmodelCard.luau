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
--     same spot at every field of view and screen shape and always stays out of the crosshair box (TTV).
--   * Reduced motion drops the overshoot; the moves stay, they are the card's information.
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
-- gun (0 on the gun, 1 at the card pose). The card's own move (MOVES) is added on top by the caller from
-- TIMES.activate.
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

-- Whether a card sits in the hand: from Astra frame 4 (the face turned to you) until the hand lets go.
function ViewmodelCard.socketUp(t: number): boolean
	return t >= POCKET + 3 * FRAME and t < T.release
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
-- rising; a card already up holds the new card's face straight away; on the way back the hand rises again from about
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

-- A point at screen position (ndcX, ndcY), `depth` studs in front of a camera with vertical field of view `fovDeg`
-- and width / height `aspect`, in the camera's axes.
function ViewmodelCard.toCamera(ndcX: number, ndcY: number, depth: number, fovDeg: number, aspect: number): Vector3
	local tanY = math.tan(math.rad(fovDeg) / 2)
	return Vector3.new(ndcX * depth * tanY * aspect, ndcY * depth * tanY, -depth)
end

export type Move = { hand: { Key }, gun: { Key } }

-- Each card's own move from TIMES.activate. `hand` is added to the held card's pose (NDC, studs with -z away from
-- the camera, degrees); `gun` to the weapon's ordinary motion (studs before VIEW_SCALE, degrees; inside ViewmodelMath's
-- phone-safe box). They play under CardFx's art for that card (vault: Design/Bonk Deck Card Effects, "Pass 3 plan,
-- version 2").
ViewmodelCard.MOVES = table.freeze({
	-- Card rips into lightning: the hand snaps forward, then whips the speed off to the left. Gun tilts with it.
	Zoomies = {
		hand = {
			k(0),
			k(0.06, C, 0.03, 0.02, -0.35, 0, 0, -10),
			k(0.2, Q, -0.12, 0, -0.3, 0, 20, 25),
			k(0.4, Q, -0.05, 0, -0.1, 0, 5, 8),
			k(0.5, Q),
		},
		gun = { k(0), k(0.08, C, 0.02, 0, 0, 0, -1.5, -12), k(0.3, Q, 0.01, 0, 0, 0, -0.8, -7), k(0.45, Q) },
	},
	-- Gravity lets go: the card floats up off the palm, slowly. The gun drifts up a little with it.
	MoonShoes = {
		hand = { k(0), k(0.3, S, 0, 0.09, 0, -8, 0, -6), k(0.42, Q, 0, 0.1, 0, -10, 0, -4), k(0.52, "inQuad") },
		gun = { k(0), k(0.25, S, 0, 0.03, 0, 2.5, 0, 2), k(0.5, S) },
	},
	-- Three slams, each bigger: 1, 2, 3. The gun dips on each.
	TripleJump = {
		hand = {
			k(0),
			k(0.05, C, 0, -0.08, 0, 6),
			k(0.12, Q, 0, 0.02, 0, -2),
			k(0.19, C, 0, -0.1, 0, 8),
			k(0.26, Q, 0, 0.02, 0, -2),
			k(0.33, C, 0, -0.12, 0, 10),
			k(0.45, Q),
		},
		gun = {
			k(0),
			k(0.05, C, 0, -0.02, 0.01, -1.5),
			k(0.12, Q),
			k(0.19, C, 0, -0.025, 0.012, -2),
			k(0.26, Q),
			k(0.33, C, 0, -0.03, 0.015, -2.5),
			k(0.45, Q),
		},
	},
	-- The card bites the hand twice (two jerks), then the gun pulses as the red runs into it.
	VampireFangs = {
		hand = {
			k(0),
			k(0.05, C, 0.02, -0.03, 0, 0, 0, -12),
			k(0.12, Q, 0, 0, 0, 0, 0, 4),
			k(0.17, C, 0.03, -0.04, 0, 0, 0, -16),
			k(0.3, Q, 0.01, 0, 0, 0, 0, 2),
			k(0.42, Q),
		},
		gun = {
			k(0),
			k(0.2, Q),
			k(0.28, C, -0.01, 0.01, -0.02, 1.5, 0, 3),
			k(0.4, Q, 0, 0, 0.01, -0.5, 0, -1),
			k(0.5, Q),
		},
	},
	-- The card burns: the hand shakes from the heat, then shakes the ash off downward. The gun shimmers.
	ExtraCrispy = {
		hand = {
			k(0),
			k(0.04, L, 0.01, 0.01, 0, 0, 0, 5),
			k(0.08, L, -0.01, -0.005, 0, 0, 0, -5),
			k(0.12, L, 0.012, 0.008, 0, 0, 0, 6),
			k(0.16, L, -0.012, -0.006, 0, 0, 0, -6),
			k(0.2, L, 0.008, 0.006, 0, 0, 0, 4),
			k(0.24, L, -0.006, 0, 0, 0, 0, -3),
			k(0.36, Q, -0.02, -0.06, 0.1, 10),
			k(0.5, Q),
		},
		gun = {
			k(0),
			k(0.3, Q),
			k(0.34, L, 0.004, 0.004, 0, 0.6, 0.3, 1.5),
			k(0.38, L, -0.004, -0.003, 0, -0.4, -0.3, -1.5),
			k(0.42, L, 0.003, 0.002, 0, 0.3, 0.2, 1),
			k(0.5, Q),
		},
	},
	-- Armour up: the forearm turns out to show the plates, holds, and clanks once more. The gun braces in.
	ThiccSkin = {
		hand = {
			k(0),
			k(0.08, C, 0, -0.02, 0.05, 0, -25, -20),
			k(0.25, L, 0, -0.02, 0.05, 0, -25, -20),
			k(0.3, C, 0, -0.05, 0.08, 0, -30, -26),
			k(0.45, Q),
		},
		gun = {
			k(0),
			k(0.1, C, -0.02, -0.015, 0.06, -1.5, 1, 4),
			k(0.3, L, -0.02, -0.015, 0.06, -1.5, 1, 4),
			k(0.45, Q),
		},
	},
	-- The palm winds back, then launches the rocket forward. The gun kicks as the booster lights.
	RocketNoodles = {
		hand = {
			k(0),
			k(0.06, Q, 0, -0.03, 0.15, -10),
			k(0.12, C, 0.06, 0.03, -0.5, 15, 0, -6),
			k(0.3, Q, 0.03, 0, -0.25, 6, 0, -2),
			k(0.45, Q),
		},
		gun = {
			k(0),
			k(0.12, Q),
			k(0.16, C, 0.01, 0.02, 0.1, 4, -0.6, -2),
			k(0.3, Q, -0.003, -0.006, -0.01, -0.7, 0.1, 0.4),
			k(0.4, Q),
		},
	},
	-- Six fast taps on the card. The gun flutters like a held trigger.
	SpamClicker = {
		hand = {
			k(0),
			k(0.03, C, 0, 0, -0.06, -6),
			k(0.06, Q),
			k(0.09, C, 0, 0, -0.06, -6),
			k(0.12, Q),
			k(0.15, C, 0, 0, -0.06, -6),
			k(0.18, Q),
			k(0.21, C, 0, 0, -0.06, -6),
			k(0.24, Q),
			k(0.27, C, 0, 0, -0.06, -6),
			k(0.3, Q),
			k(0.33, C, 0, 0, -0.08, -8),
			k(0.42, Q),
		},
		gun = {
			k(0),
			k(0.04, C, 0, 0.004, 0.03, 1),
			k(0.08, Q),
			k(0.12, C, 0, 0.004, 0.03, 1),
			k(0.16, Q),
			k(0.2, C, 0, 0.004, 0.03, 1),
			k(0.24, Q),
			k(0.28, C, 0, 0.004, 0.03, 1),
			k(0.36, Q),
		},
	},
	-- Wind up low, swing right toward the gun's underside and drive the magazine up: the gun slams down and snaps back.
	-- The swing and the way back stay low so the card never crosses the crosshair box.
	BiggerMag = {
		hand = {
			k(0),
			k(0.08, Q, -0.03, -0.05, 0.05, 0, 0, 10),
			k(0.2, C, 0.18, -0.24, 0, 0, 0, -30),
			k(0.26, C, 0.2, -0.22, 0, 0, 0, -35),
			k(0.4, Q, 0.02, -0.16, 0, 0, 0, -10),
			k(0.5, Q),
		},
		gun = {
			k(0),
			k(0.24, Q),
			k(0.28, C, 0, -0.06, 0.02, -4, 0, -3),
			k(0.34, C, 0, 0.03, -0.01, 3, 0, 1),
			k(0.42, Q),
			k(0.5, Q),
		},
	},
	-- The peel is tossed down to the floor. The gun bobs once.
	BananaDrop = {
		hand = { k(0), k(0.08, Q, 0, 0.04, 0, -10), k(0.2, C, -0.02, -0.18, 0.05, 25, 0, 15), k(0.4, Q) },
		gun = { k(0), k(0.2, Q), k(0.26, C, 0, -0.015, 0, -1, 0, 2), k(0.36, Q) },
	},
	-- The card is pressed flat to the chest and pops. The gun jumps with the pop.
	BubbleWrapArmor = {
		hand = {
			k(0),
			k(0.1, Q, 0.04, -0.05, 0.25),
			k(0.18, C, 0.05, -0.06, 0.3, 0, 0, -4),
			k(0.22, C, 0.03, -0.02, 0.2, 0, 0, 6),
			k(0.4, Q),
		},
		gun = { k(0), k(0.18, Q), k(0.21, C, 0.006, 0.008, 0.02, 1.5, 0, -2), k(0.3, Q) },
	},
	-- A Curse: the hand fumbles the card, then flicks it forward at the Leader. The gun wobbles.
	ButterFingers = {
		hand = {
			k(0),
			k(0.07, C, 0.01, -0.06, 0, 0, 0, -20),
			k(0.14, C, -0.01, 0.01, 0, 0, 0, 15),
			k(0.26, C, 0.08, 0.05, -0.4, 20, -10, 0),
			k(0.42, Q),
		},
		gun = { k(0), k(0.08, Q, 0, 0, 0, 0, 1.5, 6), k(0.16, Q, 0, 0, 0, 0, -1.5, -6), k(0.26, Q) },
	},
	-- A Curse: a sideways sauce throw across the front. The gun sways the other way.
	SauceTrail = {
		hand = { k(0), k(0.08, Q, -0.06, 0, 0.05, 0, -15, 20), k(0.2, C, 0.1, 0.03, -0.35, 10, 20, -25), k(0.4, Q) },
		gun = { k(0), k(0.2, Q), k(0.26, C, -0.01, 0, 0, 0, 1, -5), k(0.38, Q) },
	},
	-- A card trick: the card spins half round in the fingers and back. The gun twirls a little.
	FastHands = {
		hand = { k(0), k(0.12, C, 0.02, 0.03, 0, 0, 0, -170), k(0.24, C, 0, 0, 0, 0, 0, -20), k(0.36, Q) },
		gun = { k(0), k(0.1, C, 0, 0, 0, 0, 0, -14), k(0.22, Q, 0, 0, 0, 0, 0, 5), k(0.32, Q) },
	},
	-- The hand comes up to the jaw line and holds, proud. The gun tilts with it.
	MewingStreak = {
		hand = { k(0), k(0.12, Q, 0.1, 0.12, 0.1, 0, 0, -10), k(0.3, L, 0.1, 0.12, 0.1, 0, 0, -10), k(0.42, Q) },
		gun = { k(0), k(0.12, Q, 0, 0.01, 0, 1, 0, -5), k(0.3, L, 0, 0.01, 0, 1, 0, -5), k(0.42, Q) },
	},
	-- Any card without its own move (a new card before it gets one): a short push forward.
	Default = {
		hand = { k(0), k(0.08, C, 0, 0.04, -0.15, 8), k(0.25, Q) },
		gun = { k(0), k(0.1, C, 0, -0.01, 0.02, -1), k(0.2, Q) },
	},
}) :: { [string]: Move }

function ViewmodelCard.move(cardId: string?): Move
	return (cardId and ViewmodelCard.MOVES[cardId]) or ViewmodelCard.MOVES.Default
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
