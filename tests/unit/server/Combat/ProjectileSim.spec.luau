--!strict
-- The server's projectile simulation (#4). The server simulates every accepted shot from its (clamped) fire time,
-- checks walls with a cast and checks targets where the shooter saw them (rewound), so no client ever claims a hit.
-- The world cast and the target positions are passed in, so these tests need no map and no players.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CombatConfig = require(ServerScriptService.Server.Combat.CombatConfig)
local ProjectileSim = require(ServerScriptService.Server.Combat.ProjectileSim)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local SPEED = 100
local RANGE = 100

-- A shot from (0, 0, 0) along -Z at SPEED, fired at t = 10, seeing targets `rewind` seconds in the past.
local function shot(rewind: number?): ProjectileSim.Shot
	return ProjectileSim.newShot({
		shotId = 1,
		attacker = 1,
		weaponId = "ChickenBlaster",
		origin = Vector3.zero,
		direction = Vector3.new(0, 0, -1),
		speed = SPEED,
		gravity = 0,
		radius = 0.5,
		maxRange = RANGE,
		startedAt = 10,
		rewind = rewind or 0,
	})
end

-- World casts take the projectile's radius (a spherecast in the game), so a fat chicken can't slip past an edge.
local function noWalls(_from: Vector3, _displacement: Vector3, _radius: number): Vector3?
	return nil
end

-- A wall across the path at z = wallZ.
local function wallAt(wallZ: number)
	return function(from: Vector3, displacement: Vector3, _radius: number): Vector3?
		local to = from + displacement
		if from.Z > wallZ and to.Z <= wallZ then
			local fraction = (from.Z - wallZ) / (from.Z - to.Z)
			return from + displacement * fraction
		end
		return nil
	end
end

-- A target standing still at `position`.
local function standing(id: number, position: Vector3): ProjectileSim.Target
	return {
		id = id,
		positionAt = function(_t: number): Vector3?
			return position
		end,
	}
end

