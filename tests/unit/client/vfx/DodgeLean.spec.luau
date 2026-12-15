--!strict
-- The dodge's "lean and squash" pose over time (#18): lean into the dash and squash on push-off, stretch mid-dash,
-- settle back to normal, all inside about a third of a second.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local DodgeLean = require(StarterPlayer.StarterPlayerScripts.Client.vfx.DodgeLean)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("DodgeLean.pose", function()
	it("starts and ends at rest", function()
		local lean, lift = DodgeLean.pose(0)
		expect(lean).toBe(0)
		expect(lift).toBe(0)
		lean, lift = DodgeLean.pose(DodgeLean.Seconds)
		expect(lean).toBe(0)
		expect(lift).toBe(0)
		lean, lift = DodgeLean.pose(5)
		expect(lean).toBe(0)
		expect(lift).toBe(0)
		lean, lift = DodgeLean.pose(-1)
		expect(lean).toBe(0)
		expect(lift).toBe(0)
	end)

	it("leans fully and squashes down on push-off, then stretches up mid-dash", function()
		local lean, lift = DodgeLean.pose(DodgeLean.PushSeconds)
		expect(lean).toBe(DodgeLean.LeanDegrees)
		expect(lift).toBeLessThan(0)
		local _, stretch = DodgeLean.pose(DodgeLean.HoldUntil)
		expect(stretch).toBeGreaterThan(0)
	end)

	it("never leans past the maximum and finishes within the dash's i-frames plus a short settle", function()
		for t = 0, DodgeLean.Seconds, 0.01 do
			local lean = DodgeLean.pose(t)
			expect(lean).toBeGreaterThanOrEqual(0)
			expect(lean).toBeLessThanOrEqual(DodgeLean.LeanDegrees)
		end
		expect(DodgeLean.Seconds).toBeLessThanOrEqual(0.4)
	end)
end)
