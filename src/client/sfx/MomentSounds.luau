--!strict
-- Sounds for moments that were silent (#181): your dodge, the card you pick, the food guns' reloads, being hit and the
-- storm's start. Original Creator Store clips by id, looked up and picked by ear by shakoifish-dotcom 2026-12-28. The
-- banana peel's two, the storm's damage, your own knockout and the round's start and end (#28) are from 2026-12-30, the
-- shop's four (#451) from 2026-12-31.
-- The levels were measured in Studio through the game's own Sfx: shots peak at 0.6 to 0.8, the dodge at 0.2, a pick at
-- 0.4, the reloads at 0.2 (like PistolReload), being hit at 0.3, the storm at 0.46. The shop's were measured through a
-- stand-in with Sfx's fader: the bell at 0.59, the crown at 0.54, a purchase at 0.47.
-- Spec: tests/unit/client/sfx/MomentSounds.spec.luau

local SoundRecipe = require(script.Parent.SoundRecipe)

local stack = SoundRecipe.stack

-- SoundRecipe's source line has the day of its first recipes; these are from other days.
local function pickedOn(day: string)
	return function(
		takes: { { number } },
		speed: number | { number },
		length: number,
		delay: number?
	): SoundRecipe.Sound
		local sound = SoundRecipe.clip(takes, speed, length, delay)
		sound.source = string.gsub(sound.source, "2026%-12%-23 %(#181%)", day)
		return sound
	end
end

local clip = pickedOn("2026-12-28 (#181)")
local clip28 = pickedOn("2026-12-30 (#28)")
local clip451 = pickedOn("2026-12-31 (#451)")

local MomentSounds: { [string]: SoundRecipe.Sound } = {
	-- air first and foremost, then a cloth flap for the body and a slow swing for some weight; loudest 0.05 s in
	Dodge = stack(
		clip(
			{ { 9120972321, 0.883, 0.036 }, { 9120972444, 2.206, 0 }, { 9120972323, 1.847, 0.036 } },
			{ 0.97, 1.06 },
			0.26
		),
		false,
		{
			clip(
				{ { 9113819689, 0.346, 0.049 }, { 9113820125, 0.348, 0.047 }, { 9113818802, 0.33, 0.023 } },
				{ 1, 1.1 },
				0.16
			),
			clip(
				{ { 9120728815, 0.202, 0.046 }, { 9120729007, 0.249, 0.031 }, { 9120728883, 0.186, 0.058 } },
				1.15,
				0.2
			),
		}
	),
	-- DeckAdd's card flick, air while the card flies, a slap and a pop as it lands in your hand (DraftScreen: SNAP + FLY)
	CardPick = stack(
		clip({ { 9114035590, 2, 0.455 }, { 9114035348, 4.2, 0.595 }, { 9114035710, 4.5, 0.165 } }, { 0.97, 1.03 }, 0.15),
		false,
		{
			clip({ { 9120972321, 0.701, 0 }, { 9120972323, 1.467, 0 } }, 1.15, 0.22, 0.1),
			clip({ { 9113562288, 0.3, 0 } }, 1.1, 0.1, 0.29),
			clip({ { 9117183955, 0.256, 0 }, { 9117183621, 0.481, 0 } }, 1.15, 0.12, 0.29),
		}
	),
	-- The food guns' reloads, one sound per part: WeaponSounds plays each at its share of the real reload.
	-- Chicken: a grab, the empty one squeaks out, the new one is shoved in, ready
	ChickenReloadGrab = stack(
		clip({ { 9113248780, 0.3, 0 }, { 9113250227, 0.3, 0.048 } }, { 0.97, 1.03 }, 0.15),
		true,
		{}
	),
	ChickenReloadSqueak = stack(clip({ { 9125994313, 0.3, 0.004 } }, 0.8, 0.2), true, {}),
	ChickenReloadSeat = stack(clip({ { 9117531572, 0.2, 0 } }, 1, 0.2), true, {
		clip({ { 9113562288, 0.2, 0 } }, 0.85, 0.12),
	}),
	ChickenReloadReady = stack(clip({ { 9119713923, 0.35, 0.004 } }, 1, 0.05), true, {}),
	-- Noodle: a lower grab, the old tube pops off, the new one is shoved in, ready
	NoodleReloadGrab = stack(
		clip({ { 9113248780, 0.35, 0 }, { 9113250227, 0.35, 0.048 } }, { 0.88, 0.92 }, 0.15),
		true,
		{}
	),
	NoodleReloadPop = stack(clip({ { 9119669532, 0.8, 0.008 } }, 0.8, 0.2), true, {}),
	NoodleReloadSeat = stack(clip({ { 9114578351, 0.3, 0 } }, 1, 0.25), true, {
		clip({ { 9113562288, 0.3, 0 } }, 0.75, 0.12),
	}),
	NoodleReloadReady = stack(clip({ { 9119713923, 0.35, 0.004 } }, 0.85, 0.05), true, {}),
	-- a dull pillow thump over the gun's hit sound, so "I got bonked" never sounds like "I bonked"
	BonkedYou = stack(
		clip(
			{ { 9117969687, 0.267, 0.019 }, { 9117969717, 0.226, 0.053 }, { 9117969878, 0.243, 0.032 } },
			{ 0.72, 0.78 },
			0.14
		),
		false,
		{
			clip(
				{ { 9120880314, 2.176, 0.003 }, { 9120880067, 2.103, 0.003 }, { 9120880810, 1.314, 0.004 } },
				0.85,
				0.14
			),
			clip({ { 9113535217, 0.26, 0 } }, 1, 0.15),
		}
	),
	-- a long whoosh with a low roll on its loudest point, 0.87 s in; once a round, so the biggest of the five
	StormStart = stack(clip({ { 9125805758, 1.1, 0.55 } }, 0.9, 1.35), true, {
		clip({ { 9116329927, 0.36, 0.08 } }, 0.8, 1.1, 0.72),
	}),
	-- something small and wet lands
	BananaPlop = stack(clip28({ { 9113663566, 0.35, 0.095 } }, 0.8, 0.12), true, {
		clip28({ { 9113537810, 0.22, 0.034 } }, 0.9, 0.093),
	}),
	-- the peel zips out from under a foot, air, and a small bounce at the end; on average your own is as loud as your own
	-- shot (Foam Popper), somebody else's (HitFeel.OTHER_VOLUME) still softer than the match music
	BananaSlip = stack(clip28({ { 9113836375, 1.8, 0.35 } }, 1.25, 0.227), true, {
		clip28({ { 9120972321, 1, 0.036 } }, 1.3, 0.26, 0.03),
		clip28({ { 9113863640, 0.6, 0 } }, 1.7, 0.161, 0.1),
	}),
	-- twice a second while you stand in the storm, so short and the quietest here: a hiss and a dull knock
	StormHurt = stack(
		clip28(
			{ { 9117892017, 0.13, 0.05 }, { 9117892017, 0.13, 0.11 }, { 9117892017, 0.13, 0.17 } },
			{ 1.1, 1.25 },
			0.1
		),
		false,
		{
			clip28(
				{ { 9120880314, 1.43, 0.003 }, { 9120880067, 1.36, 0.003 }, { 9120880810, 0.85, 0.004 } },
				0.8,
				0.14
			),
		}
	),
	-- you go down: a low thump and a sinking boink, then your tray hits the floor as the card slams in, and bounces twice
	KnockedOut = stack(clip28({ { 9113535217, 0.9, 0.028 } }, 0.8, 0.15), true, {
		clip28({ { 9113854234, 0.8, 0.01 } }, 0.7, 0.217),
		clip28({ { 9116546067, 0.3, 0 } }, 0.8, 0.2, 0.09),
		clip28({ { 9116546067, 0.135, 0 } }, 0.95, 0.15, 0.36),
		clip28({ { 9116546067, 0.067, 0 } }, 1.1, 0.12, 0.53),
	}),
	-- Drums only, no notes: these two are heard over the match's music, which is in another key than our chimes.
	-- ba-da-BONK: two taps, each higher, then the big hollow one with a tray under it
	RoundStart = stack(clip28({ { 9125514525, 0.25, 0 } }, 1.15, 0.2), true, {
		clip28({ { 9125514525, 0.32, 0 } }, 1.35, 0.2, 0.11),
		clip28({ { 9125514525, 0.38, 0 } }, 0.9, 0.323, 0.22),
		clip28({ { 9114578351, 0.3, 0 } }, 0.85, 0.223, 0.22),
		clip28({ { 9113535217, 0.38, 0.028 } }, 1, 0.15, 0.22),
		clip28({ { 9116546067, 0.11, 0 } }, 0.9, 0.09, 0.22),
	}),
	-- ba-dum-tss: the drummer's comment on a joke, two drums down and a cymbal
	RoundEnd = stack(clip28({ { 9125514525, 0.4, 0 } }, 1.05, 0.25), true, {
		clip28({ { 9125514525, 0.5, 0 } }, 0.8, 0.323, 0.17),
		clip28({ { 9125514525, 0.2, 0 } }, 1.5, 0.15, 0.42),
		clip28({ { 9114024181, 0.4, 0.001 } }, 1.15, 0.9, 0.42),
	}),
	-- Capy's hand on the counter's bell: ding-ding. KnockoutConfirm rings twice too, but lower, and its first ring is quiet
	ShopBell = stack(clip451({ { 9114058992, 5.56, 0.067 } }, 1, 0.14), true, {
		clip451({ { 9114058992, 6.94, 0.067 } }, 1.06, 0.954, 0.15),
	}),
	-- the cheese crown lands: a clonk with something wet in it, then its mouse squeaks. Meant to play with AwardsWin
	BigCheese = stack(clip451({ { 9116546067, 0.5, 0 } }, 0.9, 0.18), true, {
		clip451({ { 9114447920, 0.71, 0.179 } }, 1, 0.2, 0.01),
		clip451({ { 9118058012, 9.52, 0.658 } }, 1.25, 0.437, 0.08),
	}),
	-- the lever springs up and the toast flies out, ding, and a corner is bitten off
	Toasted = stack(clip451({ { 9119580104, 9, 0 } }, 0.9, 0.135), true, {
		clip451({ { 9117841863, 0.82, 0.014 } }, 0.85, 0.127, 0.01),
		clip451({ { 9114058992, 2.33, 0.067 } }, 1.25, 0.875, 0.04),
		clip451({ { 9113660777, 0.39, 0.097 } }, 1.05, 0.315, 0.22),
	}),
	-- a purchase went through: the item pops off its spring, YOURS! is stamped on, and Capy's bell climbs the menu theme's
	-- chord (B, D sharp, F sharp). Played on the frame the item jumps
	ShopBought = stack(clip451({ { 9117841863, 1.25, 0.014 } }, 1.1, 0.143), true, {
		clip451({ { 9125482360, 0.58, 0.385 } }, 1, 0.25, 0.41),
		clip451({ { 9114058992, 4.2, 0.067 } }, 0.975, 0.117, 0.44),
		clip451({ { 9114058992, 5, 0.067 } }, 1.228, 0.147, 0.55),
		clip451({ { 9114058992, 5.6, 0.067 } }, 1.46, 0.73, 0.66),
	}),
}

return MomentSounds
