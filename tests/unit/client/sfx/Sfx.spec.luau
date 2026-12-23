--!strict
-- The sound mixer (#23): every take loads before its first play, so the first hit of a session isn't late (#181).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local StarterPlayer = game:GetService("StarterPlayer")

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
