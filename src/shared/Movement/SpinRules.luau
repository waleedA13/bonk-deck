--!strict
-- The banana peel spin (#66) on the client. The server decides who spins and for how long: it sets the character
-- model's `SpinEndsAt` attribute (server time) and the Humanoid's walk speed and jump height to 0 until then. The
-- spinner's client turns its own view one full circle over the spin (the first-person camera turns the character
-- with it, so everyone sees the spin) and refuses air jumps meanwhile. A bot has no client: BotService turns its
-- facing on the server with `track` and `lookAt`, and holds its fire. Feel owns anything more (stars, sound).
-- Pure. Spec: tests/unit/shared/Movement/SpinRules.spec.luau

local SpinRules = {}

-- After the spin, how long the aim code still leaves the turn alone: the spin's last step can land a frame late.
SpinRules.AimTailSeconds = 0.2

-- True while server time `now` is before a published `SpinEndsAt` (anything that isn't a number is no spin).
function SpinRules.isSpinning(endsAt: unknown, now: number): boolean
	return typeof(endsAt) == "number" and now < endsAt
end

-- True while the player's own turn scaling (AimController's Sensitivity on touch and gamepad) must leave the camera
-- alone: during the spin and a short tail, so the spin is exactly one full turn whatever the setting. Never with
-- Reduced Motion on (`reducedMotion`): SpinController doesn't turn the view then, so the player's own turn keeps
-- its Sensitivity and scope scaling.
function SpinRules.holdsAim(endsAt: unknown, now: number, reducedMotion: boolean): boolean
	return not reducedMotion and typeof(endsAt) == "number" and now < endsAt + SpinRules.AimTailSeconds
end

-- How far the view has turned (radians, 0 to one full circle) at `now` in a spin from `startedAt` to `endsAt`.
function SpinRules.turnAt(startedAt: number, endsAt: number, now: number): number
	local length = endsAt - startedAt
	if length <= 0 then
		return 2 * math.pi
	end
	return math.clamp((now - startedAt) / length, 0, 1) * 2 * math.pi
end

-- Where a spinner faces at `now`: `look` (its flat facing at the slip) turned by `turnAt`, the same way a player's
-- view turns.
function SpinRules.lookAt(look: Vector3, startedAt: number, endsAt: number, now: number): Vector3
	return CFrame.Angles(0, SpinRules.turnAt(startedAt, endsAt, now), 0) * look
end

export type Spin = { startedAt: number, endsAt: number, look: Vector3 }

-- A spin seen from the server's side (a bot): `spin` is the one in progress (or nil), `endsAt` the model's
-- `SpinEndsAt`, `facing` where the body looks now. Nil when not spinning; the same spin while it runs; a new one
-- (from now and the flat facing, or +Z when that is straight up or down) on a new slip.
function SpinRules.track(spin: Spin?, endsAt: unknown, now: number, facing: Vector3): Spin?
	if typeof(endsAt) ~= "number" or not SpinRules.isSpinning(endsAt, now) then
		return nil
	end
	if spin and spin.endsAt == endsAt then
		return spin
	end
	local look = Vector3.new(facing.X, 0, facing.Z)
	return { startedAt = now, endsAt = endsAt, look = if look.Magnitude > 0.1 then look.Unit else Vector3.zAxis }
end

return table.freeze(SpinRules)
