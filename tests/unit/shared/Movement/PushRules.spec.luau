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

describe("PushRules.airSeconds", function()
	it("is the time up to the apex and down again", function()
		-- 14 studs up and down under Roblox gravity, the trampoline's and the toaster's flight
		expect(math.abs(PushRules.airSeconds(17, 3, 3, G) - 2 * math.sqrt(2 * 14 / G)) < 1e-6).toBe(true)
	end)

	it("is longer when it lands lower, and only the fall when it starts at the apex", function()
		expect(PushRules.airSeconds(17, 3, 0, G) > PushRules.airSeconds(17, 3, 3, G)).toBe(true)
		expect(math.abs(PushRules.airSeconds(17, 17, 3, G) - math.sqrt(2 * 14 / G)) < 1e-6).toBe(true)
	end)
end)

describe("PushRules.aim", function()
	it("gives the flat way and the speed that lands on the spot", function()
		local root, spot = Vector3.new(19.5, 3, -28), Vector3.new(9, 0, 6.5)
		local direction, speed = PushRules.aim(root, spot, 17, G)
		assert(direction, "no direction")
		expect(direction.Y).toBe(0)
		local landed = root + direction * speed * PushRules.airSeconds(17, 3, P.StandHeight, G)
		expect(math.abs(landed.X - spot.X) < 1e-3 and math.abs(landed.Z - spot.Z) < 1e-3).toBe(true)
	end)

	it("goes straight up when it already stands on the spot", function()
		local direction, speed = PushRules.aim(Vector3.new(9, 3, 6.5), Vector3.new(9, 0, 6.5), 17, G)
		expect(direction).toBeNil()
		expect(speed).toBe(0)
	end)
end)

describe("PushRules.standsOn", function()
	local PAD = CFrame.new(20, 5, -28) * CFrame.Angles(0, math.rad(90), 0)

	it("is the square round the pad, at standing height", function()
		local standing = PAD.Position + Vector3.new(0, P.StandHeight, 0)
		expect(PushRules.standsOn(PAD, 8, standing)).toBe(true)
		expect(PushRules.standsOn(PAD, 8, standing + Vector3.new(3.9, 0, -3.9))).toBe(true)
		expect(PushRules.standsOn(PAD, 8, standing + Vector3.new(4.1, 0, 0))).toBe(false)
		expect(PushRules.standsOn(PAD, 8, standing + Vector3.new(0, 0, 4.1))).toBe(false)
	end)

	it("turns with the pad", function()
		local turned = CFrame.new(PAD.Position) * CFrame.Angles(0, math.rad(45), 0)
		local standing = PAD.Position + Vector3.new(0, P.StandHeight, 0)
		expect(PushRules.standsOn(turned, 8, standing + Vector3.new(5, 0, 0))).toBe(true) -- out by a corner
		expect(PushRules.standsOn(turned, 8, standing + Vector3.new(3.9, 0, 3.9))).toBe(false)
	end)

	it("forgives other hip heights, but a jump has left it", function()
		local standing = PAD.Position + Vector3.new(0, P.StandHeight, 0)
		expect(PushRules.standsOn(PAD, 8, standing + Vector3.new(0, 1, 0))).toBe(true)
		expect(PushRules.standsOn(PAD, 8, standing + Vector3.new(0, 3, 0))).toBe(false)
	end)
end)

describe("PushRules.landed", function()
	it("is any state on something solid or in water, once the body had time to leave the ground", function()
		for _, state in { "Landed", "Running", "Climbing", "Swimming" } do
			expect(PushRules.landed((Enum.HumanoidStateType :: any)[state], P.GraceSeconds + 0.01)).toBe(true)
			expect(PushRules.landed((Enum.HumanoidStateType :: any)[state], P.GraceSeconds / 2)).toBe(false)
		end
	end)

	it("is never true in the air", function()
		expect(PushRules.landed(Enum.HumanoidStateType.Freefall, 1)).toBe(false)
		expect(PushRules.landed(Enum.HumanoidStateType.Jumping, 1)).toBe(false)
	end)
end)

describe("PushRules.arrived", function()
	it("is true once the body is level with the spot or past it, whatever its height", function()
		local spot = Vector3.new(10, 0, 0)
		expect(PushRules.arrived(Vector3.new(9.5, 3, 0), spot, Vector3.xAxis)).toBe(false)
		expect(PushRules.arrived(Vector3.new(10, 9, 2), spot, Vector3.xAxis)).toBe(true)
		expect(PushRules.arrived(Vector3.new(14, 3, 0), spot, Vector3.xAxis)).toBe(true)
	end)
end)

return nil
