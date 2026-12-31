--!strict
-- How Banana Drop's peel lands, slides away under a foot and goes (#28).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local BananaPeelLook = require(StarterPlayer.StarterPlayerScripts.Client.vfx.BananaPeelLook)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local Look = BananaPeelLook

describe("BananaPeelLook.land", function()
	it("falls leaning to the floor, never through it, and is squashed as it hits", function()
		expect(Look.land(0, false).up).toBeGreaterThan(1)
		expect(math.abs(Look.land(0, false).pitch)).toBeGreaterThan(10)
		local hit = Look.land(Look.FALL, false)
		expect(hit.up).toBe(0)
		expect(hit.pitch).toBeCloseTo(0, 5)
		expect(hit.tall).toBeLessThan(0.6)
	end)

	it("never looks wider than the area that trips you", function()
		for t = 0, Look.LAND + 0.1, 1 / 120 do
			local pose = Look.land(t, false)
			expect(pose.up).toBeGreaterThanOrEqual(0)
			expect(pose.wide).toBeLessThanOrEqual(1.06)
		end
		expect((Look.slip(0, false) :: any).wide).toBeLessThanOrEqual(1.06)
	end)

	it("lies there at its own size afterwards", function()
		local still = Look.land(Look.LAND, false)
		expect(still.up).toBe(0)
		expect(still.wide).toBe(1)
		expect(still.tall).toBe(1)
	end)

	it("is over in under half a second, and with Reduce Motion it is there at once", function()
		expect(Look.LAND).toBeLessThan(0.5)
		expect(Look.land(0, true)).toEqual(Look.land(Look.LAND, false))
	end)
end)

describe("BananaPeelLook.slip", function()
	it("is stepped flat, then shoots ahead, turns over and is gone", function()
		local stepped = Look.slip(0, false) :: any
		expect(stepped.tall).toBeLessThan(0.6)
		expect(stepped.along).toBe(0)
		local before = 0
		for t = 0, Look.SLIP - 0.01, 1 / 120 do
			local pose = Look.slip(t, false) :: any
			expect(pose.along).toBeGreaterThanOrEqual(before)
			expect(pose.up).toBeGreaterThanOrEqual(0)
			before = pose.along
		end
		expect(before).toBeGreaterThan(3)
		expect(Look.slip(Look.SLIP, false)).toBeNil()
	end)

	it("never stands upright again once it flies: that would look like a new trap", function()
		for t = 0, Look.SLIP - 0.01, 1 / 120 do
			local pose = Look.slip(t, false) :: any
			if pose.along > 1.5 and pose.wide > 0.4 then
				expect(math.cos(math.rad(pose.pitch))).toBeLessThan(0.7)
			end
		end
	end)

	it("only shrinks with Reduce Motion", function()
		local pose = Look.slip(Look.GONE / 2, true) :: any
		expect(pose.along).toBe(0)
		expect(pose.up).toBe(0)
		expect(pose.pitch).toBe(0)
		expect(pose.wide).toBeLessThan(1)
		expect(Look.slip(Look.GONE, true)).toBeNil()
	end)
end)

describe("BananaPeelLook.gone", function()
	it("shrinks away where it lies", function()
		local pose = Look.gone(Look.GONE / 2) :: any
		expect(pose.along).toBe(0)
		expect(pose.wide).toBeLessThan(1)
		expect(pose.wide).toBeGreaterThan(0)
		expect(Look.gone(Look.GONE)).toBeNil()
	end)
end)

describe("BananaPeelLook.star", function()
	it("circles the head, clear of the face, a third of a turn apart", function()
		local a, b = Look.star(1, 0.5, 0.5, false), Look.star(2, 0.5, 0.5, false)
		expect(a.at.Y).toBeGreaterThan(0.5)
		expect((a.at - b.at).Magnitude).toBeGreaterThan(1)
		expect((Look.star(1, 0.6, 0.4, false).at - a.at).Magnitude).toBeGreaterThan(0.2)
	end)

	it("goes round in a tilted circle, so the ones behind show over the ones in front", function()
		local low, high = math.huge, -math.huge
		for t = 0.2, 0.8, 1 / 60 do
			local up = Look.star(1, t, 1 - t, false).at.Y
			low, high = math.min(low, up), math.max(high, up)
		end
		expect(high - low).toBeGreaterThan(0.5)
	end)

	it("pops in, goes small, and stands still with Reduce Motion", function()
		expect(Look.star(1, 0, 1, false).size).toBeLessThan(0.2)
		expect(Look.star(1, 1, 0, false).size).toBeLessThan(0.2)
		local settled = Look.star(1, 0.5, 0.5, false).size
		expect(Look.star(1, 0.09, 0.91, false).size).toBeGreaterThan(settled)
		expect(Look.star(1, 0.09, 0.91, true).size).toBeLessThanOrEqual(settled)
		expect(Look.star(3, 0.5, 0.5, false).size).toBeLessThan(settled) -- three sizes
		expect(Look.star(1, 0.2, 0.8, true).at).toEqual(Look.star(1, 0.7, 0.3, true).at)
	end)
end)
