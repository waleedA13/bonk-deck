--!strict
-- The gun shots and the pack opening (#181): shakoifish-dotcom's recipes, id by id, and the times other code counts on.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local PackSounds = require(Client.sfx.PackSounds)
local SoundManifest = require(Client.sfx.SoundManifest)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- Layers in order, takes of one layer joined by "/": https://github.com/waleedA13/bonk-deck/issues/181#issuecomment-7975208986
local PICKS: { [string]: string } = {
	ChickenFire = "9113263454/9113263444/9113263647 9119061631 9113612424 9119061631 9125994313 9119713923",
	NoodleFire = "9113263454/9113263444/9113263647 9113612424 9117892017 9125514525 9117892017 9125514525 "
		.. "9117892017 9119580104",
	PackButton = "9113863640 9119713923 9113863640 9113863640 9119713923",
	Refused = "9113863640 9113562288 9113863640 9113562288",
	PackShake = "9113535217 9116546067 9116546067 9116546067 9113535217",
	PackDrop = "9114578351 9117410302 9116546067 9116546067 9113535217",
	HintMid = "9117409728 9117183955 9117042664 9117409728 9117042664",
	HintBased = "9117410302 9117042664 9117410302 9117042664 9117042664 9117042664",
	HintGoated = "9117042664 9125805758 9117042664 9117042664 9117042664 9117043866 9117043866",
	PackOpen = "9113535217 9117409728 9113836687 9113836375 9113836375",
	CardFlip = "9114348888/9113250227",
	RevealMid = "9117183955 9113562288/9113248780 9117042664 9117042664",
	RevealBasedTease = "9125626856 9117042664 9117042664 9117042664",
	RevealBased = "9125514525 9117042664 9117042664 9117042664 9117042664 9117042664 9117042664 9126073011 "
		.. "9117043866 9117043866 9117043866 9117043866",
	RevealGoatedBuild = "9125626856 9125805758 9113535217 9117042664 9113535217 9117042664 9113535217 9117042664 "
		.. "9117042664 9113535217 9117043866 9117409728 9113535217 9117043866 9117042092 9113535217 "
		.. "9117042092 9113535217",
	RevealGoatedBuildShort = "9125626856 9125805758 9117042664 9113535217 9117043866 9113535217 9117043866 9117042092 "
		.. "9113535217 9117042092 9113535217",
	RevealGoatedSlam = "9125514525 9114578351 9114024181 9116384799 9117042664 9117042664 9117042664 9117042664 "
		.. "9114036220 9117042664 9117042664 9117042664 9117043866 9117043866 9117042092",
	Confetti = "9114348888 9117409728 9114348888 9113248780 9113248780",
	FoilShine = "9119447936 9126073011 9117042092 9119447936 9117043866 9117042092 9117042092 9117042092 "
		.. "9117042092 9117042092 9117042092 9117042092 9117042092",
	LevelUp = "9113863640 9117043866 9113863640 9117043866 9117043866 9117043866",
	Summary = "9117042664 9117042664 9113562288 9117042664 9117042664 9117042664 9117042664 9117042664",
}

-- Per sound, over all its takes and layers: volume as played (guns times 0.75, RevealGoatedBuild times 0.5), start,
-- both speeds, length and delay, each added up from the comment. Almost any wrong number in a recipe changes its row.
local TOTALS: { [string]: { number } } = {
	ChickenFire = { 4.498, 0.492, 10.4, 0.526, 0.06 },
	NoodleFire = { 4.309, 0.089, 9.6, 1.241, 0.335 },
	PackButton = { 1.563, 0.008, 7.8, 0.261, 0.05 },
	Refused = { 2.155, 0, 8.9, 0.353, 0.2 },
	PackShake = { 0.679, 0.056, 9.5, 0.705, 0.48 },
	PackDrop = { 3.073, 0.278, 9.3, 0.662, 0.1 },
	HintMid = { 1.826, 1.838, 7.456, 1.129, 0 },
	HintBased = { 2.844, 3.764, 9.47, 1.68, 0.05 },
	HintGoated = { 2.076, 5.391, 12.344, 2.488, 0.3 },
	PackOpen = { 5.01, 0.836, 10.5, 1.127, 0 },
	CardFlip = { 6.083, 0.063, 3.05, 0.083, 0 },
	RevealMid = { 1.221, 1.614, 7.256, 0.557, 0 },
	RevealBasedTease = { 1.176, 5.073, 5.752, 0.79, 0.43 },
	RevealBased = { 2.773, 7.625, 20.706, 3.195, 0.73 },
	RevealGoatedBuild = { 3.278, 7.672, 36.238, 5.075, 9.959 },
	RevealGoatedBuildShort = { 3.258, 6.263, 23.086, 2.359, 1.73 },
	RevealGoatedSlam = { 6.53, 7.111, 24.948, 11.005, 1.245 },
	Confetti = { 3.097, 0.102, 19.1, 0.476, 0.382 },
	FoilShine = { 2.925, 4.046, 26.262, 6.275, 4.45 },
	LevelUp = { 1.49, 2.294, 12.548, 0.775, 0.18 },
	Summary = { 2.51, 5.712, 10.502, 1.126, 0 },
}

local function totals(sound: SoundManifest.Sound): { number }
	local sum = { 0, 0, 0, 0, 0 }
	for _, part in SoundManifest.parts(sound) do
		for take in part.ids do
			local _, volume = SoundManifest.playback(part, take)
			sum[1] += volume
			sum[2] += if part.starts then part.starts[take] else 0
		end
		sum[3] += if part.pitch then part.pitch[1] + part.pitch[2] else 2
		sum[4] += part.maxLength or 0
		sum[5] += part.delay or 0
	end
	for i, value in sum do
		sum[i] = math.round(value * 1000) / 1000
	end
	return sum
end

local function layerIds(sound: SoundManifest.Sound): string
	local layers = {}
	for i, part in SoundManifest.parts(sound) do
		layers[i] = string.gsub(table.concat(part.ids, "/"), "rbxassetid://", "")
	end
	return table.concat(layers, " ")
end

-- s from the play call until the last layer stops
local function heard(name: string): number
	local last = 0
	for _, part in SoundManifest.parts(SoundManifest.Sounds[name]) do
		local slowest = if part.pitch then part.pitch[1] else 1
		last = math.max(last, (part.delay or 0) + (part.maxLength or math.huge) / slowest)
	end
	return last
end

describe("PackSounds", function()
	it("is shakoifish-dotcom's recipes, layer by layer, and nothing else (#181)", function()
		local ids = {}
		for name, sound in PackSounds do
			ids[name] = layerIds(sound)
			expect(SoundManifest.Sounds[name]).toBe(sound)
			for _, part in SoundManifest.parts(sound) do
				expect(string.find(part.source, "by shakoifish-dotcom 2026-12-23", 1, true) ~= nil).toBe(true)
			end
		end
		expect(ids).toEqual(PICKS)
	end)

	it("keeps every number of the recipes, and turns down only the three that were too loud", function()
		local sums = {}
		for name, sound in PackSounds do
			sums[name] = totals(sound)
		end
		expect(sums).toEqual(TOTALS)
	end)

	it("ends each gun shot before that gun can fire again at its own fire rate", function()
		expect(heard("ChickenFire")).toBeLessThan(1 / WeaponConfig.Weapons.ChickenBlaster.FireRate)
		expect(heard("NoodleFire")).toBeLessThan(1 / WeaponConfig.Weapons.NoodleSniper.FireRate)
	end)

	it("leaves the silent gap before the Goated slam (#111)", function()
		expect(heard("RevealGoatedBuild") <= 1.0501).toBe(true)
		expect(heard("RevealGoatedBuildShort") <= 0.4301).toBe(true)
	end)

	it(
		"only changes the speed of the first layer of the guns, the flip and the Mid reveal: the rest are tuned",
		function()
			local varied = { ChickenFire = true, NoodleFire = true, CardFlip = true, RevealMid = true }
			for name, sound in PackSounds do
				for i, part in SoundManifest.parts(sound) do
					local pitch = part.pitch or { 1, 1 }
					expect(pitch[1] ~= pitch[2]).toBe(i == 1 and varied[name] == true)
				end
			end
		end
	)
end)
