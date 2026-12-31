--!strict
-- What eleven cards leave on you for the rest of the match (#138), from the approved sheets, and how it moves when the
-- card does its work: Vampire Fangs' toy jaws bite with every hit, Moon Shoes' boots squash on a jump, Triple Jump's
-- wings flap in the air, Rocket Noodles' strands shoot out, Spam Clicker's finger hits its button, Zoomies' fins stretch
-- as you run, Thicc Skin's padding dents, Bubble Wrap Armor's bubbles pop with the shield, Paper Plate Armor's plates
-- are its extra health, Finger Guns' thumb snaps with every shot, Hot Spring's tub fills while you stand still. On everyone
-- else it sits on the body, and only the last card's shows (`newest`). In your own view the ones for the body (ON_BODY)
-- are on your arms and hands; the others sit on your gun, where each lands big, then settles to a small charm, so the
-- gun stays in sight. Two Curses (CURSES) are on whoever they hit, while they run. CardPieceFx draws the list.
-- Pure. Spec: tests/unit/client/vfx/CardWearLook.spec.luau

local CardPieces = require(script.Parent.CardPieces)

local at, add = CardPieces.at, CardPieces.add

type Curve = CardPieces.Curve

local CardWearLook = {}

-- As in CardPieces, but `at` is "gun", the name of a body part, "Chest" (between waist, neck and shoulders), "Torso" (the
-- same, but its front and back are the skin's own chest and back, or the cape on it),
-- "LeftShoulder" / "RightShoulder" (that joint, turning with its arm) or "LeftForearm" / "RightForearm" (that lower arm,
-- +Y to the wrist; on your own arms its +Z always faces you, so the bubbles are never on the far side). "body" and
-- "screen" are CardPieces' own.
--   ax, ay, az  the spot on the part that x, y and z (studs) count from: -1 to 1, so 0, 0, 1 is the middle of its back
--   fit         sizes follow the chest's or the forearm's own size
--   level       turns with the player, not with the swinging part
export type Piece = CardPieces.Piece & { ax: number, ay: number, az: number, fit: boolean, level: boolean }

export type State = {
	t: number, -- seconds since the gun changed
	did: number, -- seconds since the card last did its work: a hit, a jump, a shot, a wound
	beat: number?, -- seconds between the last two times it did (nil: long)
	run: number, -- how fast the player runs: 0 stands, 1 full speed
	clock: number,
	own: boolean,
	calm: boolean, -- Reduce Motion: everything stands still, only the fangs still nip a little
	phone: boolean, -- any touch screen, or a look with less detail
	small: boolean?, -- a screen about as low as a phone's, where the HUD lies differently
	gun: string?, -- the weapon id of the gun it sits on; nil counts as the starter pistol
	left: number?, -- Bubble Wrap Armor: bubbles still full (nil: all), and how many the last hit popped; see butterFingers too
	by: number?, -- Paper Plate Armor: the same of its plates, under 0 for those that came back
	bath: number?, -- Hot Spring: 0 no tub, 1 full
}

-- Measured on the models, in the gun's own studs: the body's top and side near the grip, the highest place something can
-- stand on there (the Noodle's scope), and the back end that faces you
type Gun = { top: number, side: number, stand: number, back: number }
CardWearLook.GUNS = table.freeze({
	StarterPistol = { top = 1.19, side = 0.31, stand = 1.19, back = 0.73 },
	ChickenBlaster = { top = 1.62, side = 0.6, stand = 1.62, back = 0.73 },
	NoodleSniper = { top = 1.15, side = 0.34, stand = 2, back = 1.2 },
}) :: { [string]: Gun }

local function gunOf(s: State): Gun
	return CardWearLook.GUNS[s.gun or "StarterPistol"] or CardWearLook.GUNS.StarterPistol
end

local GROW: Curve = { { 0, 0.65 }, { 0.07, 1.15 }, { 0.15, 0.97 }, { 0.25, 1.03 }, { 0.4, 1 } }
local INFLATE: Curve = { { 0, 0.4 }, { 0.09, 1.22 }, { 0.18, 0.93 }, { 0.29, 1.04 }, { 0.4, 1 } }
-- On your own arms, which come up 11 px beside a small phone's ammo
local SLIP: Curve = { { 0, 0.4 }, { 0.09, 1.08 }, { 0.18, 0.96 }, { 0.29, 1.02 }, { 0.4, 1 } }

local function put(list: { Piece }, name: string, id: string, from: string, size: number): Piece
	local piece = add(list :: { any }, name, id, from, 0, 0, 0, size) :: Piece
	piece.ax, piece.ay, piece.az, piece.fit, piece.level = 0, 0, 0, false, false
	return piece
end

-- The curve since the card did its work; its last value counts as rest when it did nothing yet or Reduce Motion is on.
local function work(curve: Curve, s: State, pace: number?): number
	return if s.calm or s.did >= s.t then curve[#curve][2] else at(curve, s.did / (pace or 1))
end

local function grown(s: State, curve: Curve?): number
	return if s.calm then 1 else at(curve or GROW, s.t)
end

-- How wide a soft thing gets when it is `tall` times its height.
local function wide(tall: number): number
	return 1 + (1 - tall) * 0.4
end

-- Three short white strokes that jump off (x, y, z) between 0.03 and 0.14 s after the card did its work, fanned out
-- upwards. Only on your own gun: the camera is close there, and phones skip them.
local function strokes(list: { Piece }, s: State, size: number, x: number, y: number, z: number)
	if s.calm or s.phone or s.did >= s.t or s.did < 0.03 or s.did >= 0.14 then
		return
	end
	local part = (s.did - 0.03) / 0.11
	for i = -1, 1 do
		local stroke = put(list, "Tick", "stroke" .. i, "gun", size * (1 - part * 0.8))
		stroke.roll = -34 * i
		local angle, far = math.rad(stroke.roll), size * (0.4 + 1.2 * part)
		stroke.x, stroke.y, stroke.z = x - far * math.sin(angle), y + far * math.cos(angle), z
	end
end

-- Vampire Fangs: degrees between the jaws
local GAPE: Curve = { { 0, 0 }, { 0.02, 4 }, { 0.07, 42 }, { 0.13, 0 }, { 0.17, 0 }, { 0.25, 22 }, { 0.4, 14 } }
local BITE: Curve = { { 0, 30 }, { 0.06, 0 }, { 0.1, 0 }, { 0.18, 14 } }
local CALM_BITE: Curve = { { 0, 14 }, { 0.06, 6 }, { 0.1, 6 }, { 0.18, 14 } }

local function vampireFangs(list: { Piece }, s: State)
	local open = if s.calm then at(CALM_BITE, s.did) elseif s.did < s.t then at(BITE, s.did) else at(GAPE, s.t)
	local size = (if s.own then 1 else 1.15) * (if s.phone then 1.12 else 1)
	for _, name in { "FangTop", "FangLow" } do
		local jaw = put(list, name, name, if s.own then "gun" else "LowerTorso", size * grown(s))
		if s.own then
			jaw.x, jaw.y, jaw.z, jaw.yaw = -0.04, 0.62, gunOf(s).back - 0.23, 164
		else
			jaw.ax, jaw.ay, jaw.az, jaw.yaw = -0.8, -0.1, -1.05, 34
		end
		jaw.pitch = if name == "FangTop" then 0.62 * open else -0.38 * open
	end
end

-- Moon Shoes: how tall the boots stand
local SQUASH: Curve =
	{ { 0, 1 }, { 0.04, 0.55 }, { 0.08, 0.5 }, { 0.15, 1.3 }, { 0.23, 0.88 }, { 0.31, 1.06 }, { 0.38, 1 } }

local function moonShoes(list: { Piece }, s: State)
	local tall = work(SQUASH, s)
	for side = -1, 1, 2 do
		local foot = if side < 0 then "LeftFoot" else "RightFoot"
		local size = (if s.own then 0.44 else 1.15) * grown(s)
		local boot = put(list, "MoonBoot", foot, if s.own then "gun" else foot, size)
		if s.own then
			boot.x, boot.y, boot.z = 0.32 * side, 1.08, 0.7
		else
			boot.ax, boot.ay, boot.x = 0, -1, 0.13 * side
		end
		boot.sx, boot.sy, boot.sz = size * wide(tall), size * tall, size * wide(tall)
	end
end

-- Triple Jump: how far the wing tips stand up, in degrees; swept back at rest, straight out in the flap
local UNFOLD: Curve = { { 0, 30 }, { 0.06, 66 }, { 0.11, 58 }, { 0.17, -50 }, { 0.22, -54 }, { 0.32, 20 }, { 0.4, 6 } }
local FLAP: Curve = { { 0, 6 }, { 0.03, 58 }, { 0.09, -52 }, { 0.15, -58 }, { 0.27, 22 }, { 0.36, 0 }, { 0.42, 6 } }
local SPREAD: Curve = { { 0, 1 }, { 0.03, 0 }, { 0.2, 0 }, { 0.42, 1 } }

local function tripleJump(list: { Piece }, s: State)
	local up, back = work(FLAP, s), work(SPREAD, s)
	if not s.calm and s.did >= s.t then
		up, back = at(UNFOLD, s.t), math.clamp((s.t - 0.24) / 0.16, 0, 1)
	end
	for side = -1, 1, 2 do
		local name = if side < 0 then "WingL" else "WingR"
		local wing = put(list, name, name, if s.own then "gun" else "Chest", (if s.own then 0.8 else 1.2) * grown(s))
		if s.own then
			wing.x, wing.y, wing.z, wing.yaw = 0.42 * side, 0.9, -0.1, -34 * back * side
		else
			wing.ax, wing.ay, wing.az, wing.z, wing.yaw = 0.35 * side, 0.3, 1, 0.22, -(6 + 20 * back) * side
		end
		wing.roll = up * side
	end
end

-- Rocket Noodles: how tall the cup and its noodles stand, and how long the strands are
local HOP: Curve = { { 0, 1 }, { 0.03, 0.72 }, { 0.06, 0.68 }, { 0.13, 1.16 }, { 0.2, 0.95 }, { 0.27, 1 } }
local STRAND: Curve = { { 0, 0.15 }, { 0.06, 1 }, { 0.09, 0.92 }, { 0.14, 0.12 } }

local function rocketNoodles(list: { Piece }, s: State)
	local tall, size = work(HOP, s), grown(s)
	local cup = put(list, "NoodleCup", "cup", if s.own then "gun" else "RightUpperLeg", size)
	local loops = put(list, "NoodleLoops", "loops", cup.at, size)
	if s.own then
		size *= 0.8 -- any bigger and it hides an enemy beside the crosshair
		cup.y, cup.z, cup.pitch = 1.24, 0.4, -90 -- lying down round the chicken, its head out of the mouth
		cup.sx, cup.sy, cup.sz = 1.2 * size, 1.2 * size, 1.2 * size
		loops.y, loops.z = 1.74, -0.08
		loops.sx, loops.sy, loops.sz = size * wide(tall), size * tall, size * wide(tall)
		if not s.calm and s.did < s.t and s.did < 0.15 then
			for i = 1, if s.phone then 2 else 3 do
				local strand = put(list, "NoodleStrand", "strand" .. i, "gun", if s.phone then 1.28 else 1)
				strand.x, strand.y, strand.z = 0.34 * i - 0.76, 1.77 - 0.24 * (i % 2), -0.56
				strand.yaw, strand.pitch, strand.roll = 26 - 16 * i, 30, 90 * i -- up past the head, clear of the crosshair
				strand.sz = 1.04 * at(STRAND, s.did) -- short: they pass close to the crosshair
			end
		end
	else
		size *= 1.2 -- the approved sheet's first one was too small to read at 30 studs
		cup.ax, cup.ay, cup.x, cup.y, cup.z, cup.roll = 1, 0, 0.48, -0.62, 0.06, -6
		cup.sx, cup.sy, cup.sz = size * wide(tall), size * tall, size * wide(tall)
		loops.ax, loops.ay, loops.x, loops.y, loops.z = 1, 0, 0.6, -0.62 + 0.97 * size * tall, 0.06
		loops.roll, loops.sx, loops.sy, loops.sz = -6, size, size * (2 - tall), size
	end
end

-- Spam Clicker: how far the finger is down, in degrees, and how tall the button stands
local SHOW: Curve = { { 0.12, 0 }, { 0.18, 30 }, { 0.22, 33 }, { 0.3, -6 }, { 0.36, 0 } }
local PRESS: Curve = { { 0, 6 }, { 0.015, 30 }, { 0.045, 33 }, { 0.075, 28 }, { 0.13, -6 }, { 0.18, 0 } }
local BUTTON: Curve = { { 0, 0.95 }, { 0.015, 0.7 }, { 0.045, 0.62 }, { 0.08, 0.7 }, { 0.13, 1.1 }, { 0.18, 1 } }

local function spamClicker(list: { Piece }, s: State)
	local size = (if s.own then 0.72 else 1.2) * grown(s)
	-- On the gun it leans back to you; on an aiming arm it lies on the outer side, which is that part's front
	local pitch, yaw = if s.own then 24 else -90, if s.own then 0 else -45
	local across, lean = math.rad(yaw), math.rad(pitch)
	local function part(name: string, id: string, right: number, up: number): Piece
		local piece = put(list, name, id, if s.own then "gun" else "RightLowerArm", size)
		local back = up * size * math.sin(lean)
		piece.pitch, piece.yaw = pitch, yaw
		piece.x = right * size * math.cos(across) + back * math.sin(across)
		piece.y = up * size * math.cos(lean)
		piece.z = back * math.cos(across) - right * size * math.sin(across)
		if s.own then
			piece.y += 1.5
			piece.z += 0.05
		else
			piece.ax, piece.az = 0.55, -0.55
		end
		return piece
	end
	part("ClickFoot", "foot", 0, 0)
	local dome, finger = part("ClickDome", "dome", 0, 0.27), part("ClickArm", "finger", 0.56, 0.2)
	dome.sy *= work(BUTTON, s)
	finger.roll = work(PRESS, s)
	if not s.calm and s.did >= s.t then
		finger.roll = at(SHOW, s.t)
		dome.sy *= 1 - 0.38 * math.clamp(finger.roll / 33, 0, 1)
	end
	if s.own then
		strokes(list, s, 0.24, -0.3, 2.05, 0.2)
	end
end

-- Zoomies: under this speed the fins are short
local RUNNING = 0.05

local STRETCH: Curve = { { 0, 0.5 }, { 0.12, 1.1 }, { 0.2, 1.6 }, { 0.3, 0.85 }, { 0.38, 1.05 }, { 0.44, 1 } }

local function zoomies(list: { Piece }, s: State)
	local running = s.run > RUNNING and not s.calm
	for side = -1, 1, 2 do
		local leg = if side < 0 then "LeftLowerLeg" else "RightLowerLeg"
		local size = (if s.own then 0.8 else 1) * grown(s)
		local name = if running then "SpeedSmear" else "SpeedFin"
		local fin = put(list, name, leg, if s.own then "gun" else leg, size)
		if s.own then
			fin.x, fin.y, fin.z, fin.yaw = 0.6 * side, 0.74, -0.45, (if side < 0 then -62 else 36)
			fin.pitch = 20
		else
			fin.ay, fin.az, fin.yaw = 0.35, 0.75, 12 * side
		end
		if running then
			fin.level = true
			fin.sz = size * (if s.own then 0.8 else 1) * (0.35 + 0.65 * s.run)
			fin.pitch += 6 * math.sin(s.clock * 21 + side)
		elseif not s.calm then
			fin.sz *= at(STRETCH, s.t)
		end
	end
end

-- Thicc Skin: how deep the padding is after a hit
local DENT: Curve =
	{ { 0, 1 }, { 0.03, 0.6 }, { 0.07, 0.52 }, { 0.15, 1.3 }, { 0.24, 0.84 }, { 0.34, 1.08 }, { 0.44, 1 } }

local ARMS = { "LeftForearm", "RightForearm" }

local function thiccSkin(list: { Piece }, s: State)
	local deep = work(DENT, s)
	if s.own then
		local size = grown(s, SLIP)
		local across = size * (1 + (1 - deep) * 0.16) -- less than on a body, see SLIP
		for _, arm in ARMS do
			local pad = put(list, "PadSleeve", arm, arm, size)
			pad.fit = true
			pad.sx, pad.sy, pad.sz = across, size * deep, across
		end
		return
	end
	local size = grown(s, INFLATE)
	local chest = put(list, "PuffChest", "chest", "Chest", size)
	chest.fit = true
	-- Down and out like jelly, so the hit shows from the front, the side and the back
	chest.sx, chest.sy, chest.sz = size * wide(deep), size * (1 + (deep - 1) * 0.55), size * wide(deep)
	for side = -1, 1, 2 do
		local name = if side < 0 then "LeftShoulder" else "RightShoulder"
		local sleeve = put(list, "PuffArm", name, name, 1.04 * size * wide(deep))
		sleeve.x, sleeve.y = 0.3 * side, 0.1
	end
end

-- The curve since the card landed; Reduce Motion has its last value from the start.
local function since(curve: Curve, s: State, late: number?): number
	return if s.calm then curve[#curve][2] else at(curve, s.t - (late or 0))
end

-- Bubble Wrap Armor: a sleeve on each of your forearms, whose bubbles swell from the wrist down; a vest and two sleeves
-- on everyone else. Each hit on the shield pops its own bubbles in that order.
local BUBBLES = 6
CardWearLook.POPPED = "51568E" -- the others' sleeves with all their air out
local SWELL: Curve = { { 0, 0 }, { 0.06, 1.3 }, { 0.12, 0.92 }, { 0.18, 1 } }
local POP: Curve = { { 0, 1 }, { 0.033, 1.18 }, { 0.05, 0.5 } } -- its height, then it is a flat scrap
local SCRAP: Curve = { { 0.05, 1.35 }, { 0.09, 0.9 }, { 0.15, 1 } } -- how wide that is
local GIVE: Curve = { { 0, 1 }, { 0.05, 0.94 }, { 0.15, 1 } }
-- On the sleeve: degrees round it from the side that faces you, and up it in half forearms, two on each of its three
-- rings. Two rows of three would be cut by its edge: the arm is as wide as it is long.
local ROUND = { { -25, 0.645 }, { 25, 0.645 }, { -25, 0 }, { 25, 0 }, { -25, -0.645 }, { 25, -0.645 } }
local OUT = 1.15 -- its outside, in half forearms
-- And all of them this far outwards, since the edge of the view stretches the outer ones. The left arm turns further as
-- it goes back under the gun (ViewmodelCard.ONTO), which would hide its sixth bubble.
local OUTWARDS = 8
local UNDER_GUN: Curve = { { 0.37, OUTWARDS }, { 0.49, 18 } }
-- On the vest, front and back alike, since others mostly see a player's back: right and up, in half chests
local STUDS = { { -0.66, 0.16 }, { 0.66, -0.48 }, { 0, 0.16 }, { -0.66, -0.48 }, { 0.66, 0.16 }, { 0, -0.48 } }

-- How high bubble `i` stands; once it has popped (true), how wide its scrap is.
local function bubble(i: number, s: State): (number, boolean)
	local popped = BUBBLES - (s.left or BUBBLES)
	local full = since(SWELL, s, 0.04 * ((i - 1) // 2))
	if i > popped then
		return full * work(GIVE, s), false
	elseif i > popped - (s.by or 1) and not s.calm then
		local fresh = s.did < 0.05
		return full * work(if fresh then POP else SCRAP, s), not fresh
	end
	return full, true
end

-- Your own arms: the camera is close, so every bubble is a piece of its own.
local function wrapSleeve(list: { Piece }, s: State, arm: string)
	local size = grown(s, SLIP)
	local outwards = if arm == "LeftForearm" then -since(UNDER_GUN, s) else OUTWARDS
	local sleeve = put(list, "WrapSleeve", arm, arm, size)
	sleeve.fit = true
	for i, spot in ROUND do
		local high, popped = bubble(i, s)
		if high > 0.02 then
			local turn = spot[1] + outwards
			local dome, angle =
				put(list, if popped then "WrapSpent" else "WrapDome", arm .. i, arm, size), math.rad(turn)
			dome.fit = true
			dome.sx = size * (if popped then 1 else high)
			if popped then
				dome.sy, dome.sz = dome.sy * high, size * high
			end
			dome.yaw = 90 + turn -- the model's round side is its -X
			dome.ax, dome.az = OUT * size * math.sin(angle), OUT * size * math.cos(angle)
			dome.ay = spot[2] * size
		end
	end
end

local function bubbleWrap(list: { Piece }, s: State)
	if s.own then
		for _, arm in ARMS do
			wrapSleeve(list, s, arm)
		end
		return
	end
	local size, left = grown(s, INFLATE), s.left or BUBBLES
	local vest = put(list, "BubbleVest", "vest", "Chest", size)
	vest.sy *= 0.83 -- modelled for a taller chest
	vest.fit = true
	for i, spot in STUDS do
		local high, popped = bubble(i, s)
		if high > 0.02 then
			for side = -1, 1, 2 do
				local stud = put(list, if popped then "WrapSpent" else "WrapStud", `stud{i * side}`, "Chest", 1.5)
				stud.ax, stud.ay = spot[1], spot[2]
				-- A full one stands in the vest, a scrap lies on it
				stud.az = (if popped then 1.185 else 1.13) * side
				stud.yaw = 90 * side
				stud.sx, stud.sy, stud.fit = 1.5 * high, 1.75, true
				if popped then
					stud.sx, stud.sy, stud.sz = 1.5, 1.75 * high, 1.5 * high
				end
			end
		end
	end
	-- One piece with its bubbles, thinner as they go; any thinner and the arm comes through
	local air = 0.92 + 0.08 * left / BUBBLES
	for _, arm in ARMS do
		local sleeve = put(list, "WrapSleeveFull", arm, arm, size)
		sleeve.fit = true
		sleeve.sx, sleeve.sz = size * air, size * air
		sleeve.color = if left == 0 then CardWearLook.POPPED else nil
	end
end

-- Butter Fingers, a Curse: whoever it is on has both hands stuck in a stick of butter that melts off them. The first
-- comes off once their first slow reload is over, the other after the last. `left`: hands still in it.
local HANDS = { "LeftHand", "RightHand" }
local SLIPS: Curve = { { 0, 1 }, { 0.05, 0.6 }, { 0.14, 1.3 }, { 0.24, 0.9 }, { 0.34, 1 } }

-- How far down a drop has fallen (0 to 1), number `i` of `count`; each is as far behind the one before it.
local function falling(s: State, i: number, count: number): number
	return if s.calm then i / (count + 1) else (s.clock * 0.9 + i / count) % 1
end

-- It slaps on: squashed flat along the arm, then it settles, the second hand a moment after the first
local SLAP_WIDE: Curve = { { 0, 0.55 }, { 0.05, 1.08 }, { 0.1, 0.94 }, { 0.18, 1 } }
local SLAP_LONG: Curve = { { 0, 0.55 }, { 0.05, 0.76 }, { 0.1, 1.06 }, { 0.18, 1 } }
local SLAP_TURN: Curve = { { 0, -16 }, { 0.05, 8 }, { 0.1, -4 }, { 0.18, 0 } } -- degrees
local SLAP_UP: Curve = { { 0, 0.22 }, { 0.05, 0 }, { 0.1, 0.04 }, { 0.18, 0 } } -- studs towards the elbow
local SECOND, DRIPS = 0.025, 0.1 -- s after the hit

local function butterFingers(list: { Piece }, s: State)
	local tall = work(SLIPS, s)
	local size = if s.own then 0.6 else 0.95
	local hands = math.clamp(s.left or #HANDS, 1, #HANDS)
	local drops = hands * (if s.phone then 1 else 2)
	for i = 1, hands do
		local stick = put(list, "Butter", HANDS[i], HANDS[i], size)
		-- Along the arm, the bare end where it shows: over the fingers, and on your own hands the wrist, which faces you
		local t = if s.calm then 1 else s.t - SECOND * (i - 1)
		stick.pitch = (if s.own then 90 else -90) + at(SLAP_TURN, t)
		stick.y = at(SLAP_UP, t)
		stick.color = "FFE59A" -- the paper too, so from afar it is a yellow hand and not a white glove
		local across = size * wide(tall) * at(SLAP_WIDE, t)
		stick.sx, stick.sy, stick.sz = across, across, size * tall * at(SLAP_LONG, t)
		if s.own then
			stick.ax = if HANDS[i] == "LeftHand" then -0.6 else 0.6 -- on the back of the hand, off the gun
		end
	end
	for i = 1, if s.own or (s.t < DRIPS and not s.calm) then 0 else drops do
		local fallen = falling(s, i, drops)
		local drop = put(list, "Dab", "drop" .. i, HANDS[1 + i % hands], 1.7 * (1 - 0.7 * fallen))
		drop.level = true
		drop.x, drop.y = if i > hands then 0.2 else -0.2, -0.35 - 1.4 * fallen * fallen
	end
end

-- Sauce Trail, a Curse: splats on the front and the back of whoever it is on, dripping; CurseFx draws the
-- puddles they leave. On your own arms one each, on the side that faces you.
local OUT_OF_SKIN = 1.03 -- half chests, and half forearms
-- Splats land wide and settle, then the sauce runs down out of them, the long run first
local WIDE: Curve = { { 0, 0.45 }, { 0.033, 1.18 }, { 0.067, 1.1 }, { 0.1, 0.96 }, { 0.15, 1 } }
local TALL: Curve = { { 0, 0.45 }, { 0.033, 0.78 }, { 0.067, 0.92 }, { 0.1, 1.05 }, { 0.15, 1 } }
local RUNS: { Curve } = {
	{ { 0.075, 0.05 }, { 0.16, 0.62 }, { 0.25, 0.9 }, { 0.34, 1 } },
	{ { 0.11, 0.05 }, { 0.16, 0.62 }, { 0.21, 0.9 }, { 0.26, 1 } },
}

local function sauceTrail(list: { Piece }, s: State)
	local across, down = grown(s, WIDE), grown(s, TALL)
	if s.own then
		for i, arm in ARMS do
			local splat = put(list, "Splat", arm, arm, 0.27)
			splat.sx, splat.sz = 0.27 * across, 0.27 * down
			splat.fit = true
			splat.pitch = 90
			splat.az = OUT_OF_SKIN
			splat.ay = 0.25 - 0.5 * (i - 1) -- not a pair
		end
		return
	end
	for side = -1, 1, 2 do
		local splat = put(list, "Splat", "splat" .. side, "Torso", 0.6)
		splat.pitch = 90 * side
		splat.ax, splat.ay, splat.az = 0.12 * side, 0.12, OUT_OF_SKIN * side
		splat.sx, splat.sz = 0.6 * across, 0.5 * down
		for i = 1, if s.phone then 1 else 2 do
			-- A drop's thin end is on top: stretched, it is a run with a bead at its foot
			local run = put(list, "Dab", `run{side}{i}`, "Torso", if i == 1 then 1.35 else 0.95)
			run.color = CardPieces.SAUCE
			run.ax, run.ay, run.az = (if i == 1 then -0.12 else 0.45) * side, 0, OUT_OF_SKIN * side
			run.sy = (if i == 1 then 2.7 else 2) * grown(s, RUNS[i])
			run.sz = 0.6
			run.y = -0.16 - 0.14 * run.sy -- it grows down out of the splat
		end
	end
end

-- Turns a piece `degrees` further about its own X.
local function nod(piece: Piece, degrees: number)
	local turn = CFrame.fromEulerAnglesYXZ(math.rad(piece.pitch), math.rad(piece.yaw), math.rad(piece.roll))
	local pitch, yaw, roll = (turn * CFrame.Angles(math.rad(degrees), 0, 0)):ToEulerAnglesYXZ()
	piece.pitch, piece.yaw, piece.roll = math.deg(pitch), math.deg(yaw), math.deg(roll)
end

-- Paper Plate Armor: its 40 extra health are four plates, one for every ten. The last of the list goes first: on others
-- the big ones that show from afar, arms, then shoulders, belly, and the chest and back with it; on your own arms the one
-- you see best on every gun stays to the end.
local PLATES, EXTRA = 4, 40
type Plate = { on: string, x: number, y: number, z: number, size: number, pitch: number, yaw: number, roll: number }
local function plate(on: string, x: number, y: number, z: number, size: number, turn: { number }): Plate
	return { on = on, x = x, y = y, z = z, size = size, pitch = turn[1], yaw = turn[2], roll = turn[3] }
end
local MINE: { { Plate } } = {
	{ plate("RightForearm", 0.46, 0.06, 1, 0.305, { -8, 25, 8 }) },
	{ plate("LeftForearm", -0.42, -0.87, 0.91, 0.35, { -8, -25, 6 }) },
	{ plate("RightForearm", 0.42, -1.06, 0.91, 0.345, { -8, 25, -6 }) },
	{ plate("LeftForearm", -0.46, 0.26, 1, 0.32, { -8, -25, -8 }) },
}
local THEIRS: { { Plate } } = {
	{ plate("Torso", 0, 0.2, -1.36, 0.45, { 6, 180, 0 }), plate("Torso", 0, 0.1, 1.12, 0.48, { 6, 0, 0 }) },
	{ plate("Torso", 0, -0.32, -1.2, 0.36, { 6, 180, 0 }), plate("Torso", 0, -0.72, -1.06, 0.29, { 6, 180, 0 }) },
	{
		plate("LeftShoulder", -0.3, 0.33, -0.1, 0.47, { -131, 57, 0 }),
		plate("RightShoulder", 0.3, 0.33, -0.1, 0.47, { -131, -57, 0 }),
	},
	{ plate("LeftForearm", -0.85, 0, 0, 0.4, { 0, -90, 0 }), plate("RightForearm", 0.85, 0, 0, 0.4, { 0, 90, 0 }) },
}
local AIR = 0.36 -- s a lost plate is seen
local SPIN = 420 -- degrees in that time
local TEAR = 0.05 -- s of the white flash
local RATTLE: Curve = { { 0, 0 }, { 0.03, 7 }, { 0.07, -6 }, { 0.12, 0 } }
local GOING: Curve = { { 0, 1 }, { 0.06, 1.15 }, { 0.25, 0.85 }, { 0.36, 0.15 } } -- big until it is nearly gone
local SHRED: Curve = { { 0, 0.4 }, { 0.05, 1 }, { 0.24, 0.8 }, { 0.36, 0.1 } }

-- Puts a plate, or what is left of it, in its spot. A shoulder's stays level while the arm swings, and that joint has no
-- size to count in: there it is studs.
local function lay(piece: Piece, spot: Plate)
	piece.level = string.match(spot.on, "Shoulder$") ~= nil
	if piece.level then
		piece.x, piece.y, piece.z = spot.x, spot.y, spot.z
	else
		piece.ax, piece.ay, piece.az = spot.x, spot.y, spot.z
	end
	piece.pitch, piece.yaw, piece.roll = spot.pitch, spot.yaw, spot.roll
end

-- How far up a plate off your left arm goes: on the guns held out by the barrel that arm is up by the crosshair already.
local LIFT: { [string]: number } = { StarterPistol = 0.8, ChickenBlaster = -0.1, NoodleSniper = 0.3 }

-- A lost plate flies level, whatever its arm does, `part` of its way: yours out to its own side of the screen with its
-- face to you, up a little and down again; off others the way it faced. In studs.
local function fling(piece: Piece, spot: Plate, s: State, part: number, aside: number)
	lay(piece, spot)
	piece.level = true
	if s.own then
		local lift = if spot.on == "LeftForearm" then LIFT[s.gun or "StarterPistol"] or LIFT.StarterPistol else 0.8
		piece.x, piece.y, piece.z = 0.42 * aside * part, (lift - part) * part, 0.1 * part
		piece.pitch, piece.yaw = 0, 0
	else
		local yaw, flat = math.rad(spot.yaw), 1.1 * math.cos(math.rad(spot.pitch)) -- a shoulder's is tipped right over
		piece.x += (flat * math.sin(yaw) + 0.5 * aside) * part
		piece.y += (1.3 - 1.8 * part) * part
		piece.z += flat * math.cos(yaw) * part
	end
end

local function paperPlates(list: { Piece }, s: State)
	local left, by = s.left or PLATES, s.by or 0
	local moves = not s.calm and s.did < s.t and s.did < AIR
	local part = s.did / AIR
	local groups: { { Plate } } = if s.own then MINE else THEIRS
	for i, places in groups do
		local late = 0.05 * (i - 1)
		local goes = moves and i > left and i <= left + by
		if not s.calm and s.t < late then
			continue
		end
		for k, spot in places do
			if i > left and not goes then
				if s.own then -- the tape that held it stays on your sleeve
					local tape = put(list, "PlateTape", "tape" .. i, spot.on, 0.3)
					tape.fit = true
					lay(tape, spot)
					tape.roll += 24
				end
				continue
			end
			local size = spot.size * since(SLIP, s, late)
			if moves and i > left + by then
				size = spot.size * at(SLIP, s.did) -- healed
			end
			local piece = put(list, if s.own then "PlateTaped" else "PaperPlate", `plate{i}{k}`, spot.on, size)
			piece.fit = s.own
			lay(piece, spot)
			local aside = if spot.x == 0 then (if k == 1 then 1 else -1) else math.sign(spot.x)
			if goes then
				fling(piece, spot, s, part, aside)
				piece.roll += SPIN * part * aside
				local across = size * at(GOING, s.did) * (if s.own then 1 else 1.5)
				piece.sx, piece.sy, piece.sz = across, across, size
				if s.did < TEAR and i == left + 1 and k == 1 then
					for layer, color in { "1A1A2E", "FFFFFF" } do
						local flash = put(list, "Pop", "tear" .. layer, spot.on, (2.7 - 0.5 * layer) * size)
						flash.color, flash.fit = color, s.own
						flash.sz = (1.8 * layer - 0.6) * size -- white stands out in front of the ink
						fling(flash, spot, s, part, aside)
						if s.own then
							flash.z += 0.02 * layer -- and both in front of the plate
						end
						flash.roll = 12
					end
				end
			elseif moves and by > 0 then
				piece.roll += at(RATTLE, s.did)
			end
			if goes and i == left + 1 and k == 1 and s.did > 0.04 and not s.phone then
				for n = 1, 3 do -- torn bits, no two alike
					local scrap = put(list, "PlateScrap", "scrap" .. n, spot.on, 0)
					local across = (if s.own then 0.5 else 0.6) * (1.2 - 0.2 * n) * at(SHRED, s.did)
					scrap.sx, scrap.sy, scrap.sz = across, across, across
					scrap.fit = s.own
					fling(scrap, spot, s, part * (0.5 + 0.15 * n), aside + 1.2 * (n - 2))
					scrap.yaw, scrap.roll = spot.yaw + 20 * (n - 2), 130 * n + 260 * part
				end
			end
		end
	end
	if not s.own and left > 0 then
		local sash = put(list, "PlateTape", "sash", "Torso", 0.8)
		sash.ay, sash.az, sash.yaw, sash.roll = 0.2, -1.36, 180, -38
		sash.z = -0.06
		sash.sy = 0.5
	end
end

-- Finger Guns: a big foam hand over each of yours, the left one a finger gun whose thumb is a piece of its own. Both turn
-- about the thumb's joint, which is their models' origin. Where that is on the hand, and how it is turned there, so that
-- the finger points where the gun does (the hands' holds: ViewmodelArms.POSES).
type Hold = { x: number, y: number, z: number, pitch: number, yaw: number, roll: number }
local FINGER: { [string]: Hold } = {
	StarterPistol = { x = 0.19, y = 1.12, z = -0.86, pitch = -28, yaw = 50.7, roll = -62.1 },
	ChickenBlaster = { x = -0.96, y = 1.28, z = 0.43, pitch = -78.4, yaw = 29.3, roll = 43.2 },
	NoodleSniper = { x = -0.96, y = 1.28, z = 0.43, pitch = -78.4, yaw = 29.3, roll = 43.2 },
}
local THEIR_FINGER: Hold = { x = -0.23, y = -0.54, z = -0.93, pitch = -90, yaw = 0, roll = 0 }
-- Degrees down: at once, for two frames of a slow phone, and up again. When the shots come faster than every PACE seconds
-- (three copies of both fire rate cards: 0.073 s) all of it goes as much faster, so it is up for the last third.
local PACE = 0.21
local THUMB: Curve = { { 0, 68 }, { 0.09, 64 }, { 0.14, 0 } }
-- Yours gets shorter on the way: seen from behind, a thumb that lies along the finger still points up your screen
local SHORT: Curve = { { 0, 0.6 }, { 0.09, 0.6 }, { 0.14, 1 } }
local KICK: Curve = { { 0, 0 }, { 0.035, 12 }, { 0.1, 0 } }
local BANG = 0.1 -- s its three wedges are at the fingertip

local function fingerGuns(list: { Piece }, s: State)
	local hold = if s.own then FINGER[s.gun or "StarterPistol"] or FINGER.StarterPistol else THEIR_FINGER
	local size = (if s.own then 0.83 else 1.15) * grown(s, if s.own then SLIP else INFLATE)
	local pace = math.clamp((s.beat or PACE) / PACE, 0.3, 1)
	local kick, thumb, short = work(KICK, s, pace), work(THUMB, s, pace), work(SHORT, s, pace)
	if not s.calm and s.did >= s.t and s.t >= 0.3 then
		thumb, short = at(THUMB, s.t - 0.3), at(SHORT, s.t - 0.3) -- one click as it lands
	end
	local names = { "FoamGun", "FoamThumb" }
	if not s.calm and s.did < s.t and s.did < BANG * pace then
		table.insert(names, "FoamBang")
	end
	for _, name in names do
		local piece = put(list, name, name, "LeftHand", size)
		piece.ax, piece.ay, piece.az = hold.x, hold.y, hold.z
		piece.pitch, piece.yaw, piece.roll = hold.pitch, hold.yaw, hold.roll
		nod(piece, kick - (if name == "FoamThumb" then 8 + thumb else 0))
		if s.own and name == "FoamThumb" then
			piece.sy *= short
		end
	end
	local mitt = put(list, "FoamMitt", "mitt", "RightHand", size * (if s.own then 1.07 else 1))
	mitt.pitch = -90
	if s.own then
		mitt.pitch, mitt.ax, mitt.ay = -82, -0.38, 0.15
	end
	for side, arm in ARMS do
		local cuff = put(list, "FoamCuff", arm, arm, (if s.own then 0.82 else 0.74) * grown(s, SLIP))
		cuff.fit = true
		cuff.ay = if side == 1 then -0.06 else 0.06
	end
end

-- Hot Spring: a rolled towel on your left arm, always. Stand still and a tub comes up round your feet, whose water rises
-- for the second the card waits; then every heal is a heart. In your own view that is by the towel, off the crosshair.
local TUB: Curve = { { 0, 0.8 }, { 0.12, 1.08 }, { 0.2, 0.97 }, { 0.3, 1 } } -- by how full it is
local TUB_TALL: Curve = { { 0, 0.1 }, { 0.12, 1.25 }, { 0.2, 0.9 }, { 0.3, 1 } }
local BEAT: Curve = { { 0, 0.3 }, { 0.08, 1.35 }, { 0.18, 1 }, { 0.28, 1.05 }, { 0.65, 1.05 }, { 0.95, 0.1 } }
local CURL: Curve = { { 0, 1 }, { 0.1, 1.25 }, { 0.35, 1 } }
local HEART, SPLASH = 0.95, 0.35 -- s each is seen
-- The face to you: on the guns held out by the barrel the arm runs away from you, so there the towel sits by the elbow
-- (`y`), out from behind the gun, and tips its face back up at you (degrees).
local FACE: { [string]: { pitch: number, yaw: number, y: number } } = {
	StarterPistol = { pitch = 0, yaw = 0, y = -0.06 },
	ChickenBlaster = { pitch = 45, yaw = -14, y = -1.1 },
	NoodleSniper = { pitch = 34, yaw = -14, y = -0.7 },
}
-- How far down your own screen the bath's edge is, by how full it is: water at once, as its ink alone looks like a fault
local WAVE: Curve = { { 0, 1.015 }, { 0.06, 0.975 }, { 1, 0.94 } }

local function hotSpring(list: { Piece }, s: State)
	local towel = put(list, "SpringTowel", "towel", "LeftForearm", 0.82 * grown(s, SLIP))
	towel.fit = true
	towel.ay = -0.06
	if s.own then
		local face = FACE[s.gun or "StarterPistol"] or FACE.StarterPistol
		towel.pitch, towel.yaw, towel.ay = face.pitch, face.yaw, face.y
	end
	local bath = s.bath or 0
	if bath <= 0 then
		return
	end
	local tub = put(list, "SpringTub", "tub", "body", if s.calm then 1 else at(TUB, bath))
	tub.sy = if s.calm then 1 else at(TUB_TALL, bath)
	if bath > 0.12 then
		local water = put(list, "SpringWater", "water", "body", tub.sx)
		water.y, water.sy = 0.04 + 0.38 * bath, 1
		water.yaw = if s.calm then 0 else 14 * s.clock % 360
	end
	if s.own then -- your own tub is under you, so in your view the bath rises along the bottom of the screen
		local wave = put(list, "SpringWave", "wave", "screen", 1.06)
		wave.x, wave.y = 0.5, at(WAVE, bath)
		if not s.calm then
			wave.x += 0.006 * math.sin(1.7 * s.clock)
			wave.y += 0.003 * math.sin(2.9 * s.clock) * bath - 0.012 * (work(CURL, s) - 1)
		end
	else
		for side = -1, if s.phone then -1 else 1, 2 do
			local steam = put(list, "SpringSteam", "steam" .. side, "body", 1.2)
			steam.x, steam.y, steam.z = 1.4 * side, 0.55, -0.2 * side
			steam.yaw = 90 + 90 * side
			steam.sy *= (0.15 + 0.85 * bath) * work(CURL, s)
			steam.roll = if s.calm then 0 else 5 * math.sin(s.clock * 2.2 + side)
		end
	end
	if bath < 1 or s.did >= s.t or s.did >= HEART then
		return
	end
	local size, rise = if s.calm then 1 else at(BEAT, s.did), if s.calm then 0.5 else s.did / HEART
	if s.own then
		local heart = put(list, "SpringHeart", "heart", "screen", 0.075 * size)
		-- Right of your cards and their key, over a tablet's ammo box; on a phone under the opened hand, left of the weapons.
		-- A 4:3 window on a computer has no such place: from seven cards on they cover it there.
		heart.x, heart.y = if s.small then 0.36 else 0.61, (if s.small then 0.87 else 0.735) - 0.08 * rise
	else
		local heart = put(list, "SpringHeart", "heart", "body", 0.8 * size)
		heart.x, heart.y = -1.8, 3 + 0.9 * rise -- not behind the arm with the gun
		heart.face = true
	end
	if not s.calm and not s.phone and s.did < SPLASH then
		local part = s.did / SPLASH
		for i = 1, 4 do
			local drop = put(list, "SpringDrop", "drop" .. i, "body", 0.9 - 0.5 * part)
			local angle, far = math.rad(90 * i + 40), 1 + 0.9 * part
			drop.x, drop.z = far * math.sin(angle), far * math.cos(angle)
			drop.y = 0.45 + 3 * part - 3 * part * part
		end
	end
end

local DRAW: { [string]: (list: { Piece }, s: State) -> () } = {
	VampireFangs = vampireFangs,
	MoonShoes = moonShoes,
	TripleJump = tripleJump,
	RocketNoodles = rocketNoodles,
	SpamClicker = spamClicker,
	Zoomies = zoomies,
	ThiccSkin = thiccSkin,
	BubbleWrapArmor = bubbleWrap,
	PaperPlateArmor = paperPlates,
	FingerGuns = fingerGuns,
	HotSpring = hotSpring,
	ButterFingers = butterFingers,
	SauceTrail = sauceTrail,
}

-- The cards with a look here, and the piece each one is about: without its model the card just burns away
CardWearLook.CARDS = table.freeze({
	VampireFangs = "FangTop",
	MoonShoes = "MoonBoot",
	TripleJump = "WingR",
	RocketNoodles = "NoodleCup",
	SpamClicker = "ClickFoot",
	Zoomies = "SpeedFin",
	ThiccSkin = "PadSleeve",
	BubbleWrapArmor = "WrapSleeve",
	PaperPlateArmor = "PlateTaped",
	FingerGuns = "FoamGun",
	HotSpring = "SpringTowel",
}) :: { [string]: string }

-- The Curses with a look here: on whoever they are on, only while they run (CurseFx), and never on a gun
CardWearLook.CURSES = table.freeze({ ButterFingers = "Butter", SauceTrail = "Splat" }) :: { [string]: string }

-- The cards that go on your body, never on your gun (ViewmodelCard.ON_BODY plays them)
CardWearLook.ON_BODY = table.freeze({
	ThiccSkin = true,
	BubbleWrapArmor = true,
	PaperPlateArmor = true,
	FingerGuns = true,
	HotSpring = true,
}) :: { [string]: boolean }

-- Where a card's charm sits once it is small: `out` studs from the gun's side on the left (nil: in the middle),
-- `down` studs under its top (nil: standing on it), `z` along it (nil: on its back end). `pair`: one on each side.
-- A card without one is not on the gun.
type Spot = { size: number, down: number?, z: number?, out: number?, pair: boolean? }
local SPOTS: { [string]: Spot } = {
	SpamClicker = { size = 0.5, z = 0.1 },
	TripleJump = { size = 0.6, down = 0.16, z = -0.75, out = 0.02, pair = true },
	VampireFangs = { size = 0.55, down = 0.45 },
	MoonShoes = { size = 0.62, down = 0.62, z = 0.4, out = 0.12, pair = true },
	RocketNoodles = { size = 0.525, down = 0.5, z = -1.05, out = 0.1 },
	Zoomies = { size = 0.6, down = 0.4, z = -0.5, out = 0, pair = true },
}

-- 0 big, 1 small and in its spot
local SETTLE: Curve = { { 1, 0 }, { 1.22, 1.08 }, { 1.32, 1 } }

local function settle(list: { Piece }, cardId: string, s: State)
	local part = if s.calm then 1 else at(SETTLE, s.t)
	local spot, gun = SPOTS[cardId], gunOf(s)
	if part == 0 or spot == nil then
		return
	end
	local size = 1 + (spot.size - 1) * part
	local y, z = if spot.down then gun.top - spot.down else gun.stand, spot.z or gun.back
	local first = { x = list[1].x, y = list[1].y, z = list[1].z }
	for _, piece in list do
		local from = if spot.pair then { x = piece.x, y = piece.y, z = piece.z } else first
		local side = if spot.pair and piece.x > 0 then 1 else -1
		local x = if spot.out then (gun.side + spot.out) * side else 0
		piece.x = from.x + (x - from.x) * part + (piece.x - from.x) * size
		piece.y = from.y + (y - from.y) * part + (piece.y - from.y) * size
		piece.z = from.z + (z - from.z) * part + (piece.z - from.z) * size
		piece.sx, piece.sy, piece.sz = piece.sx * size, piece.sy * size, piece.sz * size
	end
end

-- What a card left on a player: `from` is when the gun changed, `did` when the card last did its work, `again` when
-- another copy of the card lands. Bubble Wrap Armor also has `left` and `by` (State) and `full`, its whole shield, Paper
-- Plate Armor the first two and `under`, the health below its plates, Hot Spring `bath` (State), `spot`, `moved` and `health` (`soak`).
export type Worn = {
	from: number,
	again: number?,
	did: number,
	beat: number?, -- State
	run: number,
	own: boolean,
	over: boolean?, -- shows over looks that land later
	left: number?,
	by: number?,
	full: number?,
	bath: number?,
	spot: Vector3?,
	moved: number?,
	health: number?,
	under: number?,
}

-- The server's shield number for the player who wears Bubble Wrap Armor: less of it pops bubbles (true), more fills them again.
-- shortcut: the whole shield is the most seen so far, so a look that starts after a hit, or a second copy played in the
-- middle of a round, counts a few bubbles too many until the next spawn. Exact once the server sends the whole shield.
function CardWearLook.shield(look: Worn, shield: number, now: number): boolean
	local full = math.max(look.full or 0, shield)
	local before = look.left or BUBBLES
	local left = if full > 0 then math.ceil(shield / full * BUBBLES) else BUBBLES
	look.full, look.left = full, left
	if left < before then
		look.by, look.did = before - left, now
	end
	return left < before
end

-- The health of the player who wears Paper Plate Armor. Its plates are the next 40 they would lose, counted from the most
-- they had with it on, so it is whole when a hurt player puts it on too: true when some were lost.
function CardWearLook.plates(look: Worn, health: number, now: number): boolean
	local before = look.left
	local under = math.max(look.under or 0, health - EXTRA)
	local left = math.ceil(math.clamp(health - under, 0, EXTRA) / EXTRA * PLATES)
	look.under = under
	look.left = left
	if before and left ~= before then
		look.by, look.did = before - left, now
	end
	return before ~= nil and left < before
end

-- The place and health of the player who wears Hot Spring, once a frame. As on the server (HealClock) they stand still
-- until they are half a stud from the spot they stood on; the tub is full after the card's one second, and in a full tub
-- health that rises is a beat, at most one a second.
local STILL, WAIT, BEATS = 0.5, 1, 0.9
local SETTLES, DRAINS = 0.15, 0.15 -- s: a short stop shows no tub, and how fast one is gone
function CardWearLook.soak(look: Worn, place: Vector3, health: number, now: number, dt: number)
	local spot = look.spot
	if spot == nil or health <= 0 or (place - spot).Magnitude > STILL then -- a knocked-out body lies still too
		look.spot, look.moved = place, now
	end
	local full = math.clamp((now - (look.moved or now) - SETTLES) / (WAIT - SETTLES), 0, 1)
	local bath = math.max(full, (look.bath or 0) - dt / DRAINS, 0)
	look.bath = bath
	if bath >= 1 and health > (look.health or health) and now - look.did >= BEATS then
		look.did = now
	end
	look.health = health
end

-- The one card whose look shows on a player: the last that landed on them. Looks never pile up (shakoifish-dotcom,
-- 2026-12-29), so a card takes the last one's off, also one with no look itself. A Curse does while it runs. The draft's
-- Curse stays over the Leader's own pick (`over`): both land as the round starts.
function CardWearLook.newest(held: { [string]: Worn }, now: number): string?
	local newest: string?, last = nil, -math.huge
	for cardId, look in held do
		local from = if look.again and now >= look.again then look.again else look.from
		local rank = if look.over then math.huge else from
		if from <= now and (rank > last or (rank == last and cardId > (newest or ""))) then
			newest, last = cardId, rank
		end
	end
	return newest
end

function CardWearLook.pieces(cardId: string, s: State): { Piece }
	local list: { Piece } = {}
	local draw = DRAW[cardId]
	if draw and s.t >= 0 then
		draw(list, s)
		if s.own then
			settle(list, cardId, s)
		end
	end
	return list
end

return CardWearLook
