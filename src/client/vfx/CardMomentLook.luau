--!strict
-- The play moments of six cards whose lasting look lives elsewhere (#138): one solid thing comes out of the held card,
-- does what the card does, and is gone within 0.75 s. Banana Drop's peel, Bubble Wrap Armor's bubbles, Butter Fingers'
-- slippery butter, Sauce Trail's bottle, Fast Hands' gloves and Mewing Streak's jaw. CardPieceFx draws the list; `t` is
-- the time since the held card gave its power. In your own view everything stays at the screen's edges.
-- Pure. Spec: tests/unit/client/vfx/CardMomentLook.spec.luau

local CardPieces = require(script.Parent.CardPieces)

local at, add, flash = CardPieces.at, CardPieces.add, CardPieces.flash
local ripple, throw = CardPieces.ripple, CardPieces.throw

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
	ButterFingers = 0.6,
	SauceTrail = 0.74,
	FastHands = 0.6,
	MewingStreak = 0.7,
}) :: { [string]: number }

-- The piece each moment is about: without its model the card just burns away
CardMomentLook.FIRST = table.freeze({
	BananaDrop = "Banana",
	BubbleWrapArmor = "Bubble",
	ButterFingers = "Butter",
	SauceTrail = "Bottle",
	FastHands = "Glove",
	MewingStreak = "ChinLeft",
}) :: { [string]: string }

-- These stay on the player; the others are thrown, so they stay where the player was
CardMomentLook.WORN =
	table.freeze({ BubbleWrapArmor = true, FastHands = true, MewingStreak = true }) :: { [string]: boolean }

local GROW: Curve = { { 0, 0.3 }, { 0.05, 1.25 }, { 0.1, 0.94 }, { 0.14, 1 } } -- out of the card: past full, then settled
local SQUASH: Curve = { { 0, 0.45 }, { 0.05, 1.25 }, { 0.1, 0.9 }, { 0.14, 1 } }
local SQUEEZE: Curve = { { 0.1, 1 }, { 0.16, 1.45 }, { 0.2, 0.75 }, { 0.28, 1 } }
local TIP: Curve = { { 0.05, 12 }, { 0.12, -92 }, { 0.16, -74 } }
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
	phone = { { 0, 0.62, 0.15 }, { 1, 0.28, 0.13 }, { 0, 0.79, 0.13 }, { 1, 0.43, 0.13 }, { 0, 0.94, 0.15 } },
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

-- Squeezed in the fist, the butter shoots off forward, turning over and losing drops.
local function butter(list: { Piece }, t: number, s: State)
	local goes = 0.19
	local flown = math.max(0, t - goes)
	local wide = at(SQUEEZE, t)
	local size = (if s.own then 0.21 else 1.35) * at(GROW, t)
	local piece = add(list, "Butter", "butter", if s.own then "screen" else "body", 0.9, 3.1, -1.4, size)
	if s.own then
		piece.x, piece.y, piece.yaw, piece.pitch = 0.3, 0.68, 128, 14 -- its yellow side to you
	end
	if s.calm then
		piece.sx, piece.sy, piece.sz = size / 0.3, size / 0.3, size / 0.3
		return
	end
	piece.sx, piece.sy, piece.sz = size * wide, size * (2 - wide), size / wide
	if s.own then
		local far = math.min(1, flown / 0.4)
		piece.x += 0.11 * far
		piece.y -= 0.12 * far + 0.12 * math.sin(math.pi * far)
		local left = (1 - far) ^ 1.6 + 0.04
		piece.sx, piece.sy, piece.sz = piece.sx * left, piece.sy * left, piece.sz * left
		piece.roll = 900 * flown
		flash(list, "Pop", "pop", "screen", 0.3, 0.68, 0.02, 0.17, t - goes, 0.09)
	else
		piece.z -= 27 * flown
		piece.y += 5 * flown - 9 * flown * flown
		piece.roll = 1100 * flown
		local left = leave(t, CardMomentLook.LONG.ButterFingers, 0.07)
		piece.sx, piece.sy, piece.sz = piece.sx * left, piece.sy * left, piece.sz * left
		flash(list, "Pop", "pop", "body", 0.9, 3.1, -1.5, 1.7, t - goes, 0.1)
	end
	for i = 1, if s.phone then 3 else 6 do
		local u = t - goes - 0.03 * (i - 1)
		if u <= 0 then
			continue
		end
		local left = math.max(0.05, 1 - u / 0.42)
		if s.own then
			local drop = add(list, "Dab", "drop" .. i, "screen", 0.3, 0.68, 0, 0.3 * left)
			drop.x += (i % 3 - 1.2) * 0.22 * u
			drop.y += 2.4 * u * u - 0.35 * u
		else
			local drop = add(list, "Dab", "drop" .. i, "body", 0.9, 3.2, -1.6 - 0.8 * (i - 1), 2.6 * left)
			throw(drop, i * 2.4, 1.6, 1.5, u)
			drop.pitch, drop.yaw = 0, 0
		end
	end
end

-- The bottle tips over, gets squeezed, and five splats land in a row ahead.
local function sauce(list: { Piece }, t: number, s: State)
	local long = CardMomentLook.LONG.SauceTrail
	local pressed = if s.calm or t < 0.16 or t > 0.42 then 0 else math.sin(math.pi * (t - 0.16) / 0.26)
	local size = if s.calm then 1 else at(GROW, t) * (if t > 0.45 then leave(t, 0.62, 0.17) else 1)
	size *= if s.own then 0.17 else 1.15
	if t < 0.62 or s.calm then
		local bottle = add(list, "Bottle", "bottle", if s.own then "screen" else "body", 0.9, 2.9, -1.2, size)
		if s.own then
			bottle.x, bottle.y = 0.27, 0.72
		end
		bottle.pitch = if s.calm then -30 else at(TIP, t) * (if s.own then 0.8 else 1)
		bottle.roll = if s.own then -16 else 0
		bottle.sx *= 1 - 0.32 * pressed
		bottle.sz *= 1 + 0.12 * pressed
	end
	if s.calm then
		return
	end
	for i = 1, 5 do
		local u = t - 0.17 - 0.045 * (i - 1)
		local side = if i % 2 == 0 then 1 else -1
		if u < 0 then
			continue
		end
		if s.own then
			local far = u / 0.24
			if far < 1 then
				local x, y = 0.3 + 0.1 * far + 0.02 * side * far, 0.62 + 0.06 * far - 0.14 * math.sin(math.pi * far)
				add(list, "Blob", "blob" .. i, "screen", x, y, 0, 0.2 * (1 - 0.8 * far))
			end
			continue
		end
		local lands, z = 0.2, -2.6 - 1.45 * i
		local part = u / lands
		if part < 1 then
			local from = -2.9
			local y = 2.7 * (1 - part * part) + 0.9 * math.sin(math.pi * part) + 0.15
			add(list, "Blob", "blob" .. i, "body", 0.9 + 0.45 * side * part, y, from + (z - from) * part, 1.3)
		else
			local wide = (0.95 + 0.1 * (i % 3)) * at(GROW, u - lands) * leave(t, long, 0.1)
			local splat = add(list, "Splat", "splat" .. i, "body", 0.9 + 0.45 * side, 0.03, z, wide)
			splat.yaw = 77 * i
		end
	end
	if not s.own then
		flash(list, "Pop", "pop", "body", 0.9, 2.7, -2.9, 1.1, t - 0.16, 0.09)
	end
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
	ButterFingers = butter,
	SauceTrail = sauce,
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
