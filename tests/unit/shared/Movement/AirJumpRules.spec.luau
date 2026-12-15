--!strict
-- Air jumps (#66, Triple Jump): the pure rule the client runs to spend and refill the server's `AirJumps`
-- allowance. The jump itself is checked in Studio (physics doesn't run in specs).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AirJumpRules = require(ReplicatedStorage.Shared.Movement.AirJumpRules)
local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local C = AirJumpRules.Config

describe("AirJumpRules.allowance", function()
	it("caps Triple Jump at 2 air jumps and turns anything odd into 0", function()
		expect(C.MaxAirJumps).toBe(2)
		expect(AirJumpRules.allowance(1)).toBe(1)
		expect(AirJumpRules.allowance(2)).toBe(2)
		expect(AirJumpRules.allowance(3)).toBe(2)
		expect(AirJumpRules.allowance(1.5)).toBe(1)
		expect(AirJumpRules.allowance(-1)).toBe(0)
		expect(AirJumpRules.allowance(0 / 0)).toBe(0)
		expect(AirJumpRules.allowance(math.huge)).toBe(2)
		expect(AirJumpRules.allowance("2")).toBe(0)
		expect(AirJumpRules.allowance(nil)).toBe(0)
	end)
end)

describe("AirJumpRules spending and landing", function()
	it("gives no air jump without the card", function()
		local state = AirJumpRules.new()
		AirJumpRules.land(state, 1)
		expect(AirJumpRules.tryAirJump(state, true, false)).toBe(false)
	end)

	it("spends one per jump in the air and refills on a flat landing", function()
		local state = AirJumpRules.new()
		AirJumpRules.setAllowance(state, 2)
		AirJumpRules.land(state, 1)
		expect(AirJumpRules.tryAirJump(state, true, false)).toBe(true)
		expect(AirJumpRules.tryAirJump(state, true, false)).toBe(true)
		expect(AirJumpRules.tryAirJump(state, true, false)).toBe(false)
		expect(AirJumpRules.land(state, 1)).toBe(true)
		expect(state.left).toBe(2)
	end)

	it("never spends one on the ground (the normal jump handles that)", function()
		local state = AirJumpRules.new()
		AirJumpRules.setAllowance(state, 1)
		AirJumpRules.land(state, 1)
		expect(AirJumpRules.tryAirJump(state, false, false)).toBe(false)
		expect(state.left).toBe(1)
	end)

	it("refuses while spinning on a banana peel", function()
		local state = AirJumpRules.new()
		AirJumpRules.setAllowance(state, 1)
		AirJumpRules.land(state, 1)
		expect(AirJumpRules.tryAirJump(state, true, true)).toBe(false)
		expect(state.left).toBe(1)
	end)

	it("doesn't refill against a wall or a steep slope (the wall-climb exploit)", function()
		local state = AirJumpRules.new()
		AirJumpRules.setAllowance(state, 1)
		AirJumpRules.land(state, 1)
		AirJumpRules.tryAirJump(state, true, false)
		expect(AirJumpRules.land(state, 0.3)).toBe(false)
		expect(AirJumpRules.land(state, nil)).toBe(false)
		expect(state.left).toBe(0)
		expect(AirJumpRules.land(state, C.MinFloorNormalY)).toBe(true)
		expect(state.left).toBe(1)
	end)

	it("takes a new allowance at the next landing, but a smaller one at once", function()
		local state = AirJumpRules.new()
		AirJumpRules.setAllowance(state, 1)
		AirJumpRules.land(state, 1)
		AirJumpRules.setAllowance(state, 2)
		expect(state.left).toBe(1)
		AirJumpRules.land(state, 1)
		expect(state.left).toBe(2)
		AirJumpRules.setAllowance(state, 0)
		expect(state.left).toBe(0)
	end)
end)
