--!strict
-- A capped air jump (#66, the flight cap in shared/Movement/AirJumpRules). The Jumping state jumps by JumpHeight
-- (it overrides a velocity set beforehand), so a capped jump lowers JumpHeight on this client for the one
-- simulation step that applies it, then puts the server's back (unless the server changed it meanwhile). Keeping
-- the real Jumping state keeps the jump animation and the server's jump evidence.
-- JumpHeight is stored as a float: the value read back after a write is not the double written, so the restore
-- compares against the read-back. One pending restore per Humanoid, so a second press before the step (a phone
-- with a gamepad) never saves the lowered value as the server's.
-- Spec: tests/unit/client/Movement/CappedJump.spec.luau

local CappedJump = {}

-- A jump this close to the server's height (studs) isn't lowered: the speed's sqrt and square drift a little.
CappedJump.Tolerance = 1e-3

type Pending = { saved: number, applied: number }

local pending: { [Humanoid]: Pending } = {}

-- The server's JumpHeight for `humanoid`, the height an air jump starts from: while a lowered jump waits for its
-- step, the saved value, never the lowered one.
function CappedJump.serverHeight(humanoid: Humanoid): number
	local entry = pending[humanoid]
	if entry and humanoid.JumpHeight == entry.applied then
		return entry.saved
	end
	return humanoid.JumpHeight
end

-- Jumps (`jump`) at `height` studs. `defer` runs its callback after the simulation step that applies the jump.
function CappedJump.apply(humanoid: Humanoid, height: number, jump: () -> (), defer: (() -> ()) -> ())
	local earlier = pending[humanoid]
	if earlier and humanoid.JumpHeight == earlier.applied then
		humanoid.JumpHeight = earlier.saved -- a press before the step: start from the server's value again
	end
	pending[humanoid] = nil
	local saved = humanoid.JumpHeight
	if height >= saved - CappedJump.Tolerance then
		jump()
		return
	end
	humanoid.JumpHeight = height
	local entry = { saved = saved, applied = humanoid.JumpHeight }
	pending[humanoid] = entry
	jump()
	defer(function()
		if pending[humanoid] ~= entry then
			return -- a later press owns the restore
		end
		pending[humanoid] = nil
		if humanoid.JumpHeight == entry.applied then
			humanoid.JumpHeight = entry.saved
		end
	end)
end

return table.freeze(CappedJump)
