--!strict
-- The popcorn knockout's sound (#451).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local PopQuizSounds = require(Client.sfx.PopQuizSounds)
local SoundManifest = require(Client.sfx.SoundManifest)
local PopQuizLook = require(Client.vfx.PopQuizLook)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("PopQuizSounds", function()
	it("bursts with the giant kernel, and its last pop is heard before the popcorn is gone", function()
		expect(SoundManifest.Sounds.PopQuiz).toBe(PopQuizSounds.PopQuiz)
		local parts = SoundManifest.parts(PopQuizSounds.PopQuiz)
		expect(parts[1].delay).toBeNil() -- it swells from the first frame
		expect(parts[2].delay).toBe(PopQuizLook.POP)
		expect(#parts[2].ids).toBeGreaterThanOrEqual(3) -- never the same pop twice in a row
		for _, part in parts do
			expect((part.delay or 0) < PopQuizLook.LIFE).toBe(true)
		end
	end)
end)
