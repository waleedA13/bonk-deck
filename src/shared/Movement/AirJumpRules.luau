--!strict
-- Air jumps (#66, Triple Jump): the server publishes each player's allowance as the Player attribute `AirJumps`
-- (from CardBuild.airJumps, capped here); the client spends one per jump while airborne and refills them on a
-- landing it has checked is real floor. Pure, no services.
-- The cap: Triple Jump gives at most MaxAirJumps. Copies round down (1, 1, then 0 for the 3rd), and the draft never
-- offers a copy that adds nothing, so a player never owns a 3rd; the cap makes sure of it.
-- Grounded is not `FloorMaterial`: the Humanoid reports a floor while touching a wall at some angles, and a refill
-- there lets players climb anything (vault: LihFolk Characters and Humanoids, the wall-jump exploit). The client
-- refills only when a ray down finds a surface whose normal points mostly up (MinFloorNormalY).
-- The flight cap (decided by the person, #66): a whole flight, the ground jump plus every air jump, lifts the root
-- at most MaxJumpRise over the height it left real floor at (walking off a ledge counts). An air jump that would go
-- higher is slowed to peak right at the cap; with under MinHeadroom left the press is refused and spends nothing.
-- The ground jump is capped on the server: CharacterMovement.jumpHeight never sets JumpHeight above MaxJumpRise, so
-- 4 or more Moon Shoes copies stop adding height there.
-- So stacked Moon Shoes and Triple Jumps can't clear the Cafeteria's 32 stud outer walls from its tallest cover
-- (HANDOFF §7 and Known issues: maps keep cover + MaxJumpRise + 2 under their outer walls). Jumps under the cap
-- keep their normal speed (Moon Shoes alone, or 1 Triple Jump without Moon Shoes).
-- Server Authority is off (HANDOFF §7), so a modified client can ignore this; the server logs jumps against the
-- allowance as evidence only (MovementEvidence).
-- Spec: tests/unit/shared/Movement/AirJumpRules.spec.luau

local AirJumpRules = {}

AirJumpRules.Config = table.freeze({
	MaxAirJumps = 2, -- Triple Jump's cap (decided, #66)
	MinFloorNormalY = 0.55, -- a landing on anything steeper doesn't refill
	MaxJumpRise = 18, -- studs a whole flight can lift the root over its takeoff (Studio: clears no 32 stud wall)
	MinHeadroom = 0.5, -- studs: an air jump with less room than this under the cap is refused
})

export type State = {
	allowance: number,
	left: number,
	onFloor: boolean, -- the last landing was on real floor
	takeoffY: number?, -- the root's height when it last left real floor (nil: never seen floor)
}

-- A usable allowance from anything (the attribute is read on the client): whole jumps, 0 to MaxAirJumps.
function AirJumpRules.allowance(value: unknown): number
	if typeof(value) ~= "number" or value ~= value then
		return 0
	end
	return math.clamp(math.floor(value), 0, AirJumpRules.Config.MaxAirJumps)
end

function AirJumpRules.new(): State
	return { allowance = 0, left = 0, onFloor = false, takeoffY = nil }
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
		state.onFloor = false
		return false
	end
	state.onFloor = true
	state.left = state.allowance
	return true
end

-- The Humanoid left the ground (jumped or walked off a ledge) with its root at `rootY`. Only leaving real floor
-- sets the takeoff: after a wall or a steep slope the flight keeps the old one, so walls can't ratchet it up.
function AirJumpRules.leaveGround(state: State, rootY: number)
	if state.onFloor then
		state.takeoffY = rootY
	end
	state.onFloor = false
end

-- The upward speed for an air jump from root height `currentY`: the normal speed for `jumpHeight`, but no more
-- than the speed that peaks at `takeoffY + maxRise` under `gravity`. Nil (refused) when the jump would rise less
-- than MinHeadroom: too close to the cap, or no jump height (JumpHeight 0 during a spin).
function AirJumpRules.velocityFor(
	currentY: number,
	takeoffY: number,
	jumpHeight: number,
	gravity: number,
	maxRise: number
): number?
	local rise = math.min(math.max(jumpHeight, 0), takeoffY + maxRise - currentY)
	if not (rise >= AirJumpRules.Config.MinHeadroom) then
		return nil
	end
	return math.sqrt(2 * gravity * rise)
end

-- One air jump press: spends an air jump and returns its upward speed, or nil (nothing spent) when it can't jump:
-- on the ground, spinning, none left, or too close to the cap. No takeoff seen yet: the flight starts here, and
-- later air jumps in it keep that takeoff.
function AirJumpRules.airJump(
	state: State,
	airborne: boolean,
	spinning: boolean,
	currentY: number,
	jumpHeight: number,
	gravity: number
): number?
	if not airborne or spinning or state.left < 1 then
		return nil
	end
	if state.takeoffY == nil then
		state.takeoffY = currentY
	end
	local v = AirJumpRules.velocityFor(
		currentY,
		state.takeoffY :: number,
		jumpHeight,
		gravity,
		AirJumpRules.Config.MaxJumpRise
	)
	if not v then
		return nil
	end
	state.left -= 1
	return v
end

return table.freeze(AirJumpRules)
