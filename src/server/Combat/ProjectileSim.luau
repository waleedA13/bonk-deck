--!strict
-- The server's projectile simulation (#4). Every accepted shot is simulated here as a point (no part), from its
-- clamped fire time. Walls come from a world cast; targets are checked where the shooter saw them, `rewind`
-- seconds in the past, using the server's position history. The client never says what it hit. A target with a head
-- also has a head zone (#114) in the same rewound pose: a hit whose centre goes through it is a headshot.
-- The cast and the target positions are passed in, so the maths is unit tested without a map or players.
-- Spec: tests/unit/server/Combat/ProjectileSim.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ProjectileMath = require(ReplicatedStorage.Shared.Weapons.ProjectileMath)
local CombatConfig = require(script.Parent.CombatConfig)

local ProjectileSim = {}

export type ShotInit = {
	shotId: number,
	attacker: number,
	weaponId: string,
	origin: Vector3,
	direction: Vector3, -- unit
	speed: number,
	gravity: number,
	radius: number,
	maxRange: number,
	startedAt: number, -- server time the shot left the muzzle (the clamped firedAt)
	rewind: number, -- how far in the past the shooter saw targets (ShotRules.rewindSeconds)
}

export type Shot = ShotInit & {
	velocity: Vector3,
	endsAt: number, -- when it has flown maxRange
	simTime: number, -- simulated up to here
}

export type Target = {
	id: number,
	-- The target's root position at server time t, or nil if the server has none.
	positionAt: (t: number) -> Vector3?,
	-- #114: the target's head scale at server time t (1: a normal head, more under Melon Head). A nil function or
	-- a nil answer: the target has no head zone (no Head part right now), so it can't take a headshot.
	headScaleAt: ((t: number) -> number?)?,
	-- #307: how high the target's head centre sits above its root (`headOffset` below); nil: the default body's.
	headOffset: number?,
}

-- Casts the world along one substep with the shot's radius (the projectile's own size, so it can't slip past a wall
-- edge its body would touch). Returns where the projectile's centre is when it first touches a wall, or nil.
export type Raycast = (from: Vector3, displacement: Vector3, radius: number) -> Vector3?

export type Result = {
	kind: "Target" | "Wall" | "Expired",
	targetId: number?,
	position: Vector3,
	time: number,
	headshot: boolean?, -- #114: for a "Target" result, whether the shot's centre went through the head zone
}

function ProjectileSim.newShot(init: ShotInit): Shot
	local shot = table.clone(init) :: any
	shot.velocity = init.direction * init.speed
	shot.endsAt = init.startedAt + init.maxRange / init.speed
	shot.simTime = init.startedAt
	return shot :: Shot
end

local function positionAt(shot: Shot, t: number): Vector3
	return ProjectileMath.positionAt(shot.origin, shot.velocity, shot.gravity, t - shot.startedAt)
end

-- The height of a body's head zone above its root (#307), from the height measured on its model: the default body's
-- when that isn't a finite number, and never outside MinHeadOffset..MaxHeadOffset.
function ProjectileSim.headOffset(measured: unknown): number
	if type(measured) ~= "number" or measured ~= measured or math.abs(measured) == math.huge then
		return CombatConfig.HeadOffset
	end
	return math.clamp(measured, CombatConfig.MinHeadOffset, CombatConfig.MaxHeadOffset)
end

-- A target's head zone at time `seenAt` as (centre, radius), or nil when it has none. Melon Head grows it up from
-- the neck: the radius scales and the centre rises by the growth, so the bottom of the zone stays put. The scale is
-- clamped to MaxHeadScale here too, because the head stays inside the body capsule's reach only up to it (spec, for
-- heads up to CombatConfig.HeadOffset above the root; see nearestTarget).
local function headZone(target: Target, root: Vector3, seenAt: number): (Vector3?, number)
	local scaleAt = target.headScaleAt
	local scale = if scaleAt then scaleAt(seenAt) else nil
	if scale == nil then
		return nil, 0
	end
	if not (scale >= 1) then
		scale = 1 -- NaN or a shrink never makes the head smaller than normal
	end
	local radius = CombatConfig.HeadRadius * math.min(scale, CombatConfig.MaxHeadScale)
	local height = target.headOffset or CombatConfig.HeadOffset
	return root + Vector3.new(0, height + radius - CombatConfig.HeadRadius, 0), radius
end

