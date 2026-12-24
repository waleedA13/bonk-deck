--!strict
-- How the knockout pop-up and card move, pure: where each piece is `t` seconds after the slam. Offsets are in heights of
-- the thing, turns in degrees. The words stand still once they are in, all the rest stays alive until it leaves.
-- Reduced Motion never asks. Spec: tests/unit/client/ui/Knockouts/KnockoutMotion.spec.luau

local KnockoutMotion = {}

export type Pose = {
	x: number,
	y: number,
	scale: number,
	turn: number,
	away: number, -- 0 to 1: how far it has left the screen
}

KnockoutMotion.WIND_UP = 0.08 -- seconds it leans back before it leaves
KnockoutMotion.OUT_SECONDS = 0.22 -- the wind-up and the way out
KnockoutMotion.FLYING = 7 -- loose stars thrown out of the burst
KnockoutMotion.FLY_SECONDS = 0.75

local SLAM = 0.07
local CREEP = 0.05
local SPLASH = { 200, 235, 265, 110, 145, 170, 80 } -- degrees, y up: left, up and down, not at the crosshair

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

function KnockoutMotion.piece(name: string, t: number): Pose
	if name == "Burst" then
		local p = pop(part(t, 0, 0.18), 3)
		return pose(0, 0, 0.35 + 0.65 * p + 0.045 * math.sin(t * 11), -40 * (1 - p) + 5 * math.sin(t * 6))
	elseif name == "Face" then
		local p = pop(part(t, 0.04, 0.2), 3.5)
		local nod = math.exp(-t * 3) * 10 + 2.5 -- dizzy at first, never quite still
		return pose(0, 0.02 * math.sin(t * 9), p, nod * math.sin(t * 13))
	elseif name == "Body" then -- the card's: hardly past its size, or the feet show under the slab
		return pose(0, 0, pop(part(t, 0.04, 0.16), 1), (3 * math.exp(-t * 3) + 2) * math.sin(t * 9))
	elseif name == "Plate" then
		return pose(-0.7 * (1 - pop(part(t, 0.02, 0.15), 1.8)), 0, 1, 0)
	elseif name == "Tag" then
		return pose(-0.7 * (1 - pop(part(t, 0.09, 0.17), 1.8)), 0, 1, 0)
	elseif name == "Gun" then -- lands last, then rocks as if it could go off
		return pose(0, 0, pop(part(t, 0.16, 0.2), 3), 5 * math.sin(t * 7))
	elseif name == "Lines" then
		return pose(-1.2 * (1 - part(t, 0, 0.1)) - 0.1 * (1 + math.sin(t * 18)), 0.015 * math.sin(t * 29), 1, 0)
	elseif name == "Slashes" then
		local p = part(t, 0.1, 0.12)
		return pose(-0.9 * (1 - p) + 0.03 * math.sin(t * 16), 0, 0.3 + 0.7 * p, 0)
	end
	-- Star and Sparkle: spin out of the burst, then twinkle, never together.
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

-- The whole thing: slams in over the screen, shakes, keeps creeping closer while you read it, leans back and is
-- thrown out to the left.
function KnockoutMotion.whole(t: number, hold: number): Pose
	local far = 1 - part(math.min(t, hold), 0.25, hold - 0.25) -- it creeps up to its full size, never past its box
	if t > hold then
		local back = part(t, hold, KnockoutMotion.WIND_UP)
		local out = part(t, hold + KnockoutMotion.WIND_UP, KnockoutMotion.OUT_SECONDS - KnockoutMotion.WIND_UP) ^ 2
		return pose(0.08 * back, 0, 1 + 0.07 * back - 0.3 * out, 3 * back - 14 * out, out)
	end
	local scale = if t < SLAM then 1.45 - 0.55 * (t / SLAM) ^ 2 else 0.9 + 0.1 * pop(part(t, SLAM, 0.16), 3)
	local shake = if t < SLAM then 0 else (1 - part(t, SLAM, 0.3)) ^ 2
	return pose(
		0.07 * shake * math.cos((t - SLAM) * 75) - 0.05 * far,
		0.05 * shake * math.sin((t - SLAM) * 90),
		scale - CREEP * far,
		3.5 * shake * math.sin((t - SLAM) * 60)
	)
end

-- A loose star, from the middle of the burst: out fast, slower, then down and gone.
function KnockoutMotion.flying(index: number, t: number): Pose
	local angle = math.rad(SPLASH[(index - 1) % #SPLASH + 1])
	local p = part(t, 0.05, KnockoutMotion.FLY_SECONDS - 0.05)
	local out = (1 + 0.14 * (index % 3)) * (1 - (1 - p) ^ 3)
	return pose(
		math.cos(angle) * out,
		-math.sin(angle) * out + 0.45 * p ^ 2,
		if p <= 0 then 0 else (1 - p ^ 3) * (0.75 + 0.2 * (index % 2)),
		(if index % 2 == 0 then 1 else -1) * 420 * p
	)
end

return table.freeze(KnockoutMotion)
