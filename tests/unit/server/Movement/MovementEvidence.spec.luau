--!strict
-- What the server can see of a client-owned character's jumps (#66), counted against its air jump allowance.
-- Evidence for a person to review, never a punishment.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local MovementEvidence = require(ServerScriptService.Server.Movement.MovementEvidence)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("MovementEvidence jumps", function()
	it("counts a ground jump plus the allowed air jumps as clean", function()
		local evidence = MovementEvidence.new()
		MovementEvidence.jumped(evidence, 2)
		MovementEvidence.jumped(evidence, 2)
		MovementEvidence.jumped(evidence, 2)
		MovementEvidence.landed(evidence)
		MovementEvidence.jumped(evidence, 2)
		expect(evidence.jumps).toBe(4)
		expect(evidence.overAllowance).toBe(0)
		expect(evidence.maxAirJumps).toBe(2)
	end)

	it("flags each jump in one flight past the allowance", function()
		local evidence = MovementEvidence.new()
		MovementEvidence.jumped(evidence, 0)
		MovementEvidence.jumped(evidence, 0)
		MovementEvidence.jumped(evidence, 0)
		expect(evidence.overAllowance).toBe(2)
		expect(evidence.maxAirJumps).toBe(2)
		MovementEvidence.landed(evidence)
		MovementEvidence.jumped(evidence, 0)
		expect(evidence.overAllowance).toBe(2)
	end)
end)

describe("MovementEvidence flight height", function()
	it("logs a flight whose peak rise passes MaxJumpRise plus slack, and keeps the highest rise", function()
		local evidence = MovementEvidence.new()
		MovementEvidence.leftGround(evidence, 3)
		MovementEvidence.heightAt(evidence, 12)
		MovementEvidence.heightAt(evidence, 20)
		MovementEvidence.landed(evidence)
		expect(evidence.highFlights).toBe(0)
		expect(evidence.maxRise).toBeCloseTo(17, 5)
		MovementEvidence.leftGround(evidence, 3)
		MovementEvidence.leftGround(evidence, 8) -- Jumping then Freefall: still the first takeoff
		MovementEvidence.heightAt(evidence, 3 + 18 + MovementEvidence.RiseSlack + 1)
		MovementEvidence.landed(evidence)
		expect(evidence.highFlights).toBe(1)
		expect(evidence.maxRise).toBeCloseTo(18 + MovementEvidence.RiseSlack + 1, 5)
		expect(MovementEvidence.line(7, evidence)).toMatch("highFlights=1")
	end)

	it("ignores heights while on the ground", function()
		local evidence = MovementEvidence.new()
		MovementEvidence.heightAt(evidence, 100)
		MovementEvidence.landed(evidence)
		expect(evidence.highFlights).toBe(0)
		expect(evidence.maxRise).toBe(0)
	end)
end)