-- The nearest target whose body capsule the segment pa-pb meets at time `seenAt`, as (fraction along the segment,
-- the target, its root then). The head zone isn't tested here: for heads up to CombatConfig.HeadOffset above the root
-- (#307: every skin in the game; not the blocky Rook, #274) even the biggest Melon Head stays inside the body
-- capsule's reach for every weapon (spec), so a shot that can reach the head always meets the body capsule too.
local function nearestTarget(
	shot: Shot,
	pa: Vector3,
	pb: Vector3,
	seenAt: number,
	targets: { Target }
): (number?, Target?, Vector3?)
	local reach = CombatConfig.HitboxRadius + shot.radius
	local bottom = Vector3.new(0, CombatConfig.HitboxAxisBottom, 0)
	local top = Vector3.new(0, CombatConfig.HitboxAxisTop, 0)
	local bestFraction: number? = nil
	local bestTarget: Target? = nil
	local bestRoot: Vector3? = nil
	for _, target in targets do
		if target.id ~= shot.attacker then
			local root = target.positionAt(seenAt)
			if root then
				local fraction = ProjectileMath.segmentCapsule(pa, pb, root + bottom, root + top, reach)
				if fraction and (bestFraction == nil or fraction < bestFraction) then
					bestFraction = fraction
					bestTarget = target
					bestRoot = root
				end
			end
		end
	end
	return bestFraction, bestTarget, bestRoot
end

-- Where along p0-p1 (0..1) the segment first enters the sphere, or nil if it never does.
local function sphereEntry(p0: Vector3, p1: Vector3, centre: Vector3, radius: number): number?
	local d = p1 - p0
	local m = p0 - centre
	local c = m:Dot(m) - radius * radius
	if c <= 0 then
		return 0 -- starts inside
	end
	local a = d:Dot(d)
	local b = m:Dot(d)
	local disc = b * b - a * c
	if a <= 1e-12 or disc < 0 then
		return nil
	end
	local s = (-b - math.sqrt(disc)) / a
	return if s >= 0 and s <= 1 then s else nil
end

-- Where along p0-p1 (0..1) the segment first enters an upright cylinder (axis through `axis`, from height yLow
-- to yHigh), or nil if it never does.
local function cylinderEntry(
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

-- Whether a shot that met a target at `contact` is a headshot (#114). The fat body capsule stops the shot before
-- its centre reaches the middle of the target, so this follows the centre on in a straight line from the
-- substep's start, across the whole target (the substep's chord: gravity bends it too little over a few studs to
-- matter). It is a headshot when that line enters the head zone before it enters the torso (an upright cylinder of
-- TorsoRadius from the capsule's bottom up to the neck, the head zone's bottom), and no wall stands between the
-- body hit and the head. So a shot rising through the collarbone into the head is a body shot, one falling through
-- the head into the chest is a headshot, and the capsule's fat reach can't put a headshot on a head behind a wall.
local function isHeadshot(
	shot: Shot,
	pa: Vector3,
	contact: Vector3,
	root: Vector3,
	head: Vector3?,
	headRadius: number,
	raycast: Raycast
): boolean
	if not head then
		return false
	end
	local along = contact - pa
	local direction = if along.Magnitude > 1e-6 then along.Unit else shot.velocity.Unit
	local across = 2 * (CombatConfig.HitboxRadius + shot.radius + headRadius)
	local p1 = contact + direction * across
	local headAt = sphereEntry(pa, p1, head, headRadius)
	if not headAt then
		return false
	end
	local neck = head.Y - headRadius -- the zone's bottom: Melon Head grows it up from there
	local torsoAt = cylinderEntry(pa, p1, root, CombatConfig.TorsoRadius, root.Y + CombatConfig.HitboxAxisBottom, neck)
	if torsoAt ~= nil and torsoAt < headAt then
		return false
	end
	-- Walls up to the contact were already cast with the projectile's radius; cast the rest, centre only.
	local entry = pa + (p1 - pa) * headAt
	local beyond = entry - contact
	if (entry - pa).Magnitude > (contact - pa).Magnitude and raycast(contact, beyond, 0) ~= nil then
		return false
	end
	return true
end

-- Advances `shot` to `toTime` in steps of at most SubstepSeconds. Returns the first thing it met (a target or a
-- wall, whichever comes first along the path), "Expired" once it has flown its full range, or nil if it's still
-- flying. A shot that returned a result is finished.
function ProjectileSim.step(shot: Shot, toTime: number, raycast: Raycast, targets: { Target }): Result?
	local t0 = shot.simTime
	local t1 = math.min(toTime, shot.endsAt)
	if t1 > t0 then
		local steps = math.max(1, math.ceil((t1 - t0) / CombatConfig.SubstepSeconds))
		for i = 1, steps do
			local a = t0 + (t1 - t0) * (i - 1) / steps
			local b = t0 + (t1 - t0) * i / steps
			local pa = positionAt(shot, a)
			local pb = positionAt(shot, b)
			local segment = pb - pa

			local wallFraction: number? = nil
			local wallHit = raycast(pa, segment, shot.radius)
			if wallHit and segment.Magnitude > 0 then
				wallFraction = (wallHit - pa).Magnitude / segment.Magnitude
			end

			local seenAt = (a + b) / 2 - shot.rewind
			local targetFraction, target, root = nearestTarget(shot, pa, pb, seenAt, targets)
			if targetFraction and target and root and (wallFraction == nil or targetFraction <= wallFraction) then
				shot.simTime = a + (b - a) * targetFraction
				local contact = pa + segment * targetFraction
				local head, headRadius = headZone(target, root, seenAt)
				return {
					kind = "Target",
					targetId = target.id,
					position = contact,
					time = shot.simTime,
					headshot = isHeadshot(shot, pa, contact, root, head, headRadius, raycast),
				}
			elseif wallHit and wallFraction then
				shot.simTime = a + (b - a) * wallFraction
				return { kind = "Wall", targetId = nil, position = wallHit, time = shot.simTime }
			end
		end
		shot.simTime = t1
	end
	if toTime >= shot.endsAt then
		return { kind = "Expired", targetId = nil, position = positionAt(shot, shot.endsAt), time = shot.endsAt }
	end
	return nil
end

return ProjectileSim
