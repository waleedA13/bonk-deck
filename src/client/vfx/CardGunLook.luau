--!strict
-- What the gun does while a card lands on it (#138), pure: seconds on its own clock in; which copy of the gun to show,
-- how bright its rim is and how squashed it is out. The gun is never filled with one flat colour: it reads as a
-- missing texture. The card reaches the gun at CONTACT, which CardFx puts on ViewmodelCard.SLAM.hit.
-- Times are from the approved pose sheets, 60 frames a second (vault: Design/Bonk Deck Card Effects.md).
-- CardGunFx draws it.
-- Spec: tests/unit/client/vfx/CardGunLook.spec.luau
local CardGunLook = {}

local FRAME = 1 / 60
CardGunLook.CONTACT = 11 * FRAME -- the card hits the gun: its rim lights up for 2 frames, and it squashes back
CardGunLook.REVEAL = 13 * FRAME -- the changed gun, which then stays
CardGunLook.LOCK = 16 * FRAME -- the magazine is up in the gun: sparks, and the bolts start turning
CardGunLook.DONE = 28 * FRAME -- the rim is out and the gun is its own shape again

-- Each card's own colour, from its sheet: the card's edges and pieces, the burst and the gun's rim. Any other card has
-- its rarity's.
CardGunLook.TINT = table.freeze({
	VampireFangs = "B45CFF",
	MoonShoes = "A98BFF",
	TripleJump = "4FB2FF",
	RocketNoodles = "FF9A2E",
	SpamClicker = "FF5FA8",
	Zoomies = "2FE0C8",
	ThiccSkin = "2F6BFF",
	ExtraCrispy = "FF761C",
	BiggerMag = "FFBE1E",
	BubbleWrapArmor = "8E7BFF",
	PaperPlateArmor = "E9DDFF",
}) :: { [string]: string }

-- "changed" is the fried gun or the gun with its big magazine; `rim` how bright the line round the gun is, 0 to 1
export type Look = { skin: "normal" | "changed", rim: number }

local RIM_FADES = 0.25 -- s from full to out

function CardGunLook.at(elapsed: number, reduceMotion: boolean): Look
	if elapsed < CardGunLook.CONTACT then
		return { skin = "normal", rim = 0 }
	elseif reduceMotion then
		return { skin = "changed", rim = 0 }
	elseif elapsed < CardGunLook.REVEAL then
		return { skin = "normal", rim = 1 }
	end
	return { skin = "changed", rim = math.max(0, 0.75 - (elapsed - CardGunLook.REVEAL) / RIM_FADES) }
end

-- How hot the cracks in the fried crust glow, { time, share of the hottest }, straight lines between.
local HEAT = {
	{ CardGunLook.REVEAL, 0.3 },
	{ CardGunLook.CONTACT + 0.25, 1 },
	{ CardGunLook.CONTACT + 0.6, 0.4 },
	{ CardGunLook.CONTACT + 1, 0.21 },
	{ CardGunLook.CONTACT + 2, 0 },
}

-- The value at `elapsed` on straight lines between `keys`, 0 before the first one and the last one's from there on.
local function along(keys: { { number } }, elapsed: number): number
	if elapsed < keys[1][1] then
		return 0
	end
	for i = 2, #keys do
		local from, to = keys[i - 1], keys[i]
		if elapsed < to[1] then
			return math.map(elapsed, from[1], to[1], from[2], to[2])
		end
	end
	return keys[#keys][2]
end

-- The gun's length as the card hits it: -0.19 is 19% shorter (and half that fatter), then a spring past its own shape.
local SQUASH = {
	{ CardGunLook.CONTACT, 0 },
	{ CardGunLook.CONTACT + 0.025, -0.19 },
	{ CardGunLook.CONTACT + 0.065, -0.17 },
	{ CardGunLook.CONTACT + 0.145, 0.08 },
	{ CardGunLook.CONTACT + 0.215, -0.03 },
	{ CardGunLook.CONTACT + 0.28, 0 },
}

function CardGunLook.squash(elapsed: number, reduceMotion: boolean): number
	return if reduceMotion then 0 else along(SQUASH, elapsed)
end

function CardGunLook.heat(elapsed: number): number
	return along(HEAT, elapsed)
end

-- Your own flame next to the model's size, and its root off the muzzle in the gun's own studs: it stands on top of the
-- gun, behind the chicken's head and away from the crosshair, so you see all of it and it hides no enemy.
-- shortcut: clear of the crosshair box at the default field of view; very wide ones let it in, after the barrel itself
CardGunLook.OWN_FLAME = table.freeze({ size = 0.36, up = 0.35, back = 2 })
local AHEAD = 0.5

-- How far behind the muzzle your own flame stands on a gun whose muzzle is `out` studs from its grip: never more than
-- AHEAD in front of the grip, or a long barrel would carry it to the crosshair on a wide phone.
function CardGunLook.flameBack(out: number): number
	return math.max(CardGunLook.OWN_FLAME.back, out - AHEAD)
end

-- The solid flame's size as it bursts out of the gun, then 1. Reduce Motion: no burst.
local FLARE = {
	{ CardGunLook.REVEAL, 0.67 },
	{ CardGunLook.REVEAL + 0.045, 1.44 },
	{ CardGunLook.REVEAL + 0.105, 1.73 },
	{ CardGunLook.REVEAL + 0.235, 1.67 },
	{ CardGunLook.REVEAL + 0.48, 1.35 },
	{ CardGunLook.REVEAL + 0.7, 1 },
}

function CardGunLook.flare(elapsed: number, reduceMotion: boolean): number
	return if reduceMotion then 1 else along(FLARE, elapsed)
end

-- How far tongue `index` has shot up as the flame bursts out, one after the other: a share of its height.
function CardGunLook.rises(elapsed: number, index: number, reduceMotion: boolean): number
	local from, to = CardGunLook.REVEAL + 0.025 + 0.03 * (index - 1), CardGunLook.REVEAL + 0.105 + 0.025 * (index - 1)
	return if reduceMotion then 1 else math.map(math.clamp(elapsed, from, to), from, to, 0.3, 1)
end

-- One lick of a tongue, { share of its cycle, height, degrees it leans out }. Each tongue has its own cycle, so they
-- never move as one.
local LICK = { { 0, 0.86, -7 }, { 0.35, 1.16, 9 }, { 0.7, 0.97, 2 }, { 1, 0.86, -7 } }
local CYCLE = { 0.37, 0.31, 0.23 }

-- Tongue `index`'s height (1 is as modelled) and lean away from the middle in radians. Reduce Motion: it only breathes.
function CardGunLook.tongue(elapsed: number, index: number, reduceMotion: boolean): (number, number)
	if reduceMotion then
		return 1 + 0.04 * math.sin(elapsed / 0.9 * 2 * math.pi + index), 0
	end
	local at = (elapsed / CYCLE[index] + index / 3) % 1
	for i = 2, #LICK do
		local from, to = LICK[i - 1], LICK[i]
		if at <= to[1] then
			local share = 0.5 - 0.5 * math.cos(math.pi * (at - from[1]) / (to[1] - from[1]))
			return math.lerp(from[2], to[2], share), math.rad(math.lerp(from[3], to[3], share))
		end
	end
	return LICK[1][2], math.rad(LICK[1][3])
end

-- How far loose tip `index` has flown from its tongue: 0 just off, 1 burnt out, nil while there is none. The
-- first ones break off once their tongue is up.
function CardGunLook.tip(elapsed: number, index: number): number?
	local since = elapsed - (CardGunLook.REVEAL + 0.07 + 0.06 * index)
	if since < 0 then
		return nil
	end
	local at = since / (0.35 + 0.07 * index) % 1 / 0.62
	return if at < 1 then at else nil
end

-- The magazine's size as it lands: too big, then springing onto 1.
function CardGunLook.pop(elapsed: number): number
	local since = math.max(0, elapsed - CardGunLook.REVEAL)
	return 1 + 0.22 * math.exp(-9 * since) * math.cos(24 * since)
end

-- How far under its place the magazine still is, in the gun's own studs: up fast, a little too far, home.
local RISE = {
	{ CardGunLook.REVEAL, 0.5 },
	{ CardGunLook.LOCK, -0.06 },
	{ CardGunLook.LOCK + 0.06, 0 },
}

function CardGunLook.rise(elapsed: number): number
	return along(RISE, elapsed)
end

local BOLT_GAP = 0.022 -- s between one bolt and the next
local BOLT_TURN = 0.05

-- How far bolt `index` (1 first) still is out of its socket: 1 out, 0 home. They turn once the magazine is up.
function CardGunLook.bolt(elapsed: number, index: number): number
	return math.clamp(1 - (elapsed - CardGunLook.LOCK - (index - 1) * BOLT_GAP) / BOLT_TURN, 0, 1)
end

return CardGunLook
