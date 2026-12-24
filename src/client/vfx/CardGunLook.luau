--!strict
-- What the gun looks like while a card lands on it (#138), pure: seconds on its own clock in, which copy of the gun to
-- show and how fat its outline is out. The card's power reaches the gun at CONTACT, which CardFx puts on HITS.
-- Times are Astra's approved pose sheets at 60 frames a second (vault: Design/Bonk Deck Card Effects.md).
-- CardGunFx draws it.
-- Spec: tests/unit/client/vfx/CardGunLook.spec.luau
local CardGunLook = {}

local FRAME = 1 / 60
CardGunLook.CONTACT = 11 * FRAME -- the card touches the gun: flat in the card's colour for one frame
CardGunLook.WHITE = 12 * FRAME -- gun and hands solid white, 3 frames
CardGunLook.REVEAL = 15 * FRAME -- the changed gun, which then stays
CardGunLook.LOCK = 18 * FRAME -- the magazine is up in the gun: sparks, and the bolts start turning
CardGunLook.DONE = 30 * FRAME -- every outline is gone

-- When each card's power reaches the gun, in seconds after ViewmodelCard.TIMES.activate: where that card's own move
-- (ViewmodelCard.MOVES) knocks the gun, so the flash and the kick are one.
CardGunLook.HITS = table.freeze({
	Zoomies = 0.16,
	MoonShoes = 0.45,
	TripleJump = 0.33,
	VampireFangs = 0.28,
	ExtraCrispy = 0.3,
	ThiccSkin = 0.3,
	RocketNoodles = 0.28,
	SpamClicker = 0.36,
	BiggerMag = 0.28,
}) :: { [string]: number }

-- Each card's own colour, from its sheet: the gun's flash, and the edge the card burns away along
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
}) :: { [string]: string }

-- skin "tint" is the flat copy in the card's colour, "changed" the fried gun or the gun with its big magazine
export type Look = { skin: "normal" | "tint" | "white" | "changed", outline: number }

-- The outline after the white frames, { time, share of its fattest }, straight lines between.
local OUTLINE: { [string]: { { number } } } = {
	ExtraCrispy = { { 15 * FRAME, 23 / 28 }, { 21 * FRAME, 14 / 28 }, { 24 * FRAME, 9 / 28 }, { 30 * FRAME, 0 } },
	BiggerMag = { { 15 * FRAME, 23 / 28 }, { 21 * FRAME, 14 / 28 }, { 26 * FRAME, 6 / 28 }, { 30 * FRAME, 0 } },
	VampireFangs = { { 15 * FRAME, 23 / 28 }, { 21 * FRAME, 14 / 28 }, { 30 * FRAME, 0 } },
	MoonShoes = { { 15 * FRAME, 23 / 28 }, { 21 * FRAME, 14 / 28 }, { 30 * FRAME, 0 } },
	TripleJump = { { 15 * FRAME, 23 / 28 }, { 21 * FRAME, 14 / 28 }, { 30 * FRAME, 0 } },
	RocketNoodles = { { 15 * FRAME, 23 / 28 }, { 21 * FRAME, 14 / 28 }, { 30 * FRAME, 0 } },
	SpamClicker = { { 15 * FRAME, 23 / 28 }, { 21 * FRAME, 14 / 28 }, { 30 * FRAME, 0 } },
	Zoomies = { { 15 * FRAME, 23 / 28 }, { 21 * FRAME, 14 / 28 }, { 30 * FRAME, 0 } },
	ThiccSkin = { { 15 * FRAME, 23 / 28 }, { 21 * FRAME, 14 / 28 }, { 30 * FRAME, 0 } },
}

function CardGunLook.at(cardId: string, elapsed: number, reduceMotion: boolean): Look
	local keys = OUTLINE[cardId]
	if keys == nil or elapsed < CardGunLook.CONTACT then
		return { skin = "normal", outline = 0 }
	elseif reduceMotion then
		return { skin = "changed", outline = 0 }
	elseif elapsed < CardGunLook.WHITE then
		return { skin = "tint", outline = 0 }
	elseif elapsed < CardGunLook.REVEAL then
		return { skin = "white", outline = 1 }
	end
	for i = 2, #keys do
		local from, to = keys[i - 1], keys[i]
		if elapsed < to[1] then
			return { skin = "changed", outline = math.map(elapsed, from[1], to[1], from[2], to[2]) }
		end
	end
	return { skin = "changed", outline = 0 }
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

function CardGunLook.heat(elapsed: number): number
	return along(HEAT, elapsed)
end

-- Your own flame next to the model's size, and its root off the muzzle in the gun's own studs: it burns round the end
-- of the barrel, over the gun, so it does not hide an enemy beside the crosshair.
CardGunLook.OWN_FLAME = table.freeze({ size = 0.7, down = 0.2, back = 0.45 })

-- The solid flame's size as it bursts out of the beak, then 1. Reduce Motion: no burst.
local FLARE = {
	{ CardGunLook.REVEAL, 0.3 },
	{ CardGunLook.CONTACT + 0.1, 1.35 },
	{ CardGunLook.CONTACT + 0.15, 1.25 },
	{ CardGunLook.CONTACT + 0.22, 1.05 },
	{ CardGunLook.CONTACT + 0.3, 1 },
}

function CardGunLook.flare(elapsed: number, reduceMotion: boolean): number
	return if reduceMotion then 1 else along(FLARE, elapsed)
end

-- One lick of a tongue, { share of its cycle, height, degrees it leans out }. Each tongue has its own cycle, so they
-- never move as one.
local LICK = { { 0, 0.78, -10 }, { 0.35, 1.12, 14 }, { 0.7, 0.94, 5 }, { 1, 0.78, -10 } }
local CYCLE = { 0.38, 0.46, 0.33 }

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

-- How far loose tip `index` has flown from its tongue: 0 just off, 1 burnt out, nil while there is none.
function CardGunLook.tip(elapsed: number, index: number): number?
	local at = (elapsed / (0.25 + 0.06 * index) + 0.4 * index) % 1 / 0.6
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
