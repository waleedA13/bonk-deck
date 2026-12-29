--!strict
-- The play moments of six cards whose lasting look lives elsewhere (#138): one solid thing comes out of the held card,
-- does what the card does, and is gone within 0.75 s. Banana Drop's peel, Bubble Wrap Armor's bubbles, Fast Hands' gloves
-- and Mewing Streak's jaw. Butter Fingers and Sauce Trail, two Curses, are thrown: theirs is the hit on the body the Curse
-- is on. CardPieceFx draws the list; `t` is the time since the held card gave its power, or hit. In your own view
-- everything stays at the screen's edges.
-- Pure. Spec: tests/unit/client/vfx/CardMomentLook.spec.luau

local CardPieces = require(script.Parent.CardPieces)
local CardPlayLook = require(script.Parent.CardPlayLook)

local INK = CardPlayLook.INK
local at, add, flash = CardPieces.at, CardPieces.add, CardPieces.flash
local ripple = CardPieces.ripple

type Piece = CardPieces.Piece
type Curve = CardPieces.Curve

export type State = {
	own: boolean, -- your own view
	calm: boolean, -- Reduce Motion
	phone: boolean,
	aspect: number, -- the screen's width over its height
}

local CardMomentLook = {}

-- How long each moment lasts, in seconds
CardMomentLook.LONG = table.freeze({
	BananaDrop = 0.72,
	BubbleWrapArmor = 0.7,
	ButterFingers = 0.28,
	SauceTrail = 0.3,
	FastHands = 0.6,
	MewingStreak = 0.7,
}) :: { [string]: number }

-- The piece each moment is about: without its model the card just burns away
CardMomentLook.FIRST = table.freeze({
	BananaDrop = "Banana",
	BubbleWrapArmor = "Bubble",
	ButterFingers = "Dab",
	SauceTrail = "Dab",
	FastHands = "Glove",
	MewingStreak = "ChinLeft",
}) :: { [string]: string }

-- These are on whoever the Curse is on, not on the player who plays the card
CardMomentLook.ON_TARGET = table.freeze({ ButterFingers = true, SauceTrail = true }) :: { [string]: boolean }

-- These stay on the player; Banana Drop's peel is thrown, so it stays where the player was
CardMomentLook.WORN = table.freeze({
	BubbleWrapArmor = true,
	ButterFingers = true,
	SauceTrail = true,
	FastHands = true,
	MewingStreak = true,
}) :: { [string]: boolean }

local GROW: Curve = { { 0, 0.3 }, { 0.05, 1.25 }, { 0.1, 0.94 }, { 0.14, 1 } } -- out of the card: past full, then settled
local SQUASH: Curve = { { 0, 0.45 }, { 0.05, 1.25 }, { 0.1, 0.9 }, { 0.14, 1 } }
local APART: Curve = { { 0, 1.7 }, { 0.09, 0 }, { 0.12, 0.08 }, { 0.15, 0 } }
local CLENCH: Curve = { { 0, 0.8 }, { 0.09, 1.12 }, { 0.14, 1 }, { 0.3, 1 }, { 0.34, 1.1 }, { 0.4, 1 } }

-- 1 until `long - out`, then down to nearly nothing at `long`.
local function leave(t: number, long: number, out: number): number
	return math.clamp((long - t) / out, 0.05, 1)
end

-- Thrown up out of the card, it peels at the top; the peel drops, slaps the floor and lies there.
local function banana(list: { Piece }, t: number, s: State)
	local peels, lands = 0.24, 0.5
	local whole = t < peels and not s.calm
	if s.own then
		local x, y = 0.3 - 0.1 * t, 0.66 - 1.7 * t + 3.9 * t * t
		local size = if whole then 0.2 * at(GROW, t) else 0.21
		local piece = add(list, if whole then "Banana" else "Peel", "banana", "screen", x, y, 0, size)
		piece.roll = 900 * t
		piece.pitch = if whole then 0 else 25
		if s.calm then
			piece.x, piece.y, piece.roll = 0.27, 0.8, 0
			return
		end
		flash(list, "Pop", "pop", "screen", x, y, 0.02, 0.17, t - peels, 0.1)
		return
	end
	local y = math.max(3 + 6.2 * t - 24.4 * t * t + 0.13, 0.03)
	local piece = add(list, if whole then "Banana" else "Peel", "banana", "body", -1.2, y, -1.1, 1)
	if s.calm then
		piece.y = 0.03
		piece.sx, piece.sy, piece.sz = 1.5, 1.5, 1.5
		return
	end
	local size = (if whole then 1.5 * at(GROW, t) else 1.6) * leave(t, CardMomentLook.LONG.BananaDrop, 0.08)
	piece.sx, piece.sy, piece.sz = size, size, size
	if t < lands then
		piece.roll = if whole then 1500 * t else 40 * math.sin(26 * (lands - t)) * (lands - t) / (lands - peels)
		piece.yaw = 400 * t
	else
		piece.y = 0.03
		piece.yaw = 400 * lands
		piece.sy *= at(SQUASH, t - lands)
	end
	flash(list, "Pop", "pop", "body", -1.2, y, -1.3, 1.5, t - peels, 0.1)
	local ring = ripple(list, "Ring", "ring", "body", 0.06, 0.6, 2, t - lands, 0.2)
	if ring then
		ring.x, ring.z = -1.2, -1.1
	end
end

-- Where your own bubbles stick, half off the screen: { x, y, size }. Clear of the touch buttons, the thumbstick, the
-- weapon bar and your hand of cards, which fills the bottom left on a PC and the top left on a phone. The kill feed is
-- top right: clear of it on a PC, under it on a phone.
local EDGE: { [string]: { { number } } } = {
	pc = { { 0, 0.12, 0.15 }, { 1, 0.42, 0.15 }, { 0, 0.3, 0.18 }, { 1, 0.57, 0.18 }, { 1, 0.73, 0.15 } },
	phone = { { 0, 0.62, 0.15 }, { 1, 0.28, 0.12 }, { 0, 0.79, 0.13 }, { 1, 0.4, 0.12 }, { 0, 0.94, 0.15 } },
}

-- Bubbles fly in from all sides and stick round the player from the feet up, then the whole wrap pulls tight.
local function bubbles(list: { Piece }, t: number, s: State)
	local tight = if s.calm then 0 else math.clamp((t - 0.52) / 0.17, 0, 1)
	if s.own then
		for i, spot in if s.phone then EDGE.phone else EDGE.pc do
			local u = if s.calm then 1 else t - 0.018 * (i - 1)
			if u < 0 then
				continue
			end
			local out = 0.25 * math.max(0, 1 - u / 0.08) + 0.12 * tight
			local bubble = add(
				list,
				"Bubble",
				"bubble" .. i,
				"screen",
				if spot[1] == 0 then -out else 1 + out,
				spot[2],
				0,
				spot[3] * at(GROW, u) * (1 - 0.9 * tight)
			)
			bubble.pitch = 90
		end
		return
	end
	local count = if s.phone then 8 else 14
	for i = 1, count do
		local u = if s.calm then 1 else t - 0.016 * (i - 1)
		if u < 0 then
			continue
		end
		local angle = i * 2.39996 -- the golden angle: no two above each other
		local out = 1.5 + 2.2 * math.max(0, 1 - u / 0.09) - 0.5 * tight
		local bubble = add(
			list,
			"Bubble",
			"bubble" .. i,
			"body",
			math.cos(angle) * out,
			0.5 + 4.3 * (i - 0.5) / count,
			math.sin(angle) * out,
			(if s.phone then 1.5 else 1.25) * at(GROW, u) * (1 - 0.9 * tight)
		)
		bubble.pitch = -90
		bubble.yaw = math.deg(math.atan2(-math.cos(angle), -math.sin(angle)))
	end
	if not s.calm then
		ripple(list, "RingIce", "ring", "body", 2.4, 2.4, 1.2, t - 0.52, 0.18)
	end
end

-- A thrown Curse hits the body it is on: a wide comic star across their belly, nearer to you than they are, so their head
-- and legs stay in sight, and drops of what the card is full of flying off to every side, lower than their face. The one
-- who is hit sees drops burst off their gun hand. With Reduce Motion there is only the look it leaves (CardWearLook).
local STAR = { y = 2.6, wide = 1.9, tall = 0.93, near = 1, layers = { 1, 0.9, 0.46 } }
local SMACK: Curve = { { 0, 0.84 }, { 0.017, 1 }, { 0.05, 0.96 }, { 0.067, 0.7 }, { 0.083, 0.34 }, { 0.1, 0.04 } }
local DROP: Curve = { { 0, 0.55 }, { 0.05, 1 }, { 0.12, 0.95 }, { 0.22, 0.85 }, { 0.3, 0.1 } }
local RISES = 3.4 -- studs/s
local SPLASH: Curve = { { 0, 0.75 }, { 0.033, 1.2 }, { 0.1, 1 }, { 0.18, 0.6 }, { 0.24, 0.05 } }
-- Where your own drops go: degrees round from the screen's right, how far in screen heights, and their size
local OFF_HAND: { { number } } = {
	{ 38, 0.21, 0.3 },
	{ 78, 0.18, 0.24 },
	{ 8, 0.2, 0.24 },
	{ 112, 0.15, 0.19 },
	{ 58, 0.24, 0.15 },
	{ 22, 0.26, 0.15 },
}
local OFF_HAND_PHONE: { { number } } =
	{ { 66, 0.16, 0.25 }, { 84, 0.21, 0.3 }, { 103, 0.18, 0.25 }, { 121, 0.13, 0.2 } } -- JUMP is on their right
local DISTANT = { from = 25, there = 0.62 } -- studs from your eyes: only the body's own colour reads there
type Filling = {
	tint: string, -- this and `middle` are darker than they show: the star glows, and the bloom makes bright ones a white ball
	middle: string,
	lean: number, -- degrees
	dye: string?, -- of the drops, over butter
	far: number, -- studs its drops fly, at least
	falls: number, -- half of studs/s/s: butter is heavy
	body: string, -- the colour the whole body takes as it is hit
	there: number, -- and how much of it, 0 to 1
	distant: string, -- the purer one from far off
}
local FILLING: { [string]: Filling } = {
	ButterFingers = {
		tint = "C79E30",
		middle = "8F8874",
		lean = -9,
		far = 0.85,
		falls = 24,
		body = "FFE58A",
		there = 0.48,
		distant = "F5BE3C",
	},
	SauceTrail = {
		tint = "6CB12E",
		middle = "809072",
		lean = 12,
		dye = CardPieces.SAUCE,
		far = 1.3,
		falls = 17,
		body = "ACFF57",
		there = 0.44,
		distant = "75F53B",
	},
}

local function hit(list: { Piece }, t: number, s: State, filling: Filling)
	if s.calm then
		return
	elseif s.own then
		if t >= 0.24 then
			return
		end
		local ways = if s.phone then OFF_HAND_PHONE else OFF_HAND
		for i, way in ways do
			local angle, part = math.rad(way[1]), 1 - (1 - t / 0.24) ^ 2.4
			local size = way[3] * at(SPLASH, t)
			local out = 0.03 + way[2] * part
			local drop = add(list, "Dab", "drop" .. i, "screen", if s.phone then 0.68 else 0.7, 0.88, 0, size)
			drop.x += math.cos(angle) * out / s.aspect
			drop.y += 1.6 * t * t - math.sin(angle) * out
			drop.sx, drop.sy = 0.7 * size, 1.2 * size
			drop.roll = math.deg(angle) + 90 -- its thin end trails behind it
			drop.color = filling.dye
		end
		return
	end
	if t < 0.1 then
		for layer, color in { INK, filling.tint, filling.middle } do
			local star = add(list, "Pop", `star{layer}`, "body", 0, STAR.y, 0, STAR.layers[layer] * at(SMACK, t))
			star.face, star.color, star.roll, star.near = true, color, filling.lean, STAR.near + 0.1 * layer
			star.sx *= STAR.wide
			star.sy *= STAR.tall
		end
	end
	local count, long = if s.phone then 4 else 8, CardMomentLook.LONG.SauceTrail
	-- A phone's ammo box and weapons are over the belly of somebody close: there they start wider and higher
	local from, reach, up = if s.phone then 1.35 else 0.55, if s.phone then 0.6 else 1, if s.phone then 0.3 else 0
	for i = 1, count do
		local angle, u, far = (i + 0.5) / count * 2 * math.pi, t / long, reach * (filling.far + 0.25 * (i % 3))
		local out = from + far * (1 - (1 - u) ^ 2)
		local size = (if s.phone or i % 2 == 0 then 1.9 else 1.35) * at(DROP, t)
		local drop = add(list, "Dab", "drop" .. i, "body", math.cos(angle) * out, 0, math.sin(angle) * out, size)
		drop.y = STAR.y + up + RISES * t - filling.falls * t * t
		drop.sx, drop.sy, drop.sz = 0.65 * size, 1.2 * size, 0.65 * size
		drop.color = filling.dye
		-- Its thin end trails behind it
		drop.yaw = math.deg(math.atan2(-math.cos(angle), -math.sin(angle)))
		drop.pitch = math.deg(math.atan2(2 * far * (1 - u) / long, 2 * filling.falls * t - RISES))
	end
end

-- The colour the body a thrown Curse hits takes for a moment, and how much of it (0: none). `away`: studs from your eyes.
local TINT: Curve = { { 0, 1 }, { 0.033, 1 }, { 0.067, 0.46 }, { 0.1, 0 } }
function CardMomentLook.tint(cardId: string, t: number, calm: boolean, away: number): (string, number)
	local filling = FILLING[cardId]
	if filling == nil or calm or t < 0 then
		return INK, 0
	end
	local distant = away > DISTANT.from
	return if distant then filling.distant else filling.body,
		(if distant then DISTANT.there else filling.there) * at(TINT, t)
end

-- A wheel of gloves spins up round your hands, faster and faster, and claps shut.
local function gloves(list: { Piece }, t: number, s: State)
	local claps = 0.44
	local count = if s.phone or s.calm then 2 else 4
	local spin = if s.calm then 0 else 700 * t + 1500 * t * t
	local shut = if s.calm then 0 else math.clamp((t - claps + 0.05) / 0.05, 0, 1)
	local gone = if s.calm then 1 else leave(t, CardMomentLook.LONG.FastHands, 0.12)
	for i = 1, count do
		local angle = 360 / count * i + 45 + spin
		local a = math.rad(angle)
		local out = (1 - 0.72 * shut) * (if s.calm then 1 else at(GROW, t))
		local glove
		if s.own then
			glove = add(list, "Glove", "glove" .. i, "screen", 0, 0, 0, 0.13 * gone)
			glove.x, glove.y = 0.66 + 0.16 * out * math.cos(a) / s.aspect, 0.87 - 0.16 * out * math.sin(a)
			glove.yaw = 180
			glove.roll = 90 - angle
		else
			glove = add(list, "Glove", "glove" .. i, "body", 0, 0, -1.7, 1.15 * gone)
			glove.x, glove.y = 0.35 + 1.45 * out * math.cos(a), 2.9 + 1.45 * out * math.sin(a)
			glove.roll = angle - 90
		end
		if not s.calm and t > 0.06 and t < claps and i <= (if s.phone then 1 else 2) then
			local trail
			if s.own then
				trail = add(list, "CurlGold", "trail" .. i, "screen", 0.66, 0.87, -0.01, 0.17)
				trail.roll = angle - 24
			else
				trail = add(list, "CurlGold", "trail" .. i, "body", 0.35, 2.9, -1.65, 1.5)
				trail.yaw = 180
				trail.roll = 180 - angle - 24
			end
		end
	end
	if s.calm then
		return
	end
	if s.own then
		flash(list, "Pop", "pop", "screen", 0.66, 0.87, 0.02, 0.2, t - claps, 0.11)
	else
		flash(list, "Pop", "pop", "body", 0.35, 2.9, -2, 2.1, t - claps, 0.12)
		local ring = ripple(list, "Ring", "ring", "body", 2.9, 0.7, 2.3, t - claps, 0.16)
		if ring then
			ring.face, ring.pitch = true, 90
		end
	end
end

-- The two halves of a cut-crystal jaw snap onto the chin, clench once, and a glint runs off the corner.
local function jaw(list: { Piece }, t: number, s: State)
	local size = (if s.own then 0.4 else 1.3) * (if s.calm then 1 else at(CLENCH, t))
	size *= if s.calm then 1 else leave(t, CardMomentLook.LONG.MewingStreak, 0.12)
	local apart = if s.calm then 0 else at(APART, t)
	for i, name in { "ChinLeft", "ChinRight" } do
		local side = if i == 1 then -1 else 1
		if s.own then
			local half = add(list, name, "half" .. i, "screen", 0.5 + 0.28 * apart * side, 0.98, 0, size)
			half.pitch = -14
		else
			add(list, name, "half" .. i, "body", side * apart, 3.45, -0.35, size)
		end
	end
	if s.calm then
		return
	end
	if s.own then
		flash(list, "Glint", "glint", "screen", 0.5 + 0.2 * math.min(1, t / 0.3), 0.85, 0.03, 0.17, t - 0.1, 0.24)
	else
		flash(list, "Pop", "pop", "body", 0, 3.35, -1.4, 1.5, t - 0.09, 0.09)
		flash(list, "Glint", "glint", "body", 0.9, 3.8, -1.3, 1.7, t - 0.1, 0.24)
		local ring = ripple(list, "Ring", "ring", "body", 3.5, 1, 2.6, t - 0.09, 0.2)
		if ring then
			ring.face, ring.pitch = true, 90
		end
	end
end

local MOMENTS: { [string]: (list: { Piece }, t: number, s: State) -> () } = {
	BananaDrop = banana,
	BubbleWrapArmor = bubbles,
	ButterFingers = function(list, t, s)
		hit(list, t, s, FILLING.ButterFingers)
	end,
	SauceTrail = function(list, t, s)
		hit(list, t, s, FILLING.SauceTrail)
	end,
	FastHands = gloves,
	MewingStreak = jaw,
}

-- The pieces `t` seconds into a card's moment, nil when it is over.
function CardMomentLook.pieces(cardId: string, t: number, s: State): { Piece }?
	if t >= CardMomentLook.LONG[cardId] then
		return nil
	end
	local list: { Piece } = {}
	MOMENTS[cardId](list, t, s)
	return list
end

return CardMomentLook
