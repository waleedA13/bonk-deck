--!strict
-- Audio config (#11): the announcer lines, the music loop and the cafeteria ambience. Pure data plus a check;
-- #23 reads it to hook the sounds up. Vault: Design/Bonk Deck Audio.
--
-- Ids: a track is PLACEHOLDER until it holds an id that came back from a Creator Store search (Roblox-licensed
-- audio) or that a teammate uploaded under the group from a source they hold a licence for. Never guess an id.
-- Every real id needs a `source`: where it came from, the licence, who uploaded it, the date. `check` enforces it.
-- Spec: tests/unit/shared/Audio/AudioConfig.spec.luau

local AudioConfig = {}

AudioConfig.PLACEHOLDER = "rbxassetid://REPLACE_ME"

-- AudioTextToSpeech.Text limit (engine docs, read 2026-12-12).
AudioConfig.MAX_LINE_CHARS = 300

export type Line = {
	text: string,
	meme: boolean?, -- slang that will date; the week 2 clean voice pack replaces these
}

export type Track = {
	id: string,
	search: string, -- what to search for in the Creator Store (documentation)
	source: string?, -- required once the id is real
	bus: string, -- "Music" or "Ambience"
	volume: number,
	looped: boolean,
}

-- The announcer speaks through the engine's AudioTextToSpeech, so there are no voice assets to upload.
-- Notes for #23:
-- - Request limit: 1 + 6 per player each minute for the whole experience, and 4 a second per client. Six
--   clients loading all 14 lines at join is 84 requests against a budget of 37, so load a line on first use,
--   never all lines on every client at join. Generating once on the server would cost less, but nobody has
--   checked that server-made speech reaches clients: confirm that before choosing it.
-- - When Meme Mode is off, skip lines marked `meme`. `check` keeps one plain line in every event for that.
-- - Measured in Studio with the first voice (11): the knockout lines ran 0.8 to 1.6 s, the others up to 3.4 s. Not measured again with voice 3.
-- - One announcer voice at a time, 2D, on its own volume slider (#18). No pitch jitter: lines are learned cues.
-- - Every line needs a visual twin (kill feed, round banner, curse icon): nothing may depend on sound.
AudioConfig.Announcer = {
	voiceId = "3", -- "United States male #1" in the engine's voice list
	-- Off: the lines are puns, and nobody on the team can check a machine translation is still clean.
	autoLocalize = false,
	source = "Roblox engine AudioTextToSpeech, VoiceId 3 (United States male #1); lines written by the team (vault Design/Bonk Deck Audio), voice chosen by shakoifish-dotcom from the engine docs samples, 2026-12-17",
	-- Event name to its lines. Several lines under one event rotate.
	events = {
		Knockout = {
			{ text = "Bonked!" },
			{ text = "Confetti time!" },
			{ text = "Order up!" },
		},
		DoubleKnockout = { { text = "Two for one special!" } }, -- one player, 2 knockouts within 3 s
		LeaderDown = { { text = "Leader down! Clean-up on aisle one." } },
		RoundStart = {
			{ text = "Trays up. Bonk!" },
			{ text = "Lunch rush! Go, go, go!" },
		},
		RoundWin = {
			{ text = "Last one standing. Seconds, anyone?" },
			{ text = "Round over. Clean plate!" },
		},
		RoundNoWinner = { { text = "Nobody wins. Everybody mops." } },
		MatchWin = {
			{ text = "Aura maxed. Match won!", meme = true },
			{ text = "Top of the food chain!" },
		},
		LeaderCursed = {
			{ text = "Leader, you've been cursed. No refunds!" },
			{ text = "Somebody ordered a curse!" },
		},
	} :: { [string]: { Line } },
}

AudioConfig.Tracks = {
	Music = {
		id = "rbxassetid://1839940665",
		search = "quirky comedy",
		source = "Creator Store, Roblox-licensed (APM Music, uploaded by APMOfficial), Blu Can Swing 60, album QUIRKY COMEDY (Juice Music), 61.3 s; picked by shakoifish-dotcom, 2026-12-12",
		bus = "Music",
		volume = 0.5,
		looped = true,
	},
	CafeteriaAmbience = {
		id = "rbxassetid://9112875348",
		search = "restaurant walla",
		source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects), Spago Bar Area 1 (SFX), Ambience - Walla category, 36.0 s loop; picked by shakoifish-dotcom, 2026-12-12",
		bus = "Ambience",
		volume = 0.4,
		looped = true,
	},
} :: { [string]: Track }

function AudioConfig.isRealId(id: string): boolean
	return id ~= "" and string.find(id, "REPLACE_ME", 1, true) == nil
end

-- Problems with the config, one line each; empty when everything is fine.
function AudioConfig.check(events: { [string]: { Line } }, tracks: { [string]: Track }): { string }
	local problems: { string } = {}
	for name, lines in events do
		if #lines == 0 then
			table.insert(problems, `{name}: no lines`)
		end
		local plain = false
		for i, line in lines do
			plain = plain or not line.meme
			if line.text == "" then
				table.insert(problems, `{name} line {i}: empty text`)
			elseif #line.text > AudioConfig.MAX_LINE_CHARS then
				table.insert(problems, `{name} line {i}: over {AudioConfig.MAX_LINE_CHARS} characters`)
			end
		end
		if #lines > 0 and not plain then
			table.insert(problems, `{name}: every line is meme, Meme Mode off would leave it silent`)
		end
	end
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
