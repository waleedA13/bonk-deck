--!strict
-- The menu's theme (#52), 2D, through the Audio API. The button sounds are MenuPress and MenuHover in SoundManifest,
-- played through Sfx (#181, MenuController.cue).
-- The theme is our own upload. Never guess an id (same rule as shared/Audio/AudioConfig).
-- AudioPlayer (its Volume does the fades) -> AudioFader "Music" (the settings) -> the output.
-- Spec: tests/unit/client/ui/MainMenu/MenuSounds.spec.luau

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local MenuSounds = {}

-- "Kitchen Band", looped while the menu shows. With an empty id nothing plays.
MenuSounds.THEME = {
	id = "rbxassetid://130220769509715",
	source = "Original track, made from scratch without samples (vault: Assets/refs/bonk-deck/bonk-deck-menu-theme-full.mp3), uploaded privately by Risotto Games 2026-12-22",
	volume = 0.5,
}
MenuSounds.FADE = TweenInfo.new(0.8, Enum.EasingStyle.Sine)

local folder: Folder? = nil
local theme: AudioPlayer? = nil
local music: AudioFader? = nil
local musicLevel = 1

local function wire(source: Instance, target: Instance)
	local new = Instance.new("Wire")
	new.SourceInstance = source
	new.TargetInstance = target
	new.Parent = source
end

-- Builds the player. Safe to call twice.
function MenuSounds.start()
	if folder then
		return
	end
	local new = Instance.new("Folder")
	new.Name = "MenuSounds"
	local output = Instance.new("AudioDeviceOutput")
	output.Parent = new
	if MenuSounds.THEME.id ~= "" then
		local fader = Instance.new("AudioFader")
		fader.Name = "Music"
		fader.Volume = musicLevel
		fader.Parent = new
		wire(fader, output)
		local player = Instance.new("AudioPlayer")
		player.Name = "Theme"
		player.Asset = MenuSounds.THEME.id
		player.Looping = true
		player.Volume = 0
		player.Parent = new
		wire(player, fader)
		theme, music = player, fader
	end
	new.Parent = SoundService
	folder = new
end

-- 0..1 from the Music setting; squared, so the slider feels even.
function MenuSounds.setMusicVolume(volume: number)
	musicLevel = math.clamp(volume, 0, 1) ^ 2
	if music then
		music.Volume = musicLevel
	end
end

-- Fades the theme in when the menu shows, and out when it closes into a match.
function MenuSounds.setTheme(on: boolean)
	local player = theme
	if not player then
		return
	end
	if on and not player.IsPlaying then
		player:Play()
	end
	local fade = TweenService:Create(player, MenuSounds.FADE, { Volume = if on then MenuSounds.THEME.volume else 0 })
	fade.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed and not on then -- a newer fade cancels this one
			player:Stop()
		end
	end)
	fade:Play()
end

function MenuSounds.stop()
	if folder then
		folder:Destroy()
		folder = nil
	end
	theme, music = nil, nil
end

return MenuSounds
