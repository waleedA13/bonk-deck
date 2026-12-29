--!strict
-- What the cards' solid looks are made of (#138): CardMomentLook and CardWearLook list the pieces of a moment with this,
-- CardPieceFx draws them. `name` is a model in ReplicatedStorage.CardModels.PackCards. Pure; covered by their specs.

local CardPieces = {}

-- Where a piece is measured from. Sizes multiply the model's own size.
--   body    a 5-stud figure's feet, facing -Z, grown to the character's height
--   gun     your gun's grip, in the gun's own studs
--   hit     the point on your gun where a card goes in, seen flat on: x right, y up, in the gun's own studs
--   screen  x, y as parts of the screen, sizes in screen heights
export type Piece = {
	name: string,
	id: string, -- its own among the pieces of one list
	at: string,
	x: number,
	y: number,
	z: number,
	pitch: number, -- degrees, turned yaw first
	yaw: number,
	roll: number,
	sx: number,
	sy: number,
	sz: number,
	face: boolean, -- turned to the camera first
	near: number?, -- with `face`: studs nearer to the camera, and no bigger there than it looks from 10 studs away
	color: string?, -- paints the whole model this colour (hex)
}

export type Curve = { { number } }

-- Dyes a butter drop (Dab) into one of sauce: over its own yellow this gives Curse green, and its ink stays ink.
CardPieces.SAUCE = "8BFF8C"

-- Every flash: there at once, past full, then in to nothing. The time runs from 0 to 1.
local FLASH: Curve = { { 0, 0.55 }, { 0.2, 1 }, { 0.45, 0.8 }, { 1, 0.04 } }

-- The curve's value at `t`, held at both ends.
function CardPieces.at(curve: Curve, t: number): number
	local before = curve[1]
	for _, key in curve do
		if t < key[1] then
			local span = key[1] - before[1]
			if span <= 0 then
				return key[2]
			end
			return before[2] + (key[2] - before[2]) * (t - before[1]) / span
		end
		before = key
	end
	return before[2]
end

function CardPieces.add(
	list: { Piece },
	name: string,
	id: string,
	from: string,
	x: number,
	y: number,
	z: number,
	size: number
): Piece
	local piece: Piece = {
		name = name,
		id = id,
		at = from,
		x = x,
		y = y,
		z = z,
		pitch = 0,
		yaw = 0,
		roll = 0,
		sx = size,
		sy = size,
		sz = size,
		face = false,
	}
	table.insert(list, piece)
	return piece
end

-- A star of light for `long` seconds, turned to the camera; nothing before or after.
function CardPieces.flash(
	list: { Piece },
	name: string,
	id: string,
	from: string,
	x: number,
	y: number,
	z: number,
	size: number,
	t: number,
	long: number
): Piece?
	if t < 0 or t >= long then
		return nil
	end
	local star = CardPieces.add(list, name, id, from, x, y, z, size * CardPieces.at(FLASH, t / long))
	star.face = true
	star.roll = 40 * t / long
	return star
end

-- A thin ring running outwards from `small` to `big` studs in `long` seconds, fast at first, thinner and thinner.
function CardPieces.ripple(
	list: { Piece },
	name: string,
	id: string,
	from: string,
	y: number,
	small: number,
	big: number,
	t: number,
	long: number
): Piece?
	if t < 0 or t >= long then
		return nil
	end
	local part = t / long
	-- A ring cannot get thinner by scaling: three models, the last one a hairline
	local thin = if part < 0.35 then "" elseif part < 0.7 then "2" else "3"
	local ring = CardPieces.add(list, name .. thin, id, from, 0, y, 0, small + (big - small) * (1 - (1 - part) ^ 3))
	ring.sy = 2.4 * (1 - part) + 0.05
	return ring
end

-- A bit thrown from (x, y, z) at `angle` round the up axis: `out` and `up` studs a second, falling.
function CardPieces.throw(piece: Piece, angle: number, out: number, up: number, t: number)
	piece.x += math.cos(angle) * out * t
	piece.z += math.sin(angle) * out * t
	piece.y += up * t - 7 * t * t
	piece.pitch = 500 * t
	piece.yaw = angle * 57
end

return table.freeze(CardPieces)
