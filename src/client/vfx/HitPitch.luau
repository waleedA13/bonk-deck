--!strict
-- Your hits in a row (#315): the same hit sound, a semitone higher each time. The server counts them (#314). Pure.
-- Spec: tests/unit/client/vfx/HitPitch.spec.luau

local HitPitch = {}

HitPitch.MAX_STEPS = 5 -- semitones above the first hit

-- The playback speed for a HitLanded payload's hit sound; nil leaves the sound as it is.
function HitPitch.speed(_payload: any, _me: number): number?
	return nil
end

return table.freeze(HitPitch)
