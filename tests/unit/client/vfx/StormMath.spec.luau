--!strict
-- Storm wall and off-screen warning math (#7): pure, so the wall and the arrow only draw what these return.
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

describe("StormMath.edgeArrow", function()
	local viewport = Vector2.new(1000, 600)

	it("hides the arrow when the point is on screen and in front", function()
		local _, _, onScreen = StormMath.edgeArrow(Vector3.new(500, 300, 10), viewport, 40)
		expect(onScreen).toBe(true)
	end)

	it("pins an off-screen point to the screen edge, pointing toward it", function()
		local pos, angle, onScreen = StormMath.edgeArrow(Vector3.new(2000, 300, 10), viewport, 40)
		expect(onScreen).toBe(false)
		expect(math.abs(pos.X - (1000 - 40)) < 0.01).toBe(true)
		expect(math.abs(pos.Y - 300) < 0.01).toBe(true)
		expect(math.abs(angle) < 0.01).toBe(true) -- 0 degrees = pointing right
	end)

	it("mirrors a point behind the camera, so the arrow points the right way", function()
		-- Behind the camera and projected to the right: the real point is to the left.
		local pos, angle, onScreen = StormMath.edgeArrow(Vector3.new(700, 300, -10), viewport, 40)
		expect(onScreen).toBe(false)
		expect(math.abs(pos.X - 40) < 0.01).toBe(true)
		expect(math.abs(math.abs(angle) - 180) < 0.01).toBe(true)
	end)

	it("turns around the pixel the camera looks at when given one (phones with a notch)", function()
		local pos, angle = StormMath.edgeArrow(Vector3.new(2000, 200, 10), viewport, 40, Vector2.new(400, 200))
		expect((pos - Vector2.new(960, 200)).Magnitude).toBeLessThan(0.01)
		expect(math.abs(angle)).toBeLessThan(0.01)
	end)

	it("keeps the arrow inside the margin on every edge", function()
		for _, point in { Vector3.new(500, -900, 5), Vector3.new(-50, 2000, 5), Vector3.new(500, 300, -1) } do
			local pos = StormMath.edgeArrow(point, viewport, 40)
			expect(pos.X >= 40 - 0.01 and pos.X <= 960 + 0.01).toBe(true)
			expect(pos.Y >= 40 - 0.01 and pos.Y <= 560 + 0.01).toBe(true)
		end
	end)
end)
