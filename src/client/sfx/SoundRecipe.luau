--!strict
-- The short form for sounds built from many layers (#181): shakoifish-dotcom rebuilds a picked sound from original
-- Creator Store clips, one line per layer. `clip` and `stack` take the recipes on #181 as they are written there and
-- return plain SoundManifest entries. Nothing here is an edited or uploaded file. Pure data, no instances.
-- Spec: tests/unit/client/sfx/SoundRecipe.spec.luau

local SoundRecipe = {}

export type Sound = {
	ids: { string },
	source: string,
	volume: number, -- 0..1 before the player's Sfx and Master sliders
	pitch: { number }?, -- { min, max } PlaybackSpeed jitter
	maxLength: number?, -- s of the file from the take's start; a longer take stops here (heard for maxLength / pitch)
	starts: { number }?, -- s of silence to skip, one per id, so the hit lands on the play call
	gains: { number }?, -- times `volume`, one per id, so a quiet recording matches its family
	rare: boolean?, -- plays seconds apart at most, or feel picked fewer takes than MIN_TAKES: one take is enough
	delay: number?, -- s after the play call; extra layers only
	layers: { Sound }?, -- played with this one; one take each is enough, variety comes from the first layer
}

-- Titles as the Creator Store gives them (looked up 2026-12-23, MomentSounds' 2026-12-28 to 31; each one ends in "(SFX)"
-- and loaded in Studio).
local TITLES: { [number]: string } = table.freeze({
	[9113248780] = "Bag Grab Quick 2",
	[9113250227] = "Bag Grab Quick 11",
	[9113263444] = "Balloon Pop 2",
	[9113263454] = "Balloon Pop 1",
	[9113263647] = "Balloon Pop 4",
	[9113263649] = "Balloon Pop 3",
	[9113535217] = "Body Slam Low End Thump 2",
	[9113537810] = "Boink Wet Suction Pop Blip Hollow 2",
	[9113562288] = "Box Grab Department Store Type 1",
	[9113612424] = "Buggy Whip Quick Swish Crack 2",
	[9113660777] = "Cactus Crunches 3",
	[9113663566] = "Cake Wet Splats 4",
	[9113818802] = "Cloth Flap 9",
	[9113819689] = "Cloth Flap 12",
	[9113820125] = "Cloth Flap 19",
	[9113836375] = "Cloth Rip Zippy 6",
	[9113836687] = "Cloth Rip Zippy 7",
	[9113854234] = "Comic Boinks 1",
	[9113863640] = "Comic Tube Bounce 6",
	[9114024181] = "Cymbal Various Crashing Hits Ringing 6",
	[9114035348] = "Deck Of Cards 2",
	[9114035590] = "Deck Of Cards 6",
	[9114035710] = "Deck Of Cards 9",
	[9114036220] = "Deep Impacts 1",
	[9114058992] = "Desk Bell Rings 7",
	[9114348888] = "Envelope Slam Down 16",
	[9114447920] = "Fish Flop Gooshy 6",
	[9114578351] = "Giant Pvc Pipe Big Rubber Mallet Hits 6",
	[9116329927] = "Low Impacts 2",
	[9116384799] = "Magic Burst 2",
	[9116546067] = "Metal Container 1",
	[9117042092] = "Music Box Swan Lake Single Notes 3",
	[9117042664] = "Music Box Swan Lake Single Notes 7",
	[9117043866] = "Music Box Swan Lake Single Notes 20",
	[9117183621] = "Pacifier 2",
	[9117183955] = "Pacifier 3",
	[9117409728] = "Plastic Bag Handling Crunchy Cellophane 7",
	[9117410302] = "Plastic Bag Handling Crunchy Cellophane 13",
	[9117531572] = "Plastic Ice Chest 2",
	[9117841863] = "Pop Airy 7",
	[9117892017] = "Pressure Blast 12",
	[9117969687] = "Punch Kit Beefy Hit 2",
	[9117969717] = "Punch Kit Beefy Hit 3",
	[9117969878] = "Punch Kit Beefy Hit 4",
	[9118058012] = "Rat Squeaks 15",
	[9119061631] = "Sharp Punch 8",
	[9119447936] = "Sparkle Bell Tree Wind Chimes 1",
	[9119580104] = "Stapler Reverberant 1",
	[9119669532] = "Suction Pop 5",
	[9119713923] = "Switch 1",
	[9120728815] = "Whoosh Heavy Punches 1",
	[9120728883] = "Whoosh Heavy Punches 2",
	[9120729007] = "Whoosh Heavy Punches 3",
	[9120880067] = "Wood Grab Muted Thuds 15",
	[9120880314] = "Wood Grab Muted Thuds 17",
	[9120880810] = "Wood Grab Muted Thuds 24",
	[9120972321] = "Wood Whoosh Slicing Air Quick Swings 4",
	[9120972323] = "Wood Whoosh Slicing Air Quick Swings 3",
	[9120972444] = "Wood Whoosh Slicing Air Quick Swings 1",
	[9125482360] = "Date Stamp Big Office Impact Squeak Reverber",
	[9125514525] = "Drum Tom Tom Single Hits Bent Drum Head Stri",
	[9125626856] = "Light Cone Suck Synth And Reverse Cymbal Bui",
	[9125805758] = "Rising Whoosh Hissing Build Up Ascending Swo",
	[9125994313] = "Squeeze Toy Squeaky Rubber With Noisemaker H",
	[9126073011] = "Synth Sparkle Tone High Pitch Bell Tone Ding",
})

-- take = { id, volume, start in the file (s) }; speed = one number or { min, max }; length = s of the file, so it is
-- heard for length / speed. A volume above 1 becomes a gain.
function SoundRecipe.clip(takes: { { number } }, speed: number | { number }, length: number, delay: number?): Sound
	local ids: { string }, titles: { string }, starts: { number }, gains: { number } = {}, {}, {}, {}
	for i, take in takes do
		local id, volume, from = take[1], take[2], take[3]
		ids[i] = `rbxassetid://{id}`
		titles[i] = assert(TITLES[id], `SoundRecipe: {id} has no title, so it would ship with no source`)
		gains[i] = volume
		starts[i] = from
	end
	return {
		ids = ids,
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): "
			.. table.concat(titles, ", ")
			.. " (SFX); recipe by shakoifish-dotcom 2026-12-23 (#181)",
		volume = 1,
		pitch = if type(speed) == "number" then { speed, speed } else speed,
		maxLength = length,
		starts = starts,
		gains = gains,
		delay = delay,
	}
end

-- `loudness` turns every layer up or down together, so the recipe's own numbers stay readable.
function SoundRecipe.stack(first: Sound, rare: boolean, layers: { Sound }, loudness: number?): Sound
	first.rare = if rare then true else nil
	first.layers = layers
	first.volume *= loudness or 1
	for _, layer in layers do
		layer.volume *= loudness or 1
	end
	return first
end

-- One list out of several; a name in two of them is an error, never a silent overwrite.
function SoundRecipe.join(...: { [string]: Sound }): { [string]: Sound }
	local all: { [string]: Sound } = {}
	for _, sounds in { ... } do
		for name, sound in sounds do
			assert(all[name] == nil, `SoundRecipe: {name} is in two lists`)
			all[name] = sound
		end
	end
	return all
end

return SoundRecipe
