--!strict
-- The Kitchen's spinning plate (#244), the pure part: its angle at a server time, its velocity, and where a child sits.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local PlateRules = require(ReplicatedStorage.Shared.Movement.PlateRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local SPEED = math.rad(Config.SpinningPlate.DegreesPerSecond)
local TURN = 360 / math.abs(Config.SpinningPlate.DegreesPerSecond) -- seconds

describe("PlateRules.angle", function()
	it("changes at the plate's speed and starts over every full turn", function()
		expect(math.abs(PlateRules.angle(0)) < 1e-9).toBe(true)
		expect(math.abs(PlateRules.angle(1) - SPEED) < 1e-9).toBe(true)
		expect(math.abs(PlateRules.angle(TURN * 3 + 1) - SPEED) < 1e-6).toBe(true)
	end)

	it("stays exact at a real server time", function()
		local t = TURN * 119000000 -- about 1.8 billion seconds
		expect(math.abs(PlateRules.angle(t + 2) - 2 * SPEED) < 1e-4).toBe(true)
	end)
end)

describe("PlateRules.velocity", function()
	it("turns about the world's up axis, the way the angle changes", function()
		expect(PlateRules.velocity()).toEqual(Vector3.new(0, SPEED, 0))
	end)
end)

-- The arrows painted on the plate's rim point clockwise seen from above (waleedA13, 2026-12-26). Seen from there with +x
-- to the right, +z is down, so something at +x has to go to +z.
describe("the way the plate turns", function()
	local ARM = Vector3.new(4, 0, 0)

	it("is clockwise seen from above for what is drawn on it, like its arrows", function()
		local drawn = PlateRules.turn(Vector3.zero, PlateRules.angle(1)) * ARM
		expect(drawn.Z > 1).toBe(true)
	end)

	it("is the same for whoever stands on it", function()
		local carried = PlateRules.velocity():Cross(ARM)
		expect(carried.Z > 1).toBe(true)
	end)
end)

describe("PlateRules.turn", function()
	it("carries a child round the middle and keeps it flat, whichever way the disc lies", function()
		local centre = Vector3.new(9, -0.35, 6.5)
		local home = CFrame.new(centre + Vector3.new(4, 0.4, 0))
		local moved = PlateRules.turn(centre, math.pi / 2) * home
		-- a growing angle turns counter-clockwise seen from above: +x goes to -z
		expect((moved.Position - (centre + Vector3.new(0, 0.4, -4))).Magnitude < 1e-4).toBe(true)
		expect((moved.UpVector - Vector3.yAxis).Magnitude < 1e-4).toBe(true)
		expect(((PlateRules.turn(centre, 0) * home).Position - home.Position).Magnitude < 1e-4).toBe(true)
	end)
end)

return nil
