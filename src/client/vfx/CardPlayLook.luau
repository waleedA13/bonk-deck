--!strict
-- A played card itself (#138), pure: a glint over its face, its edges charging up, the chunks it breaks into on their way
-- into the gun, and the comic burst where they go in. Seconds in; numbers out. CardFx draws the card and the chunks,
-- CardPieceFx the burst.
-- Spec: tests/unit/client/vfx/CardPlayLook.spec.luau
local CardPieces = require(script.Parent.CardPieces)

local CardPlayLook = {}

CardPlayLook.BREAK = 0.035 -- s before its power lands that the card comes apart
CardPlayLook.INK = "1A1A2E"
CardPlayLook.GLOWS = 0.22 -- how much darker a colour goes on a glowing part, or an orange comes out yellow
local WIND = 0.14 -- s its edges take to charge
local GLINT_FROM, GLINT_LONG = 0.12, 0.24 -- s after the face is up
local FLY = 0.045 -- s a chunk flies
local GAP = 0.005 -- s between one chunk and the next
local SAG = 0.08 -- studs the chunks dip on the way, under the crosshair
local BURST = 0.16
local BEHIND = 0.15 -- studs an after-image stays behind the card, which tips towards you as it swings
local BOX_X, BOX_Y = 0.16, 0.2 -- the crosshair box that stays clear, in half screens
local LAYERS = { 1, 0.84, 0.5 } -- the ink, colour and white star's size: the ink only shows as an outline

-- A chunk's place on the card, in parts of it from its top left corner. Uneven, so it breaks and is not sliced.
export type Cut = { x: number, y: number, w: number, h: number }
local function cut(x: number, y: number, w: number, h: number): Cut
	return table.freeze({ x = x, y = y, w = w, h = h })
end
CardPlayLook.CUTS = table.freeze({
	pc = {
		cut(0, 0, 0.58, 0.32),
		cut(0.58, 0, 0.42, 0.32),
		cut(0, 0.32, 0.42, 0.34),
		cut(0.42, 0.32, 0.58, 0.34),
		cut(0, 0.66, 0.55, 0.34),
		cut(0.55, 0.66, 0.45, 0.34),
	},
	phone = {
		cut(0, 0, 0.56, 0.45),
		cut(0.56, 0, 0.44, 0.55),
		cut(0, 0.45, 0.56, 0.55),
		cut(0.56, 0.55, 0.44, 0.45),
	},
})

-- How far across the face the glint is, -1 to 1, `t` seconds after the face came up. Nil: none.
function CardPlayLook.glint(t: number): number?
	local at = (t - GLINT_FROM) / GLINT_LONG
	return if at > 0 and at < 1 then at * 2 - 1 else nil
end

-- How bright the card's edges burn with `left` seconds to go before it breaks: 0 ink, 1 white-hot.
function CardPlayLook.charge(left: number): number
	return math.clamp(1 - left / WIND, 0, 1) ^ 1.5
end

-- How many times further off, and so bigger, an after-image from `was` studs away is drawn: the same on screen, but behind
-- the card, now `is` studs away.
function CardPlayLook.behind(was: number, is: number): number
	return math.max(1, (is + BEHIND) / was)
end

export type Flight = { x: number, y: number, z: number, turn: number, size: number }

-- Chunk `i`, `s` seconds after the card broke at (x, y, z), on its way to (tx, ty, tz); (ox, oy) is its own place on the
-- card. `turn` in degrees. Nil once it is in.
function CardPlayLook.flight(
	i: number,
	s: number,
	x: number,
	y: number,
	z: number,
	tx: number,
	ty: number,
	tz: number,
	ox: number,
	oy: number,
	calm: boolean
): Flight?
	local u = math.max(0, s - (i - 1) * GAP) / FLY
	if u >= 1 then
		return nil
	end
	local part = u ^ 1.6 -- slow off the card, fastest as it goes in
	local bow = if calm then 0 else math.sin(math.pi * u)
	local own = 1 - part + 0.5 * bow -- flung a little apart first, all on one point at the end
	return {
		x = x + (tx - x) * part + ox * own,
		y = y + (ty - y) * part + oy * own - SAG * bow,
		z = z + (tz - z) * part,
		turn = if calm then 0 else (if i % 2 == 0 then -1 else 1) * (150 + 35 * i) * u,
		size = 1 - 0.6 * part,
	}
end

CardPlayLook.FLIGHT = 0.3 -- s a thrown card is in the air, however far it goes
local AWAY, RISES = 60, 6 -- studs
local BEND = 2.5 -- how late it turns in: 1 is straight across the crosshair
local TURN, TIP = 360, -25 -- degrees it spins on the way, and how flat it lies halfway: you can see which card it is

export type Thrown = { part: number, turn: number, tip: number, size: number }

-- A thrown card `u` (0 to 1) into its flight: the part of its way behind it, degrees, and its size, `grows` at the end.
-- `near` and `far` are studs from your eyes to both ends: going away it starts slow and speeds up, so on screen it
-- shrinks evenly. At one speed a card out of your hand would be a dot within two frames. One that grows (your own) never
-- ends more than a fifth as big on screen as it began, so thrown at somebody close it does not hide them.
function CardPlayLook.thrown(u: number, near: number, far: number, grows: number, calm: boolean): Thrown
	local times = far / math.max(near, 0.1)
	if grows > 1 and times > 1.01 then
		grows = math.min(grows, times / 5)
	end
	return {
		part = if times > 1.01 then (times ^ u - 1) / (times - 1) else u,
		turn = if calm then 0 else TURN * u * u * (3 - 2 * u),
		tip = if calm then 0 else TIP * math.sin(math.pi * u),
		size = 1 + (grows - 1) * u,
	}
end

-- Where your own thrown card is, `u` of its time and `part` of its way (`thrown`) into it: beside the crosshair at first, as
-- it left your hand, and turning in at the end. Straight at who you aim at it would cover two thirds of the crosshair box.
function CardPlayLook.way(eye: Vector3, start: Vector3, to: Vector3, u: number, part: number): Vector3
	local out, there = start - eye, to - eye
	local toward = out.Unit:Lerp(there.Unit, u ^ BEND).Unit
	return eye + toward * (out.Magnitude + (there.Magnitude - out.Magnitude) * part)
end

-- Where a card with nobody to hit flies, from `p` in your camera's space: straight away from your eyes and a little up, so
-- it shrinks where your hand let it go and never crosses the crosshair.
function CardPlayLook.past(p: Vector3): Vector3
	return p * (AWAY / -p.Z) + Vector3.yAxis * RISES
end

-- How big the ink star gets for a card of `pips`
local function starSize(pips: number): number
	return 0.72 + 0.07 * pips
end

-- (x, y), `depth` in front of your eyes, moved just far enough that the biggest burst there stays out of the crosshair
-- box. `tan`: of half the field of view; `scale`: the gun's.
function CardPlayLook.clear(
	x: number,
	y: number,
	depth: number,
	tan: number,
	aspect: number,
	scale: number
): (number, number)
	local reach = starSize(5) * scale
	local nearX, nearY = math.min(x, BOX_X * depth * tan * aspect), math.max(y, -BOX_Y * depth * tan)
	local dx, dy = x - nearX, y - nearY
	local off = math.sqrt(dx * dx + dy * dy)
	if off >= reach then
		return x, y
	elseif off < 1e-4 then -- in the box: out at its lower right corner
		local corner = reach * math.sqrt(0.5)
		return BOX_X * depth * tan * aspect + corner, -BOX_Y * depth * tan - corner
	end
	return nearX + dx / off * reach, nearY + dy / off * reach
end

local STAR: CardPieces.Curve = { { 0, 0.6 }, { 0.12, 1 }, { 0.35, 1 }, { 0.85, 0.1 }, { 1, 0.05 } }
-- Where the strokes round the star point, degrees from the right: none towards the crosshair, up and left of it
local STROKES = { -20, 40, -75, 80, -130, 10, -100 }

-- The burst where the card goes into the gun, `t` seconds after it hits: an ink star, the card's colour and a white
-- middle, with strokes that jump off it. `pips` is the card's rarity, 1 to 5: a rarer card bursts bigger.
function CardPlayLook.burst(t: number, tint: string, pips: number, calm: boolean): { CardPieces.Piece }
	local list: { CardPieces.Piece } = {}
	if t < 0 or t >= BURST then
		return list
	end
	local part = t / BURST
	local size = starSize(pips) * (if calm then 0.8 else CardPieces.at(STAR, part))
	for layer, color in { CardPlayLook.INK, tint, "FFFFFF" } do
		local star = CardPieces.add(list, "Pop", `burst{layer}`, "hit", 0, 0, 0, size * LAYERS[layer])
		star.color = color
		star.roll = 12 -- a comic star stands a little askew
		star.sz = size * (0.3 + 0.5 * layer) -- each stands out in front of the one round it
	end
	if not calm then
		for i = 1, pips + 1 do
			local angle = math.rad(STROKES[i])
			local out = 0.55 + 0.5 * (1 - (1 - part) ^ 2)
			local stroke = CardPieces.add(
				list,
				"Tick",
				`stroke{i}`,
				"hit",
				math.cos(angle) * out,
				math.sin(angle) * out,
				0,
				0.34 * (1 - part)
			)
			stroke.color = tint
			stroke.roll = math.deg(angle) - 90
		end
	end
	return list
end

return table.freeze(CardPlayLook)
