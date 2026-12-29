--!strict
-- What a card sounds like as it lands (#181, #138): the slam on your gun or the slap on your body (CardPieceFx plays
-- them with the burst), then 0.03 to 0.06 s later the card's own sound, on the beats of its look if it has one. The nine
-- cards missing here have theirs in CardPlaySounds.
-- Built only from original Creator Store clips the game already loads, each one shaped by speed and length: nothing
-- uploaded, no gun recordings, no voices. Your own cards only, as others' are not heard. Data for SoundManifest.
-- Spec: tests/unit/client/sfx/CardHitSounds.spec.luau, which holds the beats against the looks.

type Take = {
	ids: { string },
	source: string,
	volume: number,
	pitch: { number }?,
	maxLength: number?,
	starts: { number }?,
	gains: { number }?,
	rare: boolean?,
	delay: number?,
	layers: { Take }?,
}

local function source(title: string): string
	return `Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): {title} (SFX); found by search 2026-12 (#181), layered for #138 2026-12-27`
end

-- One clip: how loud, how fast, which seconds of its file, and how long after the card shows.
local function clip(
	id: number,
	title: string,
	gain: number,
	speed: number,
	from: number,
	length: number,
	delay: number?
): Take
	return {
		ids = { `rbxassetid://{id}` },
		source = source(title),
		volume = 1,
		pitch = { speed, speed },
		maxLength = length,
		starts = { from },
		gains = { gain },
		delay = delay,
	}
end

-- A card's own sound is heard once per play, so one take is enough.
local function stack(first: Take, layers: { Take }): Take
	first.rare = true
	first.layers = layers
	return first
end

