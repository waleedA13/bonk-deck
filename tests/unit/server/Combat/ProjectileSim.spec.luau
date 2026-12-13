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

return nil
