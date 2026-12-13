--!strict
-- The audio config (#11): announcer lines and the two looped tracks, with where each real id came from.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local AudioConfig = require(ReplicatedStorage.Shared.Audio.AudioConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("AudioConfig", function()
	it("passes its own check", function()
		expect(AudioConfig.check(AudioConfig.Announcer.events, AudioConfig.Tracks)).toEqual({})
	end)

	it("has 10 to 15 announcer lines and a source for the voice", function()
		local count = 0
		for _, lines in AudioConfig.Announcer.events do
			count += #lines
		end
		expect(count).toBeGreaterThanOrEqual(10)
		expect(count).toBeLessThanOrEqual(15)
		expect(AudioConfig.Announcer.source).never.toBe("")
	end)

	it("covers the events the issue names", function()
		for _, name in { "Knockout", "RoundStart", "RoundWin", "MatchWin", "LeaderCursed" } do
			expect(AudioConfig.Announcer.events[name]).never.toBeNil()
		end
	end)

	it("ships the music loop and the cafeteria ambience with real, sourced ids", function()
		for _, name in { "Music", "CafeteriaAmbience" } do
			local track = AudioConfig.Tracks[name]
			expect(`{name} real={AudioConfig.isRealId(track.id)}`).toBe(`{name} real=true`)
			expect(track.source).toEqual(expect.any("string"))
			expect(track.looped).toBe(true)
		end
	end)

	it("treats placeholders and empty strings as not real", function()
		expect(AudioConfig.isRealId(AudioConfig.PLACEHOLDER)).toBe(false)
		expect(AudioConfig.isRealId("")).toBe(false)
		expect(AudioConfig.isRealId("rbxassetid://123")).toBe(true)
	end)

	it(
		"reports a real id with no source or a wrong shape, a wrong bus, an empty or all-meme event and bad text",
		function()
			local problems = AudioConfig.check({
				Empty = {},
				Blank = { { text = "" } },
				Long = { { text = string.rep("a", AudioConfig.MAX_LINE_CHARS + 1) } },
				AllMeme = { { text = "Aura!", meme = true } },
			}, {
				NoSource = { id = "rbxassetid://123", search = "x", bus = "Music", volume = 1, looped = true },
				BareNumber = { id = "123", search = "x", source = "s", bus = "Music", volume = 1, looped = true },
				WrongBus = { id = AudioConfig.PLACEHOLDER, search = "x", bus = "SFX", volume = 1, looped = true },
			})
			expect(problems).toEqual({
				"AllMeme: every line is meme, Meme Mode off would leave it silent",
				"BareNumber: id is not rbxassetid://<number>",
				"Blank line 1: empty text",
				"Empty: no lines",
				"Long line 1: over 300 characters",
				"NoSource: real id with no source",
				"WrongBus: unknown bus SFX",
			})
		end
	)
end)
