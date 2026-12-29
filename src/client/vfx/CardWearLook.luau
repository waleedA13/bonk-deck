--!strict
-- What eight cards leave on you for the rest of the match (#138), from the approved sheets, and how it moves when the
-- card does its work: Vampire Fangs' toy jaws bite with every hit, Moon Shoes' boots squash on a jump, Triple Jump's
-- wings flap in the air, Rocket Noodles' strands shoot out, Spam Clicker's finger hits its button, Zoomies' fins stretch
-- as you run, Thicc Skin's padding dents, Bubble Wrap Armor's bubbles pop with the shield. On everyone else it sits on
-- the body, each card in a place of its own, since one player can hold several. In your own view the two for the body
-- (ON_BODY) are on both your forearms; the others sit on your gun, where each lands big, then settles to a small charm,
-- so the gun stays in sight. Two Curses (CURSES) are on whoever they hit, while they run. CardPieceFx draws the list.
-- Pure. Spec: tests/unit/client/vfx/CardWearLook.spec.luau

local CardPieces = require(script.Parent.CardPieces)

local at, add = CardPieces.at, CardPieces.add

type Curve = CardPieces.Curve

local CardWearLook = {}

-- As in CardPieces, but `at` is "gun", the name of a body part, "Chest" (between waist, neck and shoulders), "Torso" (the
-- same, but its front and back are the skin's own chest and back, or the cape on it),
-- "LeftShoulder" / "RightShoulder" (that joint, turning with its arm) or "LeftForearm" / "RightForearm" (that lower arm,
-- +Y to the wrist; on your own arms its +Z always faces you, so the bubbles are never on the far side).
--   ax, ay, az  the spot on the part that x, y and z (studs) count from: -1 to 1, so 0, 0, 1 is the middle of its back
--   fit         sizes follow the chest's or the forearm's own size
--   level       turns with the player, not with the swinging part
export type Piece = CardPieces.Piece & { ax: number, ay: number, az: number, fit: boolean, level: boolean }

export type State = {
	t: number, -- seconds since the gun changed
	did: number, -- seconds since the card last did its work: a hit, a jump, a shot, a wound
	run: number, -- how fast the player runs: 0 stands, 1 full speed
	clock: number,
	own: boolean,
	calm: boolean, -- Reduce Motion: everything stands still, only the fangs still nip a little
	phone: boolean,
	gun: string?, -- the weapon id of the gun it sits on; nil counts as the starter pistol
	left: number?, -- Bubble Wrap Armor: bubbles still full (nil: all), and how many the last hit popped; see butterFingers too
	by: number?,
	padded: number?, -- seconds Thicc Skin's padding is on the same body: the vest goes over it, your own wrap leaves it the wrist
	wrapped: number?, -- and Bubble Wrap Armor, so your own padding is one cuff there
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

-- The curve since the card did its work; its first value counts as rest when it did nothing yet or Reduce Motion is on.
local function work(curve: Curve, s: State): number
	return if s.calm or s.did >= s.t then curve[#curve][2] else at(curve, s.did)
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

-- Under the vest the others' chest is this deep, so a hit doesn't push it through
local UNDER_VEST = 0.8
-- Both armors on your own arm: the wrap keeps this much of it, from the elbow on. The padding is one roll with the plaster
-- above that, here in half forearms, so you see both cards.
local WRAP_KEEPS, CUFF = 0.74, 0.716
local COVERS = 0.09 -- seconds until a landing wrap is thicker than your arm (SLIP); the padding stays whole that long
local ARMS = { "LeftForearm", "RightForearm" }

local function thiccSkin(list: { Piece }, s: State)
	local deep = work(DENT, s)
	if s.own then
		local size = grown(s, SLIP)
		local across = size * (1 + (1 - deep) * 0.16) -- less than on a body, see SLIP
		local cuff = s.wrapped ~= nil and (s.calm or s.wrapped >= COVERS)
		for _, arm in ARMS do
			local pad = put(list, if cuff then "PadCuff" else "PadSleeve", arm, arm, size)
			pad.fit = true
			-- A dent pulls the cuff down onto the bubbles, or bare arm would show between them
			pad.ay = if cuff then CUFF + 0.27 * math.min(deep - 1, 0) else 0
			pad.sx, pad.sy, pad.sz = across, size * deep, across
		end
		return
	end
	local size = grown(s, INFLATE)
	local chest = put(list, "PuffChest", "chest", "Chest", size)
	chest.fit = true
	-- Down and out like jelly, so the hit shows from the front, the side and the back
	chest.sx, chest.sy, chest.sz = size * wide(deep), size * (1 + (deep - 1) * 0.55), size * wide(deep)
	if s.wrapped then
		chest.sz *= UNDER_VEST
	end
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
-- Over Thicc Skin's padding the vest is this much wider and deeper, measured so that none of the padding comes through
local OVER_WIDE, OVER_DEEP = 1.35, 1.65
-- On the sleeve: degrees round it from the side that faces you, and up it in half forearms, two on each of its three
-- rings. Two rows of three would be cut by its edge: the arm is as wide as it is long.
local ROUND = { { -25, 0.645 }, { 25, 0.645 }, { -25, 0 }, { 25, 0 }, { -25, -0.645 }, { 25, -0.645 } }
local OUT = 1.15 -- its outside, in half forearms
local ROOM: Curve = { { 0, 1 }, { 0.1, WRAP_KEEPS } } -- makes room as Thicc Skin lands on it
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
	local later = s.t - (s.padded or s.t) -- how long after the wrap Thicc Skin landed, and brought the arm up again
	local size, tall = grown(s, SLIP), if s.padded then since(ROOM, s, later) else 1
	local outwards = if arm == "LeftForearm" then -since(UNDER_GUN, s, math.max(later, 0)) else OUTWARDS
	local sleeve = put(list, "WrapSleeve", arm, arm, size)
	sleeve.fit = true
	sleeve.sy, sleeve.ay = size * tall, tall - 1
	for i, spot in ROUND do
		local high, popped = bubble(i, s)
		if high > 0.02 then
			local turn = spot[1] + outwards
			local dome, angle =
				put(list, if popped then "WrapSpent" else "WrapDome", arm .. i, arm, size), math.rad(turn)
			dome.fit = true
			dome.sx, dome.sy = size * (if popped then 1 else high), size * tall
			if popped then
				dome.sy, dome.sz = dome.sy * high, size * high
			end
			dome.yaw = 90 + turn -- the model's round side is its -X
			dome.ax, dome.az = OUT * size * math.sin(angle), OUT * size * math.cos(angle)
			dome.ay = spot[2] * size * tall + tall - 1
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
	if s.padded then
		vest.sx, vest.sz = vest.sx * OVER_WIDE, vest.sz * OVER_DEEP
	end
	vest.fit = true
	for i, spot in STUDS do
		local high, popped = bubble(i, s)
		if high > 0.02 then
			for side = -1, 1, 2 do
				local stud = put(list, if popped then "WrapSpent" else "WrapStud", `stud{i * side}`, "Chest", 1.5)
				stud.ax, stud.ay = spot[1] * (if s.padded then OVER_WIDE else 1), spot[2]
				-- A full one stands in the vest, a scrap lies on it
				stud.az = (if popped then 1.185 else 1.13) * side * (if s.padded then OVER_DEEP else 1)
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
local TORSO_OUT, CHEST_OUT, VEST_OUT, PADDING = 1.03, 1.05, 1.24, 1.75 -- half chests, and times that with Thicc Skin under it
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
			splat.az = if s.wrapped or s.padded then 1.35 else 1.03
			splat.ay = 0.25 - 0.5 * (i - 1) -- not a pair
		end
		return
	end
	local bare = not (s.wrapped or s.padded)
	local place = if bare then "Torso" else "Chest" -- the armor sits on that
	local out = if bare
		then TORSO_OUT
		else (if s.wrapped then VEST_OUT else CHEST_OUT) * (if s.padded then PADDING else 1)
	for side = -1, 1, 2 do
		local splat = put(list, "Splat", "splat" .. side, place, 0.6)
		splat.pitch = 90 * side
		splat.ax, splat.ay, splat.az = 0.12 * side, 0.12, out * side
		splat.sx, splat.sz = 0.6 * across, 0.5 * down
		for i = 1, if s.phone then 1 else 2 do
			-- A drop's thin end is on top: stretched, it is a run with a bead at its foot
			local run = put(list, "Dab", `run{side}{i}`, place, if i == 1 then 1.35 else 0.95)
			run.color = CardPieces.SAUCE
			run.ax, run.ay, run.az = (if i == 1 then -0.12 else 0.45) * side, 0, out * side
			run.sy = (if i == 1 then 2.7 else 2) * grown(s, RUNS[i])
			run.sz = 0.6
			run.y = -0.16 - 0.14 * run.sy -- it grows down out of the splat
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
}) :: { [string]: string }

-- The Curses with a look here: on whoever they are on, only while they run (CurseFx), and never on a gun
CardWearLook.CURSES = table.freeze({ ButterFingers = "Butter", SauceTrail = "Splat" }) :: { [string]: string }

-- The cards that go on your body, never on your gun (ViewmodelCard.ON_BODY plays them)
CardWearLook.ON_BODY = table.freeze({ ThiccSkin = true, BubbleWrapArmor = true }) :: { [string]: boolean }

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
-- another copy of the card lands. Bubble Wrap Armor also has `left` and `by` (State) and `full`, its whole shield.
export type Worn = {
	from: number,
	again: number?,
	did: number,
	run: number,
	own: boolean,
	left: number?,
	by: number?,
	full: number?,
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

-- Your own gun has room for this many cards' looks before they pile up; a body has room for all of them.
local OWN_ROOM = 2

local function onGun(cardId: string): boolean
	return CardWearLook.CARDS[cardId] ~= nil and not CardWearLook.ON_BODY[cardId]
end

-- Whether a card shows now: on your own gun only the newest few that have landed.
function CardWearLook.shows(held: { [string]: Worn }, cardId: string, now: number): boolean
	local look = held[cardId]
	if not look.own or not onGun(cardId) then
		return true
	end
	local newer = 0
	for id, other in held do
		if other.from > look.from and other.from <= now and onGun(id) then
			newer += 1
		end
	end
	return newer < OWN_ROOM
end

function CardWearLook.pieces(cardId: string, s: State): { Piece }
	local list: { Piece } = {}
	if s.t >= 0 then
		DRAW[cardId](list, s)
		if s.own then
			settle(list, cardId, s)
		end
	end
	return list
end

return CardWearLook
