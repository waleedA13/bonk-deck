--!strict
-- How Banana Drop's peel moves (#28): it drops off the dodger and splays on the floor, shoots away under the foot that
-- steps on it, or shrinks when its time is up. And the stars round the head of whoever slipped. BananaPeelFx draws it.
-- With Reduce Motion (`calm`) it only comes and goes.
-- Pure. Spec: tests/unit/client/vfx/BananaPeelLook.spec.luau

local CardPieces = require(script.Parent.CardPieces)

local at = CardPieces.at

type Curve = CardPieces.Curve
-- Studs along the way it slides and over the floor, degrees turned over, and its size across and up
export type Pose = { along: number, up: number, pitch: number, wide: number, tall: number }

local BananaPeelLook = {}

BananaPeelLook.FALL = 0.13 -- seconds until it hits the floor
BananaPeelLook.LAND = 0.36 -- and until it lies still
BananaPeelLook.SLIP = 0.45
BananaPeelLook.GONE = 0.15
BananaPeelLook.STARS = 3

local DROP, LEAN = 2.2, -18 -- studs: a dodger's hip; degrees
local STEPPED = 0.05 -- seconds flat under the foot
-- Studs, studs, degrees. Less than a full turn: a peel that stands upright in the air looks like a new trap
local SLIDE, HOP, TURNS = 4.5, 1.7, 330
-- Never much wider than it lies there, or it would show the area that trips you wrongly
local WIDE: Curve = { { 0, 0.8 }, { 0.13, 1.06 }, { 0.2, 0.92 }, { 0.28, 1.02 }, { 0.36, 1 } }
local TALL: Curve = { { 0, 1.1 }, { 0.12, 1.2 }, { 0.13, 0.4 }, { 0.2, 1.1 }, { 0.28, 0.92 }, { 0.36, 1 } }

local ROUND, OVER, TURN, TILT = 1.05, 1.3, 450, 22 -- studs out and over the head's middle, degrees a second, degrees
local BIG = { 0.8, 0.7, 0.6 } -- each star
local POP: Curve = { { 0, 0.05 }, { 0.09, 1.15 }, { 0.15, 1 } }
local SHRINK = 0.14 -- seconds

local function pose(along: number, up: number, pitch: number, wide: number, tall: number): Pose
	return { along = along, up = up, pitch = pitch, wide = wide, tall = tall }
end

function BananaPeelLook.land(t: number, calm: boolean): Pose
	if calm or t >= BananaPeelLook.LAND then
		return pose(0, 0, 0, 1, 1)
	end
	local fallen = math.clamp(t / BananaPeelLook.FALL, 0, 1)
	return pose(0, DROP * (1 - fallen * fallen), LEAN * (1 - fallen), at(WIDE, t), at(TALL, t))
end

-- Nil once it has shrunk away.
function BananaPeelLook.gone(t: number): Pose?
	if t >= BananaPeelLook.GONE then
		return nil
	end
	local size = 1 - t / BananaPeelLook.GONE
	return pose(0, 0, 0, size, size)
end

-- Nil once it is gone.
function BananaPeelLook.slip(t: number, calm: boolean): Pose?
	if calm then
		return BananaPeelLook.gone(t)
	elseif t >= BananaPeelLook.SLIP then
		return nil
	elseif t < STEPPED then
		return pose(0, 0, 0, 1.05, 0.2)
	end
	local u = (t - STEPPED) / (BananaPeelLook.SLIP - STEPPED)
	local size = math.clamp((1 - u) / 0.3, 0.05, 1)
	return pose(SLIDE * (1 - (1 - u) * (1 - u)), HOP * 4 * u * (1 - u), TURNS * u, size, size)
end

-- Star `i`, `t` seconds after the slip and `left` before the spin ends: where it is from the head's middle, and its size.
function BananaPeelLook.star(i: number, t: number, left: number, calm: boolean): { at: Vector3, size: number }
	local turned = math.rad(360 / BananaPeelLook.STARS * i + (if calm then 0 else TURN * t))
	local round = Vector3.new(math.cos(turned), 0, math.sin(turned)) * ROUND
	return {
		at = CFrame.Angles(0, 0, math.rad(TILT)) * round + Vector3.yAxis * OVER,
		size = BIG[i] * math.clamp(math.min(if calm then 1 else at(POP, t), left / SHRINK), 0.05, 1.15),
	}
end

return BananaPeelLook
