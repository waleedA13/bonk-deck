--!strict
-- Your hits in a row (#315): the same hit sound, a semitone higher each time. The server counts them (#314). Pure.
-- Spec: tests/unit/client/vfx/HitPitch.spec.luau

local HitPitch = {}

HitPitch.MAX_STEPS = 5 -- semitones above the first hit

-- The speed for a HitLanded payload's hit sound (Sfx.play); nil for somebody else's hit, which keeps its random pitch:
-- six players climbing at once would be noise. Your first hit gets 1, or its random pitch could top the second.
function HitPitch.speed(payload: any, me: number): number?
	if payload.attacker ~= me then
		return nil
	end
	local streak = if type(payload.hitStreak) == "number" then payload.hitStreak else 1
	return 2 ^ (math.clamp(streak - 1, 0, HitPitch.MAX_STEPS) / 12)
end

return table.freeze(HitPitch)
