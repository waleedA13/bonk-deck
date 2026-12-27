--!strict
-- Your hits in a row (#315): the same hit sound, a semitone higher each time. The server counts them (#314). Pure.
-- Spec: tests/unit/client/vfx/HitPitch.spec.luau

local HitPitch = {}

HitPitch.MAX_STEPS = 5 -- semitones above the first hit

-- The playback speed for a HitLanded payload's hit sound; nil leaves the sound as it is.
-- Only your own hits climb: six players shooting would be noise.
function HitPitch.speed(payload: any, me: number): number?
	local streak = payload.hitStreak
	if payload.attacker ~= me or type(streak) ~= "number" or streak < 2 then
		return nil
	end
	return 2 ^ (math.min(streak - 1, HitPitch.MAX_STEPS) / 12)
end

return table.freeze(HitPitch)
