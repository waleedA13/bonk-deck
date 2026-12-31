--!strict
-- The loops (#52, #11), 2D: the menu's theme, the match's music and the lunch crowd. Their ids are in
-- shared/Audio/AudioConfig.
-- One AudioPlayer each (its Volume does the fades) -> Sfx's Music fader, which follows the Music and Master sliders.
-- Spec: tests/unit/client/sfx/Music.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local AudioConfig = require(ReplicatedStorage.Shared.Audio.AudioConfig)
local Sfx = require(script.Parent.Sfx)

local Music = {}

Music.FADE = TweenInfo.new(0.8, Enum.EasingStyle.Sine)

local players: { [string]: AudioPlayer } = {}
local playing: { [string]: boolean } = {}
local showing = { menu = false, awards = false }
local mapSignal: RBXScriptConnection? = nil

-- Which loops play. `mapId`: Workspace's MapId, nil in the Practice Range and until a map is in.
function Music.wanted(menu: boolean, awards: boolean, mapId: unknown): { [string]: boolean }
	return {
		MenuTheme = menu,
		Music = not menu and not awards, -- the awards have their own fanfare, in another key
		CafeteriaAmbience = not menu and mapId == "CafeteriaClash", -- the one map where people eat
	}
end

local function update()
	for name, on in Music.wanted(showing.menu, showing.awards, Workspace:GetAttribute("MapId")) do
		local player: AudioPlayer? = players[name]
		if player == nil or on == (playing[name] == true) then
			continue
		end
		playing[name] = on
		if on and not player.IsPlaying then
			player:Play()
		end
		local fade =
			TweenService:Create(player, Music.FADE, { Volume = if on then AudioConfig.Tracks[name].volume else 0 })
		fade.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed and not playing[name] then -- a newer fade cancels this one
				player:Stop()
			end
		end)
		fade:Play()
	end
end

-- The main menu or the awards came up or went away.
function Music.set(screen: "menu" | "awards", shown: boolean)
	showing[screen] = shown
	update()
end

-- Builds the players and starts what fits. After the menu, or the match's music would be heard before it. Safe to call
-- twice.
function Music.start()
	if mapSignal then
		return
	end
	local bus = Sfx.bus("Music")
	for name, track in AudioConfig.Tracks do
		if AudioConfig.isRealId(track.id) then
			local player = Instance.new("AudioPlayer")
			player.Name = name
			player.Asset = track.id
			player.Looping = track.looped
			if track.loopEnd then
				player.LoopRegion = NumberRange.new(0, track.loopEnd)
			end
			player.Volume = 0
			local wire = Instance.new("Wire")
			wire.SourceInstance = player
			wire.TargetInstance = bus
			wire.Parent = player
			player.Parent = bus
			players[name] = player
		end
	end
	mapSignal = Workspace:GetAttributeChangedSignal("MapId"):Connect(update)
	update()
end

function Music.stop()
	if mapSignal then
		mapSignal:Disconnect()
		mapSignal = nil
	end
	for _, player in players do
		player:Destroy()
	end
	table.clear(players)
	table.clear(playing)
	showing.menu, showing.awards = false, false
end

return Music
