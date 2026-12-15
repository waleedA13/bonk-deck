--!strict
-- Air jumps (#66, Triple Jump): the server publishes each player's allowance as the Player attribute `AirJumps`
-- (from CardBuild.airJumps, capped here); the client spends one per jump while airborne and refills them on a
-- landing it has checked is real floor. Pure, no services.
-- The cap: Triple Jump gives at most MaxAirJumps. Copies round down (1, 1, then 0 for the 3rd), and the draft never
-- offers a copy that adds nothing, so a player never owns a 3rd; the cap makes sure of it.
-- Grounded is not `FloorMaterial`: the Humanoid reports a floor while touching a wall at some angles, and a refill
-- there lets players climb anything (vault: LihFolk Characters and Humanoids, the wall-jump exploit). The client
-- refills only when a ray down finds a surface whose normal points mostly up (MinFloorNormalY).
-- Server Authority is off (HANDOFF §7), so a modified client can ignore this; the server logs jumps against the
-- allowance as evidence only (MovementEvidence).
-- Spec: tests/unit/shared/Movement/AirJumpRules.spec.luau

local AirJumpRules = {}

AirJumpRules.Config = table.freeze({
	MaxAirJumps = 2, -- Triple Jump's cap (decided, #66)
	MinFloorNormalY = 0.55, -- a landing on anything steeper doesn't refill
})

export type State = {
	allowance: number,
	left: number,
}

-- A usable allowance from anything (the attribute is read on the client): whole jumps, 0 to MaxAirJumps.
function AirJumpRules.allowance(value: unknown): number
	if typeof(value) ~= "number" or value ~= value then
		return 0
	end
	return math.clamp(math.floor(value), 0, AirJumpRules.Config.MaxAirJumps)
end

function AirJumpRules.new(): State
	return { allowance = 0, left = 0 }
end

-- A new allowance (cards changed). A bigger one waits for the next landing; a smaller one applies at once.
function AirJumpRules.setAllowance(state: State, value: unknown)
	state.allowance = AirJumpRules.allowance(value)
	state.left = math.min(state.left, state.allowance)
end

-- Spends one air jump. Only in the air (the normal jump works from the ground) and never while spinning.
function AirJumpRules.tryAirJump(state: State, airborne: boolean, spinning: boolean): boolean
	if not airborne or spinning or state.left < 1 then
		return false
	end
	state.left -= 1
	return true
end

-- A landing on a floor whose up-normal is `floorNormalY` (nil: no floor found). Refills when it is real floor.
function AirJumpRules.land(state: State, floorNormalY: number?): boolean
	if not floorNormalY or floorNormalY < AirJumpRules.Config.MinFloorNormalY then
		return false
	end
	state.left = state.allowance
	return true
end

return table.freeze(AirJumpRules)
