--!strict
-- The sound mixer (#23): every take loads before its first play, so the first hit of a session isn't late (#181).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local sfx = StarterPlayer.StarterPlayerScripts.Client.sfx
local Sfx = require(sfx.Sfx)
local SoundManifest = require(sfx.SoundManifest)

local afterEach = JestGlobals.afterEach
local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function loadedAssets(): { string }
	local assets: { string } = {}
	local mixer = SoundService:FindFirstChild(Sfx.FOLDER_NAME)
	for _, child in if mixer then mixer:GetChildren() else {} do
		if child:IsA("AudioPlayer") then
			table.insert(assets, child.Asset)
		end
	end
	table.sort(assets)
	return assets
end

local function manifestAssets(): { string }
	local assets: { string } = {}
	for _, sound in SoundManifest.Sounds do
		for _, part in SoundManifest.parts(sound) do
			table.move(part.ids, 1, #part.ids, #assets + 1, assets)
		end
	end
	table.sort(assets)
	return assets
end

describe("Sfx.preload", function()
	afterEach(function()
		Sfx.stop()
	end)

	it("makes a player for every take of every sound and layer", function()
		Sfx.preload()
		expect(loadedAssets()).toEqual(manifestAssets())
	end)

	it("leaves nothing for the first play to load", function()
		Sfx.preload()
		local before = #loadedAssets()
		for name in SoundManifest.Sounds do
			expect(Sfx.play(name, 0)).toBe(true)
		end
		expect(#loadedAssets()).toBe(before)
	end)
end)

describe("Sfx.bus", function()
	afterEach(function()
		Sfx.stop()
	end)

	it("gives the effects and the music a fader each, at their sliders' defaults", function()
		expect(Sfx.bus("Sfx").Volume).toBeCloseTo(0.8, 5)
		expect(Sfx.bus("Music").Volume).toBeCloseTo(0.64, 5) -- squared, so the slider feels even
	end)

	it("turns the music down with Master as much as the effects (#28)", function()
		expect(Sfx.level("Sfx", 80, 50)).toBeCloseTo(0.4, 5)
		expect(Sfx.level("Music", 80, 50)).toBeCloseTo(0.32, 5)
		expect(Sfx.level("Music", 80, 100)).toBeCloseTo(0.64, 5)
		expect(Sfx.level("Music", 80, 0)).toBe(0)
	end)
end)

-- Roblox makes everybody's steps, jumps and landings as Sounds in their root part, outside the mixer (#28).
describe("Roblox's own character sounds", function()
	afterEach(function()
		Sfx.stop()
	end)

	local function level(sound: Sound): number
		local group = sound.SoundGroup
		return if group then group.Volume else 1
	end

	it("are as loud as the effects' fader, those of a body that was there first and of one that comes later", function()
		local first, later = Instance.new("Sound"), Instance.new("Sound")
		first.Parent = Workspace
		Sfx.preload()
		later.Parent = Workspace
		local fader = Sfx.bus("Sfx").Volume
		task.wait() -- Workspace can tell of it a moment later
		local levels = { level(first), level(later) }
		first:Destroy()
		later:Destroy()
		expect(levels[1]).toBeCloseTo(fader, 5)
		expect(levels[2]).toBeCloseTo(fader, 5)
	end)
end)

-- Hits in a row climb (#315), and random pitch would hide a semitone.
describe("Sfx.play at a speed", function()
	afterEach(function()
		Sfx.stop()
	end)

	-- Played at 0, so the players that started are the ones with volume 0.
	local function speeds(name: string, speed: number?): { number }
		Sfx.play(name, 0, speed)
		local found: { number } = {}
		for _, child in (SoundService:FindFirstChild(Sfx.FOLDER_NAME) :: Instance):GetChildren() do
			if child:IsA("AudioPlayer") and child.Volume == 0 then
				table.insert(found, child.PlaybackSpeed)
			end
		end
		return found
	end

	it("plays the middle of the sound's pitch range times the speed, every time", function()
		local pitch = SoundManifest.Sounds.ChickenHit.pitch :: { number }
		for _ = 1, 3 do
			local found = speeds("ChickenHit", 1.25)
			expect(#found).toBe(1)
			expect(found[1]).toBeCloseTo((pitch[1] + pitch[2]) / 2 * 1.25, 4)
			Sfx.stop()
		end
	end)

	it("keeps the random pitch without one", function()
		local pitch = SoundManifest.Sounds.ChickenHit.pitch :: { number }
		local seen = {}
		for _ = 1, 8 do
			local found = speeds("ChickenHit")
			expect(found[1] >= pitch[1] - 1e-4 and found[1] <= pitch[2] + 1e-4).toBe(true)
			table.insert(seen, found[1])
			Sfx.stop()
		end
		expect(math.max(table.unpack(seen))).toBeGreaterThan(math.min(table.unpack(seen))) -- not one fixed speed
	end)
end)

describe("Sfx.cut", function()
	afterEach(function()
		Sfx.stop()
	end)

	-- Played at 0, so a player that started has volume 0 and one that never did still has the engine's 1.
	local function look(): (number, number)
		local started, playing = 0, 0
		for _, child in (SoundService:FindFirstChild(Sfx.FOLDER_NAME) :: Instance):GetChildren() do
			if child:IsA("AudioPlayer") then
				started += if child.Volume == 0 then 1 else 0
				playing += if child.IsPlaying then 1 else 0
			end
		end
		return started, playing
	end

	-- CardPlay's slap and pop come 0.13 and 0.18 s after its whoosh, and last 0.3 and 0.4 s.
	it("keeps the layers that still wait from starting", function()
		Sfx.play("CardPlay", 0)
		Sfx.cut("CardPlay")
		task.wait(0.3)
		local started, playing = look()
		expect(started).toBe(1)
		expect(playing).toBe(0)
	end)

	it("stops the later layers that are already playing", function()
		Sfx.play("CardPlay", 0)
		task.wait(0.25)
		local started, playing = look()
		expect(started).toBe(3)
		expect(playing >= 2).toBe(true) -- the whoosh may be over
		Sfx.cut("CardPlay")
		task.wait()
		local _, after = look()
		expect(after).toBe(0)
	end)

	it("lets the next play have all its layers again", function()
		Sfx.cut("CardPlay")
		Sfx.play("CardPlay", 0)
		task.wait(0.3)
		expect((look())).toBe(3)
	end)

	it("has nothing to do for a sound that isn't in the manifest yet", function()
		expect(function()
			Sfx.cut("NotASound")
		end).never.toThrow()
	end)
end)
