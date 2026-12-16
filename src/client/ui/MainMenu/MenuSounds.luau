--!strict
-- The menu's button sounds (#52): one short click family, 2D, through the Audio API. Sound only doubles what
-- the pop and the ink splat already show, so nothing depends on it.
-- Ids: each came back from a Creator Store search on 2026-12-13 and is Roblox-licensed catalogue audio.
-- Never guess an id (same rule as shared/Audio/AudioConfig).

local SoundService = game:GetService("SoundService")

local MenuSounds = {}

export type Cue = "Hover" | "Press"

type Def = { id: string, source: string, volume: number, speed: number }

MenuSounds.CUES = {
	Press = {
		id = "rbxassetid://9119717523",
		source = "Creator Store, Roblox-licensed (Pro Sound Effects): Switch Click On Or Off Toggle Button 2 (SFX), found 2026-12-13",
		volume = 0.6,
		speed = 1,
	},
	-- The same family, quieter and higher, so a hover never sounds like a press.
	Hover = {
		id = "rbxassetid://9119717529",
		source = "Creator Store, Roblox-licensed (Pro Sound Effects): Switch Click On Or Off Toggle Button 1 (SFX), found 2026-12-13",
		volume = 0.22,
		speed = 1.3,
	},
} :: { [string]: Def }

local folder: Folder? = nil
local players: { [string]: AudioPlayer } = {}
local level = 1

-- Builds the players. Safe to call twice.
function MenuSounds.start()
	if folder then
		return
	end
	local new = Instance.new("Folder")
	new.Name = "MenuSounds"
	local output = Instance.new("AudioDeviceOutput")
	output.Parent = new
	for cue, def in MenuSounds.CUES do
		local player = Instance.new("AudioPlayer")
		player.Name = cue
		player.Asset = def.id
		player.PlaybackSpeed = def.speed
		player.Volume = def.volume * level
		player.Parent = new
		local wire = Instance.new("Wire")
		wire.SourceInstance = player
		wire.TargetInstance = output
		wire.Parent = player
		players[cue] = player
	end
	new.Parent = SoundService
	folder = new
end

-- 0..1 from the Sound FX setting; squared, so the slider feels even.
function MenuSounds.setVolume(volume: number)
	level = math.clamp(volume, 0, 1) ^ 2
	for cue, player in players do
		player.Volume = MenuSounds.CUES[cue].volume * level
	end
end

function MenuSounds.play(cue: Cue)
	local player = players[cue]
	if player and level > 0 then
		player.TimePosition = 0
		player:Play()
	end
end

function MenuSounds.stop()
	if folder then
		folder:Destroy()
		folder = nil
	end
	table.clear(players)
end

return MenuSounds
