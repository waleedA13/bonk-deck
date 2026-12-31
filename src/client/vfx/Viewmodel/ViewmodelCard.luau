--!strict
-- Playing a card in first person (#138), pure: the off hand's pocket pull and each card's own hand and gun move.
-- Viewmodel samples this every frame of a play; the card art on the hand is CardFx's (feel), placed with
-- Viewmodel.socket("card").
--   * Timeline: the left hand lets go of the gun and drops into the pocket below the screen (TIMES.pocket), comes up
--     with the card already in its fingers, past the hold and back with a twist of the wrist (TIMES.up), and shows it,
--     drifting a little, long enough to read the picture (Zoey, Lucas). From TIMES.activate the card is slammed onto the
--     gun (SLAM): the hand winds up and lands back on its own place on the gun, which kicks. A card for your own body
--     (ON_BODY) is slapped on below the screen, the arm comes up with it, and the gun stays still. A card that is thrown at
--     something does its own move (MOVES) until TIMES.release, and the hand drops below the edge (TIMES.sunk) and slides back onto
--     the gun by TIMES.done. A second card mid-play carries on from where the hand is (replayFrom); a swap or the scope
--     cuts the play short (cutTo).
--   * Only the off hand moves. The gun stays in the right hand with every normal motion, so fire, reload and aim
--     never wait for a card (Kai). Nothing here reads or blocks input.
--   * The hand is placed by screen position (NDC, -1..1, +y up) and depth, not by a fixed offset, so it lands on the
--     same spot at every field of view and screen shape, and the card stays out of the crosshair box (TTV). Hard sway
--     at the narrowest view on a 4:3 screen can still push a corner in for a moment (FOLLOW).
--   * Reduced motion drops the overshoot, the drift, the gun moves and the card's follow of the gun's sway. The hand moves stay:
--     they say which card went off (Vee).
-- Spec: tests/unit/client/vfx/Viewmodel/ViewmodelCard.spec.luau

local ViewmodelMath = require(script.Parent.ViewmodelMath)

type Pose = ViewmodelMath.Pose
type Key = ViewmodelMath.Key
type Ease = ViewmodelMath.Ease

local ViewmodelCard = {}

local POCKET = 0.05 -- s: hand off the gun and down into the pocket
local RISES = 0.13 -- s from the pocket up to the hold
local SHOW = 0.32 -- s the card is shown before it goes off
local MOVE = 0.55 -- s for the card's own move
local SINK = 0.08 -- s for the empty hand to drop below the bottom edge after the release
local SLIDE = POCKET -- s from below the edge back onto the gun, the pocket move in reverse

-- Seconds from the call to `Viewmodel.playCard`. The card is in the hand from `pocket`.
ViewmodelCard.TIMES = table.freeze({
	pocket = POCKET,
	up = POCKET + RISES,
	activate = POCKET + RISES + SHOW,
	release = POCKET + RISES + SHOW + MOVE,
	sunk = POCKET + RISES + SHOW + MOVE + SINK,
	done = POCKET + RISES + SHOW + MOVE + SINK + SLIDE,
})
local T = ViewmodelCard.TIMES

-- Where the hand holds the card: the left of the screen, low (NDC), `depth` studs in front of the camera before
-- Viewmodel.VIEW_SCALE. The card stands above it, higher than a phone's thumbstick.
ViewmodelCard.HOLD = table.freeze({ x = -0.46, y = -0.56, depth = 1.45 })
-- NDC the hand moves on touch: the card is smaller there and sits between the health bar and the crosshair (CardFx).
ViewmodelCard.TOUCH = table.freeze({ x = 0.1, y = -0.06 })

-- The left arm while it holds the card: the hand upright with its palm to the camera, the forearm hanging down and
-- the elbow bent back toward the body. Used in place of the gun pose's wrist and elbow (ViewmodelArms.chain).
ViewmodelCard.WRIST = CFrame.Angles(math.rad(10), 0, math.rad(-8))
ViewmodelCard.ELBOW = CFrame.Angles(math.rad(-35), 0, math.rad(6))
-- The hand in camera axes: a fist, fingers up (+Y camera along the hand's -Y) and palm toward the camera (hand +X to
-- camera +Z), turned until its fingers and thumb close over the front of the card's bottom edge.
ViewmodelCard.HAND = CFrame.fromMatrix(Vector3.zero, Vector3.new(0, 0, 1), Vector3.new(0, -1, 0), Vector3.new(1, 0, 0))
	* CFrame.Angles(0, math.rad(35), 0)
-- Where the middle of the card is from the middle of the hand while the hand is at HAND, in camera axes and the arms' own
-- studs: standing up out of the fist, behind the front of its fingers.
ViewmodelCard.CARD_ON_HAND = Vector3.new(0, 0.78, -0.06)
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

-- The pocket pull, in hold-relative units (x, y NDC; z studs, -z away from the camera; degrees): the hand comes up with the
-- card leaning left and half turned away, shoots past the hold with a twist of the wrist, and settles.
local DROP = -1.3 -- NDC from the hold down to the pocket: hand and card below the bottom edge
local TOP = 0.08 -- s into the rise: the overshoot
local ROLL = 8 -- degrees the card leans left while it is held
local RISE: { Key } = {
	k(0, nil, -0.04, DROP, 0, 0, 26, 26),
	k(0.04, Q, -0.02, DROP * 0.25, 0, 0, 14, 16),
	k(TOP, Q, -0.03, 0.07, 0.06, -5, -9, 1),
	k(RISES, S, 0, 0, 0, 0, 0, ROLL),
}
-- The same rise for reduced motion: straight to the hold, by TOP, without the overshoot and its twist.
local CALM_RISE: { Key } = { RISE[1], RISE[2], k(TOP, Q, 0, 0, 0, 0, 0, ROLL) }
-- One slow drift while the card is shown, out and back, so it never stands still: nearer, up and turning in the light.
local DRIFT: { Key } = {
	k(0, nil, 0, 0, 0, 0, 0, ROLL),
	k(SHOW * 0.55, S, 0.015, 0.035, 0.09, 4, 17, 2),
	k(SHOW, S, 0, 0, 0, 0, 0, ROLL),
}
-- The way back down, accelerating out of view.
local SINK_KEYS: { Key } = { k(0, nil, 0, 0, 0, 0, 0, ROLL), k(SINK, "inQuad", -0.04, DROP, 0, 0, 26, 26) }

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
	elseif t < T.up then
		ViewmodelMath.sample(if calm then CALM_RISE else RISE, t - POCKET, out)
	elseif t < T.release then
		if calm or t >= T.activate then
			ViewmodelMath.sample(RISE, RISES, out)
		else
			ViewmodelMath.sample(DRIFT, t - T.up, out)
		end
	elseif t < T.sunk then
		ViewmodelMath.sample(SINK_KEYS, t - T.release, out)
	else
		ViewmodelMath.sample(SINK_KEYS, SINK, out)
		weight = (1 - (t - T.sunk) / SLIDE) ^ 2 -- the pocket's outQuad in reverse: lands softly on the gun
	end
	return weight
end

-- How far right or up (NDC) or nearer (studs) a jump may still be pulling the hand, or leaning the card (degrees), when
-- the new card shows. More than DRIFT, so a card that is just being shown gives way at once.
local CARRIED_RIGHT, CARRIED_UP, CARRIED_NEAR, CARRIED_LEAN = 0.05, 0.04, 0.12, 15

-- Whether a card sits in the hand: from the pocket until the hand lets go. `carried` is what a jump carries and `left`
-- how much of it still shows: a card played while the hand is over at the gun, shows your arm, or leans right, shows
-- once the hand is back, or it would sweep through the crosshair box.
function ViewmodelCard.socketUp(t: number, carried: Pose?, left: number?): boolean
	if carried and left then
		if
			carried.x * left > CARRIED_RIGHT
			or carried.y * left > CARRIED_UP
			or carried.z * left > CARRIED_NEAR
			or carried.roll * left < -CARRIED_LEAN
		then
			return false
		end
	end
	return t >= POCKET and t < T.release
end

local riseScratch = ViewmodelMath.newPose()

-- The time on the rise when the hand is `y` (NDC) below the hold, without the overshoot.
local function riseAt(y: number): number
	local best, bestGap = POCKET, math.huge
	for i = 0, 24 do
		local t = TOP * i / 24
		ViewmodelMath.sample(RISE, t, riseScratch)
		local gap = math.abs(math.min(riseScratch.y, 0) - y)
		if gap < bestGap then
			best, bestGap = POCKET + t, gap
		end
	end
	return best
end

-- Every card that is not thrown (MOVES) goes into the gun with one move: the hand draws back until `wind`, then swings
-- from the hold onto its own place on the gun and lands at `hit`, seconds after TIMES.activate. CardFx breaks the card
-- on the way.
ViewmodelCard.SLAM = table.freeze({ wind = 0.12, hit = 0.25 })
local SLAM = ViewmodelCard.SLAM

function ViewmodelCard.slams(cardId: string?): boolean
	return cardId ~= nil and ViewmodelCard.MOVES[cardId] == nil and not ViewmodelCard.ON_BODY[cardId]
end

-- The cards that go on yourself. The hand slaps the card on below the bottom edge (`slap`), the arm comes up with what
-- it left there (`grows`, up by `shown`), and goes back to the gun from `leaves`, a tenth of a second after its last
-- bubbles are full, to `back`: seconds after TIMES.activate.
ViewmodelCard.ON_BODY = table.freeze({
	BubbleWrapArmor = true,
	FingerGuns = true,
	HotSpring = true,
	PaperPlateArmor = true,
	ThiccSkin = true,
}) :: { [string]: boolean }
ViewmodelCard.ONTO = table.freeze({ slap = 0.12, grows = 0.18, shown = 0.25, leaves = 0.55, back = 0.67 })
local ONTO = ViewmodelCard.ONTO

-- When `cardId`'s move leaves the hold, in seconds after TIMES.activate. A thrown card's never does.
local function leaves(cardId: string?): number
	return if cardId and ViewmodelCard.ON_BODY[cardId]
		then ONTO.leaves
		elseif ViewmodelCard.slams(cardId) then SLAM.wind
		else math.huge
end

-- How far that hand is off the gun, `at` seconds after TIMES.activate: 1 at the hold, 0 once it is back.
local function offGun(cardId: string?, at: number): number
	if cardId and ViewmodelCard.ON_BODY[cardId] then
		return 1 - ViewmodelMath.ease("inOutQuad", (at - ONTO.leaves) / (ONTO.back - ONTO.leaves))
	end
	return 1 - ViewmodelMath.ease("inQuad", (at - SLAM.wind) / (SLAM.hit - SLAM.wind))
end

-- The time while the hand leaves the gun, or while it slides back onto it, when it is `weight` off it.
local function leavingAt(weight: number): number
	return POCKET * (1 - math.sqrt(1 - weight))
end
local function slidingAt(weight: number): number
	return T.sunk + SLIDE * (1 - math.sqrt(weight))
end

-- Where a new play starts when a card is played at time `t` of `cardId`'s (nil: no play running). Rising keeps rising; a
-- card already up holds the new card's face at once (after a swing to the gun, once `socketUp` says so); on the way back
-- the hand rises again from about where it is; a slamming hand turns round, and one back on the gun starts afresh.
function ViewmodelCard.replayFrom(t: number?, cardId: string?): number
	if t == nil or t < 0 or t >= T.done then
		return 0
	elseif t < T.up then
		return t
	elseif t > T.activate + leaves(cardId) then
		local weight = offGun(cardId, t - T.activate)
		return if weight > 0.95 then T.up else leavingAt(weight) -- hardly off the hold: that card is still up
	elseif t <= T.release then
		return T.up
	elseif t < T.sunk then
		ViewmodelMath.sample(SINK_KEYS, t - T.release, riseScratch)
		return riseAt(riseScratch.y)
	end
	return leavingAt((1 - (t - T.sunk) / SLIDE) ^ 2) -- sliding back: leave the gun again from the same spot
end

-- Where a play of `cardId` running at `t` jumps when a swap or the scope cuts it short: onto the way back, from about
-- where the hand is, so it drops out of view and returns to the gun without a jump. A held card is let go at once.
function ViewmodelCard.cutTo(t: number, cardId: string?): number
	if t < 0 or t >= T.release then
		return t
	elseif t > T.activate + leaves(cardId) then
		local weight = offGun(cardId, t - T.activate)
		return if weight > 0 then slidingAt(weight) else t
	elseif t >= T.up then
		return T.release
	elseif t >= POCKET then
		ViewmodelMath.sample(RISE, t - POCKET, riseScratch)
		local sunk = math.sqrt(math.clamp(riseScratch.y / DROP, 0, 1)) -- the sink is inQuad from 0 to DROP
		return T.release + SINK * sunk
	end
	return slidingAt(ViewmodelMath.ease("outQuad", t / POCKET)) -- still leaving the gun: slide back onto it
end

-- Whether a swap to `weapon` or the scope cuts a play of `cardId` short. A weapon card (#177, its id is the weapon's)
-- swaps to its own weapon as it goes off: that swap must not cut the play that shows it.
function ViewmodelCard.isCut(cardId: string?, weapon: string, swapping: boolean, scoped: boolean): boolean
	return scoped or (swapping and cardId ~= weapon)
end

-- The card whose move a cut at `t` carries on with: none (no move at all) when the card's own hadn't
-- started or ends on the gun, so the hand drops straight down instead of heading for where that move would have ended.
function ViewmodelCard.cutId(cardId: string?, t: number): string?
	return if t < T.activate or leaves(cardId) < math.huge then nil else cardId
end

-- A point at screen position (ndcX, ndcY), `depth` studs in front of a camera with vertical field of view `fovDeg`
-- and width / height `aspect`, in the camera's axes.
function ViewmodelCard.toCamera(ndcX: number, ndcY: number, depth: number, fovDeg: number, aspect: number): Vector3
	local tanY = math.tan(math.rad(fovDeg) / 2)
	return Vector3.new(ndcX * depth * tanY * aspect, ndcY * depth * tanY, -depth)
end

-- Where the card is in a hand at `hand`, whose arm is drawn at `armScale`: the fingers keep hold of it however the hand
-- turns. The card's -Z points along the view while the hand is at HAND.
function ViewmodelCard.cardOn(hand: CFrame, armScale: number): CFrame
	return hand * ViewmodelCard.HAND:Inverse() * CFrame.new(ViewmodelCard.CARD_ON_HAND * armScale)
end

-- Where a pose from `handAt` puts the hand, in the camera's axes. `viewScale` is how much nearer (and smaller) the
-- viewmodel is drawn.
function ViewmodelCard.place(pose: Pose, fovDeg: number, aspect: number, viewScale: number): CFrame
	local hold = ViewmodelCard.HOLD
	local depth = (hold.depth - pose.z) * viewScale -- -z is forward, as in the camera's axes
	return CFrame.new(ViewmodelCard.toCamera(hold.x + pose.x, hold.y + pose.y, depth, fovDeg, aspect))
		* CFrame.Angles(math.rad(pose.pitch), math.rad(pose.yaw), math.rad(pose.roll))
		* ViewmodelCard.HAND
end

-- The hand between its place on the gun and the card pose, `weight` off the gun. The two can be almost half a turn
-- apart, and a dodge that rolls the gun takes them past it, where one Lerp would suddenly turn the other way round. So
-- it goes through a middle taken from the gun at rest, which no gun motion moves.
-- `lean`: a hold with the fingers round the front of the grip (the pistol's) rolls the hand to the right on its way, and
-- the top of the card with it, through the crosshair box. So the hand leans back this many degrees, then snaps over.
function ViewmodelCard.blend(onGun: CFrame, onRestingGun: CFrame, onCard: CFrame, weight: number, lean: number?): CFrame
	local middle = onRestingGun:Lerp(onCard, 0.5)
	local hand = onGun:Lerp(middle, weight):Lerp(middle:Lerp(onCard, weight), weight)
	if lean == nil then
		return hand
	end
	local share = 1 - (2 * weight - 1) ^ 6 -- none at either end, nearly all of it in between
	return hand * ViewmodelCard.HAND:Inverse() * CFrame.Angles(0, 0, math.rad(lean * share)) * ViewmodelCard.HAND
end

export type Move = { hand: { Key }, gun: { Key } }

-- What the gun does as a card is slammed onto it from the left: it leans into the coming hand, is knocked away and back,
-- and springs home. The hand's keys are its pose off the hold while it still is off the gun: back and nearer you, then
-- over and down, so the card passes under the crosshair with its top towards the gun.
local SLAM_MOVE: Move = {
	hand = {
		k(0, nil, 0, 0, 0, 0, 0, ROLL),
		k(0.07, Q, -0.1, 0.03, 0.24, 10, 6, 24),
		k(SLAM.wind, S, -0.13, 0.01, 0.27, 8, 6, 28),
		k(0.16, L, -0.14, -0.42, 0.1, -17, 3, 8),
		k(0.2, L, -0.12, -1.2, 0, -45, 0, -10),
		k(SLAM.hit, L, 0, -1.5, 0, -72, 0, -18),
	},
	gun = {
		k(0),
		k(SLAM.wind, S, -0.02, 0, 0.01, 0, 0.8, 4),
		k(SLAM.hit, S, -0.02, 0, 0, 0, 0.8, 4),
		k(SLAM.hit + 0.035, C, 0.075, -0.055, 0.115, -5, -3, -14), -- as far as a phone's safe box lets the gun go
		k(SLAM.hit + 0.08, S, 0.07, -0.05, 0.11, -4.5, -2.8, -13),
		k(SLAM.hit + 0.155, C, -0.022, 0.014, -0.032, 2, 0.6, 5),
		k(SLAM.hit + 0.225, S, 0.009, -0.005, 0.012, -0.5, 0, -2),
		k(SLAM.hit + 0.3, S),
	},
}

-- A card for yourself: a short lift, down out of sight onto your body, then the fist comes up nearer to you, so the
-- forearm is big enough to read on a phone. Its keys are the whole pose too.
local ONTO_MOVE: Move = {
	hand = {
		k(0, nil, 0, 0, 0, 0, 0, ROLL),
		k(0.05, Q, 0, 0.05, 0.06, 4, 0, 10),
		k(ONTO.slap, I, 0, -1.2, 0.12, -20, 0, 2),
		k(0.15, L, 0, -1, 0.2, -14, 0, 0),
		k(0.215, Q, 0, 0.41, 0.36, 0, 0, 4),
		k(ONTO.shown, S, 0, 0.33, 0.35, 0, 0, 0),
		k(ONTO.back, S, 0, 0.33, 0.35, 0, 0, -3),
	},
	gun = { k(0) },
}

-- The thrown cards' own moves from TIMES.activate. `hand` is added to the held card's pose (NDC, studs with -z away from
-- the camera, degrees); `gun` to the weapon's ordinary motion (studs before VIEW_SCALE, degrees; inside ViewmodelMath's
-- phone-safe box). They play under CardFx's art for that card (vault: Design/Bonk Deck Card Effects, "Pass 3 plan,
-- version 2").
ViewmodelCard.MOVES = table.freeze({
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
	-- A Curse: the card slips, is caught, then the hand draws back and flicks it at whoever is cursed. The gun wobbles
	-- as if it slips too.
	ButterFingers = {
		hand = {
			k(0),
			k(0.06, I, -0.13, -0.22, 0, 0, 0, -20),
			k(0.13, Q, -0.13, 0.03, 0.12, -10, 0, 4),
			k(0.2, I, -0.05, 0.02, -0.45, 14, -10, 0),
			k(0.26, Q, -0.04, 0, -0.5, 18, -12, 0),
			k(0.42, S),
		},
		gun = {
			k(0),
			k(0.07, I, 0.01, -0.02, 0, -1, 2, 9),
			k(0.14, S, -0.01, 0, 0, 0.5, -2, -9),
			k(0.21, Q, 0, 0.01, 0.02, 1.5, 0, -3),
			k(0.32, Q),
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
	-- A Curse: as heavy as a melon. The hand sinks under it and heaves it up and away. The gun sinks along.
	MelonHead = {
		hand = {
			k(0),
			k(0.11, Q, 0.02, -0.17, 0.1, -14, 0, 5),
			k(0.2, I, 0, 0.08, -0.4, 20, 0, -3),
			k(0.27, Q, 0, 0.11, -0.46, 26, 0, -4),
			k(0.46, S),
		},
		gun = {
			k(0),
			k(0.11, Q, 0, -0.04, 0, -3, 0, -4),
			k(0.21, I, 0, 0.012, 0.02, 1.5, 0, 3),
			k(0.38, Q),
		},
	},
}) :: { [string]: Move }

-- The thrown Curses leave the hand whole, this many seconds after TIMES.activate, and CardFx flies them on.
ViewmodelCard.LETS_GO =
	table.freeze({ ButterFingers = 0.2, SauceTrail = 0.19, MelonHead = 0.2 }) :: { [string]: number }

local NO_MOVE: Move = { hand = {}, gun = {} }

function ViewmodelCard.move(cardId: string?): Move
	return if cardId == nil
		then NO_MOVE
		elseif ViewmodelCard.ON_BODY[cardId] then ONTO_MOVE
		else ViewmodelCard.MOVES[cardId] or SLAM_MOVE
end

local moveScratch, turnScratch = ViewmodelMath.newPose(), ViewmodelMath.newPose()

-- Seconds the hand's turn trails its path through a move, so the wrist follows the arm instead of moving as one block.
local WRIST_LAG = 1 / 40

-- The hand's offset from HOLD at `t` seconds into a play of `cardId`: the pull plus the card's own hand move from
-- TIMES.activate. A move may end away from the hold: the hand drops out of view from where it ended (Astra frames 21
-- and 22, release and retract). Returns how far the hand is off the gun (as `pull`).
function ViewmodelCard.handAt(cardId: string?, t: number, calm: boolean, out: Pose): number
	local weight = ViewmodelCard.pull(t, calm, out)
	if t >= T.activate and t < T.done and leaves(cardId) < math.huge then
		ViewmodelMath.sample(ViewmodelCard.move(cardId).hand, t - T.activate, out)
		return offGun(cardId, t - T.activate)
	end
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
