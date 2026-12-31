--!strict
-- Client sound output (#23) on the Audio API: AudioPlayer -> Wire -> AudioFader (one per slider) -> AudioDeviceOutput.
-- Each fader follows #18's sliders (local Player attributes SettingSfx or SettingMusic times SettingMaster), so a
-- slider at 0 mutes it at once. Music.luau plays into the Music one. Hit sounds are 2D: your own hits at full volume, other
-- players' quieter (HitFeel). One AudioPlayer per take, made by Sfx.preload at start, so the instance count stays fixed.
-- shortcut: other players' hits are 2D, not positional; add an AudioEmitter per hit if playtests miss direction.
-- Roblox makes everybody's steps, jumps and landings itself, as classic Sounds in their bodies: a SoundGroup puts those
-- under the effects' slider too.
-- shortcut: only while SoundService.CharacterSoundsUseNewApi is off; on, they are AudioPlayers and need a fader.
-- Every sound here is information with a visual twin (hitmarker, burst), so muting loses nothing.

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local SettingsModel = require(script.Parent.Parent.ui.Settings.SettingsModel)
local SoundManifest = require(script.Parent.SoundManifest)

local Sfx = {}

Sfx.FOLDER_NAME = "BonkSfx"
local BODY_SOUNDS = "BonkBodySounds"
local BUSES: { [string]: string } = table.freeze({ Sfx = "Sfx", Music = "Music" })
Sfx.BUSES = BUSES

local folder: Folder? = nil
local bodySounds: SoundGroup? = nil
local faders: { [string]: AudioFader } = {}
local players: { [string]: { AudioPlayer } } = {}
local bags: { [string]: SoundManifest.Bag } = {}
local cuts: { [string]: number } = {} -- times Sfx.cut stopped a sound, so its late layers know not to start
local rng = Random.new()
local connections: { RBXScriptConnection } = {}

local function wire(source: Instance, target: Instance, parent: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = source
	w.TargetInstance = target
	w.Parent = parent
end

local function setting(id: string): number
	local player = Players.LocalPlayer
	-- No LocalPlayer when CI runs the specs on a server: the defaults apply.
	return SettingsModel.read(id, if player then player:GetAttribute(SettingsModel.attribute(id)) else nil)
end

-- A fader's volume from its slider and Master, both 0 to 100. The music's own slider is squared, so it feels even.
function Sfx.level(bus: string, slider: number, master: number): number
	local volume = SettingsModel.volume(slider, master)
	return if bus == "Music" then volume * SettingsModel.volume(slider, 100) else volume
end

local function applyVolumes()
	local master = setting("Master")
	for bus, fader in faders do
		fader.Volume = Sfx.level(bus, setting(bus), master)
	end
	if bodySounds then
		bodySounds.Volume = faders.Sfx.Volume
	end
end

local function groupBodySounds(): SoundGroup
	local group = Instance.new("SoundGroup")
	group.Name = BODY_SOUNDS
	group.Parent = SoundService
	local function follow(instance: Instance)
		if instance:IsA("Sound") then
			instance.SoundGroup = group
		end
	end
	table.insert(connections, Workspace.DescendantAdded:Connect(follow))
	for _, instance in Workspace:GetDescendants() do
		follow(instance)
	end
	return group
end

local function root(): Folder
	local f = folder
	if f and f.Parent then
		return f
	end
	local created = Instance.new("Folder")
	created.Name = Sfx.FOLDER_NAME
	local output = Instance.new("AudioDeviceOutput")
	output.Parent = created
	for _, bus in BUSES do
		local fader = Instance.new("AudioFader")
		fader.Name = bus
		fader.Parent = created
		wire(fader, output, created)
		faders[bus] = fader
	end
	created.Parent = SoundService
	folder = created
	bodySounds = groupBodySounds()
	applyVolumes()
	local localPlayer = Players.LocalPlayer
	if localPlayer then
		for _, id in { "Master", "Sfx", "Music" } do
			local signal = localPlayer:GetAttributeChangedSignal(SettingsModel.attribute(id))
			table.insert(connections, signal:Connect(applyVolumes))
		end
	end
	return created
end

-- The fader a source outside SoundManifest wires into (the pack machine's looping hum, #111).
function Sfx.bus(name: string): AudioFader
	root()
	return faders[name]
end

local function takes(name: string, sound: SoundManifest.Sound): { AudioPlayer }
	local cached = players[name]
	if cached then
		return cached
	end
	local parent = root()
	local list: { AudioPlayer } = {}
	for i, id in sound.ids do
		local player = Instance.new("AudioPlayer")
		player.Name = `{name}{i}`
		player.Asset = id
		player.Parent = parent
		wire(player, faders.Sfx, player)
		list[i] = player
	end
	players[name] = list
	bags[name] = SoundManifest.newBag()
	return list
end

local function partKey(name: string, i: number): string
	return if i == 1 then name else `{name}#{i}`
end

-- Makes every take now: an AudioPlayer loads its audio as soon as it exists, but one made on the first play is heard
-- about 0.3 s late. Doesn't yield.
function Sfx.preload()
	for name, sound in SoundManifest.Sounds do
		for i, part in SoundManifest.parts(sound) do
			takes(partKey(name, i), part)
		end
	end
end

-- Plays one take on its player: `region` and `volume` as SoundManifest.playback gives them.
function Sfx.startTake(
	player: AudioPlayer,
	sound: SoundManifest.Sound,
	region: NumberRange,
	volume: number,
	speed: number?
)
	local pitch = sound.pitch or { 1, 1 }
	player.PlaybackSpeed = if speed then (pitch[1] + pitch[2]) / 2 * speed else rng:NextNumber(pitch[1], pitch[2])
	player.Volume = volume
	-- The engine stops at the region's end, even when the first play waits for the audio to load (a timer missed that).
	player.PlaybackRegion = region
	player.TimePosition = region.Min
	player:Play()
end

-- Plays one take of `name` (and of each of its layers) at `scale` x the manifest volume. Returns whether it started.
-- With a `speed` it plays at that many times its usual pitch, without the random part (#315).
function Sfx.play(name: string, scale: number?, speed: number?): boolean
	local sound = SoundManifest.Sounds[name]
	if sound == nil then
		return false
	end
	local cut = cuts[name]
	for i, part in SoundManifest.parts(sound) do
		local key = partKey(name, i)
		-- The take is picked now even for a delayed layer: after Sfx.stop, takes() would build the mixer again.
		local list = takes(key, part)
		local take = SoundManifest.nextTake(bags[key], #list, rng)
		local region, volume = SoundManifest.playback(part, take)
		local delay = if i == 1 then 0 else part.delay or 0
		if delay > 0 then
			task.delay(delay, function()
				if cuts[name] == cut then
					Sfx.startTake(list[take], part, region, volume * (scale or 1), speed)
				end
			end)
		else
			Sfx.startTake(list[take], part, region, volume * (scale or 1), speed)
		end
	end
	return true
end

-- Silences every take and layer of one sound, for a show the player skipped. Sfx.stop takes the whole mixer down.
function Sfx.cut(name: string)
	local sound = SoundManifest.Sounds[name]
	if sound == nil then
		return
	end
	cuts[name] = (cuts[name] or 0) + 1
	for i in SoundManifest.parts(sound) do
		local list: { AudioPlayer } = players[partKey(name, i)] or {}
		for _, player in list do
			player:Stop()
		end
	end
end

function Sfx.stop()
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	local f = folder
	if f then
		f:Destroy()
		folder = nil
	end
	if bodySounds then
		bodySounds:Destroy()
		bodySounds = nil
	end
	table.clear(faders)
	table.clear(players)
	table.clear(bags)
end

return Sfx
