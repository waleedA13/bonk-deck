--!strict
-- The menu theme (#52): when it plays, the volume it takes from the settings, and its fades.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local SoundManifest = require(StarterPlayer.StarterPlayerScripts.Client.sfx.SoundManifest)
local MenuSounds = require(StarterPlayer.StarterPlayerScripts.Client.ui.MainMenu.MenuSounds)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

describe("MenuSounds theme", function()
	local id, fade = MenuSounds.THEME.id, MenuSounds.FADE
	local theme: AudioPlayer
	local fader: AudioFader

	beforeEach(function()
		MenuSounds.THEME.id = SoundManifest.Sounds.MenuPress.ids[1] -- any sound does: the spec never listens
		MenuSounds.FADE = TweenInfo.new( -- half its time: two tests wait for four whole fades
			fade.Time / 2,
			fade.EasingStyle,
			fade.EasingDirection,
			fade.RepeatCount,
			fade.Reverses,
			fade.DelayTime / 2
		)
		MenuSounds.start()
		theme = (SoundService :: any).MenuSounds.Theme
		fader = (SoundService :: any).MenuSounds.Music
	end)

	afterEach(function()
		MenuSounds.stop()
		MenuSounds.THEME.id, MenuSounds.FADE = id, fade
	end)

	local function waitForFade(waited: number?)
		expect(fade.Time).toBeLessThan(1.8) -- at half the time, one far too long would still fit into Jest's 5 s
		task.wait(MenuSounds.FADE.Time * 1.25 - (waited or 0))
		task.wait() -- a slow server's last frame can be longer than that quarter: let the fade see it too
	end

	it("loops and is silent until the menu shows", function()
		expect(theme.Looping).toBe(true)
		expect(theme.Volume).toBe(0)
	end)

	it("fades in with the menu and out to nothing when it closes", function()
		MenuSounds.setTheme(true)
		expect(theme.IsPlaying).toBe(true) -- playing, or about to once the track is loaded
		waitForFade()
		expect(theme.Volume).toBeCloseTo(MenuSounds.THEME.volume, 3)
		MenuSounds.FADE = fade -- its full time: one long frame must not skip the look into its middle
		MenuSounds.setTheme(false)
		task.wait(0.1) -- early in the fade, so a slow test server doesn't miss it
		expect(theme.Volume).toBeGreaterThan(0) -- a fade, not a cut
		waitForFade(0.1)
		expect(theme.Volume).toBeCloseTo(0, 3)
		expect(theme.IsPlaying).toBe(false)
	end)

	it("comes back when the menu opens again in the middle of a fade out", function()
		MenuSounds.setTheme(true)
		local playing = theme.IsPlaying -- a test server may play nothing, so only a change counts
		waitForFade()
		MenuSounds.setTheme(false)
		task.wait(MenuSounds.FADE.Time / 2)
		MenuSounds.setTheme(true)
		waitForFade()
		expect(theme.Volume).toBeCloseTo(MenuSounds.THEME.volume, 3)
		expect(theme.IsPlaying).toBe(playing) -- the fade out it cut short must not stop it
	end)

	it("follows the Music volume at once, down to nothing", function()
		MenuSounds.setMusicVolume(0.5)
		expect(fader.Volume).toBeCloseTo(0.25, 5) -- squared, so the slider feels even
		MenuSounds.setMusicVolume(0)
		expect(fader.Volume).toBe(0)
		MenuSounds.setMusicVolume(1)
		expect(fader.Volume).toBe(1)
	end)

	it("reaches the speakers only through the Music fader", function()
		local targets = {}
		for _, item in SoundService.MenuSounds:GetDescendants() do
			if item:IsA("Wire") and item.SourceInstance == theme then
				table.insert(targets, item.TargetInstance)
			end
		end
		expect(targets).toEqual({ fader })
	end)

	it("plays nothing while no track is set", function()
		MenuSounds.stop()
		MenuSounds.THEME.id = ""
		MenuSounds.start()
		MenuSounds.setTheme(true)
		expect((SoundService :: any).MenuSounds:FindFirstChild("Theme")).toBeNil()
	end)
end)
