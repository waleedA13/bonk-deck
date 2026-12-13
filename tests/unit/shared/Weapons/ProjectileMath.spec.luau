--!strict
-- Projectile maths shared by server and client (#4): closed-form motion and the segment-versus-capsule test.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ProjectileMath = require(ReplicatedStorage.Shared.Weapons.ProjectileMath)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function near(a: Vector3, b: Vector3): boolean
	return (a - b).Magnitude < 1e-4
end

describe("ProjectileMath.positionAt", function()
	it("moves in a straight line with no gravity", function()
		local p = ProjectileMath.positionAt(Vector3.new(1, 2, 3), Vector3.new(0, 0, -100), 0, 0.5)
		expect(near(p, Vector3.new(1, 2, -47))).toBe(true)
	end)

	it("drops by half g t squared", function()
		local p = ProjectileMath.positionAt(Vector3.zero, Vector3.new(10, 0, 0), 20, 1)
		expect(near(p, Vector3.new(10, -10, 0))).toBe(true)
	end)
end)

describe("ProjectileMath.segmentCapsule", function()
	local axisA = Vector3.new(0, -1, -10)
	local axisB = Vector3.new(0, 1, -10)

	it("hits a capsule the segment passes through and says where along the segment", function()
		local fraction = ProjectileMath.segmentCapsule(Vector3.new(0, 0, 0), Vector3.new(0, 0, -20), axisA, axisB, 1)
		assert(fraction, "expected a hit")
		expect(fraction).toBeCloseTo(0.5, 3)
	end)

	it("hits when the segment only grazes the radius", function()
		local fraction =
			ProjectileMath.segmentCapsule(Vector3.new(0.9, 0, 0), Vector3.new(0.9, 0, -20), axisA, axisB, 1)
		expect(fraction).never.toBe(nil)
	end)

	it("misses a capsule off to the side, above, or out of the segment's reach", function()
		expect(ProjectileMath.segmentCapsule(Vector3.new(1.1, 0, 0), Vector3.new(1.1, 0, -20), axisA, axisB, 1)).toBe(
			nil
		)
		expect(ProjectileMath.segmentCapsule(Vector3.new(0, 2.5, 0), Vector3.new(0, 2.5, -20), axisA, axisB, 1)).toBe(
			nil
		)
		expect(ProjectileMath.segmentCapsule(Vector3.new(0, 0, 0), Vector3.new(0, 0, -5), axisA, axisB, 1)).toBe(nil)
	end)

	it("works for a zero-length segment (a point)", function()
		expect(ProjectileMath.segmentCapsule(Vector3.new(0, 0, -10), Vector3.new(0, 0, -10), axisA, axisB, 1)).toBe(0)
	end)
end)

return nil
