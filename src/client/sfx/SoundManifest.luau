--!strict
-- Hit sounds (#23): every id here came back from a Studio Creator Store search (Roblox-licensed audio) and carries a
-- `source` line; never guess an id (lihfolk-sfx rules, HANDOFF rule 8). Pure data plus a check and a take picker.
-- Each sound has several takes, played round robin with small pitch jitter so 4 hits a second never grate.
-- A sound can stack extra `layers` (#181: the BONK's pan ring, hollow bonk and thump), each its own round robin,
-- started together (or `delay` s later). A `rare` sound (a reload, a card play) may ship with one take.
-- Spec: tests/unit/client/sfx/SoundManifest.spec.luau

local SoundManifest = {}

SoundManifest.MIN_TAKES = 3

export type Sound = {
	ids: { string },
	source: string,
	volume: number, -- 0..1 before the player's Sfx and Master sliders
	pitch: { number }?, -- { min, max } PlaybackSpeed jitter
	maxLength: number?, -- s; a longer take fades out here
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
end

-- Problems with the list, one line each, sorted; empty when everything is fine.
function SoundManifest.check(sounds: { [string]: Sound }): { string }
	local problems = {}
	for name, sound in sounds do
		checkPart(problems, name, sound, if sound.rare then 1 else SoundManifest.MIN_TAKES)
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
