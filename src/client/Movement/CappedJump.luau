--!strict
-- A capped air jump (#66, the flight cap in shared/Movement/AirJumpRules). The Jumping state jumps by JumpHeight
-- (it overrides a velocity set beforehand), so a capped jump lowers JumpHeight on this client for the one
-- simulation step that applies it, then puts the server's back (unless the server changed it meanwhile). Keeping
-- the real Jumping state keeps the jump animation and the server's jump evidence.
-- Spec: tests/unit/client/Movement/CappedJump.spec.luau

local CappedJump = {}

-- The server's JumpHeight for `humanoid`, the height an air jump starts from.
function CappedJump.serverHeight(humanoid: Humanoid): number
	return humanoid.JumpHeight
end

-- Jumps (`jump`) at `height` studs. `defer` runs its callback after the simulation step that applies the jump.
function CappedJump.apply(humanoid: Humanoid, height: number, jump: () -> (), defer: (() -> ()) -> ())
	local saved = humanoid.JumpHeight
	humanoid.JumpHeight = height
	jump()
	defer(function()
		if humanoid.JumpHeight == height then
			humanoid.JumpHeight = saved
		end
	end)
end

return table.freeze(CappedJump)