describe("ProjectileSim.step", function()
	it("flies without hitting anything until the step time", function()
		local s = shot()
		expect(ProjectileSim.step(s, 10.1, noWalls, {})).toBe(nil)
		expect(s.simTime).toBe(10.1)
	end)

	it("hits a target in its path and reports who, where and when", function()
		local s = shot()
		local result = ProjectileSim.step(s, 10.5, noWalls, { standing(2, Vector3.new(0, 0, -20)) })
		assert(result and result.kind == "Target", "expected a target hit")
		expect(result.targetId).toBe(2)
		-- Contact is about a hitbox radius plus the projectile radius in front of the target's axis.
		expect(math.abs(result.position.Z + 20) <= CombatConfig.HitboxRadius + 0.5 + 0.1).toBe(true)
		expect(math.abs(result.time - 10.2) < 0.05).toBe(true)
	end)

	it("never hits the shooter", function()
		local s = shot()
		expect(ProjectileSim.step(s, 10.05, noWalls, { standing(1, Vector3.new(0, 0, -2)) })).toBe(nil)
	end)

	it("stops at a wall in front of the target", function()
		local s = shot()
		local result = ProjectileSim.step(s, 10.5, wallAt(-10), { standing(2, Vector3.new(0, 0, -20)) })
		assert(result and result.kind == "Wall", "expected a wall hit")
		expect(math.abs(result.position.Z + 10) < 1e-3).toBe(true)
	end)

	it("casts walls with the projectile's own radius", function()
		local s = shot()
		local radii = {}
		local function spy(_from: Vector3, _displacement: Vector3, radius: number): Vector3?
			table.insert(radii, radius)
			return nil
		end
		ProjectileSim.step(s, 10.05, spy, {})
		expect(#radii > 0).toBe(true)
		for _, radius in radii do
			expect(radius).toBe(0.5)
		end
	end)

	it("hits the target in front of a wall", function()
		local s = shot()
		local result = ProjectileSim.step(s, 10.5, wallAt(-30), { standing(2, Vector3.new(0, 0, -20)) })
		assert(result and result.kind == "Target", "expected a target hit")
	end)

	it("expires at its maximum range (range check)", function()
		local s = shot()
		local beyond = standing(2, Vector3.new(0, 0, -(RANGE + 10)))
		expect(ProjectileSim.step(s, 10.5, noWalls, { beyond })).toBe(nil)
		local result = ProjectileSim.step(s, 12, noWalls, { beyond })
		assert(result, "expected the shot to expire")
		expect(result.kind).toBe("Expired")
	end)

	it("checks targets where the shooter saw them, not where they are now (rewind)", function()
		-- The target crosses the lane: at t < 10.1 it stands in it, after that it has moved 5 studs aside.
		local crossing: ProjectileSim.Target = {
			id = 2,
			positionAt = function(t: number): Vector3?
				return if t < 10.1 then Vector3.new(0, 0, -20) else Vector3.new(5, 0, -20)
			end,
		}
		-- The shot reaches z = -20 at about t = 10.2. Seen with no rewind, the target has moved on.
		expect(ProjectileSim.step(shot(0), 10.5, noWalls, { crossing })).toBe(nil)
		-- The shooter saw everything 0.15 s late, so on its screen the chicken met the target.
		local result = ProjectileSim.step(shot(0.15), 10.5, noWalls, { crossing })
		assert(result and result.kind == "Target", "expected a rewound hit")
	end)

	it("ignores a target with no history at that time", function()
		local unknown: ProjectileSim.Target = {
			id = 2,
			positionAt = function(_t: number): Vector3?
				return nil
			end,
		}
		expect(ProjectileSim.step(shot(), 10.5, noWalls, { unknown })).toBe(nil)
	end)

	it("catches a backdated shot up in small steps, so a moving target is met where it was", function()
		-- Starts 0.3 s in the past (the clamped firedAt), stepped once to now.
		local s = shot()
		local runner: ProjectileSim.Target = {
			id = 2,
			-- In the lane only between t = 10.17 and 10.21, when the chicken gets there. One long segment
			-- checked at its midpoint (t = 10.15) would miss.
			positionAt = function(t: number): Vector3?
				return if t >= 10.17 and t <= 10.21 then Vector3.new(0, 0, -20) else Vector3.new(20, 0, -20)
			end,
		}
		local result = ProjectileSim.step(s, 10.3, noWalls, { runner })
		assert(result and result.kind == "Target", "expected the catch-up to meet the runner")
	end)
end)

-- #114: a head zone, a sphere HeadOffset above the root, judged in the same rewound pose as the body capsule. A shot
-- is a headshot when its centre passes through the zone while it crosses the target (the projectile's own radius
-- doesn't count, or a fat chicken would turn chest shots into headshots). Melon Head grows the zone up from the neck
-- by a scale kept with each pose; the body capsule never changes.
local HEAD = CombatConfig.HeadOffset
local HEAD_R = CombatConfig.HeadRadius

-- A target with a head standing still at `position`; `scaleAt` gives its head scale at a time (1 when nil).
-- `headOffset` is its head's height above the root (nil: the default body's).
local function headed(
	id: number,
	position: Vector3,
	scaleAt: ((t: number) -> number?)?,
	headOffset: number?
): ProjectileSim.Target
	return {
		id = id,
		headOffset = headOffset,
		positionAt = function(_t: number): Vector3?
			return position
		end,
		headScaleAt = scaleAt or function(_t: number): number?
			return 1
		end,
	}
end

local WeaponConfig = require(game:GetService("ReplicatedStorage").Shared.Weapons.WeaponConfig)

-- A shot from `origin` towards `aim`, fired at t = 10 (for shots rising or falling at a target).
local function aimed(origin: Vector3, aim: Vector3): ProjectileSim.Shot
	return ProjectileSim.newShot({
		shotId = 1,
		attacker = 1,
		weaponId = "ChickenBlaster",
		origin = origin,
		direction = (aim - origin).Unit,
		speed = SPEED,
		gravity = 0,
		radius = 0.5,
		maxRange = RANGE,
		startedAt = 10,
		rewind = 0,
	})
end

local function scale(s: number): (t: number) -> number
	return function(_t: number): number
		return s
	end
end

-- The shot flies along y = 0, so a root at y = -h puts the shot h studs above that root.
local function stepAt(height: number, target: (Vector3) -> ProjectileSim.Target, rewind: number?): ProjectileSim.Result?
	return ProjectileSim.step(shot(rewind), 10.5, noWalls, { target(Vector3.new(0, -height, -20)) })
end

describe("ProjectileSim.step: headshots (#114)", function()
	it("marks a hit whose centre goes through the head zone as a headshot", function()
		local result = stepAt(HEAD, function(p)
			return headed(2, p)
		end)
		assert(result and result.kind == "Target", "expected a hit")
		expect(result.headshot).toBe(true)
	end)

	it("doesn't mark a chest hit as a headshot", function()
		local result = stepAt(0, function(p)
			return headed(2, p)
		end)
		assert(result and result.kind == "Target", "expected a hit")
		expect(result.headshot).toBe(false)
	end)

	it("doesn't count a fat projectile whose edge only grazes the head", function()
		-- The centre passes 0.25 studs outside the head zone, closer than the 0.5-stud projectile radius.
		local result = stepAt(HEAD + HEAD_R + 0.25, function(p)
			return headed(2, p)
		end)
		assert(result and result.kind == "Target", "expected a body hit")
		expect(result.headshot).toBe(false)
	end)

	it("never gives a headshot on a target with no head", function()
		local result = stepAt(HEAD, function(p)
			return standing(2, p)
		end)
		assert(result and result.kind == "Target", "expected a hit")
		expect(result.headshot).toBe(false)
	end)

	it("Melon Head: a shot above a normal head but inside the 2x zone is a headshot", function()
		local above = HEAD + 1.5 * HEAD_R -- outside the normal zone (radius 1), inside the 2x one grown from the neck
		local normal = stepAt(above, function(p)
			return headed(2, p, scale(1))
		end)
		assert(normal and normal.kind == "Target", "expected a body hit on a normal head")
		expect(normal.headshot).toBe(false)

		local melon = stepAt(above, function(p)
			return headed(2, p, scale(2))
		end)
		assert(melon and melon.kind == "Target", "expected a hit on a melon head")
		expect(melon.headshot).toBe(true)
	end)

	it("Melon Head doesn't make the body capsule any bigger", function()
		local reach = CombatConfig.HitboxRadius + 0.5
		local beside = headed(2, Vector3.new(reach + 0.1, 0, -20), scale(2))
		expect(ProjectileSim.step(shot(), 10.5, noWalls, { beside })).toBe(nil)
	end)

	it("doesn't count a shot rising through the collarbone into the head (it went through the chest first)", function()
		-- Rises at about 31 degrees to a point just under the head zone; its line passes inside the head radius.
		local root = Vector3.new(0, 0, -20)
		local collarbone = root + Vector3.new(0, HEAD - HEAD_R - 0.05, 0)
		local s = aimed(collarbone + Vector3.new(0, -12, 20), collarbone)
		local result = ProjectileSim.step(s, 10.5, noWalls, { headed(2, root) })
		assert(result and result.kind == "Target", "expected a hit")
		expect(result.headshot).toBe(false)
	end)

	it("counts a shot rising steeply (35 degrees) straight at the head as a headshot", function()
		-- A target jumping just above the shooter: the line clears the chest, which is only about a stud deep.
		local root = Vector3.new(0, 0, -20)
		local head = root + Vector3.new(0, HEAD, 0)
		local s = aimed(head + Vector3.new(0, -20 * math.tan(math.rad(35)), 20), head)
		local result = ProjectileSim.step(s, 10.5, noWalls, { headed(2, root) })
		assert(result and result.kind == "Target", "expected a hit")
		expect(result.headshot).toBe(true)
	end)

	it("doesn't give a headshot through a wall between the body hit and the head", function()
		-- The body capsule's fat reach meets the shot at z = -18.33, just short of a wall at z = -19; the head
		-- behind the wall starts at z = -19.4.
		local result = ProjectileSim.step(shot(), 10.5, wallAt(-19), { headed(2, Vector3.new(0, -HEAD, -20)) })
		assert(result and result.kind == "Target", "expected the body hit in front of the wall")
		expect(result.headshot).toBe(false)
	end)

	it("counts a shot falling through the head into the chest as a headshot", function()
		local root = Vector3.new(0, 0, -20)
		local head = root + Vector3.new(0, HEAD, 0)
		local s = aimed(head + Vector3.new(0, 12, 20), head)
		local result = ProjectileSim.step(s, 10.5, noWalls, { headed(2, root) })
		assert(result and result.kind == "Target", "expected a hit")
		expect(result.headshot).toBe(true)
	end)

	it("gives no headshot when the target's head is gone by the time of the hit (headScaleAt says nil)", function()
		local result = stepAt(HEAD, function(p)
			return headed(2, p, function(_t: number): number?
				return nil
			end)
		end)
		assert(result and result.kind == "Target", "expected a hit")
		expect(result.headshot).toBe(false)
	end)

	it("keeps the biggest Melon Head inside every weapon's body reach, so the head never adds reach", function()
		-- The sim only checks the head of a target the body capsule already met. If a #26 retune breaks this,
		-- the head needs its own reach test again.
		local maxScale = CombatConfig.MaxHeadScale
		local radius = HEAD_R * maxScale
		local centre = HEAD + HEAD_R * (maxScale - 1)
		local overTop = math.max(0, centre - CombatConfig.HitboxAxisTop)
		for id, weapon in WeaponConfig.Weapons do
			local reach = CombatConfig.HitboxRadius + weapon.projectileRadius
			expect(`{id}: {overTop + radius <= reach}`).toBe(`{id}: true`)
		end
	end)

	it("uses the head size from when the shooter saw the target, not when the shot is judged", function()
		-- Melon Head ends at t = 10.15. The shot reaches the target at about t = 10.2.
		local function endsAt1015(t: number): number
			return if t < 10.15 then 2 else 1
		end
		local above = HEAD + 1.5 * HEAD_R
		local function target(p: Vector3): ProjectileSim.Target
			return headed(2, p, endsAt1015)
		end

		local seenDuring = stepAt(above, target, 0.1) -- the shooter saw the target at about t = 10.1
		assert(seenDuring and seenDuring.kind == "Target", "expected a hit")
		expect(seenDuring.headshot).toBe(true)

		local seenAfter = stepAt(above, target, 0)
		assert(seenAfter and seenAfter.kind == "Target", "expected a hit")
		expect(seenAfter.headshot).toBe(false)
	end)
end)

-- #307: the head zone sits at each body's own head height; its size is the same for all. Heights are studs above the
-- root, measured in Studio on ReplicatedStorage.Skins and the bots' body (2026-12-25): the Head part's bottom, centre
-- and top, and the middle of the UpperTorso.
local BODIES: { [string]: { bottom: number, centre: number, top: number, chest: number } } = {
	SirYapsalot = { bottom = 0.33, centre = 1.04, top = 1.74, chest = -0.70 },
	Iris = { bottom = 0.32, centre = 1.03, top = 1.73, chest = -0.70 },
	Rook = { bottom = 0.32, centre = 1.05, top = 1.77, chest = -0.70 },
	Gilt = { bottom = 0.32, centre = 0.93, top = 1.55, chest = -0.70 },
	Forge = { bottom = 0.32, centre = 0.94, top = 1.56, chest = -0.70 },
	LilRizzler = { bottom = 0.19, centre = 0.92, top = 1.64, chest = -0.19 },
	CapyBaraBa = { bottom = -0.02, centre = 0.75, top = 1.52, chest = -0.18 },
	BlockyRook = { bottom = 1.51, centre = 2.11, top = 2.71, chest = 0.20 }, -- #274, not in the game yet
	Bot = { bottom = 1.09, centre = 1.67, top = 2.25, chest = 0.20 },
}

describe("ProjectileSim.step: a head zone at each body's own height (#307)", function()
	local function headshotAt(height: number, headOffset: number?, s: number?): string
		local result = stepAt(height, function(p)
			return headed(2, p, scale(s or 1), headOffset)
		end)
		return if result and result.kind == "Target" then tostring(result.headshot) else "miss"
	end

	it("gives a headshot at the middle of every body's head, and none at the middle of its chest", function()
		for name, body in BODIES do
			expect(`{name} head {headshotAt(body.centre, body.centre)}`).toBe(`{name} head true`)
			expect(`{name} chest {headshotAt(body.chest, body.centre)}`).toBe(`{name} chest false`)
		end
	end)

	it("gives no headshot through the air over a body's head", function()
		for name, body in BODIES do
			expect(`{name} {headshotAt(body.top + 0.05, body.centre)}`).toBe(`{name} false`)
		end
	end)

	it("keeps the zone the same size at every height", function()
		for name, body in BODIES do
			local edges = {}
			for _, off in { -HEAD_R - 0.02, -HEAD_R + 0.02, HEAD_R - 0.02, HEAD_R + 0.02 } do
				table.insert(edges, headshotAt(body.centre + off, body.centre))
			end
			expect(`{name} {table.concat(edges, " ")}`).toBe(`{name} false true true false`)
		end
	end)

	it("puts the neck under the lower head: a shot rising through a skin's collarbone is a body shot", function()
		local root = Vector3.new(0, 0, -20)
		local collarbone = root + Vector3.new(0, BODIES.CapyBaraBa.centre - HEAD_R - 0.05, 0)
		local s = aimed(collarbone + Vector3.new(0, -12, 20), collarbone)
		local target = headed(2, root, nil, BODIES.CapyBaraBa.centre)
		local result = ProjectileSim.step(s, 10.5, noWalls, { target })
		assert(result and result.kind == "Target", "expected a hit")
		expect(result.headshot).toBe(false)
	end)

	it("counts a steep shot (35 degrees) straight at a low head: the torso ends at that head's own neck", function()
		local root = Vector3.new(0, 0, -20)
		local head = root + Vector3.new(0, BODIES.CapyBaraBa.centre, 0)
		local s = aimed(head + Vector3.new(0, -20 * math.tan(math.rad(35)), 20), head)
		local target = headed(2, root, nil, BODIES.CapyBaraBa.centre)
		local result = ProjectileSim.step(s, 10.5, noWalls, { target })
		assert(result and result.kind == "Target", "expected a hit")
		expect(result.headshot).toBe(true)
	end)

	it("Melon Head grows a low head up from its own neck", function()
		local low = BODIES.CapyBaraBa.centre
		expect(headshotAt(low + 1.5 * HEAD_R, low, 1)).toBe("false")
		expect(headshotAt(low + 1.5 * HEAD_R, low, 2)).toBe("true")
		expect(headshotAt(low - HEAD_R - 0.05, low, 2)).toBe("false") -- the neck stays where it was
	end)
end)

describe("ProjectileSim.headOffset (#307)", function()
	it("is the measured height of the skin's head", function()
		expect(ProjectileSim.headOffset(0.75)).toBe(0.75)
		expect(ProjectileSim.headOffset(2.11)).toBe(2.11)
	end)

	it("is the default body's when the head can't be measured", function()
		expect(ProjectileSim.headOffset(nil)).toBe(CombatConfig.HeadOffset)
		expect(ProjectileSim.headOffset(0 / 0)).toBe(CombatConfig.HeadOffset)
		expect(ProjectileSim.headOffset(math.huge)).toBe(CombatConfig.HeadOffset)
	end)

	it("keeps the zone inside the body capsule, above the root's centre", function()
		expect(ProjectileSim.headOffset(-3)).toBe(CombatConfig.MinHeadOffset)
		expect(ProjectileSim.headOffset(9)).toBe(CombatConfig.MaxHeadOffset)
		expect(CombatConfig.MinHeadOffset - CombatConfig.HeadRadius).toBeGreaterThanOrEqual(0)
		expect(CombatConfig.MaxHeadOffset + CombatConfig.HeadRadius).toBeLessThanOrEqual(
			CombatConfig.HitboxAxisTop + CombatConfig.HitboxRadius
		)
	end)
end)

return nil
