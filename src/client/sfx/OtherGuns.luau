--!strict
-- Everyone else's gun (#28): the sound it makes in their own hands, heard from where they fired it, quieter with distance
-- and well under yours. A few voices, each AudioPlayers -> AudioEmitter at the muzzle -> one AudioListener on the camera
-- -> Sfx's fader, so the Sfx and Master sliders hold. Players of their own, or a shot across the hall would cut yours
-- short. At most VOICES shots sound at once, the nearest ones: six guns stay a fight, and a phone has little to play.
-- Walls don't muffle it. It tells no more than the shot itself, which every client gets from the server and draws.
-- Spec: tests/unit/client/sfx/OtherGuns.spec.luau

local Workspace = game:GetService("Workspace")

local HitFeel = require(script.Parent.Parent.vfx.HitFeel)
local Sfx = require(script.Parent.Sfx)
local SoundManifest = require(script.Parent.SoundManifest)

local OtherGuns = {}

OtherGuns.VOICES = 4
OtherGuns.VOLUME = 0.45 -- of your own gun, from right beside you
OtherGuns.CURVE = table.freeze({ [15] = 1, [50] = 0.5, [110] = 0.2, [200] = 0.08 }) -- studs: share of VOLUME
local FILE = 0.5 -- s: the longest file of a part that plays whole (the Foam Popper's)
local GROUP = "OtherGuns" -- keeps these emitters and their listener to each other

export type Heard = { freeAt: number, distance: number }
type Voice = Heard & { spot: Attachment, emitter: AudioEmitter, players: { [string]: { AudioPlayer } }, shots: number }

local voices: { Voice } = {}
local listener: AudioListener? = nil

local function wire(source: Instance, target: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = source
	w.TargetInstance = target
	w.Parent = source
end

-- The take voice `i` has of a sound part: going round the voices goes round the takes.
local function takeOf(part: SoundManifest.Sound, i: number): number
	return (i - 1) % #part.ids + 1
end

-- How long the gun sound `name` is heard, so how long its shot needs a voice.
function OtherGuns.seconds(name: string): number
	local longest = 0
	for _, part in SoundManifest.parts(SoundManifest.Sounds[name]) do
		local slowest = if part.pitch then part.pitch[1] else 1
		longest = math.max(longest, (part.delay or 0) + (part.maxLength or FILE) / slowest)
	end
	return longest
end

-- The voice for a shot `distance` studs away: the one free the longest, else the farthest shot's if that is farther.
function OtherGuns.pick(from: { Heard }, distance: number, now: number): number?
	local free, freeAt = nil :: number?, now
	local busy, farthest = nil :: number?, distance
	for i, voice in from do
		if voice.freeAt <= freeAt then
			free, freeAt = i, voice.freeAt
		elseif voice.freeAt > now and voice.distance > farthest then
			busy, farthest = i, voice.distance
		end
	end
	return free or busy
end

-- Builds every voice now, as a player made at the first shot is heard late. Safe to call twice.
function OtherGuns.start()
	if listener then
		return
	end
	local ears = Instance.new("AudioListener")
	ears.AudioInteractionGroup = GROUP
	wire(ears, Sfx.bus("Sfx"))
	ears.Parent = Workspace.CurrentCamera
	listener = ears
	for i = 1, OtherGuns.VOICES do
		local spot = Instance.new("Attachment")
		spot.Name = "OtherGun"
		local emitter = Instance.new("AudioEmitter")
		emitter.AudioInteractionGroup = GROUP
		emitter:SetDistanceAttenuation(OtherGuns.CURVE)
		local players: { [string]: { AudioPlayer } } = {}
		for _, name in HitFeel.FIRE_SOUND do
			players[name] = {}
			for p, part in SoundManifest.parts(SoundManifest.Sounds[name]) do
				local player = Instance.new("AudioPlayer")
				player.Name = name
				player.Asset = part.ids[takeOf(part, i)]
				wire(player, emitter)
				player.Parent = spot
				players[name][p] = player
			end
		end
		emitter.Parent = spot
		spot.Parent = Workspace.Terrain
		voices[i] = { freeAt = 0, distance = 0, spot = spot, emitter = emitter, players = players, shots = 0 }
	end
end

-- Plays the gun sound `name` (HitFeel.FIRE_SOUND) at `position`.
function OtherGuns.play(name: string, position: Vector3)
	local camera, ears = Workspace.CurrentCamera, listener
	if camera == nil or ears == nil then
		return
	end
	ears.Parent = camera
	local now, distance = os.clock(), (position - camera.CFrame.Position).Magnitude
	local i = OtherGuns.pick(voices, distance, now)
	if i == nil then
		return
	end
	local voice = voices[i]
	if voice.freeAt > now then -- taken from a farther shot: none of that may be heard from here
		for _, players in voice.players do
			for _, player in players do
				player:Stop()
			end
		end
	end
	voice.shots += 1
	local shot = voice.shots
	voice.freeAt, voice.distance = now + OtherGuns.seconds(name), distance
	voice.emitter.Parent = nil -- moved in place, every other shot starts where the voice's last one was
	voice.spot.WorldPosition = position
	voice.emitter.Parent = voice.spot
	for p, part in SoundManifest.parts(SoundManifest.Sounds[name]) do
		local player = voice.players[name][p]
		local region, volume = SoundManifest.playback(part, takeOf(part, i))
		local function start()
			Sfx.startTake(player, part, region, volume * OtherGuns.VOLUME)
		end
		if part.delay then
			task.delay(part.delay, function()
				if voice.shots == shot then
					start()
				end
			end)
		else
			start() -- now: a delay of 0 would still wait a frame
		end
	end
end

function OtherGuns.stop()
	for _, voice in voices do
		voice.spot:Destroy()
	end
	table.clear(voices)
	if listener then
		listener:Destroy()
		listener = nil
	end
end

return OtherGuns
