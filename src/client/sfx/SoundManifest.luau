--!strict
-- Hit sounds (#23): every id here came back from a Studio Creator Store search (Roblox-licensed audio) and carries a
-- `source` line; never guess an id (lihfolk-sfx rules, HANDOFF rule 8). Pure data plus a check and a take picker.
-- Each sound has several takes, played round robin with small pitch jitter so 4 hits a second never grate.
-- A sound can stack extra `layers` (#181: the BONK's pan ring, hollow bonk and thump), each its own round robin,
-- started together (or `delay` s later). A `rare` sound (a weapon swap, a card play) may ship with one take.
-- Spec: tests/unit/client/sfx/SoundManifest.spec.luau

local SoundManifest = {}

SoundManifest.MIN_TAKES = 3
SoundManifest.MAX_GAIN = 10 -- AudioPlayer.Volume stops at 10
SoundManifest.WHOLE_TAKE = 60000 -- s, the end of a new AudioPlayer's PlaybackRegion: plays to the end of the file

export type Sound = {
	ids: { string },
	source: string,
	volume: number, -- 0..1 before the player's Sfx and Master sliders
	pitch: { number }?, -- { min, max } PlaybackSpeed jitter
	maxLength: number?, -- s from the take's start; a longer take stops here
	starts: { number }?, -- s of silence to skip, one per id, so the hit lands on the play call
	gains: { number }?, -- times `volume`, one per id, so a quiet recording matches its family
	rare: boolean?, -- plays seconds apart at most, so one take is enough
	delay: number?, -- s after the play call; extra layers only
	layers: { Sound }?, -- played with this one; one take each is enough, variety comes from the first layer
}

SoundManifest.Sounds = table.freeze({
	-- Rubber Chicken Blaster: a squeaky rubber toy hit, light and fast.
	ChickenHit = {
		ids = {
			"rbxassetid://9125994313",
			"rbxassetid://9125994570",
			"rbxassetid://9125994773",
			"rbxassetid://9125994778",
			"rbxassetid://9125994785",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Squeeze Toy Squeaky Rubber With Noisemaker Hits 2, 10, 11, 12, 13 (SFX), 0.5 to 0.6 s; found by search 2026-12-15 (#23)",
		volume = 0.5,
		pitch = { 0.95, 1.06 },
	},
	-- Pool Noodle Sniper: a heavy wet splat, cut short so it never smears into the next shot.
	NoodleHit = {
		ids = {
			"rbxassetid://9113663566",
			"rbxassetid://9113663393",
			"rbxassetid://9113663473",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Cake Wet Splats 2, 3, 4 (SFX), 0.9 to 1.5 s; found by search 2026-12-15 (#23)",
		volume = 0.7,
		pitch = { 0.96, 1.03 },
		maxLength = 0.6,
	},
	-- Food launcher (#157), the jelly lands: a low, heavy wet splat.
	LauncherSplat = {
		ids = {
			"rbxassetid://9113663566",
			"rbxassetid://9113663393",
			"rbxassetid://9113663473",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Cake Wet Splats 2, 3, 4 (SFX), 0.9 to 1.5 s, the NoodleHit takes played lower and in full; picked by the user 2026-12-20 (#157)",
		volume = 0.8,
		pitch = { 0.8, 0.88 },
	},
	-- Map vote (#129), a tap on a card: a small wet cartoon pop.
	VoteTap = {
		ids = {
			"rbxassetid://9113537810",
			"rbxassetid://9113537815",
			"rbxassetid://9113537940",
			"rbxassetid://9113537936",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Boink Wet Suction Pop Blip Hollow 2, 3, 4, 5 (SFX), about 1 s; found by search 2026-12-17 (#129)",
		volume = 0.5,
		pitch = { 0.96, 1.05 },
		maxLength = 0.5,
	},
	-- Map vote (#129), the winning map: a cheeky brass sting. Fixed pitch, it is a tune.
	VoteWin = {
		ids = {
			"rbxassetid://1841485292",
			"rbxassetid://1841484983",
			"rbxassetid://9039636793",
		},
		source = "Creator Store, Roblox-licensed (APM Music, uploaded by APMOfficial): Mexican Chase Sting c, High Roller Mambo Sting c, Stargazing (sting c); found by search 2026-12-17 (#129)",
		volume = 0.5,
		maxLength = 2,
	},
	-- BONK! headshot (#115), over the weapon's own hit: a pan ring, a hollow bonk and a low thump at once. The bonk is
	-- the loudest layer and sits where phone speakers can play it; the thump is for headphones.
	BonkHeadshot = {
		ids = {
			"rbxassetid://9125782351",
			"rbxassetid://9125782023",
			"rbxassetid://9125781216",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Pot Clank Hit Metal Pan Some Ring Handle Stove, 3 takes (SFX), 1.7 to 1.9 s; picked by shakoifish-dotcom 2026-12-21 (#181)",
		volume = 0.5,
		pitch = { 0.97, 1.03 },
		maxLength = 0.45,
		starts = { 0, 0, 0.03 },
		gains = { 1, 2, 1 },
		layers = {
			{
				ids = {
					"rbxassetid://9120917438",
					"rbxassetid://9120917609",
					"rbxassetid://9120917604",
					"rbxassetid://9120917605",
					"rbxassetid://9120917794",
				},
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Wood Impacts Soft Impacts On Temple Blocks 1, 2, 3, 4, 5 (SFX), 0.5 s; picked by shakoifish-dotcom 2026-12-21 (#181)",
				volume = 0.9,
				pitch = { 0.97, 1.03 },
				gains = { 2, 1.55, 1.25, 1.25, 1.55 },
			},
			{
				ids = {
					"rbxassetid://9113564874",
					"rbxassetid://9113574140",
					"rbxassetid://9113568839",
				},
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Boxing Hits 6, 17, 20 (SFX), 0.6 to 0.7 s; picked by shakoifish-dotcom 2026-12-21 (#181)",
				volume = 0.45,
				pitch = { 0.97, 1.03 },
				starts = { 0.02, 0, 0 },
			},
		} :: { Sound },
	},
	-- Starter pistol (#178), one foam dart: a toy pop gun. The takes were recorded up to 12 dB apart.
	PistolFire = {
		ids = {
			"rbxassetid://9119669380",
			"rbxassetid://9119669532",
			"rbxassetid://9119669618",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Suction Pop 4, 5, 6 (SFX), 0.3 to 0.5 s; picked by shakoifish-dotcom 2026-12-21 (#181)",
		volume = 0.8,
		pitch = { 0.96, 1.05 },
		starts = { 0.013, 0.008, 0.011 },
		gains = { 1, 1.4, 3.9 },
	},
	-- Starter pistol (#178), the reload: small clunky toy clicks.
	PistolReload = {
		ids = {
			"rbxassetid://9118138684",
			"rbxassetid://9118138693",
			"rbxassetid://9118139174",
		},
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Relay Clicks 14, 15, 20 (SFX), 0.4 to 0.5 s; picked by shakoifish-dotcom 2026-12-21 (#181)",
		volume = 0.7,
		pitch = { 0.97, 1.03 },
		gains = { 1, 1, 1.2 },
	},
	-- Weapon swap (#178): a quick plastic grab. The take is close to silent for its first 0.2 s, and quiet after it.
	WeaponSwap = {
		ids = { "rbxassetid://9114633396" },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Grab Phone Small Plastic Rattly Grab Toss 14 (SFX), 0.5 s; picked by shakoifish-dotcom 2026-12-21 (#181)",
		volume = 0.8,
		pitch = { 0.97, 1.03 },
		maxLength = 0.27,
		starts = { 0.2 },
		gains = { 4 },
		rare = true,
	},
	-- Card play (#138): a whoosh, a cardboard slap 0.13 s later and a comic pop at 0.18 s (feel's timing).
	CardPlay = {
		ids = { "rbxassetid://9126047581" },
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Synth Air Whoosh Cheesy Karate Style Swishes 13 (SFX), 0.3 s; picked by shakoifish-dotcom 2026-12-21 (#181)",
		volume = 0.75,
		pitch = { 0.97, 1.03 },
		gains = { 4 },
		rare = true,
		layers = {
			{
				ids = { "rbxassetid://9113562288" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Box Grab Department Store Type 1 (SFX), 0.3 s; picked by shakoifish-dotcom 2026-12-21 (#181)",
				volume = 0.5,
				pitch = { 0.97, 1.03 },
				delay = 0.13,
			},
			{
				ids = { "rbxassetid://9113263649" },
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects): Balloon Pop 3 (SFX), 0.4 s; picked by shakoifish-dotcom 2026-12-21 (#181)",
				volume = 0.3,
				pitch = { 0.97, 1.03 },
				delay = 0.18,
			},
		} :: { Sound },
	},
} :: { [string]: Sound })

local function checkPart(problems: { string }, label: string, sound: Sound, minTakes: number)
	for i, id in sound.ids do
		if string.match(id, "^rbxassetid://%d+$") == nil then
			table.insert(problems, `{label}: id {i} is not rbxassetid://<number>`)
		end
	end
	if #sound.ids < minTakes then
		table.insert(problems, `{label}: needs at least {minTakes} take{if minTakes == 1 then "" else "s"}`)
	end
	if sound.source == nil or sound.source == "" then
		table.insert(problems, `{label}: real ids with no source`)
	end
	if not (sound.volume >= 0 and sound.volume <= 1) then
		table.insert(problems, `{label}: volume must be 0..1`)
	end
	local starts = sound.starts
	if starts then
		if #starts ~= #sound.ids then
			table.insert(problems, `{label}: needs one start per take`)
		end
		for i, start in starts do
			if not (start >= 0) then
				table.insert(problems, `{label}: start {i} must be 0 or more`)
			end
		end
	end
	local gains = sound.gains
	if gains then
		if #gains ~= #sound.ids then
			table.insert(problems, `{label}: needs one gain per take`)
		end
		for i, gain in gains do
			if not (gain > 0 and gain <= SoundManifest.MAX_GAIN) then
				table.insert(problems, `{label}: gain {i} must be above 0 and at most {SoundManifest.MAX_GAIN}`)
			end
		end
	end
end

-- Problems with the list, one line each, sorted; empty when everything is fine.
function SoundManifest.check(sounds: { [string]: Sound }): { string }
	local problems = {}
	for name, sound in sounds do
		checkPart(problems, name, sound, if sound.rare then 1 else SoundManifest.MIN_TAKES)
		if sound.delay ~= nil then
			table.insert(problems, `{name}: only an extra layer can have a delay`)
		end
		local layers: { Sound } = sound.layers or {}
		for i, layer in layers do
			local label = `{name} layer {i + 1}`
			checkPart(problems, label, layer, 1)
			local delay = layer.delay
			if delay ~= nil and not (delay >= 0) then
				table.insert(problems, `{label}: delay must be 0 or more`)
			end
			if layer.layers ~= nil then
				table.insert(problems, `{label}: a layer can't have layers`)
			end
		end
	end
	table.sort(problems)
	return problems
end

-- The sound, then its extra layers in order: everything one play starts.
function SoundManifest.parts(sound: Sound): { Sound }
	local parts = { sound }
	local layers: { Sound } = sound.layers or {}
	for _, layer in layers do
		table.insert(parts, layer)
	end
	return parts
end

-- The part of take `i` to play (s in the file) and how loud, before the caller's scale.
function SoundManifest.playback(sound: Sound, i: number): (NumberRange, number)
	local starts, gains, maxLength = sound.starts, sound.gains, sound.maxLength
	local from = if starts then starts[i] else 0
	local to = if maxLength then from + maxLength else SoundManifest.WHOLE_TAKE
	return NumberRange.new(from, to), sound.volume * (if gains then gains[i] else 1)
end

export type Bag = { order: { number }, last: number }

function SoundManifest.newBag(): Bag
	return { order = {}, last = 0 }
end

-- Shuffled rounds: every take once per round, never the same take twice in a row (across rounds too).
function SoundManifest.nextTake(bag: Bag, count: number, rng: Random): number
	if count <= 1 then
		return 1
	end
	if #bag.order == 0 then
		for i = 1, count do
			bag.order[i] = i
		end
		for i = count, 2, -1 do
			local j = rng:NextInteger(1, i)
			bag.order[i], bag.order[j] = bag.order[j], bag.order[i]
		end
		if bag.order[#bag.order] == bag.last then
			bag.order[1], bag.order[#bag.order] = bag.order[#bag.order], bag.order[1]
		end
	end
	local take = table.remove(bag.order) :: number
	bag.last = take
	return take
end

return SoundManifest
