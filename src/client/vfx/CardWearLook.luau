--!strict
-- What nine cards leave on you for the rest of the match (#138), from the approved sheets, and how it moves when the
-- card does its work: Vampire Fangs' toy jaws bite with every hit, Moon Shoes' boots squash on a jump, Triple Jump's
-- wings flap in the air, Rocket Noodles' strands shoot out, Spam Clicker's finger hits its button, Zoomies' fins stretch
-- as you run, Thicc Skin's padding dents, Bubble Wrap Armor's bubbles pop with the shield, Paper Plate Armor's plates
-- rattle on a shot. In your own view it sits on your gun, on everyone else on the body, each card
-- in a place of its own, since one player can hold several. On your gun it lands big, then settles to a small charm (an
-- armor to its own size, where it landed), so the gun stays in sight. CardPieceFx draws the list.
-- Pure. Spec: tests/unit/client/vfx/CardWearLook.spec.luau

local CardPieces = require(script.Parent.CardPieces)

local at, add = CardPieces.at, CardPieces.add

type Curve = CardPieces.Curve

local CardWearLook = {}

-- As in CardPieces, but `at` is "gun", the name of a body part, "Chest" (between waist, neck and shoulders) or
-- "LeftShoulder" / "RightShoulder" (that joint, turning with its arm).
--   ax, ay, az  the spot on the part that x, y and z (studs) count from: -1 to 1, so 0, 0, 1 is the middle of its back
--   fit         sizes follow the chest's own size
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
	left: number?, -- Bubble Wrap Armor: bubbles still full (nil: all), and how many the last hit popped
	by: number?,
	padded: boolean?, -- Thicc Skin's padding is on the same body, so the armors go over it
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
-- `turn` degrees from straight up. Only on your own gun: the camera is close there, and phones skip them.
local function strokes(list: { Piece }, s: State, size: number, turn: number, x: number, y: number, z: number)
	if s.calm or s.phone or s.did >= s.t or s.did < 0.03 or s.did >= 0.14 then
		return
	end
	local part = (s.did - 0.03) / 0.11
	for i = -1, 1 do
		local stroke = put(list, "Tick", "stroke" .. i, "gun", size * (1 - part * 0.8))
		stroke.roll = turn - 34 * i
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
		strokes(list, s, 0.24, 0, -0.3, 2.05, 0.2)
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

local function thiccSkin(list: { Piece }, s: State)
	local deep, size = work(DENT, s), grown(s, INFLATE)
	if s.own then
		local ball = put(list, "PuffBall", "ball", "gun", 0.95 * size)
		ball.x, ball.y, ball.z, ball.pitch, ball.yaw = -0.25, 0.42, -0.6, -90, 48 -- turned to the side you can see
		ball.sx, ball.sy, ball.sz = ball.sx * wide(deep), ball.sy * deep, ball.sz * wide(deep)
		strokes(list, s, 0.3, 60, -1.5, 0.75, -0.9)
		return
	end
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

-- The two armors hold a place and a size of their own on each gun, measured on the models so that the thumb buttons
-- leave them free on a phone with safe strips at its sides (the Galaxy A06, 799 x 359): `size` is the pieces', `roll`
-- how far the sheet leans on a round body. The sniper's plates sit beside its scope, since its AIM button is lower down.
type Place = { x: number, y: number, z: number, size: number, roll: number }
local WRAP: { [string]: Place } = {
	StarterPistol = { x = -0.3, y = 0.8, z = 0.02, size = 1, roll = 0 },
	ChickenBlaster = { x = -0.338, y = 1.493, z = -0.2, size = 1.1, roll = -62 },
	NoodleSniper = { x = -0.325, y = 0.755, z = 0.02, size = 1, roll = 0 },
}
local GUARD: { [string]: Place } = {
	StarterPistol = { x = 0.53, y = 1.02, z = 0.5, size = 1, roll = 0 },
	ChickenBlaster = { x = 0.5, y = 1.62, z = 0.52, size = 1.1, roll = 0 },
	NoodleSniper = { x = 0.5, y = 2.05, z = 0, size = 1, roll = 0 },
}

-- The curve since the gun changed; Reduce Motion has its last value from the start.
local function since(curve: Curve, s: State, late: number?): number
	return if s.calm then curve[#curve][2] else at(curve, s.t - (late or 0))
end

-- Puts `piece` at `offset` in `frame`, turned and grown with it.
local function onto(piece: Piece, frame: CFrame, offset: Vector3, size: number)
	local spot = frame * offset
	local pitch, yaw, roll = frame:ToEulerAnglesYXZ()
	piece.x, piece.y, piece.z = spot.X, spot.Y, spot.Z
	piece.pitch, piece.yaw, piece.roll = math.deg(pitch), math.deg(yaw), math.deg(roll)
	piece.sx, piece.sy, piece.sz = piece.sx * size, piece.sy * size, piece.sz * size
end

-- Bubble Wrap Armor: the sheet unrolls, then its bubbles swell two by two, front pair first. Each hit on the shield
-- pops its own bubbles in that order, and the sheet's flat spent ones show.
local BUBBLES = 6
local SWELL: Curve = { { 0, 0 }, { 0.06, 1.45 }, { 0.12, 1.25 }, { 0.6, 1.25 }, { 0.84, 1 } }
local UNROLL: Curve = { { 0, 0.05 }, { 0.06, 1 } }
local WRAP_SIZE: Curve = { { 0.05, 1 }, { 0.13, 1.51 }, { 0.2, 1.35 }, { 0.7, 1.35 }, { 0.92, 1 } }
local POP: Curve = { { 0, 1 }, { 0.033, 1.18 }, { 0.083, 0.08 }, { 0.15, 0 } }
local GIVE: Curve = { { 0, 1 }, { 0.05, 0.94 }, { 0.15, 1 } }
-- Over Thicc Skin's padding the vest is this much wider and deeper, measured so that none of the padding comes through
local OVER_WIDE, OVER_DEEP = 1.35, 1.65
-- The sheet's rows, as modelled: up and along it
local ROWS =
	{ { 0.124, -0.202 }, { -0.124, -0.306 }, { 0.124, 0.052 }, { -0.124, -0.052 }, { 0.124, 0.306 }, { -0.124, 0.202 } }
-- On the vest: right and up, in half chests
local STUDS = { { -0.66, 0.16 }, { 0.66, -0.48 }, { 0, 0.16 }, { -0.66, -0.48 }, { 0.66, 0.16 }, { 0, -0.48 } }

local function bubbleWrap(list: { Piece }, s: State)
	local size, long, left = since(WRAP_SIZE, s), since(UNROLL, s), s.left or BUBBLES
	local popped = BUBBLES - left
	local spot = WRAP[s.gun or "StarterPistol"] or WRAP.StarterPistol
	local frame = CFrame.new(spot.x, spot.y, spot.z) * CFrame.Angles(0, 0, math.rad(spot.roll))
	if s.own then
		local sheet = put(list, "BubbleSheet", "sheet", "gun", 1)
		sheet.sx, sheet.sy, sheet.sz = size * (2 - long), size, size * long
		onto(sheet, frame, Vector3.zero, spot.size)
	else
		local vest = put(list, "BubbleVest", "vest", "Chest", grown(s, INFLATE))
		vest.sy *= 0.83 -- modelled for a taller chest
		if s.padded then
			vest.sx, vest.sz = vest.sx * OVER_WIDE, vest.sz * OVER_DEEP
		end
		vest.fit = true
	end
	for i = 1, BUBBLES do
		local full = since(SWELL, s, 0.05 + 0.04 * ((i - 1) // 2))
		if i > popped then
			full *= work(GIVE, s)
		elseif i > popped - (s.by or 1) then
			full *= work(POP, s)
		else
			full = 0
		end
		if full <= 0.02 then
			continue
		end
		if s.own then
			local row, across = ROWS[i], size * math.min(full, 1.18)
			local dome = put(list, "BubbleDome", "dome" .. i, "gun", 1)
			dome.sx, dome.sy, dome.sz = size * full, across, across * long
			onto(dome, frame, Vector3.new(-0.026 * size, row[1] * size, row[2] * size * long) * spot.size, spot.size)
			continue
		end
		for side = -1, 1, 2 do
			local dome = put(list, "BubbleDome", `dome{i}{side}`, "Chest", 1.8 * math.min(full, 1.18))
			dome.ax, dome.ay, dome.yaw = STUDS[i][1], STUDS[i][2], 90 * side
			dome.az = 1.13 * side * (if s.padded then OVER_DEEP else 1)
			dome.sx, dome.fit = 2.2 * full, true
		end
	end
end

-- Paper Plate Armor: slap, slap, slap, each plate bends past flat and back, then the tape. A shot rattles them in turn.
local PLATE_SIZE: Curve = { { 0.7, 1.25 }, { 0.92, 1 } }
-- Both count from 0.06 s before the plate hits
local SLAP: Curve = { { 0, 0 }, { 0.001, 0.7 }, { 0.04, 1.3 }, { 0.06, 1.06 }, { 0.1, 0.96 }, { 0.18, 1 } }
local BEND: Curve = { { 0.04, 24 }, { 0.06, 0 }, { 0.1, -7 }, { 0.18, 0 } }
local REACH: Curve = { { 0, 0.25 }, { 0.06, 0 } }
local TAPE: Curve = { { 0.41, 0 }, { 0.47, 1.15 }, { 0.53, 1 } }
local RATTLE: Curve = { { 0, 0 }, { 0.025, 1 }, { 0.075, -0.4 }, { 0.13, 0 } }
-- The top one first: right, up, towards you, and how far it turns outward. Each lies over the one before.
local PLATES = { { 0.14, 0.205, 0, 8 }, { 0.035, 0.02, 0.1, 4 }, { -0.065, -0.17, 0.195, 0 } }

local function paperPlates(list: { Piece }, s: State)
	local spot = GUARD[s.gun or "StarterPistol"] or GUARD.StarterPistol
	local size, from = since(PLATE_SIZE, s), if s.own then "gun" else "Chest"
	-- Leaning back into the light on the gun, flat on everyone else's chest
	local frame = if s.own
		then CFrame.new(spot.x, spot.y, spot.z) * CFrame.fromEulerAnglesYXZ(math.rad(-24), math.rad(-10), 0)
		else CFrame.Angles(0, math.pi, 0)
	local grow, front = if s.own then spot.size else 1.7, if s.own then 0 elseif s.padded then -1.95 else -1
	for i, plate in PLATES do
		local late = 0.01 + 0.12 * (i - 1)
		local out, shaken = since(SLAP, s, late), 0
		if not s.calm and s.did < s.t then
			shaken = at(RATTLE, s.did - 0.012 * (i - 1))
		end
		if out > 0.02 then
			local piece = put(list, "PaperPlate", "plate" .. i, from, size * out)
			local offset =
				Vector3.new(plate[1], plate[2] + 0.012 * shaken, plate[3] + 0.03 * shaken + since(REACH, s, late))
			local turn = CFrame.Angles(0, 0, math.rad(8 * (i - 2) * shaken))
				* CFrame.Angles(0, math.rad(plate[4]), 0)
				* CFrame.Angles(math.rad(since(BEND, s, late) - 14 * shaken), 0, 0)
			onto(piece, frame * CFrame.new(offset * size * grow) * turn, Vector3.zero, grow)
			piece.az = front
		end
	end
	local tape = since(TAPE, s)
	if tape > 0.02 then
		local piece = put(list, "PlateTape", "tape", from, size)
		piece.sx *= tape
		onto(piece, frame, Vector3.zero, grow)
		piece.az = front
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
}

-- The cards with a look here, and the piece each one is about: without its model the card just burns away
CardWearLook.CARDS = table.freeze({
	VampireFangs = "FangTop",
	MoonShoes = "MoonBoot",
	TripleJump = "WingR",
	RocketNoodles = "NoodleCup",
	SpamClicker = "ClickFoot",
	Zoomies = "SpeedFin",
	ThiccSkin = "PuffBall",
	BubbleWrapArmor = "BubbleSheet",
	PaperPlateArmor = "PaperPlate",
}) :: { [string]: string }

-- Where a card's charm sits once it is small: `out` studs from the gun's side on the left (nil: in the middle),
-- `down` studs under its top (nil: standing on it), `z` along it (nil: on its back end). `pair`: one on each side.
-- A card without one (the armors) stays where it landed.
type Spot = { size: number, down: number?, z: number?, out: number?, pair: boolean? }
local SPOTS: { [string]: Spot } = {
	SpamClicker = { size = 0.5, z = 0.1 },
	TripleJump = { size = 0.6, down = 0.16, z = -0.75, out = 0.02, pair = true },
	VampireFangs = { size = 0.55, down = 0.45 },
	MoonShoes = { size = 0.62, down = 0.62, z = 0.4, out = 0.12, pair = true },
	RocketNoodles = { size = 0.525, down = 0.5, z = -1.05, out = 0.1 },
	ThiccSkin = { size = 0.5, down = 0.62, z = -0.25, out = 0.06 },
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

-- The server's shield number for the player who wears Bubble Wrap Armor: less of it pops bubbles, more fills them again.
-- shortcut: the whole shield is the most seen so far, so a look that starts after a hit, or a second copy played in the
-- middle of a round, counts a few bubbles too many until the next spawn. Exact once the server sends the whole shield.
function CardWearLook.shield(look: Worn, shield: number, now: number)
	local full = math.max(look.full or 0, shield)
	local before = look.left or BUBBLES
	local left = if full > 0 then math.ceil(shield / full * BUBBLES) else BUBBLES
	look.full, look.left = full, left
	if left < before then
		look.by, look.did = before - left, now
	end
end

-- Your own gun has room for this many cards' looks before they pile up; a body has room for all of them.
local OWN_ROOM = 2

-- Whether a card shows now: on your own gun only the newest few that have landed.
function CardWearLook.shows(held: { [string]: Worn }, cardId: string, now: number): boolean
	local look = held[cardId]
	local newer = 0
	for _, other in held do
		if other.from > look.from and other.from <= now then
			newer += 1
		end
	end
	return not look.own or newer < OWN_ROOM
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
