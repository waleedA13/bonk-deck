--!strict
-- What an accepted shot hits (#4, #309). The server follows the shot's whole line at once, up to its range: walls come
-- from a world cast, and targets are checked where the shooter saw them, `rewind` seconds before the (clamped) fire
-- time, using the server's position history. The client never says what it hit. A hit counts where the shot first
-- touches the body, if nothing stands between the shot and the body's middle (`trace`). A target with a head also has a
-- head zone (#114) in the same rewound pose: a hit whose centre goes through it is a headshot. With Bouncy Bullets
-- (#206) the line turns off the first walls it meets and goes on with the range it has left.
-- The cast and the target positions are passed in, so the maths is unit tested without a map or players.
-- Spec: tests/unit/server/Combat/ProjectileSim.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ProjectileMath = require(ReplicatedStorage.Shared.Weapons.ProjectileMath)
local CombatConfig = require(script.Parent.CombatConfig)

local ProjectileSim = {}

export type Shot = {
	shotId: number,
	attacker: number,
	weaponId: string,
	origin: Vector3,
	direction: Vector3, -- unit
	radius: number,
	maxRange: number,
	startedAt: number, -- server time the shot left the muzzle (the clamped firedAt)
	rewind: number, -- how far in the past the shooter saw targets (ShotRules.targetRewind)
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

-- Casts the world from `from` along `displacement` with the shot's radius (the projectile's own size, so it can't slip
-- past a wall edge its body would touch; 0: a thin ray). Returns where the projectile's centre is when it first touches a
-- wall, that wall's normal (a unit vector) and the point on the wall it touches, or nil. No point: a map's unseen
-- barrier, where a shot leaves no mark and never turns off.
export type Raycast = (from: Vector3, displacement: Vector3, radius: number) -> (Vector3?, Vector3?, Vector3?)

-- #206: one turn off a wall.
export type Bounce = {
	position: Vector3, -- where the shot's centre was when it turned, just in front of the wall
	direction: Vector3, -- unit, where it flies next
	mark: Vector3, -- the point on the wall it touched
	normal: Vector3, -- the wall's, a unit vector
}

export type Result = {
	kind: "Target" | "Wall" | "Expired",
	targetId: number?,
	position: Vector3, -- where the shot's centre was when it ended
	normal: Vector3?, -- the wall's, only for "Wall"
	mark: Vector3?, -- the point on the wall it touched, only for "Wall"; nil for a map's unseen barrier
	headshot: boolean?, -- #114: for a "Target" result, whether the shot's centre went through the head zone
	bounces: { Bounce }?, -- #206: its turns, in order; nil for a shot that flew straight
}

-- A shot turns this many studs before it touches the wall, back along the way it came (known to be clear), because a
-- sphere cast skips a wall the sphere already touches where it starts. CombatService keeps a muzzle as far off one.
local BOUNCE_GAP = 0.05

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
-- heads up to CombatConfig.HeadOffset above the root; see `trace`).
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

-- Whether a shot that met a target at `contact` is a headshot (#114). The fat body capsule stops the shot before
-- its centre reaches the middle of the target, so this follows the centre on in a straight line across the whole
-- target. It is a headshot when that line enters the head zone before it enters the torso (an upright cylinder of
-- TorsoRadius from the capsule's bottom up to the neck, the head zone's bottom), and no wall stands between the
-- body hit and the head. So a shot rising through the collarbone into the head is a body shot, one falling through
-- the head into the chest is a headshot, and the capsule's fat reach can't put a headshot on a head behind a wall.
local function isHeadshot(
	shot: Shot,
	contact: Vector3,
	root: Vector3,
	head: Vector3?,
	headRadius: number,
	raycast: Raycast
): boolean
	if not head then
		return false
	end
	local from = shot.origin
	local to = contact + shot.direction * 2 * (CombatConfig.HitboxRadius + shot.radius + headRadius)
	local headAt = ProjectileMath.sphereEntry(from, to, head, headRadius)
	if not headAt then
		return false
	end
	local neck = head.Y - headRadius -- the zone's bottom: Melon Head grows it up from there
	local feet = root.Y + CombatConfig.HitboxAxisBottom
	local torsoAt = ProjectileMath.cylinderEntry(from, to, root, CombatConfig.TorsoRadius, feet, neck)
	if torsoAt ~= nil and torsoAt < headAt then
		return false
	end
	-- Walls up to the contact were already cast with the projectile's radius; cast the rest, centre only.
	local beyond = from:Lerp(to, headAt) - contact
	if beyond:Dot(shot.direction) > 0 and raycast(contact, beyond, 0) ~= nil then
		return false
	end
	return true
end

-- Follows the shot in a straight line (#309) and returns what ends it: the first target it touches, the wall, or "Expired"
-- at its full range. Every target is looked up once, at the moment the shooter saw it when they fired.
-- A target takes the hit when the shot touches its body capsule before it reaches the wall AND nothing stands between the
-- shot and the body's middle line where the two are nearest (at the wall, when the shot ends before that). The capsule is
-- wider than the body, so first touch alone would hit someone through a thin wall they stand against; the line to the
-- middle never meets a wall behind them. That line is cast from the middle outwards: a ray that starts on a wall's face
-- (a shooter pressed against it) can miss that wall, and a middle that dips into a step still counts as in the open.
-- A target that fails lets the shot go on to the next one.
-- The head zone isn't tested for reach: for heads up to CombatConfig.HeadOffset above the root (#307: every skin in the
-- game; not the blocky Rook, #274) even the biggest Melon Head stays inside the body capsule's reach for every weapon
-- (spec), so a shot that can reach the head always meets the body capsule too.
local function straight(shot: Shot, raycast: Raycast, targets: { Target }): Result
	local from = shot.origin
	local wall, normal, mark = raycast(from, shot.direction * shot.maxRange, shot.radius)
	local to = wall or from + shot.direction * shot.maxRange

	local seenAt = shot.startedAt - shot.rewind
	local reach = CombatConfig.HitboxRadius + shot.radius
	local first: number? = nil
	local hit: Target? = nil
	local hitRoot = Vector3.zero
	for _, target in targets do
		local root = if target.id ~= shot.attacker then target.positionAt(seenAt) else nil
		if root then
			local bottom = root + Vector3.new(0, CombatConfig.HitboxAxisBottom, 0)
			local top = root + Vector3.new(0, CombatConfig.HitboxAxisTop, 0)
			local touch = ProjectileMath.capsuleEntry(from, to, bottom, top, reach)
			if touch and (first == nil or touch < first) then
				local passes, middle = ProjectileMath.closestPoints(from, to, bottom, top)
				if raycast(middle, passes - middle, 0) == nil then
					first, hit, hitRoot = touch, target, root
				end
			end
		end
	end

	if first and hit then
		local contact = from:Lerp(to, first)
		local head, headRadius = headZone(hit, hitRoot, seenAt)
		return {
			kind = "Target",
			targetId = hit.id,
			position = contact,
			headshot = isHeadshot(shot, contact, hitRoot, head, headRadius, raycast),
		}
	elseif wall then
		return { kind = "Wall", position = wall, normal = normal, mark = mark }
	end
	return { kind = "Expired", position = to }
end

-- Follows the whole shot and returns what ends it. It turns off up to `wallBounces` walls (#206; nil: none), as light off a
-- mirror, and never flies further than its range in all. Each stretch hits as a shot of its own would (`straight`), so
-- never its shooter, and a headshot counts by the way it flies there.
function ProjectileSim.trace(shot: Shot, raycast: Raycast, targets: { Target }, wallBounces: number?): Result
	local leg = shot
	local bounces: { Bounce } = {}
	while true do
		local result = straight(leg, raycast, targets)
		local normal, mark = result.normal, result.mark
		local direction = leg.direction
		-- A surface it isn't flying into would send it on into the wall, so it ends there.
		if #bounces >= (wallBounces or 0) or not normal or not mark or direction:Dot(normal) >= 0 then
			result.bounces = if #bounces > 0 then bounces else nil
			return result
		end
		local flown = math.max((result.position - leg.origin).Magnitude - BOUNCE_GAP, 0)
		leg = table.clone(leg)
		leg.origin += direction * flown
		leg.direction = (direction - 2 * direction:Dot(normal) * normal).Unit
		leg.maxRange -= flown
		table.insert(bounces, { position = leg.origin, direction = leg.direction, mark = mark, normal = normal })
	end
end

return ProjectileSim