local sounds: { [string]: Take } = {
	-- Every card that goes into the gun: a cardboard smack, a thump, and the hollow toy gun ringing for a moment.
	CardSlam = {
		ids = { "rbxassetid://9113564874", "rbxassetid://9113574140", "rbxassetid://9113568839" },
		source = source("Boxing Hits 6, 17, 20"),
		volume = 0.2,
		pitch = { 0.92, 1 },
		maxLength = 0.16,
		starts = { 0.02, 0, 0 },
		layers = {
			clip(9114348888, "Envelope Slam Down 16", 0.68, 1.05, 0.001, 0.12),
			clip(9114578351, "Giant Pvc Pipe Big Rubber Mallet Hits 6", 0.48, 0.95, 0, 0.2),
		},
	},
	-- The two for your body: a soft slap on yourself, no gun in it.
	CardSlap = {
		ids = {
			"rbxassetid://9118736023",
			"rbxassetid://9118736388",
			"rbxassetid://9118736375",
			"rbxassetid://9118736386",
		},
		source = source("Rubber Raft Slapping Punching 2, 4, 5, 3"),
		volume = 0.75,
		pitch = { 1.1, 1.2 },
		maxLength = 0.14,
		starts = { 0.013, 0.366, 0.426, 0.361 },
		gains = { 1.25, 1.2, 1.1, 0.75 },
		layers = {
			clip(9114457494, "Fist Hit Sofa 1", 0.25, 1, 0, 0.2),
			clip(9114348888, "Envelope Slam Down 16", 0.5, 1.25, 0.001, 0.1),
		},
	},
	-- One of Bubble Wrap Armor's bubbles, as the shield loses it. The same take three times, so quick hits overlap.
	BubblePop = {
		ids = { "rbxassetid://9113263649", "rbxassetid://9113263649", "rbxassetid://9113263649" },
		source = source("Balloon Pop 3"),
		volume = 0.3,
		pitch = { 1.6, 2.3 },
		maxLength = 0.2,
		starts = { 0.001, 0.001, 0.001 },
	},

	-- The toy jaws ratchet open, then snap shut at 0.13 s.
	VampireFangsPlay = stack(clip(9118043063, "Ratchet Comic 1", 0.5, 1.5, 0.09, 0.15), {
		clip(9119055161, "Shark Bite Smaller Teeth Snaps 4", 0.6, 0.95, 0.015, 0.2, 0.13),
		clip(9119056218, "Shark Bite Smaller Teeth Snaps 10", 0.35, 0.75, 0.01, 0.2, 0.13),
	}),
	-- One boot, then the other, each a springy boink.
	MoonShoesPlay = stack(clip(9113537810, "Boink Wet Suction Pop Blip Hollow 2", 0.7, 1, 0.055, 0.25), {
		clip(9113537936, "Boink Wet Suction Pop Blip Hollow 5", 0.7, 1.3, 0.354, 0.3, 0.13),
	}),
	-- Three puffs of air, each higher: one for every jump. The wings beat down on the second.
	TripleJumpPlay = stack(clip(9117017471, "Mouth Poof Blowing A Burst Of Air 2", 1.4, 0.85, 0.011, 0.1), {
		clip(9117017471, "Mouth Poof Blowing A Burst Of Air 2", 1.6, 1.07, 0.011, 0.12, 0.11),
		clip(9117017471, "Mouth Poof Blowing A Burst Of Air 2", 1.8, 1.35, 0.011, 0.28, 0.22),
	}),
	-- The padding puffs up, then wobbles.
	ThiccSkinPlay = stack(clip(9117019318, "Mouth Poof Blowing A Burst Of Air 10", 1.5, 0.7, 0.004, 0.14), {
		clip(9112752910, "Bubble Wobble Comic Bloops Slight Rhythm 4", 0.9, 1.05, 0.064, 0.4, 0.07),
	}),
	-- The gun fries: a sear that dies away, and the crust crunches as its crumbs fly. Two lengths of the sear make the fade.
	ExtraCrispyPlay = stack(clip(9119166425, "Sizzle Short And Explosive Sear 13", 0.33, 1, 0.102, 0.75), {
		clip(9113734831, "Celery Breaks 2", 1.1, 0.9, 0.503, 0.16, 1 / 15),
		clip(9119165650, "Sizzle Short And Explosive Sear 4", 0.45, 0.95, 0.207, 0.3),
	}),
	-- The big magazine is pushed up, locks, and its bolts click tight, each a step higher.
	BiggerMagPlay = stack(clip(9118043063, "Ratchet Comic 1", 0.3, 1.2, 0.09, 0.06), {
		clip(9117531572, "Plastic Ice Chest 2", 0.26, 0.85, 0, 0.27, 0.05),
		clip(9119716036, "Switch Cassette Deck Dbx Buttons Clicks 9", 0.9, 0.9, 0.049, 0.1, 0.13),
		clip(9119716036, "Switch Cassette Deck Dbx Buttons Clicks 9", 0.9, 1, 0.049, 0.1, 0.19),
		clip(9119716036, "Switch Cassette Deck Dbx Buttons Clicks 9", 0.9, 1.12, 0.049, 0.1, 0.25),
	}),
	-- Paper plates strapped on, one after the other.
	PaperPlateArmorPlay = stack(clip(9114348888, "Envelope Slam Down 16", 0.47, 1.3, 0.001, 0.1), {
		clip(9114348888, "Envelope Slam Down 16", 0.51, 1.45, 0.001, 0.1, 0.1),
		clip(9114348888, "Envelope Slam Down 16", 0.6, 1.6, 0.001, 0.12, 0.19),
		clip(9113562288, "Box Grab Department Store Type 1", 0.5, 1.1, 0, 0.2, 0.2),
	}),
	-- A knock on a hollow melon, and a wet one after it.
	MelonHeadPlay = stack(clip(9120917438, "Wood Impacts Soft Impacts On Temple Blocks 1", 1.8, 0.72, 0, 0.35), {
		clip(9113663566, "Cake Wet Splats 4", 0.45, 0.9, 0.095, 0.25, 0.06),
	}),
	-- The rubber chicken: squeezed, and let go again.
	ChickenBlasterPlay = stack(
		clip(9125994313, "Squeeze Toy Squeaky Rubber With Noisemaker Hits", 0.45, 0.9, 0, 0.16),
		{
			clip(9125994570, "Squeeze Toy Squeaky Rubber With Noisemaker Hits", 0.45, 1.2, 0, 0.3, 0.19),
		}
	),
	-- The pool noodle: a hollow foam tube swung round.
	NoodleSniperPlay = stack(clip(9113863528, "Comic Tube Bounce 2", 0.75, 0.9, 0.03, 0.25), {
		clip(9126047581, "Synth Air Whoosh Cheesy Karate Style Swishes 13", 2.2, 0.8, 0, 0.25, 0.08),
		clip(9113863785, "Comic Tube Bounce 8", 0.65, 1.25, 0.005, 0.25, 0.24),
	}),
	-- Two fingers cock and go blip, blip. Nowhere near a shot, since you can shoot meanwhile.
	FingerGunsPlay = stack(clip(9118138684, "Relay Clicks 14", 1, 1.1, 0, 0.1), {
		clip(9113537815, "Boink Wet Suction Pop Blip Hollow 3", 0.68, 1.5, 0, 0.2, 0.08),
		clip(9113537815, "Boink Wet Suction Pop Blip Hollow 3", 0.68, 1.8, 0, 0.25, 0.21),
	}),
	-- A tub of hot water bubbles up under a breath of steam.
	HotSpringPlay = stack(clip(9112752667, "Bubble Wobble Comic Bloops Slight Rhythm 2", 0.7, 0.95, 0.125, 0.45), {
		clip(9119165650, "Sizzle Short And Explosive Sear 4", 0.24, 0.7, 0.207, 0.35, 0.04),
	}),
	-- A long boink that floats off on a breath of air.
	GravityIsOptionalPlay = stack(clip(9113537936, "Boink Wet Suction Pop Blip Hollow 5", 0.6, 0.95, 0.354, 0.48), {
		clip(9117017335, "Mouth Poof Blowing A Burst Of Air 1", 1.8, 0.8, 0.035, 0.32, 0.1),
	}),
	-- The spotlight comes on: a small cymbal and two bright notes.
	MainCharacterEnergyPlay = stack(
		clip(9114024181, "Cymbal Various Crashing Hits Ringing 6", 0.25, 1.15, 0.001, 0.55),
		{
			clip(9117042092, "Music Box Swan Lake Single Notes 3", 0.4, 0.794, 0.175, 0.3),
			clip(9117042092, "Music Box Swan Lake Single Notes 3", 0.45, 1, 0.175, 0.45, 0.12),
		}
	),
	-- A shot knocks on a wall and springs off it, then off the next, higher.
	BouncyBulletsPlay = stack(clip(9120917438, "Wood Impacts Soft Impacts On Temple Blocks 1", 1.4, 1.2, 0, 0.12), {
		clip(9113863785, "Comic Tube Bounce 8", 0.6, 1.5, 0.005, 0.16, 0.02),
		clip(9120917438, "Wood Impacts Soft Impacts On Temple Blocks 1", 1.4, 1.5, 0, 0.12, 0.17),
		clip(9113863785, "Comic Tube Bounce 8", 0.65, 1.9, 0.005, 0.3, 0.19),
	}),
	-- The packet is grabbed, then two bites.
	SnackBreakPlay = stack(clip(9113250227, "Bag Grab Quick 11", 0.6, 1.1, 0.048, 0.12), {
		clip(9113734737, "Celery Breaks 1", 0.72, 0.95, 0.473, 0.16, 0.1),
		clip(9113734745, "Celery Breaks 3", 0.55, 1.05, 0.443, 0.16, 0.27),
	}),
	-- A low drum as the shark comes up, then one big bite.
	UnderdogArcPlay = stack(clip(9125514525, "Drum Tom Tom Single Hits Bent Drum Head Stri", 0.2, 0.95, 0, 0.3), {
		clip(9119055963, "Shark Bite Smaller Teeth Snaps 7", 0.55, 0.65, 0.011, 0.25, 0.2),
		clip(9114578351, "Giant Pvc Pipe Big Rubber Mallet Hits 6", 0.12, 0.7, 0, 0.2, 0.2),
	}),
}

return table.freeze(sounds)
