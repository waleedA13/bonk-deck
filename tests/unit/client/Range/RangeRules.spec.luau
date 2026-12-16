--!strict
-- The Practice Range's pure rules (#24): hits, the strafing dummy, the slow lob, the dodge, stats and the timed test.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local RangeRules = require(StarterPlayer.StarterPlayerScripts.Client.Range.RangeRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("RangeRules.rayDistance", function()
	local origin = Vector3.zero
	local forward = -Vector3.zAxis

	it("gives the distance along the shot when it passes within the radius", function()
		expect(RangeRules.rayDistance(origin, forward, Vector3.new(0, 0, -10), 1)).toBeCloseTo(10)
		expect(RangeRules.rayDistance(origin, forward, Vector3.new(0.9, 0, -10), 1)).toBeCloseTo(10)
	end)

	it("misses beside, behind, out of range, and with no direction", function()
		expect(RangeRules.rayDistance(origin, forward, Vector3.new(1.5, 0, -10), 1)).toBe(nil)
		expect(RangeRules.rayDistance(origin, forward, Vector3.new(0, 0, 10), 1)).toBe(nil)
		expect(RangeRules.rayDistance(origin, forward, Vector3.new(0, 0, -(RangeRules.HIT_RANGE + 5)), 1)).toBe(nil)
		expect(RangeRules.rayDistance(origin, Vector3.zero, Vector3.new(0, 0, -10), 1)).toBe(nil)
	end)
end)

describe("RangeRules.arrivalSeconds", function()
	it("gives the flight time to the point on the shot nearest the target", function()
		local origin, forward = Vector3.zero, -Vector3.zAxis
		expect(RangeRules.arrivalSeconds(origin, forward, Vector3.new(3, 0, -60), 120)).toBeCloseTo(0.5)
	end)

	it("never schedules a target behind the shooter, past range, or with no speed", function()
		local origin, forward = Vector3.zero, -Vector3.zAxis
		expect(RangeRules.arrivalSeconds(origin, forward, Vector3.new(0, 0, 10), 120)).toBe(nil)
		expect(RangeRules.arrivalSeconds(origin, forward, Vector3.new(0, 0, -(RangeRules.HIT_RANGE + 1)), 120)).toBe(
			nil
		)
		expect(RangeRules.arrivalSeconds(origin, forward, Vector3.new(0, 0, -10), 0)).toBe(nil)
	end)
end)

describe("RangeRules.strafeAlpha", function()
	it("starts at one end, reaches the other at half a period, and stays between", function()
		expect(RangeRules.strafeAlpha(0)).toBeCloseTo(0)
		expect(RangeRules.strafeAlpha(RangeRules.STRAFE_PERIOD / 2)).toBeCloseTo(1)
		for t = 0, 10, 0.13 do
			local a = RangeRules.strafeAlpha(t)
			expect(a >= 0 and a <= 1).toBe(true)
		end
	end)
end)

describe("RangeRules.lobPosition and dodgeCounts", function()
	it("starts and lands on its ends with an arc above the line", function()
		local from, to = Vector3.new(0, 4, 0), Vector3.new(0, 4, -20)
		expect((RangeRules.lobPosition(from, to, 0) - from).Magnitude).toBeCloseTo(0)
		expect((RangeRules.lobPosition(from, to, 1) - to).Magnitude).toBeCloseTo(0)
		expect(RangeRules.lobPosition(from, to, 0.5).Y > 4 + 2).toBe(true)
	end)

	it("counts a dodge only while the ball is in the air", function()
		expect(RangeRules.dodgeCounts(10.5, 10, 11.6)).toBe(true)
		expect(RangeRules.dodgeCounts(9.9, 10, 11.6)).toBe(false)
		expect(RangeRules.dodgeCounts(11.7, 10, 11.6)).toBe(false)
	end)
end)

describe("RangeRules stats", function()
	it("has no accuracy before the first shot, then a whole percent", function()
		local stats = RangeRules.newStats()
		expect(RangeRules.accuracy(stats)).toBe(nil)
		RangeRules.shot(stats, true)
		RangeRules.shot(stats, false)
		RangeRules.shot(stats, true)
		expect(stats.shots).toBe(3)
		expect(stats.hits).toBe(2)
		expect(RangeRules.accuracy(stats)).toBe(67)
	end)
end)

describe("RangeRules timed test", function()
	it("finishes on the last knockdown with the time since the start", function()
		local test = RangeRules.newTest(100)
		for _ = 1, RangeRules.TEST_TARGETS - 1 do
			expect(RangeRules.testDown(test, 105)).toBe(nil)
		end
		expect(RangeRules.testDown(test, 112.5)).toBeCloseTo(12.5)
		expect(RangeRules.testDown(test, 113)).toBe(nil) -- already over
	end)

	it("keeps the faster time as the best", function()
		expect(RangeRules.best(nil, 14.2)).toBe(14.2)
		expect(RangeRules.best(12, 14.2)).toBe(12)
		expect(RangeRules.best(15, 14.2)).toBe(14.2)
	end)

	it("shows times with two decimals", function()
		expect(RangeRules.formatTime(12.5)).toBe("12.50")
		expect(RangeRules.formatTime(nil)).toBe("-")
	end)
end)
