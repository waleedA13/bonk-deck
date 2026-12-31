--!strict
-- The audio config (#11): the three looped tracks, with where each real id came from.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local AudioConfig = require(ReplicatedStorage.Shared.Audio.AudioConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("AudioConfig", function()
	it("passes its own check", function()
		expect(AudioConfig.check(AudioConfig.Tracks)).toEqual({})
	end)

	it("ships the music loop, the cafeteria ambience and the menu's theme with real, sourced ids", function()
		for _, name in { "Music", "CafeteriaAmbience", "MenuTheme" } do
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

	it("reports a real id with no source or a wrong shape, and a wrong bus", function()
		local problems = AudioConfig.check({
			NoSource = { id = "rbxassetid://123", search = "x", bus = "Music", volume = 1, looped = true },
			BareNumber = { id = "123", search = "x", source = "s", bus = "Music", volume = 1, looped = true },
			WrongBus = { id = AudioConfig.PLACEHOLDER, search = "x", bus = "SFX", volume = 1, looped = true },
		})
		expect(problems).toEqual({
			"BareNumber: id is not rbxassetid://<number>",
			"NoSource: real id with no source",
			"WrongBus: unknown bus SFX",
		})
	end)
end)
