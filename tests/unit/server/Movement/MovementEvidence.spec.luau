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
