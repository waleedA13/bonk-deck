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
	-- One press well under the flight cap (the cap has its own specs below).
	local function press(state: AirJumpRules.State, airborne: boolean, spinning: boolean): boolean
		return AirJumpRules.airJump(state, airborne, spinning, 1, 7.2, 196.2) ~= nil
	end

	it("gives no air jump without the card", function()
		local state = AirJumpRules.new()
		AirJumpRules.land(state, 1)
		expect(press(state, true, false)).toBe(false)
	end)

	it("spends one per jump in the air and refills on a flat landing", function()
		local state = AirJumpRules.new()
		AirJumpRules.setAllowance(state, 2)
		AirJumpRules.land(state, 1)
		expect(press(state, true, false)).toBe(true)
		expect(press(state, true, false)).toBe(true)
		expect(press(state, true, false)).toBe(false)
		expect(AirJumpRules.land(state, 1)).toBe(true)
		expect(state.left).toBe(2)
	end)

	it("never spends one on the ground (the normal jump handles that)", function()
		local state = AirJumpRules.new()
		AirJumpRules.setAllowance(state, 1)
		AirJumpRules.land(state, 1)
		expect(press(state, false, false)).toBe(false)
		expect(state.left).toBe(1)
	end)

	it("refuses while spinning on a banana peel", function()
		local state = AirJumpRules.new()
		AirJumpRules.setAllowance(state, 1)
		AirJumpRules.land(state, 1)
		expect(press(state, true, true)).toBe(false)
		expect(state.left).toBe(1)
	end)

	it("doesn't refill against a wall or a steep slope (the wall-climb exploit)", function()
		local state = AirJumpRules.new()
		AirJumpRules.setAllowance(state, 1)
		AirJumpRules.land(state, 1)
		press(state, true, false)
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

describe("AirJumpRules.velocityFor (the flight cap)", function()
	local G = 196.2
	local function speed(height: number): number
		return math.sqrt(2 * G * height)
	end

	it("caps a full flight at 18 studs over the takeoff, refusing with under half a stud left", function()
		expect(C.MaxJumpRise).toBe(18)
		expect(C.MinHeadroom).toBe(0.5)
	end)

	it("gives the normal jump speed while the jump stays under the cap", function()
		-- 1 Triple Jump without Moon Shoes: an air jump at the top of a 7.2 stud ground jump peaks at 14.4.
		expect(AirJumpRules.velocityFor(7.2, 0, 7.2, G, C.MaxJumpRise)).toBeCloseTo(speed(7.2), 5)
		expect(AirJumpRules.velocityFor(105, 100, 7.2, G, C.MaxJumpRise)).toBeCloseTo(speed(7.2), 5)
	end)

	it("slows a jump that would pass the cap so it peaks right at takeoff + MaxJumpRise", function()
		local v = AirJumpRules.velocityFor(12, 0, 10.08, G, 18)
		assert(v, "expected a jump")
		expect(v).toBeCloseTo(speed(6), 5)
		expect(12 + v * v / (2 * G)).toBeCloseTo(18, 5)
	end)

	it("refuses when less than MinHeadroom is left, and above the cap", function()
		expect(AirJumpRules.velocityFor(17.6, 0, 7.2, G, 18)).toBe(nil)
		expect(AirJumpRules.velocityFor(25, 0, 7.2, G, 18)).toBe(nil)
		expect(AirJumpRules.velocityFor(17.4, 0, 7.2, G, 18)).toBeCloseTo(speed(0.6), 5)
	end)

	it("refuses a jump with no height (JumpHeight 0 still on the client after a spin)", function()
		expect(AirJumpRules.velocityFor(5, 0, 0, G, 18)).toBe(nil)
		expect(AirJumpRules.velocityFor(5, 0, 0.3, G, 18)).toBe(nil)
		local state = AirJumpRules.new()
		AirJumpRules.setAllowance(state, 2)
		AirJumpRules.land(state, 1)
		AirJumpRules.leaveGround(state, 0)
		expect(AirJumpRules.airJump(state, true, false, 5, 0, G)).toBe(nil)
		expect(state.left).toBe(2)
	end)
end)

describe("AirJumpRules takeoff and airJump", function()
	local G = 196.2

	it("takes off from the root's height when it leaves real floor, walking off a ledge included", function()
		local state = AirJumpRules.new()
		AirJumpRules.land(state, 1)
		AirJumpRules.leaveGround(state, 12)
		expect(state.takeoffY).toBe(12)
		AirJumpRules.land(state, 1)
		AirJumpRules.leaveGround(state, 3)
		expect(state.takeoffY).toBe(3)
	end)

	it("keeps the old takeoff after touching a wall or a steep slope, so walls can't ratchet a flight up", function()
		local state = AirJumpRules.new()
		AirJumpRules.land(state, 1)
		AirJumpRules.leaveGround(state, 3)
		AirJumpRules.land(state, 0.2)
		AirJumpRules.leaveGround(state, 20)
		expect(state.takeoffY).toBe(3)
	end)

	it("spends an air jump and returns its speed, and a refused press spends nothing", function()
		local state = AirJumpRules.new()
		AirJumpRules.setAllowance(state, 2)
		AirJumpRules.land(state, 1)
		AirJumpRules.leaveGround(state, 0)
		local v = AirJumpRules.airJump(state, true, false, 10, 10.08, G)
		assert(v, "expected a jump")
		expect(10 + v * v / (2 * G)).toBeCloseTo(C.MaxJumpRise, 5)
		expect(state.left).toBe(1)
		expect(AirJumpRules.airJump(state, true, false, 17.8, 10.08, G)).toBe(nil)
		expect(state.left).toBe(1)
		expect(AirJumpRules.airJump(state, false, false, 1, 10.08, G)).toBe(nil)
		expect(AirJumpRules.airJump(state, true, true, 1, 10.08, G)).toBe(nil)
		expect(state.left).toBe(1)
	end)

	it("takes off from where it is when no floor was ever seen (a spawn mid-air)", function()
		local state = AirJumpRules.new()
		AirJumpRules.setAllowance(state, 1)
		state.left = 1
		local v = AirJumpRules.airJump(state, true, false, 50, 7.2, G)
		assert(v, "expected a jump")
		expect(v).toBeCloseTo(math.sqrt(2 * G * 7.2), 5)
		expect(state.takeoffY).toBe(50)
	end)

	it("keeps that mid-air takeoff for the rest of the flight, so later air jumps share its cap", function()
		local state = AirJumpRules.new()
		AirJumpRules.setAllowance(state, 2)
		state.left = 2
		local first = AirJumpRules.airJump(state, true, false, 50, 10.08, G)
		assert(first, "expected a jump")
		expect(first).toBeCloseTo(math.sqrt(2 * G * 10.08), 5)
		local second = AirJumpRules.airJump(state, true, false, 60.08, 10.08, G)
		assert(second, "expected a jump")
		expect(60.08 + second * second / (2 * G)).toBeCloseTo(50 + C.MaxJumpRise, 5)
	end)
end)
