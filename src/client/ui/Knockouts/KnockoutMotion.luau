--!strict
-- How the knockout pop-up and card move, pure: where each piece is `t` seconds after the slam. Offsets are in heights of
-- the thing, turns in degrees. The words and plates stand still once they are in, the card's from the start with its
-- gun, all the rest stays alive until it leaves. Reduced Motion never asks. Spec: tests/unit/client/ui/Knockouts/KnockoutMotion.spec.luau

local KnockoutMotion = {}

export type Pose = {
	x: number,
	y: number,
	scale: number,
	turn: number,
	away: number, -- 0 to 1: how far it has left the screen
}

KnockoutMotion.WIND_UP = 0.055 -- seconds it leans back before it leaves
KnockoutMotion.OUT_SECONDS = 0.205 -- the wind-up and the way out

local CREEP = 0.05
-- The slam: seconds, scale, turn, and how it gets there (the power of an ease out). It hits, freezes, then settles.
local SLAM = table.freeze({
	{ 0, 0.72, 8, 1 },
	{ 0.075, 1.12, -4, 3 },
	{ 0.105, 1.12, -4, 1 },
	{ 0.165, 0.97, 1, 2 },
	{ 0.225, 1, 0, 2 },
})
local HIT = SLAM[3][1] -- it shakes from here
-- A streak's (#315): softer, in from its side of the screen, and it stands still after it. It can come with every shot.
local STREAK_SLAM = table.freeze({
	{ 0, 0.68, 8, 1 },
	{ 0.09, 1.06, -2, 2 },
	{ 0.15, 0.98, 1, 2 },
	{ 0.21, 1, 0, 2 },
})
local SLIDE = 0.35 -- heights
-- Its number's, by itself: there from the first frame, as the words are, and stamped on.
local STAMP = table.freeze({
	{ 0, 0.82, 0, 1 },
	{ 0.07, 1.16, 0, 3 },
	{ 0.13, 0.96, 0, 2 },
	{ 0.19, 1, 0, 2 },
})

local function pose(x: number, y: number, scale: number, turn: number, away: number?): Pose
	return { x = x, y = y, scale = scale, turn = turn, away = away or 0 }
end

-- 0 to 1 over `seconds` from `start`.
local function part(t: number, start: number, seconds: number): number
	return math.clamp((t - start) / seconds, 0, 1)
end

-- 0 to 1 past 1 and back: the pop.
local function pop(p: number, over: number): number
	local q = p - 1
	return 1 + (over + 1) * q ^ 3 + over * q ^ 2
end

-- Scale and turn `t` seconds into one of the slams above.
local function slammed(slam: { { number } }, t: number): (number, number)
	for i = 2, #slam do
		local from, to = slam[i - 1], slam[i]
		if t < to[1] then
			local p = 1 - (1 - part(t, from[1], to[1] - from[1])) ^ to[4]
			return from[2] + (to[2] - from[2]) * p, from[3] + (to[3] - from[3]) * p
		end
	end
	return 1, 0
end

function KnockoutMotion.piece(name: string, t: number): Pose
	if name == "Burst" then
		local p = pop(part(t, 0, 0.18), 3)
		return pose(0, 0, 0.35 + 0.65 * p + 0.045 * math.sin(t * 11), -40 * (1 - p) - 3 + 5 * math.sin(t * 6))
	elseif name == "Face" then
		local p = pop(part(t, 0, 0.13), 3.5) -- there when the slam hits
		local nod = math.exp(-t * 3) * 10 + 2.5 -- dizzy at first, never quite still
		return pose(0, 0.02 * math.sin(t * 9), p, nod * math.sin(t * 13))
	elseif name == "Body" then -- the card's: hardly past its size, it is cut off below the chest
		return pose(0, 0, pop(part(t, 0, 0.1), 1), (3 * math.exp(-t * 3) + 2) * math.sin(t * 9))
	elseif name == "Plate" then
		return pose(-0.35 * (1 - pop(part(t, 0.02, 0.12), 1.8)), 0, 1, 0)
	elseif name == "Lines" then
		return pose(-1.2 * (1 - part(t, 0, 0.1)) - 0.1 * (1 + math.sin(t * 18)), 0.015 * math.sin(t * 29), 1, 0)
	elseif name == "Number" then
		return pose(0, 0, (slammed(STAMP, t)), 0)
	elseif name == "Count" then -- the number again, one higher: always readable, as every shot can add one
		return pose(0, 0, 1 + 0.3 * (1 - part(t, 0, 0.16)) ^ 2, 0)
	elseif name == "Slashes" then
		local p = part(t, 0.1, 0.12)
		return pose(-0.9 * (1 - p) + 0.03 * math.sin(t * 16), 0, 0.3 + 0.7 * p, 0)
	end
	-- The stars, then the sparkle: spin out of the burst, then twinkle in turns.
	local late = if name == "Star" then 0.1 else 0.18
	local p = pop(part(t, late, 0.22), 2.6)
	local beat = t * 8 + late * 30
	return pose(
		0,
		0.04 * math.sin(beat * 0.7),
		p * (1 + 0.14 * math.sin(beat)),
		-300 * (1 - p) + 14 * math.sin(beat * 0.6)
	)
end

-- The whole thing: slams in, freezes, shakes, keeps creeping closer while you read it, leans back and is thrown out
-- to the left. Past its size it grows to the left, away from the crosshair. `most`: a streak, and the biggest it may get.
function KnockoutMotion.whole(t: number, hold: number, most: number?): Pose
	local far = 1 - part(math.min(t, hold), 0.25, hold - 0.25) -- it creeps up to its full size, never past its box
	if t > hold then
		local back = part(t, hold, KnockoutMotion.WIND_UP)
		local out = part(t, hold + KnockoutMotion.WIND_UP, KnockoutMotion.OUT_SECONDS - KnockoutMotion.WIND_UP) ^ 3
		return pose(0.08 * back, 0, 1 + 0.07 * back - 0.3 * out, 3 * back - 12 * out, out)
	end
	local scale, turn = slammed(if most then STREAK_SLAM else SLAM, t)
	if most then
		return pose(-SLIDE * (1 - part(t, 0, STREAK_SLAM[2][1])) ^ 2, 0, math.min(scale, most), turn)
	end
	local shake = if t < HIT then 0 else (1 - part(t, HIT, 0.25)) ^ 2
	return pose(
		-0.05 * shake * math.sin((t - HIT) * 75) - 0.05 * far - 1.1 * math.max(scale - 1, 0),
		0.05 * shake * math.sin((t - HIT) * 90),
		scale * (1 - CREEP * far),
		turn + 2 * shake * math.sin((t - HIT) * 60)
	)
end

return table.freeze(KnockoutMotion)
