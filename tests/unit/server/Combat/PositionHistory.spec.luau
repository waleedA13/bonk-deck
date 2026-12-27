--!strict
-- The per-combatant ring buffer of server positions used to rewind targets to what a shooter saw (#4).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local PositionHistory = require(ServerScriptService.Server.Combat.PositionHistory)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function near(a: Vector3?, b: Vector3): boolean
	return a ~= nil and (a - b).Magnitude < 1e-4
end

-- Samples at t = 10, 11, 12, ... moving 1 stud along X per second.
local function filled(capacity: number, count: number): PositionHistory.Ring
	local ring = PositionHistory.new(capacity)
	for i = 0, count - 1 do
		PositionHistory.push(ring, 10 + i, Vector3.new(i, 0, 0))
	end
	return ring
end

describe("PositionHistory.oldest", function()
	it("is the oldest position still kept, also after the buffer went round", function()
		local ring = PositionHistory.new(3)
		expect(PositionHistory.oldest(ring)).toBe(nil)
		PositionHistory.push(ring, 1, Vector3.new(1, 0, 0))
		expect(PositionHistory.oldest(ring)).toBe(Vector3.new(1, 0, 0))
		for t = 2, 5 do
			PositionHistory.push(ring, t, Vector3.new(t, 0, 0))
		end
		expect(PositionHistory.oldest(ring)).toBe(Vector3.new(3, 0, 0))
	end)
end)

describe("PositionHistory.at", function()
	it("interpolates between samples", function()
		expect(near(PositionHistory.at(filled(8, 4), 11.5), Vector3.new(1.5, 0, 0))).toBe(true)
	end)

	it("returns the newest sample for a time after it", function()
		expect(near(PositionHistory.at(filled(8, 4), 20), Vector3.new(3, 0, 0))).toBe(true)
	end)

	it("returns nil before the oldest kept sample and for an empty buffer", function()
		expect(PositionHistory.at(filled(8, 4), 9.9)).toBe(nil)
		expect(PositionHistory.at(PositionHistory.new(8), 10)).toBe(nil)
	end)

	it("forgets the oldest samples once it wraps", function()
		local ring = filled(4, 6) -- keeps t = 12..15
		expect(PositionHistory.at(ring, 11.5)).toBe(nil)
		expect(near(PositionHistory.at(ring, 12), Vector3.new(2, 0, 0))).toBe(true)
		expect(near(PositionHistory.at(ring, 14.25), Vector3.new(4.25, 0, 0))).toBe(true)
	end)

	it("ignores a sample that isn't newer than the last one", function()
		local ring = filled(8, 3)
		PositionHistory.push(ring, 11, Vector3.new(100, 0, 0))
		expect(near(PositionHistory.at(ring, 11), Vector3.new(1, 0, 0))).toBe(true)
	end)
end)

-- #114: Melon Head grows a target's head zone. The scale is kept with each pose, so a rewound shot uses the head the
-- target had when the shooter saw it, not the head it has when the server judges the shot.
describe("PositionHistory.headScaleAt", function()
	it("is 1 when samples carry no head scale", function()
		expect(PositionHistory.headScaleAt(filled(8, 4), 11.5)).toBe(1)
	end)

	it("is 1 for an empty buffer and before the oldest sample", function()
		expect(PositionHistory.headScaleAt(PositionHistory.new(8), 10)).toBe(1)
		expect(PositionHistory.headScaleAt(filled(8, 4), 9)).toBe(1)
	end)

	it("holds the scale of the newest sample at or before the time (no blending)", function()
		local ring = PositionHistory.new(8)
		PositionHistory.push(ring, 10, Vector3.zero, 1)
		PositionHistory.push(ring, 11, Vector3.zero, 2)
		PositionHistory.push(ring, 12, Vector3.zero, 1)
		expect(PositionHistory.headScaleAt(ring, 10.9)).toBe(1)
		expect(PositionHistory.headScaleAt(ring, 11)).toBe(2)
		expect(PositionHistory.headScaleAt(ring, 11.9)).toBe(2)
		expect(PositionHistory.headScaleAt(ring, 12)).toBe(1)
		expect(PositionHistory.headScaleAt(ring, 30)).toBe(1)
	end)

	it("forgets old scales once the buffer wraps", function()
		local ring = PositionHistory.new(2)
		PositionHistory.push(ring, 10, Vector3.zero, 2)
		PositionHistory.push(ring, 11, Vector3.zero, 1)
		PositionHistory.push(ring, 12, Vector3.zero, 1)
		expect(PositionHistory.headScaleAt(ring, 10)).toBe(1)
	end)

	it("overwrites a wrapped slot's scale with the new sample's", function()
		local ring = PositionHistory.new(2)
		PositionHistory.push(ring, 10, Vector3.zero, 2)
		PositionHistory.push(ring, 11, Vector3.zero, 2)
		PositionHistory.push(ring, 12, Vector3.zero, 1) -- lands in t = 10's slot
		expect(PositionHistory.headScaleAt(ring, 11)).toBe(2)
		expect(PositionHistory.headScaleAt(ring, 12)).toBe(1)
	end)
end)

describe("PositionHistory.minDistance", function()
	it("finds the closest the combatant came to a point inside a time window", function()
		local ring = filled(8, 6) -- x = 0..5 at t = 10..15
		expect(PositionHistory.minDistance(ring, Vector3.new(3, 4, 0), 11, 14)).toBeCloseTo(4, 4)
		-- Only the window counts: x = 0 is outside it.
		expect(PositionHistory.minDistance(ring, Vector3.new(0, 0, 0), 12.5, 14)).toBeCloseTo(2.5, 4)
	end)

	it("is math.huge when the buffer has nothing for that window", function()
		expect(PositionHistory.minDistance(PositionHistory.new(4), Vector3.zero, 0, 1)).toBe(math.huge)
	end)
end)

describe("PositionHistory.sampleDue", function()
	local function samplesIn(seconds: number, dt: number, hz: number): number
		local since, count = math.huge, 0
		for _ = 1, math.floor(seconds / dt + 0.5) do
			local due
			due, since = PositionHistory.sampleDue(since, dt, 1 / hz)
			if due then
				count += 1
			end
		end
		return count
	end

	it("keeps the sampling rate at a frame rate that doesn't divide it (no drift)", function()
		expect(samplesIn(1, 1 / 50, 30)).toBe(30)
		expect(samplesIn(1, 1 / 60, 30)).toBe(30)
		expect(samplesIn(1, 1 / 45, 30)).toBe(30)
	end)

	it("takes one sample, not a burst, after a long hitch", function()
		local due, since = PositionHistory.sampleDue(0, 2, 1 / 30)
		expect(due).toBe(true)
		local again = PositionHistory.sampleDue(since, 0, 1 / 30)
		expect(again).toBe(false)
	end)
end)

return nil
