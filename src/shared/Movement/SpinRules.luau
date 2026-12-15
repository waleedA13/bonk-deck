--!strict
-- The banana peel spin (#66) on the client. The server decides who spins and for how long: it sets the character
-- model's `SpinEndsAt` attribute (server time) and the Humanoid's walk speed and jump height to 0 until then. The
-- spinner's client turns its own view one full circle over the spin (the first-person camera turns the character
-- with it, so everyone sees the spin) and refuses air jumps meanwhile. Feel owns anything more (stars, sound).
-- Pure. Spec: tests/unit/shared/Movement/SpinRules.spec.luau

local SpinRules = {}

-- True while server time `now` is before a published `SpinEndsAt` (anything that isn't a number is no spin).
function SpinRules.isSpinning(endsAt: unknown, now: number): boolean
	return typeof(endsAt) == "number" and now < endsAt
end

-- How far the view has turned (radians, 0 to one full circle) at `now` in a spin from `startedAt` to `endsAt`.
function SpinRules.turnAt(startedAt: number, endsAt: number, now: number): number
	local length = endsAt - startedAt
	if length <= 0 then
		return 2 * math.pi
	end
	return math.clamp((now - startedAt) / length, 0, 1) * 2 * math.pi
end

return table.freeze(SpinRules)
