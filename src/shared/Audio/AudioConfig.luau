--!strict
-- Audio config (#11, #52): the loops client/sfx/Music plays: the match's music, the lunch crowd and the menu's theme.
-- Pure data plus a check.
-- Vault: Design/Bonk Deck Audio.
--
-- Ids: a track is PLACEHOLDER until it holds an id that came back from a Creator Store search (Roblox-licensed
-- audio) or that a teammate uploaded under the group from a source they hold a licence for. Never guess an id.
-- Every real id needs a `source`: where it came from, the licence, who uploaded it, the date. `check` enforces it.
-- Spec: tests/unit/shared/Audio/AudioConfig.spec.luau

local AudioConfig = {}

AudioConfig.PLACEHOLDER = "rbxassetid://REPLACE_ME"

export type Track = {
	id: string,
	search: string, -- what to search for in the Creator Store (documentation)
	source: string?, -- required once the id is real
	bus: string, -- "Music" or "Ambience"; both follow the Music slider
	volume: number,
	looped: boolean,
	loopEnd: number?, -- s: where it starts over, for a file that ends in silence
}

AudioConfig.Tracks = {
	Music = {
		id = "rbxassetid://1839940665",
		search = "quirky comedy",
		source = "Creator Store, Roblox-licensed (APM Music, uploaded by APMOfficial), Blu Can Swing 60, album QUIRKY COMEDY (Juice Music), 61.3 s; picked by shakoifish-dotcom, 2026-12-12",
		bus = "Music",
		volume = 0.25, -- about as loud as the menu's theme, and under shots, hits and reloads (metered 2026-12-30)
		looped = true,
		loopEnd = 59.2,
	},
	CafeteriaAmbience = {
		id = "rbxassetid://9112875348",
		search = "restaurant walla",
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects), Spago Bar Area 1 (SFX), Ambience - Walla category, 36.0 s loop; picked by shakoifish-dotcom, 2026-12-12",
		bus = "Ambience",
		volume = 0.4,
		looped = true,
	},
	MenuTheme = {
		id = "rbxassetid://130220769509715",
		search = "none: our own track, Kitchen Band",
		source = "Original track, made from scratch without samples (vault: Assets/refs/bonk-deck/bonk-deck-menu-theme-full.mp3), uploaded privately by Risotto Games 2026-12-22",
		bus = "Music",
		volume = 0.5,
		looped = true,
	},
} :: { [string]: Track }

function AudioConfig.isRealId(id: string): boolean
	return id ~= "" and string.find(id, "REPLACE_ME", 1, true) == nil
end

-- Problems with the config, one line each; empty when everything is fine.
function AudioConfig.check(tracks: { [string]: Track }): { string }
	local problems: { string } = {}
	for name, track in tracks do
		if track.bus ~= "Music" and track.bus ~= "Ambience" then
			table.insert(problems, `{name}: unknown bus {track.bus}`)
		end
		if AudioConfig.isRealId(track.id) then
			if string.match(track.id, "^rbxassetid://%d+$") == nil then
				table.insert(problems, `{name}: id is not rbxassetid://<number>`)
			end
			if track.source == nil or track.source == "" then
				table.insert(problems, `{name}: real id with no source`)
			end
		end
	end
	table.sort(problems)
	return problems
end

return AudioConfig
