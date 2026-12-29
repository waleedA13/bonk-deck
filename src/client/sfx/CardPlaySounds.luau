--!strict
-- What nine cards sound like as they give their power, right after CardPlay (#181, #138): shakoifish-dotcom's recipes
-- from https://github.com/waleedA13/bonk-deck/issues/181#issuecomment-7976620271, original Creator Store clips by id.
-- The delays follow the cards' looks (#138: CardMomentLook, CardWearLook): change them together. Spam Clicker and Bubble
-- Wrap Armor have the later ones from https://github.com/waleedA13/bonk-deck/pull/242#issuecomment-8141537257.
-- No sound per step or per shot: footsteps and guns already play there.
-- Spec: tests/unit/client/sfx/CardPlaySounds.spec.luau

local SoundRecipe = require(script.Parent.SoundRecipe)

local clip = SoundRecipe.clip
local stack = SoundRecipe.stack

local CardPlaySounds: { [string]: SoundRecipe.Sound } = {
	-- two shoe squeaks, then a dash
	ZoomiesPlay = stack(clip({ { 9117183955, 0.164, 0.006 } }, 1.15, 0.069), true, {
		clip({ { 9117183955, 0.19, 0.006 } }, 1.4, 0.085, 0.1),
		clip({ { 9125805758, 0.714, 1.45 } }, 1.15, 0.342, 0.17),
		clip({ { 9113863640, 0.349, 0 } }, 1.3, 0.126, 0.17),
	}),
	-- a puff of air and a rush
	RocketNoodlesPlay = stack(clip({ { 9114578351, 0.575, 0 } }, 0.9, 0.197), true, {
		clip({ { 9117892017, 0.073, 0.11 } }, 0.75, 0.227, 0.015),
		clip({ { 9125805758, 0.456, 1.45 } }, 0.8, 0.333, 0.04),
	}),
	-- button clicks that speed up; the last and loudest is the finger's one press, at 0.2 s
	SpamClickerPlay = stack(clip({ { 9119713923, 0.191, 0.004 } }, 0.5, 0.029), true, {
		clip({ { 9119713923, 0.22, 0.004 } }, 0.55, 0.029, 0.08),
		clip({ { 9119713923, 0.239, 0.004 } }, 0.6, 0.034, 0.14),
		clip({ { 9119713923, 0.266, 0.004 } }, 0.66, 0.034, 0.18),
		clip({ { 9119713923, 0.291, 0.004 } }, 0.72, 0.034, 0.2),
		clip({ { 9113562288, 0.39, 0 } }, 1.1, 0.065, 0.2),
		clip({ { 9113863640, 0.442, 0 } }, 1.6, 0.161, 0.2),
	}),
	-- tossed, peeled at 0.21 s, splat on the floor at 0.5 s
	BananaDropPlay = stack(clip({ { 9113863640, 0.62, 0 } }, 1.5, 0.149), true, {
		clip({ { 9113836687, 0.422, 0.008 } }, 0.95, 0.097, 0.21),
		clip({ { 9113663566, 0.376, 0.095 } }, 0.95, 0.114, 0.5),
		clip({ { 9113854234, 1.162, 0.01 } }, 1.1, 0.217, 0.5),
	}),
	-- small pops as the bubbles swell on your arm, then the wrap pulls tight at 0.24 s, before the arm goes down
	BubbleWrapArmorPlay = stack(clip({ { 9113263649, 0.115, 0.001 } }, 1.7, 0.081), true, {
		clip({ { 9113263649, 0.132, 0.001 } }, 1.9, 0.091, 0.04),
		clip({ { 9113263649, 0.153, 0.001 } }, 2.1, 0.107, 0.08),
		clip({ { 9113263649, 0.176, 0.001 } }, 2.35, 0.12, 0.12),
		clip({ { 9113263649, 0.181, 0.001 } }, 2.6, 0.131, 0.16),
		clip({ { 9117410302, 0.896, 0.587 } }, 1, 0.397, 0.1),
		clip({ { 9113263649, 0.213, 0.001 } }, 1.25, 0.179, 0.24),
		clip({ { 9113863640, 0.576, 0 } }, 1.1, 0.134, 0.24),
	}),
	-- a squish, then the butter pops out of the fist at 0.19 s
	ButterFingersPlay = stack(clip({ { 9113663566, 0.3, 0.095 } }, 1.35, 0.11), true, {
		clip({ { 9113537810, 0.613, 0.034 } }, 1.35, 0.093, 0.19),
		clip({ { 9125805758, 0.604, 1.5 } }, 1.2, 0.19, 0.2),
		clip({ { 9113863640, 0.634, 0 } }, 1.8, 0.165, 0.19),
	}),
	-- one squirt at 0.16 s, three splats from 0.37 s
	SauceTrailPlay = stack(clip({ { 9113863640, 0.422, 0 } }, 1.2, 0.123), true, {
		clip({ { 9113663566, 0.278, 0.095 } }, 0.8, 0.1, 0.16),
		clip({ { 9113663566, 0.276, 0.095 } }, 1.15, 0.084, 0.37),
		clip({ { 9113663566, 0.324, 0.095 } }, 1.3, 0.094, 0.46),
		clip({ { 9113663566, 0.36, 0.095 } }, 1, 0.121, 0.55),
	}),
	-- gloves whirl faster, then clap at 0.44 s
	FastHandsPlay = stack(clip({ { 9125805758, 0.341, 1.4 } }, 1, 0.154), true, {
		clip({ { 9125805758, 0.397, 1.4 } }, 1.2, 0.138, 0.15),
		clip({ { 9125805758, 0.447, 1.4 } }, 1.45, 0.125, 0.26),
		clip({ { 9125805758, 0.505, 1.4 } }, 1.7, 0.175, 0.34),
		clip({ { 9114348888, 0.622, 0.001 } }, 0.9, 0.178, 0.44),
		clip({ { 9113562288, 0.359, 0 } }, 1.2, 0.07, 0.44),
		clip({ { 9113863640, 0.432, 0 } }, 1.2, 0.142, 0.44),
	}),
	-- the jaw snaps shut at 0.09 s on a drum hit, then a quiet ting
	MewingStreakPlay = stack(clip({ { 9125805758, 0.366, 1.45 } }, 1.2, 0.121), true, {
		clip({ { 9125514525, 0.174, 0 } }, 1, 0.3, 0.09),
		clip({ { 9116546067, 0.123, 0 } }, 1.5, 0.076, 0.09),
		clip({ { 9117042092, 0.099, 0.175 } }, 1.25, 0.253, 0.14),
		clip({ { 9117042092, 0.088, 0.175 } }, 1.25, 0.527, 0.14),
		clip({ { 9117042092, 0.062, 0.175 } }, 1.25, 0.902, 0.14),
		clip({ { 9119713923, 0.125, 0.004 } }, 0.5, 0.029, 0.33),
	}),
}

return table.freeze(CardPlaySounds)
