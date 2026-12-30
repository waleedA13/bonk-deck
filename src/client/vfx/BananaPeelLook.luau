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

BananaPeelLook.FALL = 0.14 -- seconds until it hits the floor
BananaPeelLook.LAND = 0.4 -- and until it lies still
BananaPeelLook.SLIP = 0.62
BananaPeelLook.GONE = 0.15
BananaPeelLook.STARS = 3

local DROP = 2.2 -- studs: a dodger's hip
local STEPPED = 0.05 -- seconds flat under the foot
local SLIDE, HOP, TURNS = 6.5, 2.2, 560 -- studs, studs, degrees
local WIDE: Curve = { { 0, 0.6 }, { 0.14, 1.32 }, { 0.21, 0.9 }, { 0.29, 1.06 }, { 0.4, 1 } }
local TALL: Curve = { { 0, 1.1 }, { 0.13, 1.25 }, { 0.14, 0.42 }, { 0.21, 1.22 }, { 0.29, 0.92 }, { 0.4, 1 } }

local ROUND, OVER, TURN = 1.35, 1.15, 420 -- studs out and over the head's middle, degrees a second
local POP = 0.1 -- seconds for a star to come or go

local function pose(along: number, up: number, pitch: number, wide: number, tall: number): Pose
	return { along = along, up = up, pitch = pitch, wide = wide, tall = tall }
end

function BananaPeelLook.land(t: number, calm: boolean): Pose
	if calm or t >= BananaPeelLook.LAND then
		return pose(0, 0, 0, 1, 1)
	end
	local fallen = math.clamp(t / BananaPeelLook.FALL, 0, 1)
	return pose(0, DROP * (1 - fallen * fallen), 0, at(WIDE, t), at(TALL, t))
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
		return pose(0, 0, 0, 1.35, 0.35)
	end
	local u = (t - STEPPED) / (BananaPeelLook.SLIP - STEPPED)
	local size = math.clamp((1 - u) / 0.3, 0.05, 1)
	return pose(SLIDE * (1 - (1 - u) * (1 - u)), HOP * 4 * u * (1 - u), TURNS * u, size, size)
end

-- Star `i`, `t` seconds after the slip and `left` before the spin ends: where it is from the head's middle, and its size.
function BananaPeelLook.star(i: number, t: number, left: number, calm: boolean): { at: Vector3, size: number }
	local turned = 360 / BananaPeelLook.STARS * i + (if calm then 0 else TURN * t)
	local out = Vector3.new(math.cos(math.rad(turned)), 0, math.sin(math.rad(turned))) * ROUND
	return {
		at = out + Vector3.yAxis * (OVER + 0.15 * math.sin(math.rad(turned * 2))),
		size = math.clamp(math.min(t, left) / POP, 0.05, 1),
	}
end

return BananaPeelLook
