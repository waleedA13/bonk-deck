--!strict
-- Shot maths (#4, #309): a shot is one straight line, and a body is an upright capsule. Pure, so it is tested without a map.
-- Spec: tests/unit/shared/Weapons/ProjectileMath.spec.luau

local ProjectileMath = {}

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

-- The nearest point on each of the segments p0-p1 and a-b to the other one, as (on p0-p1, on a-b).
function ProjectileMath.closestPoints(p0: Vector3, p1: Vector3, a: Vector3, b: Vector3): (Vector3, Vector3)
	local s, t = closestParams(p0, p1, a, b)
	return p0 + (p1 - p0) * s, a + (b - a) * t
end

-- If the segment p0-p1 comes within `radius` of the capsule axis a-b, the fraction (0..1) along p0-p1 of its closest
-- approach; otherwise nil. A shot's hit is where it first touches a body instead: `capsuleEntry`.
function ProjectileMath.segmentCapsule(p0: Vector3, p1: Vector3, a: Vector3, b: Vector3, radius: number): number?
	local s, t = closestParams(p0, p1, a, b)
	local onSegment = p0 + (p1 - p0) * s
	local onAxis = a + (b - a) * t
	if (onSegment - onAxis).Magnitude <= radius then
		return s
	end
	return nil
end

-- Where along p0-p1 (0..1) the segment first enters the sphere, or nil if it never does; 0 when it starts inside.
-- Measured from the closest approach, so it stays exact on a line hundreds of studs long.
function ProjectileMath.sphereEntry(p0: Vector3, p1: Vector3, centre: Vector3, radius: number): number?
	local toCentre = centre - p0
	if toCentre.Magnitude <= radius then
		return 0
	end
	local path = p1 - p0
	local length = path.Magnitude
	if length <= 1e-6 then
		return nil
	end
	local unit = path / length
	local along = toCentre:Dot(unit)
	local beside = (toCentre - unit * along).Magnitude
	if beside > radius then
		return nil
	end
	local entry = along - math.sqrt(radius * radius - beside * beside)
	return if entry >= 0 and entry <= length then entry / length else nil
end

-- Where along p0-p1 (0..1) the segment first enters an upright cylinder (axis through `axis`, from height yLow
-- to yHigh), or nil if it never does.
function ProjectileMath.cylinderEntry(
	p0: Vector3,
	p1: Vector3,
	axis: Vector3,
	radius: number,
	yLow: number,
	yHigh: number
): number?
	local d = p1 - p0
	local mx, mz = p0.X - axis.X, p0.Z - axis.Z
	local a = d.X * d.X + d.Z * d.Z
	local c = mx * mx + mz * mz - radius * radius
	local lo, hi = 0, 1
	if a <= 1e-12 then
		if c > 0 then
			return nil
		end
	else
		local b = mx * d.X + mz * d.Z
		local disc = b * b - a * c
		if disc < 0 then
			return nil
		end
		local root = math.sqrt(disc)
		lo, hi = math.max(lo, (-b - root) / a), math.min(hi, (-b + root) / a)
	end
	if math.abs(d.Y) <= 1e-12 then
		if p0.Y < yLow or p0.Y > yHigh then
			return nil
		end
	else
		local ta, tb = (yLow - p0.Y) / d.Y, (yHigh - p0.Y) / d.Y
		lo, hi = math.max(lo, math.min(ta, tb)), math.min(hi, math.max(ta, tb))
	end
	return if lo <= hi then lo else nil
end

-- Where along p0-p1 (0..1) the segment first touches an upright capsule (`radius` round the axis from `bottom` up to
-- `top`), or nil if it never does; 0 when it starts inside (#309).
function ProjectileMath.capsuleEntry(p0: Vector3, p1: Vector3, bottom: Vector3, top: Vector3, radius: number): number?
	local first = ProjectileMath.cylinderEntry(p0, p1, bottom, radius, bottom.Y, top.Y)
	for _, centre in { bottom, top } do
		local entry = ProjectileMath.sphereEntry(p0, p1, centre, radius)
		if entry and (first == nil or entry < first) then
			first = entry
		end
	end
	return first
end

return ProjectileMath
