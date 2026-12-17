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
	-- #114: the target's head scale at server time t (1: a normal head, more under Melon Head). nil: the target
	-- has no head zone (a model with no Head part), so it can't take a headshot.
	headScaleAt: ((t: number) -> number)?,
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

-- A target's head zone at time `seenAt` as (centre, radius), or nil when it has none. Melon Head grows it up from
-- the neck: the radius scales and the centre rises by the growth, so the bottom of the zone stays put.
local function headZone(target: Target, root: Vector3, seenAt: number): (Vector3?, number)
	local scaleAt = target.headScaleAt
	if not scaleAt then
		return nil, 0
	end
	local scale = scaleAt(seenAt) -- CombatService.setHeadScale keeps it finite and within 1..MaxHeadScale
	if not (scale >= 1) then
		scale = 1 -- NaN or a shrink never makes the head smaller than normal
	end
	local radius = CombatConfig.HeadRadius * scale
	return root + Vector3.new(0, CombatConfig.HeadOffset + radius - CombatConfig.HeadRadius, 0), radius
end

-- The nearest target the segment pa-pb meets at time `seenAt`, as (fraction along the segment, target id, its head
-- zone's centre and radius). A target is met by its body capsule (with the projectile's radius) or by its head
-- zone (centre only); the head only adds reach where Melon Head grows it past the capsule.
local function nearestTarget(
	shot: Shot,
	pa: Vector3,
	pb: Vector3,
	seenAt: number,
	targets: { Target }
): (number?, number?, Vector3?, number)
	local reach = CombatConfig.HitboxRadius + shot.radius
	local bottom = Vector3.new(0, CombatConfig.HitboxAxisBottom, 0)
	local top = Vector3.new(0, CombatConfig.HitboxAxisTop, 0)
	local bestFraction: number? = nil
	local bestId: number? = nil
	local bestHead: Vector3? = nil
	local bestHeadRadius = 0
	for _, target in targets do
		if target.id ~= shot.attacker then
			local root = target.positionAt(seenAt)
			if root then
				local fraction = ProjectileMath.segmentCapsule(pa, pb, root + bottom, root + top, reach)
				local head, headRadius = headZone(target, root, seenAt)
				if head then
					local headFraction = ProjectileMath.segmentCapsule(pa, pb, head, head, headRadius)
					if headFraction and (fraction == nil or headFraction < fraction) then
						fraction = headFraction
					end
				end
				if fraction and (bestFraction == nil or fraction < bestFraction) then
					bestFraction = fraction
					bestId = target.id
					bestHead = head
					bestHeadRadius = headRadius
				end
			end
		end
	end
	return bestFraction, bestId, bestHead, bestHeadRadius
end

-- Whether a shot that met a target at `contact` goes through its head zone (#114). The fat body capsule stops the
-- shot before its centre reaches the middle of the target, so this follows the centre on in a straight line from
-- the substep's start, across the whole target, and asks whether it passes through the head zone.
local function throughHead(shot: Shot, pa: Vector3, contact: Vector3, head: Vector3?, headRadius: number): boolean
	if not head then
		return false
	end
	local along = contact - pa
	local direction = if along.Magnitude > 1e-6 then along.Unit else shot.velocity.Unit
	local across = 2 * (CombatConfig.HitboxRadius + shot.radius + headRadius)
	return ProjectileMath.segmentCapsule(pa, contact + direction * across, head, head, headRadius) ~= nil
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

			local targetFraction, targetId, head, headRadius =
				nearestTarget(shot, pa, pb, (a + b) / 2 - shot.rewind, targets)
			if targetFraction and (wallFraction == nil or targetFraction <= wallFraction) then
				shot.simTime = a + (b - a) * targetFraction
				local contact = pa + segment * targetFraction
				return {
					kind = "Target",
					targetId = targetId,
					position = contact,
					time = shot.simTime,
					headshot = throughHead(shot, pa, contact, head, headRadius),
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
