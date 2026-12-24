--!strict
-- What restarts a healing card's wait (#105), per character life: when the body last moved and when it last shot.
-- Moving is judged from the server's own position samples, never from anything a client says: the body has moved once
-- it is more than CombatConfig.StillRadius from the spot it stood on, whatever moved it, and that place is the new
-- spot. So jitter inside the radius never counts, and a slow walk always does in the end. Works the same for bots.
-- Pure; one small table per life, nothing made per sample. The heal itself: CardBuild.healTick.
-- Spec: tests/unit/server/Combat/HealClock.spec.luau

local CombatConfig = require(script.Parent.CombatConfig)

local HealClock = {}

export type Clock = {
	spot: Vector3?, -- where the body stands; nil until the first sample
	movedAt: number, -- server time
	shotAt: number, -- server time of the last accepted shot
}

-- A new life at server time `t`: both waits start now.
function HealClock.new(t: number): Clock
	return { spot = nil, movedAt = t, shotAt = t }
end

-- One position sample of the body at server time `t`.
function HealClock.sample(clock: Clock, position: Vector3, t: number)
	local spot = clock.spot
	if spot == nil then
		clock.spot = position
	elseif (position - spot).Magnitude > CombatConfig.StillRadius then
		clock.spot = position
		clock.movedAt = t
	end
end

-- The server accepted a shot at server time `t`.
function HealClock.shot(clock: Clock, t: number)
	clock.shotAt = t
end

return table.freeze(HealClock)
