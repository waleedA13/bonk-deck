--!strict
-- Pushes from map pieces (#101), the pure part: how fast up, which way, and when a push stops holding its speed.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local PushRules = require(ReplicatedStorage.Shared.Movement.PushRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local P = Config.Push
local G = 196.2

describe("PushRules.upSpeed", function()
	it("peaks at the apex from wherever the root is", function()
		for _, rootY in { 3, 6, 10 } do
			local v = PushRules.upSpeed(17, rootY, G)
			expect(math.abs(rootY + v * v / (2 * G) - 17) < 1e-6).toBe(true)
		end
	end)

	it("adds nothing at or over the apex, so a push never stacks on a jump", function()
		expect(PushRules.upSpeed(17, 17, G)).toBe(0)
		expect(PushRules.upSpeed(17, 25, G)).toBe(0)
	end)
end)

describe("PushRules.direction", function()
	it("uses the direction it was given, flat and unit length", function()
		expect(PushRules.direction(Vector3.new(0, 5, -4), Vector3.xAxis)).toEqual(Vector3.new(0, 0, -1))
	end)

	it("uses the way the player is moving when none was given, and nil when standing still", function()
		expect(PushRules.direction(nil, Vector3.new(3, 0, 0))).toEqual(Vector3.xAxis)
		expect(PushRules.direction(nil, Vector3.zero)).toBeNil()
	end)
end)

describe("PushRules.stopsHolding", function()
	it("holds while the body moves at speed", function()
		expect(PushRules.stopsHolding(0.4, 32, 32)).toBe(false)
	end)

	it("gives the push a moment to get up to speed, then lets go when something blocks it", function()
		expect(PushRules.stopsHolding(P.GraceSeconds / 2, 0, 32)).toBe(false)
		expect(PushRules.stopsHolding(P.GraceSeconds + 0.01, 32 * P.BlockedShare - 1, 32)).toBe(true)
	end)

	it("lets go after MaxSeconds whatever happens", function()
		expect(PushRules.stopsHolding(P.MaxSeconds, 32, 32)).toBe(true)
	end)
end)

return nil
