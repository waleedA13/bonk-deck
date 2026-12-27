--!strict
-- Projectile maths (#4, #309): where a straight shot first touches a body, and how close it passes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ProjectileMath = require(ReplicatedStorage.Shared.Weapons.ProjectileMath)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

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

-- #309: a shot is one long line, so a hit counts where it first touches the body, not where it passes closest.
describe("ProjectileMath.capsuleEntry", function()
	local bottom = Vector3.new(0, -1, -10)
	local top = Vector3.new(0, 1, -10)

	it("says where the line first touches the side: the radius before the axis", function()
		local fraction = ProjectileMath.capsuleEntry(Vector3.zero, Vector3.new(0, 0, -20), bottom, top, 1)
		assert(fraction, "expected a hit")
		expect(fraction).toBeCloseTo(0.45, 4)
	end)

	it("touches the round top and bottom", function()
		local down = ProjectileMath.capsuleEntry(Vector3.new(0, 10, -10), Vector3.new(0, -10, -10), bottom, top, 1)
		assert(down, "expected a hit from above")
		expect(down).toBeCloseTo(0.4, 4) -- at y = 2, the radius over the axis
		local up = ProjectileMath.capsuleEntry(Vector3.new(0, -10, -10), Vector3.new(0, 10, -10), bottom, top, 1)
		assert(up, "expected a hit from below")
		expect(up).toBeCloseTo(0.4, 4)
		-- 0.6 over the axis end, the round top is only 0.8 deep.
		local over = ProjectileMath.capsuleEntry(Vector3.new(0, 1.6, 0), Vector3.new(0, 1.6, -20), bottom, top, 1)
		assert(over, "expected a hit on the round top")
		expect(over).toBeCloseTo((10 - 0.8) / 20, 4)
	end)

	it("misses just past the radius, beside it and over it", function()
		local function passes(offset: Vector3): boolean
			return ProjectileMath.capsuleEntry(offset, offset + Vector3.new(0, 0, -20), bottom, top, 1) == nil
		end
		expect(passes(Vector3.new(0.99, 0, 0))).toBe(false)
		expect(passes(Vector3.new(1.01, 0, 0))).toBe(true)
		expect(passes(Vector3.new(0, 1.99, 0))).toBe(false)
		expect(passes(Vector3.new(0, 2.01, 0))).toBe(true)
	end)

	it("is 0 when the line starts inside", function()
		expect(ProjectileMath.capsuleEntry(Vector3.new(0.5, 0, -10), Vector3.new(0, 0, -20), bottom, top, 1)).toBe(0)
		expect(ProjectileMath.capsuleEntry(Vector3.new(0, 1.5, -10), Vector3.new(0, 9, -10), bottom, top, 1)).toBe(0)
	end)

	it("misses a body the line is too short to reach, or that is behind its start", function()
		expect(ProjectileMath.capsuleEntry(Vector3.zero, Vector3.new(0, 0, -8.9), bottom, top, 1)).toBe(nil)
		expect(ProjectileMath.capsuleEntry(Vector3.zero, Vector3.new(0, 0, 20), bottom, top, 1)).toBe(nil)
	end)

	it("works for a line with no length", function()
		expect(ProjectileMath.capsuleEntry(Vector3.zero, Vector3.zero, bottom, top, 1)).toBe(nil)
		expect(ProjectileMath.capsuleEntry(Vector3.new(0, 0, -10), Vector3.new(0, 0, -10), bottom, top, 1)).toBe(0)
	end)

	it("is as exact at 200 studs as up close, in any direction", function()
		for _, yaw in { 0, 23, 45, 71, 90 } do
			local forward = CFrame.Angles(0, math.rad(yaw), 0).LookVector
			local side = Vector3.new(-forward.Z, 0, forward.X)
			local origin = Vector3.new(3000, 50, -400)
			for _, height in { 0, 1.5 } do
				local root = origin + forward * 200 - Vector3.new(0, height, 0)
				local reach = if height > 1 then math.sqrt(1 - 0.25) else 1 -- 0.5 up the round top
				local seen = {}
				for _, off in { reach - 0.01, reach + 0.01 } do
					local entry = ProjectileMath.capsuleEntry(
						origin + side * off,
						origin + side * off + forward * 220,
						root - Vector3.new(0, 1, 0),
						root + Vector3.new(0, 1, 0),
						1
					)
					table.insert(seen, tostring(entry ~= nil))
				end
				expect(`{yaw} deg, {height} up: {table.concat(seen, " ")}`).toBe(`{yaw} deg, {height} up: true false`)
			end
		end
	end)
end)

describe("ProjectileMath.closestPoints", function()
	it("gives the nearest point on each of two lines", function()
		local onLine, onAxis = ProjectileMath.closestPoints(
			Vector3.new(1, 0.5, 0),
			Vector3.new(1, 0.5, -20),
			Vector3.new(0, -1, -10),
			Vector3.new(0, 1, -10)
		)
		expect((onLine - Vector3.new(1, 0.5, -10)).Magnitude < 1e-4).toBe(true)
		expect((onAxis - Vector3.new(0, 0.5, -10)).Magnitude < 1e-4).toBe(true)
	end)

	it("stays on both lines past their ends", function()
		local onLine, onAxis = ProjectileMath.closestPoints(
			Vector3.new(0, 5, 0),
			Vector3.new(0, 5, -8),
			Vector3.new(0, -1, -10),
			Vector3.new(0, 1, -10)
		)
		expect((onLine - Vector3.new(0, 5, -8)).Magnitude < 1e-4).toBe(true)
		expect((onAxis - Vector3.new(0, 1, -10)).Magnitude < 1e-4).toBe(true)
	end)
end)

return nil
