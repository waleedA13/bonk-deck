--!strict
-- Storm wall and storm warning math (#7): pure, so the wall and the warning only draw what these return.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local StormMath = require(StarterPlayer.StarterPlayerScripts.Client.vfx.StormMath)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

describe("StormMath.valid", function()
	it("accepts a finite centre and a positive finite radius only", function()
		expect(StormMath.valid(Vector3.zero, 50)).toBe(true)
		expect(StormMath.valid(Vector3.zero, 0)).toBe(false)
		expect(StormMath.valid(Vector3.zero, -1)).toBe(false)
		expect(StormMath.valid(Vector3.zero, 0 / 0)).toBe(false)
		expect(StormMath.valid(Vector3.new(0 / 0, 0, 0), 10)).toBe(false)
		expect(StormMath.valid(Vector3.zero, math.huge)).toBe(false)
	end)
end)

describe("StormMath.warns", function()
	local inside, outside = Vector3.new(5, 0, 0), Vector3.new(50, 0, 0)

	it("warns only while your own body stands outside the circle", function()
		expect(StormMath.warns(Vector3.zero, 10, outside, false)).toBe(true)
		expect(StormMath.warns(Vector3.zero, 10, inside, false)).toBe(false)
	end)

	it("stays quiet while you watch someone else, wherever your knocked out body lies (#19)", function()
		expect(StormMath.warns(Vector3.zero, 10, outside, true)).toBe(false)
	end)
end)

describe("StormMath.segments", function()
	it("rings the circle with panels at the radius, standing on the centre's height", function()
		local centre = Vector3.new(10, 2, -5)
		local panels = StormMath.segments(centre, 40, 16, StormMath.WALL_HEIGHT)
		expect(#panels).toBe(16)
		for _, panel in panels do
			local p = panel.cframe.Position
			expect(math.abs((flat(p) - flat(centre)).Magnitude - 40) < 0.01).toBe(true)
			expect(math.abs(p.Y - (centre.Y + StormMath.WALL_HEIGHT / 2)) < 0.01).toBe(true)
			expect(panel.size.Y).toBe(StormMath.WALL_HEIGHT)
			-- each panel faces the centre (its look vector points in or out along the radius)
			local radial = (flat(p) - flat(centre)).Unit
			expect(math.abs(panel.cframe.LookVector:Dot(radial)) > 0.999).toBe(true)
		end
	end)

	it("makes panels wide enough to close the ring with no gaps", function()
		local radius, count = 60, 24
		local panels = StormMath.segments(Vector3.zero, radius, count, StormMath.WALL_HEIGHT)
		local chord = 2 * radius * math.sin(math.pi / count)
		expect(panels[1].size.X >= chord).toBe(true)
	end)

	it("stands at least 1.5x player height (style sheet: hazards and the storm wall)", function()
		expect(StormMath.WALL_HEIGHT >= 1.5 * 5).toBe(true)
	end)
end)

describe("StormMath.outside", function()
	it("checks the flat distance from the centre, ignoring height", function()
		local centre = Vector3.new(0, 0, 0)
		expect(StormMath.outside(centre, 10, Vector3.new(5, 50, 0))).toBe(false)
		expect(StormMath.outside(centre, 10, Vector3.new(10.5, 0, 0))).toBe(true)
	end)
end)

describe("StormMath.approach", function()
	it("moves toward the target and snaps when close", function()
		local r = StormMath.approach(100, 50, 0.1)
		expect(r < 100 and r > 50).toBe(true)
		expect(StormMath.approach(50.01, 50, 0.016)).toBe(50)
	end)

	it("never overshoots, even after a long frame", function()
		expect(StormMath.approach(100, 50, 10)).toBe(50)
	end)
end)
