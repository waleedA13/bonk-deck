--!strict
-- The short form for sounds built from many layers (#181): what clip, stack and join turn into.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local SoundManifest = require(Client.sfx.SoundManifest)
local SoundRecipe = require(Client.sfx.SoundRecipe)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local BALLOON = 9113263454
local BALLOON_2 = 9113263444

describe("SoundRecipe.clip", function()
	it("is one take from its start, at one fixed speed", function()
		local sound = SoundRecipe.clip({ { BALLOON, 0.3, 0.02 } }, 0.75, 0.1, 0.05)
		expect(sound.ids).toEqual({ `rbxassetid://{BALLOON}` })
		expect(sound.starts).toEqual({ 0.02 })
		expect(sound.pitch).toEqual({ 0.75, 0.75 })
		expect(sound.maxLength).toBe(0.1)
		expect(sound.delay).toBe(0.05)
		local _, volume = SoundManifest.playback(sound, 1)
		expect(volume).toBeCloseTo(0.3, 5)
	end)

	it("keeps a level per take, and one above 1 as a gain", function()
		local sound = SoundRecipe.clip({ { BALLOON, 0.3, 0 }, { BALLOON_2, 1.5, 0 } }, { 0.97, 1.03 }, 0.1)
		expect(sound.pitch).toEqual({ 0.97, 1.03 })
		expect(sound.volume <= 1).toBe(true)
		local _, first = SoundManifest.playback(sound, 1)
		local _, second = SoundManifest.playback(sound, 2)
		expect(first).toBeCloseTo(0.3, 5)
		expect(second).toBeCloseTo(1.5, 5)
	end)

	it("names every recording on its source line", function()
		local source = SoundRecipe.clip({ { BALLOON, 1, 0 }, { BALLOON_2, 1, 0 } }, 1, 0.1).source
		expect(string.find(source, "Balloon Pop 1, Balloon Pop 2", 1, true) ~= nil).toBe(true)
		expect(string.find(source, "Roblox-licensed", 1, true) ~= nil).toBe(true)
	end)

	it("refuses an id with no name, so no recording ships without its source", function()
		expect(function()
			SoundRecipe.clip({ { 1, 1, 0 } }, 1, 0.1)
		end).toThrow()
	end)
end)

describe("SoundRecipe.stack", function()
	it("turns every layer down together", function()
		local clip = SoundRecipe.clip
		local sound = SoundRecipe.stack(
			clip({ { BALLOON, 0.4, 0 } }, 1, 0.1),
			true,
			{ clip({ { BALLOON_2, 2, 0 } }, 1, 0.1) },
			0.5
		)
		local levels = {}
		for i, part in SoundManifest.parts(sound) do
			local _, volume = SoundManifest.playback(part, 1)
			levels[i] = volume
		end
		expect(levels[1]).toBeCloseTo(0.2, 5)
		expect(levels[2]).toBeCloseTo(1, 5)
		expect(SoundManifest.check({ Test = sound })).toEqual({})
	end)
end)

describe("SoundRecipe.join", function()
	it("puts the lists together", function()
		local a = SoundRecipe.clip({ { BALLOON, 1, 0 } }, 1, 0.1)
		expect(SoundRecipe.join({ A = a }, { B = a })).toEqual({ A = a, B = a })
	end)

	it("refuses a name that is in two lists, so neither is lost quietly", function()
		local a = SoundRecipe.clip({ { BALLOON, 1, 0 } }, 1, 0.1)
		expect(function()
			SoundRecipe.join({ A = a }, { A = a })
		end).toThrow("A is in two lists")
	end)
end)
