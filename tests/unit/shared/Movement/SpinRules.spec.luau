--!strict
-- The banana peel spin on the client (#66): when a character spins and how far its view has turned.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local SpinRules = require(ReplicatedStorage.Shared.Movement.SpinRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("SpinRules.isSpinning", function()
	it("is true only before the server's end time", function()
		expect(SpinRules.isSpinning(10, 9.5)).toBe(true)
		expect(SpinRules.isSpinning(10, 10)).toBe(false)
		expect(SpinRules.isSpinning(nil, 9)).toBe(false)
		expect(SpinRules.isSpinning("10", 9)).toBe(false)
		expect(SpinRules.isSpinning(0 / 0, 9)).toBe(false)
	end)
end)

describe("SpinRules.turnAt", function()
	it("turns one full circle over the spin and stays there after it", function()
		expect(SpinRules.turnAt(10, 11, 10)).toBe(0)
		expect(SpinRules.turnAt(10, 11, 10.5)).toBeCloseTo(math.pi, 5)
		expect(SpinRules.turnAt(10, 11, 11)).toBeCloseTo(2 * math.pi, 5)
		expect(SpinRules.turnAt(10, 11, 12)).toBeCloseTo(2 * math.pi, 5)
		expect(SpinRules.turnAt(10, 11, 9)).toBe(0)
	end)

	it("treats a spin with no length as already done", function()
		expect(SpinRules.turnAt(10, 10, 10)).toBeCloseTo(2 * math.pi, 5)
	end)
end)

describe("SpinRules.holdsAim", function()
	it("holds the player's own aim scaling for the spin and a short tail after it", function()
		expect(SpinRules.holdsAim(11, 10.5, false)).toBe(true)
		expect(SpinRules.holdsAim(11, 11 + SpinRules.AimTailSeconds / 2, false)).toBe(true)
		expect(SpinRules.holdsAim(11, 11 + SpinRules.AimTailSeconds + 0.01, false)).toBe(false)
		expect(SpinRules.holdsAim(nil, 10, false)).toBe(false)
		expect(SpinRules.holdsAim("11", 10, false)).toBe(false)
	end)

	it("never holds it with Reduced Motion on, because then the view doesn't turn", function()
		expect(SpinRules.holdsAim(11, 10.5, true)).toBe(false)
		expect(SpinRules.holdsAim(11, 11 + SpinRules.AimTailSeconds / 2, true)).toBe(false)
	end)
end)
