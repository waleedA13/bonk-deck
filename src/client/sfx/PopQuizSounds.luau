--!strict
-- The popcorn knockout (#451): the body swells, bursts, and the kernels pop in the air over a rustle of their bag. Only
-- clips the game already has. The moments are PopQuizLook's, so the sound can't slip off the picture.
-- Spec: tests/unit/client/sfx/PopQuizSounds.spec.luau

local PopQuizLook = require(script.Parent.Parent.vfx.PopQuizLook)
local SoundRecipe = require(script.Parent.SoundRecipe)

local POP = PopQuizLook.POP

local function clip(
	takes: { { number } },
	speed: number | { number },
	length: number,
	delay: number?
): SoundRecipe.Sound
	local sound = SoundRecipe.clip(takes, speed, length, delay)
	sound.source = string.gsub(sound.source, "2026%-12%-23 %(#181%)", "2026-12-31 (#451)")
	return sound
end

local PopQuizSounds: { [string]: SoundRecipe.Sound } = {
	PopQuiz = SoundRecipe.stack(clip({ { 9113537810, 0.35, 0.034 } }, 1.1, 0.093), true, {
		-- the burst, the loudest of them
		clip({ { 9113263454, 0.6, 0 }, { 9113263444, 0.6, 0.007 }, { 9113263647, 0.6, 0 } }, { 0.78, 0.84 }, 0.14, POP),
		clip({ { 9113535217, 0.3, 0.028 } }, 1, 0.14, POP),
		clip({ { 9117409728, 0.8, 0.1 } }, 1.05, 0.35, POP + 0.04),
		clip({ { 9113263649, 0.22, 0.001 } }, 1.9, 0.1, POP + 0.09),
		clip({ { 9113263649, 0.2, 0.001 } }, 2.3, 0.1, POP + 0.15),
		clip({ { 9113263649, 0.17, 0.001 } }, 1.7, 0.1, POP + 0.23),
		clip({ { 9113263649, 0.13, 0.001 } }, 2.5, 0.1, POP + 0.31),
	}),
}

return PopQuizSounds
