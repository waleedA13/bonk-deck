--!strict
-- The loops (#52, #11): which one plays where, their fades, and the one way they reach the speakers.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local AudioConfig = require(ReplicatedStorage.Shared.Audio.AudioConfig)
local sfx = StarterPlayer.StarterPlayerScripts.Client.sfx
local Music = require(sfx.Music)
local Sfx = require(sfx.Sfx)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

describe("Music.wanted", function()
	local function heard(menu: boolean, awards: boolean, mapId: string?): string
		local names: { string } = {}
		for name, on in Music.wanted(menu, awards, mapId) do
			if on then
				table.insert(names, name)
			end
		end
		table.sort(names)
		return table.concat(names, " ")
	end

	it("plays the theme alone over the menu, whatever the match behind it does", function()
		expect(heard(true, false, "CafeteriaClash")).toBe("MenuTheme")
		expect(heard(true, true, "GrandmasBackyard")).toBe("MenuTheme")
	end)

	it(
		"plays the match's music on every map and in the Practice Range, the lunch crowd only where people eat",
		function()
			expect(heard(false, false, "CafeteriaClash")).toBe("CafeteriaAmbience Music")
			expect(heard(false, false, "GrandmasBackyard")).toBe("Music")
			expect(heard(false, false, "MicrowaveKitchen")).toBe("Music")
			expect(heard(false, false, nil)).toBe("Music")
		end
	)

	it("leaves the awards to their own fanfare", function()
		expect(heard(false, true, "GrandmasBackyard")).toBe("")
		expect(heard(false, true, "CafeteriaClash")).toBe("CafeteriaAmbience")
	end)
end)

describe("Music", function()
	local fade = Music.FADE
	local SECONDS = fade.Time / 2

	local function loop(name: string): AudioPlayer
		return Sfx.bus("Music"):FindFirstChild(name) :: AudioPlayer
	end

	local function waitForFade()
		expect(fade.Time).toBeLessThan(1.8) -- the game's own: in this shorter wait a far too long one would go unseen
		task.wait(SECONDS * 1.25)
		task.wait() -- a slow server's last frame can be longer than that quarter: let the fade see it too
	end

	beforeEach(function()
		Music.FADE = TweenInfo.new(SECONDS, fade.EasingStyle)
		workspace:SetAttribute("MapId", "CafeteriaClash")
	end)

	afterEach(function()
		Music.stop()
		Sfx.stop()
		Music.FADE = fade
		workspace:SetAttribute("MapId", nil)
	end)

	it("fades from the menu's theme into the match and back", function()
		Music.set("menu", true) -- the menu builds first
		Music.start()
		expect(loop("Music").Volume).toBe(0)
		waitForFade()
		expect(loop("MenuTheme").Volume).toBeCloseTo(AudioConfig.Tracks.MenuTheme.volume, 3)
		expect(loop("Music").IsPlaying).toBe(false) -- never a note of it under the menu

		Music.set("menu", false)
		task.wait(0.1)
		expect(loop("MenuTheme").Volume).toBeGreaterThan(0) -- a fade, not a cut
		waitForFade()
		expect(loop("MenuTheme").Volume).toBeCloseTo(0, 3)
		expect(loop("MenuTheme").IsPlaying).toBe(false)
		expect(loop("Music").Volume).toBeCloseTo(AudioConfig.Tracks.Music.volume, 3)
		expect(loop("CafeteriaAmbience").Volume).toBeCloseTo(AudioConfig.Tracks.CafeteriaAmbience.volume, 3)

		Music.set("menu", true)
		waitForFade()
		expect(loop("MenuTheme").Volume).toBeCloseTo(AudioConfig.Tracks.MenuTheme.volume, 3)
		expect(loop("Music").Volume).toBeCloseTo(0, 3)
	end)

	it("starts with the match's music where there is no menu, as in the Practice Range", function()
		workspace:SetAttribute("MapId", nil)
		Music.start()
		expect(loop("Music").IsPlaying).toBe(true) -- playing, or about to once the track is loaded
		waitForFade()
		expect(loop("Music").Volume).toBeCloseTo(AudioConfig.Tracks.Music.volume, 3)
		expect(loop("CafeteriaAmbience").Volume).toBe(0)
	end)

	it("starts the match's music over before the silence its file ends with", function()
		Music.start()
		expect(loop("Music").LoopRegion.Max).toBeCloseTo(59.2, 2) -- the file is 61.3 s, silent from 59.4 s
		expect(loop("MenuTheme").LoopRegion.Max).toBeGreaterThan(80) -- whole: this one has no such end
	end)

	it("comes back when the awards close in the middle of its fade out", function()
		Music.start()
		waitForFade()
		local playing = loop("Music").IsPlaying -- a test server may play nothing, so only a change counts
		Music.set("awards", true)
		task.wait(SECONDS / 2)
		Music.set("awards", false)
		waitForFade()
		expect(loop("Music").Volume).toBeCloseTo(AudioConfig.Tracks.Music.volume, 3)
		expect(loop("Music").IsPlaying).toBe(playing) -- the fade out it cut short must not stop it
	end)

	it("takes the lunch crowd away with the cafeteria", function()
		Music.start()
		waitForFade()
		workspace:SetAttribute("MapId", "GrandmasBackyard")
		waitForFade()
		expect(loop("CafeteriaAmbience").Volume).toBeCloseTo(0, 3)
		expect(loop("Music").Volume).toBeCloseTo(AudioConfig.Tracks.Music.volume, 3)
	end)

	it("loops every track, and reaches the speakers only through the Music fader", function()
		Music.start()
		local bus = Sfx.bus("Music")
		for name in AudioConfig.Tracks do
			local player = loop(name)
			expect(player.Looping).toBe(true)
			local targets = {}
			for _, item in bus:GetDescendants() do
				if item:IsA("Wire") and item.SourceInstance == player then
					table.insert(targets, item.TargetInstance)
				end
			end
			expect(targets).toEqual({ bus })
		end
	end)
end)
