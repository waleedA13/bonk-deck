--!strict
-- Jelly goo shapes (#157): pure, so LauncherGoo only places parts. What matters for play: nothing ever reaches past the
-- server's ring, the splat stays low, and every client draws the same one.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local Goo = require(StarterPlayer.StarterPlayerScripts.Client.vfx.LauncherGooModel)

local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect

local RADIUS = Config.FoodLauncher.HitRadius
local SPLAT = Config.FoodLauncher.SplatSeconds

-- How far from the landing a blob really reaches over the floor: a long lump falling steeply hardly sticks out.
local function reach(blob: any): number
	local flat = Vector3.new(blob.offset.X, 0, blob.offset.Z)
	local out = if flat.Magnitude > 1e-6 then flat.Unit else Vector3.xAxis
	local axes = CFrame.lookAt(Vector3.zero, blob.along)
	return flat.Magnitude + (axes:VectorToObjectSpace(out) * blob.size).Magnitude / 2
end

describe("LauncherGooModel.flight", function()
	local origin, landing = Vector3.new(0, 6, 0), Vector3.new(0, 0, 40)
	local payload = { origin = origin, landing = landing }

	it("stretches the jelly along its path and keeps its volume", function()
		for i = 0, 10 do
			local _, scale = Goo.flight(payload, i / 10, 18, 1)
			expect(scale.X * scale.Y * scale.Z).toBeCloseTo(1, 4)
		end
		local cframe, scale = Goo.flight(payload, 0, 18, 1)
		expect(scale.Y).toBeGreaterThan(1.1)
		local path = (landing - origin + Vector3.new(0, 72, 0)).Unit
		expect(cframe.UpVector:Dot(path)).toBeCloseTo(1, 4)
	end)

	it("lands right way up and follows its path backwards", function()
		local cframe = Goo.flight(payload, 1, 18, 1)
		local path = (landing - origin - Vector3.new(0, 72, 0)).Unit
		expect(cframe.UpVector:Dot(path)).toBeCloseTo(-1, 4)
		expect(cframe.UpVector.Y).toBeGreaterThan(0.5)
	end)

	it("doesn't tumble under Reduced Motion", function()
		for i = 0, 10 do
			expect((Goo.flight(payload, i / 10, 18, 0.25)).UpVector.Y).toBeCloseTo(1, 4)
		end
	end)

	it("survives a launch straight up", function()
		local cframe = Goo.flight({ origin = origin, landing = origin }, 0.5, 18, 1)
		expect(cframe.Position.X == cframe.Position.X).toBe(true)
		expect(cframe.UpVector.Y == cframe.UpVector.Y).toBe(true)
	end)
end)

describe("LauncherGooModel blast", function()
	it("starts at the landing and is gone fast, so it hides nobody for long", function()
		expect(Goo.core(0, RADIUS, 1)).never.toBeNil()
		expect(Goo.core(0.15, RADIUS, 1)).toBeNil()
	end)

	it("leaves out the white flash under Reduced Motion", function()
		expect(Goo.core(0, RADIUS, 0.25)).toBeNil()
	end)

	it("swells less under Reduced Motion", function()
		expect(Goo.body(3, 0.13, 1, RADIUS, 0.25).size.Y).toBeLessThan(Goo.body(3, 0.13, 1, RADIUS, 1).size.Y)
	end)
end)

describe("LauncherGooModel splat", function()
	it("never reaches past the server's ring", function()
		for step = 0, 60 do
			local t = step / 60 * SPLAT
			for i = 1, #Goo.ARMS do
				expect(reach(Goo.arm(i, t, 1, RADIUS, 1))).toBeLessThanOrEqual(RADIUS)
			end
			for i = 1, Goo.DROPS do
				expect(reach(Goo.drop(i, t, 1, RADIUS, 1))).toBeLessThanOrEqual(RADIUS)
			end
			for i = 1, Goo.BODIES do
				expect(reach(Goo.body(i, t, 1, RADIUS, 1))).toBeLessThanOrEqual(RADIUS)
			end
		end
	end)

	it("moves every lump smoothly: no jump when it tears off or lands", function()
		for i = 1, Goo.DROPS do
			for step = 0, 1199 do
				local a = Goo.drop(i, step / 1000, 1, RADIUS, 1)
				local b = Goo.drop(i, (step + 1) / 1000, 1, RADIUS, 1)
				expect((a.offset - b.offset).Magnitude).toBeLessThan(0.3)
			end
		end
	end)

	it("throws the drops up, then rests them low on the floor", function()
		for i = 1, Goo.DROPS do
			local highest = 0
			for step = 0, 60 do
				highest = math.max(highest, Goo.drop(i, step / 60, 1, RADIUS, 1).offset.Y)
			end
			expect(highest).toBeGreaterThan(1)
			local rest = Goo.drop(i, Goo.SETTLED, 1, RADIUS, 1)
			expect(rest.offset.Y).toBeCloseTo(0, 5)
			expect(rest.size.Y / 2).toBeLessThan(1) -- half is under the floor
		end
	end)

	it("holds still between settling and sinking, so nothing moves per frame", function()
		local a, b = Goo.arm(1, Goo.SETTLED, 1, RADIUS, 1), Goo.arm(1, Goo.SETTLED + 1, 1, RADIUS, 1)
		expect((a.size - b.size).Magnitude).toBeCloseTo(0, 5)
		expect((a.offset - b.offset).Magnitude).toBeCloseTo(0, 5)
	end)

	it("sinks into the floor at the end", function()
		local full, half = Goo.body(1, 2.7, 1, RADIUS, 1), Goo.body(1, 2.7, 0.4, RADIUS, 1)
		expect(half.size.Y).toBeLessThan(full.size.Y)
		expect(half.size.X).toBeLessThan(full.size.X)
		expect(Goo.body(1, 3, 0, RADIUS, 1).size.Y).toBeCloseTo(0, 5)
	end)
end)

describe("LauncherGooModel launch", function()
	it("spits drops out of the launcher and drips behind the jelly, both short-lived", function()
		local dir = Vector3.new(0, 1, 1).Unit
		expect(Goo.spit(1, 0.1, dir)).never.toBeNil()
		expect(Goo.spit(1, 1, dir)).toBeNil()
		local payload = { origin = Vector3.new(0, 6, 0), landing = Vector3.new(0, 0, 40) }
		expect(Goo.drip(1, payload, 0, 18)).toBeNil()
		local drip = Goo.drip(1, payload, 0.5, 18) :: any
		expect(drip.offset.Z).toBeLessThan(20) -- behind the jelly
	end)
end)
