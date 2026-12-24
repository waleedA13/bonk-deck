--!strict
-- The awards screen's sounds (#25), built from original Creator Store clips, a few layers each: the slam of the giant
-- card, a fanfare as the crown lands, a flick per dealt card, a rising chime for an award of your own, and the
-- rewards. Every note is in C major, so they fit together however close they fall. Data for SoundManifest.
-- Specs: tests/unit/client/ui/Awards/AwardsSounds.spec.luau, tests/unit/client/sfx/SoundManifest.spec.luau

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

-- One clip: how loud, how fast, and which seconds of its file.
local function clip(id: number, title: string, gain: number, speed: number, from: number, length: number): Take
	return {
		ids = { `rbxassetid://{id}` },
		source = `Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): {title} (SFX); found by search 2026-12-23 (#181), layered for #25`,
		volume = 1,
		pitch = { speed, speed },
		maxLength = length,
		starts = { from },
		gains = { gain },
	}
end

-- One music box note, `delay` s in. The three recordings are C, G and E, each bent as little as possible.
local NOTES: { [string]: { any } } = {
	C3 = { 9117042664, 7, 0.499, 0.816 },
	D3 = { 9117042664, 7, 0.561, 0.816 },
	E3 = { 9117042664, 7, 0.629, 0.816 },
	G3 = { 9117042664, 7, 0.748, 0.816 },
	C4 = { 9117042664, 7, 0.999, 0.816 },
	E4 = { 9117043866, 20, 0.839, 0.586 },
	G4 = { 9117043866, 20, 0.998, 0.586 },
	C5 = { 9117042092, 3, 0.794, 0.175 },
	E5 = { 9117042092, 3, 1, 0.175 },
}
local function note(name: string, gain: number, length: number, delay: number): Take
	local n = NOTES[name]
	local take = clip(n[1], `Music Box Swan Lake Single Notes {n[2]}`, gain, n[3], n[4], length)
	take.delay = if delay > 0 then delay else nil
	return take
end

-- Heard once a match, so one take each is enough.
local function stack(first: Take, layers: { Take }): Take
	first.rare = true
	first.layers = layers
	return first
end

return table.freeze({
	AwardsLand = stack(clip(9114348888, "Envelope Slam Down 16", 1.2, 0.9, 0.001, 0.15), {
		clip(9113535217, "Body Slam Low End Thump 2", 0.9, 1, 0.028, 0.15),
		clip(9114578351, "Giant Pvc Pipe Big Rubber Mallet Hits 6", 0.35, 0.75, 0, 0.223),
	}),
	AwardsWin = stack(clip(9125514525, "Drum Tom Tom Single Hits Bent Drum Head Stri", 0.6, 0.8, 0, 0.323), {
		clip(9114024181, "Cymbal Various Crashing Hits Ringing 6", 0.6, 0.9, 0.001, 0.99),
		note("C3", 0.33, 0.65, 0),
		note("G3", 0.3, 0.97, 0),
		note("C4", 0.5, 1.2, 0.1),
		note("E4", 0.5, 0.8, 0.2),
		note("G4", 0.5, 0.9, 0.3),
		note("C5", 0.55, 0.9, 0.42),
	}),
	-- Up to four times in half a second: three takes and a little jitter.
	AwardsDeal = {
		ids = { "rbxassetid://9114348888", "rbxassetid://9113250227", "rbxassetid://9113248780" },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Envelope Slam Down 16, Bag Grab Quick 11, Bag Grab Quick 2 (SFX); found by search 2026-12-23 (#181), picked for #25",
		volume = 0.8,
		pitch = { 1.45, 1.6 },
		maxLength = 0.083,
		starts = { 0.015, 0.048, 0 },
		gains = { 5, 1, 0.9 },
	} :: Take,
	AwardsMine = stack(clip(9126073011, "Synth Sparkle Tone High Pitch Bell Tone Ding", 0.45, 1.087, 0.385, 0.87), {
		clip(9113863640, "Comic Tube Bounce 6", 0.45, 1.3, 0, 0.126),
		note("E4", 0.5, 0.3, 0),
		note("G4", 0.5, 0.35, 0.08),
		note("C5", 0.55, 0.5, 0.16),
		note("E5", 0.55, 0.6, 0.26),
	}),
	AwardsXp = stack(note("C3", 0.3, 0.12, 0), {
		note("D3", 0.3, 0.12, 0.12),
		note("E3", 0.3, 0.12, 0.24),
		note("G3", 0.35, 0.3, 0.36),
	}),
	AwardsLevel = stack(clip(9113863640, "Comic Tube Bounce 6", 0.48, 1.3, 0, 0.126), {
		note("E4", 0.42, 0.14, 0),
		note("G4", 0.4, 0.22, 0.09),
		note("C5", 0.45, 0.4, 0.18),
	}),
	AwardsBrain = stack(clip(9113263649, "Balloon Pop 3", 0.3, 1.1, 0, 0.2), {
		note("E5", 0.3, 0.3, 0),
	}),
})
