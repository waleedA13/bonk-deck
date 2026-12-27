--!strict
-- What the server can see of a player's movement (#66), as evidence for a person to review. Never a punishment:
-- Server Authority is off (HANDOFF §7), so the client owns its character and the server only watches.
-- Jumps: the owner's Humanoid state replicates to the server (seen in one local Studio session: every Jumping,
-- ground or air, and every Landed arrived; under real latency a lost Landed could merge two flights), so each
-- flight's jumps are counted against the `AirJumps` allowance. The first jump of a flight is the ground jump; a
-- flight that starts by walking off a ledge counts its first air jump as that, which errs toward the player. A
-- modified client can hide its states, so a clean log proves nothing.
-- Height: each flight's peak root sample over its takeoff, against the flight cap (AirJumpRules.Config.MaxJumpRise,
-- which also caps the server's JumpHeight) plus RiseSlack. The takeoff comes from the same replicated states, so a client
-- that hides them hides this too; one that ignores the cap and keeps its states shows up as highFlights.
-- Spins: the server sets walk speed and jump height to 0 for the spin, which a modified client can ignore, so it logs
-- how far each spinner moved sideways meanwhile, less the reach of each dodge it made (dodging out is allowed).
-- A spin that starts in the air keeps the momentum it had (a fall off a ledge, an air jump), so an honest spinner can
-- count as moved, and so can one a map piece pushes (#101) or the Kitchen's plate carries (#244, up to 5 studs):
-- read movedSpins with where the slip was.
-- Logged once when the player leaves, with the combat stats (a flight still open then is scored first).
-- Spec: tests/unit/server/Movement/MovementEvidence.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AirJumpRules = require(ReplicatedStorage.Shared.Movement.AirJumpRules)

local MovementEvidence = {}

export type Evidence = {
	jumps: number,
	inFlight: number, -- jumps since the last landing
	overAllowance: number, -- jumps past 1 + the allowance in one flight
	maxAirJumps: number, -- the most jumps after the first in one flight
	airborne: boolean, -- between leaving the ground and landing
	takeoffY: number, -- the root's height when this flight left the ground
	peakY: number, -- the highest root sample this flight
	maxRise: number, -- the highest any flight rose over its takeoff
	highFlights: number, -- flights that rose past AirJumpRules.Config.MaxJumpRise + RiseSlack
	spins: number, -- banana peel spins
	movedSpins: number, -- spins the spinner moved more than SpinMoveStuds sideways in (walk speed was 0)
}

-- Studs over the flight cap (MaxJumpRise) before a flight counts as high: sampling, a slope under the takeoff.
MovementEvidence.RiseSlack = 3

-- An honest spinner has walk speed 0 and drifts a little at most; a dash or a modified client goes further.
MovementEvidence.SpinMoveStuds = 3

function MovementEvidence.new(): Evidence
	return {
		jumps = 0,
		inFlight = 0,
		overAllowance = 0,
		maxAirJumps = 0,
		airborne = false,
		takeoffY = 0,
		peakY = 0,
		maxRise = 0,
		highFlights = 0,
		spins = 0,
		movedSpins = 0,
	}
end

-- The character left the ground (Jumping or Freefall) with its root at `rootY`. Later calls in the same flight
-- keep the first takeoff.
function MovementEvidence.leftGround(evidence: Evidence, rootY: number)
	if not evidence.airborne then
		evidence.airborne = true
		evidence.takeoffY = rootY
		evidence.peakY = rootY
	end
end

-- A server sample of the root's height (CombatService samples at PositionHistory's rate). Only counts in flight.
function MovementEvidence.heightAt(evidence: Evidence, rootY: number)
	if evidence.airborne and rootY > evidence.peakY then
		evidence.peakY = rootY
	end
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
	if evidence.airborne then
		evidence.airborne = false
		local rise = evidence.peakY - evidence.takeoffY
		evidence.maxRise = math.max(evidence.maxRise, rise)
		if rise > AirJumpRules.Config.MaxJumpRise + MovementEvidence.RiseSlack then
			evidence.highFlights += 1
		end
	end
end

-- A spin ended; the character moved `moved` studs sideways during it (server position history).
function MovementEvidence.spun(evidence: Evidence, moved: number)
	evidence.spins += 1
	if moved > MovementEvidence.SpinMoveStuds then
		evidence.movedSpins += 1
	end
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
		if new == Enum.HumanoidStateType.Jumping or new == Enum.HumanoidStateType.Freefall then
			local root = humanoid.RootPart
			if root then
				MovementEvidence.leftGround(evidence, root.Position.Y)
			end
		end
		if new == Enum.HumanoidStateType.Jumping then
			MovementEvidence.jumped(evidence, allowance())
		elseif GROUNDED[new] then
			MovementEvidence.landed(evidence)
		end
	end)
end

function MovementEvidence.line(id: number, evidence: Evidence): string
	return `[Movement] stats {id} jumps={evidence.jumps} overAllowance={evidence.overAllowance} maxAirJumps={evidence.maxAirJumps} highFlights={evidence.highFlights} maxRise={string.format(
		"%.1f",
		evidence.maxRise
	)} spins={evidence.spins} movedSpins={evidence.movedSpins}`
end

return table.freeze(MovementEvidence)
