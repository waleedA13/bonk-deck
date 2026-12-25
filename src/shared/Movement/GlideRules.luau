--!strict
-- The slow fall (#205, Gravity Is Optional): the server publishes each player's allowance as the Player attribute
-- `FallSpeedCut` (0.75 = falls 75% slower, 0 without the card); the client applies it to its own body while jump is
-- held (client/Movement/GlideController).
-- A fall's time goes with 1 / sqrt(gravity), so falling at a quarter of the speed takes a sixteenth of gravity, not a
-- quarter of it.
-- Gravity alone isn't enough: a jump turns mid-frame, and the rest of that frame at full gravity (up to 6.5 studs/s at
-- 30 fps) cuts the 1.08 s to 0.87 s on average. So the speed is also held to what a slowed fall has at that depth. That
-- keeps the average within 5% at 30 fps and 3% at 60, and a late press (already falling fast) slows the fall at once.
-- Only ever slows a fall, never lifts: the 18 stud flight cap (AirJumpRules) stands.
-- Server Authority is off (HANDOFF §7), so a modified client can fall as it likes; no damage depends on it.
-- Pure. Spec: tests/unit/shared/Movement/GlideRules.spec.luau

local GlideRules = {}

GlideRules.Config = table.freeze({
	MaxCut = 0.9, -- whatever the cards say, a fall never stops
})

export type State = {
	topY: number?, -- the root's height where this fall started (nil: not seen yet)
}

-- A usable share from anything (the attribute is read on the client): 0 to MaxCut.
function GlideRules.cut(value: unknown): number
	if typeof(value) ~= "number" or value ~= value then
		return 0
	end
	return math.clamp(value, 0, GlideRules.Config.MaxCut)
end

function GlideRules.new(): State
	return { topY = nil }
end

-- One frame, before physics, for a root at `rootY` with vertical speed `speedY`. `falling`: the Humanoid is in Freefall,
-- spinning or not. `held`: jump is held and the body may glide (alive, not anchored, knocked out or spinning). Returns
-- the part of gravity to take away (studs/s², 0: none) and, when the body falls faster than a slowed fall does here, the
-- vertical speed to set.
function GlideRules.step(
	state: State,
	falling: boolean,
	held: boolean,
	cut: number,
	rootY: number,
	speedY: number,
	gravity: number
): (number, number?)
	local down = falling and speedY <= 0 -- 0 counts: a body stepping off a ledge starts its fall at 0
	-- A fall first seen halfway (the card played in mid-air) started above here, by its speed.
	local seen = state.topY or rootY + (if down then speedY * speedY / (2 * gravity) else 0)
	-- The higher of the two: a fall moved up (a teleport) starts over there, from the old top it would hang in the air.
	local top = if down then math.max(seen, rootY) else rootY
	state.topY = top
	if not down or not held or cut <= 0 then
		return 0, nil
	end
	local share = 1 - cut
	local fallen = top - rootY
	local slowed = -share * math.sqrt(2 * gravity * fallen)
	return gravity * (1 - share * share), if speedY < slowed then slowed else nil
end

return table.freeze(GlideRules)
