--!strict
-- Projectile maths used by both the server simulation and the client visuals (#4), so both draw the same path.
-- Motion is closed form from the launch data, so any machine can say where a shot is at any time.
-- Spec: tests/unit/shared/Weapons/ProjectileMath.spec.luau

local ProjectileMath = {}

-- Where a shot launched from `origin` with `velocity` is `t` seconds later. `gravity` pulls down (studs/s^2).
function ProjectileMath.positionAt(origin: Vector3, velocity: Vector3, gravity: number, t: number): Vector3
	return origin + velocity * t - Vector3.new(0, 0.5 * gravity * t * t, 0)
end

-- Closest points between segment p0-p1 and segment a-b (Ericson, Real-Time Collision Detection 5.1.9).
-- Returns the parameters s (along p0-p1) and t (along a-b), both in 0..1.
local function closestParams(p0: Vector3, p1: Vector3, a: Vector3, b: Vector3): (number, number)
	local d1 = p1 - p0
	local d2 = b - a
	local r = p0 - a
	local aa = d1:Dot(d1)
	local ee = d2:Dot(d2)
	local f = d2:Dot(r)
	local EPS = 1e-9

	if aa <= EPS and ee <= EPS then
		return 0, 0
	end
	if aa <= EPS then
		return 0, math.clamp(f / ee, 0, 1)
	end
	local c = d1:Dot(r)
	if ee <= EPS then
		return math.clamp(-c / aa, 0, 1), 0
	end
	local bb = d1:Dot(d2)
	local denom = aa * ee - bb * bb
	local s = if denom > EPS then math.clamp((bb * f - c * ee) / denom, 0, 1) else 0
	local t = (bb * s + f) / ee
	if t < 0 then
		t = 0
		s = math.clamp(-c / aa, 0, 1)
	elseif t > 1 then
		t = 1
		s = math.clamp((bb - c) / aa, 0, 1)
	end
	return s, t
end

-- If the segment p0-p1 comes within `radius` of the capsule axis a-b, the fraction (0..1) along p0-p1 of its
-- closest approach; otherwise nil. The closest approach stands in for the first contact, which is close enough
-- for the short steps the simulation takes (a step is about 2 studs).
function ProjectileMath.segmentCapsule(p0: Vector3, p1: Vector3, a: Vector3, b: Vector3, radius: number): number?
	local s, t = closestParams(p0, p1, a, b)
	local onSegment = p0 + (p1 - p0) * s
	local onAxis = a + (b - a) * t
	if (onSegment - onAxis).Magnitude <= radius then
		return s
	end
	return nil
end

return ProjectileMath
