--!strict
-- What the server can see of a player's movement (#66), as evidence for a person to review. Never a punishment:
-- Server Authority is off (HANDOFF §7), so the client owns its character and the server only watches.
-- Jumps: the owner's Humanoid state replicates to the server (seen in one local Studio session: every Jumping,
-- ground or air, and every Landed arrived; under real latency a lost Landed could merge two flights), so each
-- flight's jumps are counted against the `AirJumps` allowance. The first jump of a flight is the ground jump; a
-- flight that starts by walking off a ledge counts its first air jump as that, which errs toward the player. A
-- modified client can hide its states, so a clean log proves nothing.
-- Logged once when the player leaves, with the combat stats.
-- Spec: tests/unit/server/Movement/MovementEvidence.spec.luau

local MovementEvidence = {}

export type Evidence = {
	jumps: number,
	inFlight: number, -- jumps since the last landing
	overAllowance: number, -- jumps past 1 + the allowance in one flight
	maxAirJumps: number, -- the most jumps after the first in one flight
}

function MovementEvidence.new(): Evidence
	return { jumps = 0, inFlight = 0, overAllowance = 0, maxAirJumps = 0 }
end

-- A Jumping state with `allowance` air jumps (the published `AirJumps`).
function MovementEvidence.jumped(evidence: Evidence, allowance: number)
	evidence.jumps += 1
	evidence.inFlight += 1
	local airJumps = evidence.inFlight - 1
	evidence.maxAirJumps = math.max(evidence.maxAirJumps, airJumps)
	if airJumps > allowance then
		evidence.overAllowance += 1
	end
end

-- Back on something: a landing, running, climbing or swimming.
function MovementEvidence.landed(evidence: Evidence)
	evidence.inFlight = 0
end

local GROUNDED: { [Enum.HumanoidStateType]: boolean } = {
	[Enum.HumanoidStateType.Landed] = true,
	[Enum.HumanoidStateType.Running] = true,
	[Enum.HumanoidStateType.Climbing] = true,
	[Enum.HumanoidStateType.Swimming] = true,
}

-- Counts a character's jumps into `evidence` until the character goes. `allowance` reads the current one.
function MovementEvidence.watch(humanoid: Humanoid, evidence: Evidence, allowance: () -> number): RBXScriptConnection
	return humanoid.StateChanged:Connect(function(_old: Enum.HumanoidStateType, new: Enum.HumanoidStateType)
		if new == Enum.HumanoidStateType.Jumping then
			MovementEvidence.jumped(evidence, allowance())
		elseif GROUNDED[new] then
			MovementEvidence.landed(evidence)
		end
	end)
end

function MovementEvidence.line(id: number, evidence: Evidence): string
	return `[Movement] stats {id} jumps={evidence.jumps} overAllowance={evidence.overAllowance} maxAirJumps={evidence.maxAirJumps}`
end

return table.freeze(MovementEvidence)
