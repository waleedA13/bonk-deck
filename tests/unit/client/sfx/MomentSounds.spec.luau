--!strict
-- The sounds for moments that were silent: shakoifish-dotcom's picks of 2026-12-28 (#181), and of 2026-12-30 for the
-- banana peel (#28), id by id.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local MomentSounds = require(Client.sfx.MomentSounds)
local SoundManifest = require(Client.sfx.SoundManifest)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- Layers in order, a layer's takes joined by "/".
local PICKS: { [string]: string } = {
	Dodge = "9120972321/9120972444/9120972323 9113819689/9113820125/9113818802 9120728815/9120729007/9120728883",
	CardPick = "9114035590/9114035348/9114035710 9120972321/9120972323 9113562288 9117183955/9117183621",
	ChickenReloadGrab = "9113248780/9113250227",
	ChickenReloadSqueak = "9125994313",
	ChickenReloadSeat = "9117531572 9113562288",
	ChickenReloadReady = "9119713923",
	NoodleReloadGrab = "9113248780/9113250227",
	NoodleReloadPop = "9119669532",
	NoodleReloadSeat = "9114578351 9113562288",
	NoodleReloadReady = "9119713923",
	BonkedYou = "9117969687/9117969717/9117969878 9120880314/9120880067/9120880810 9113535217",
	StormStart = "9125805758 9116329927",
	BananaPlop = "9113663566 9113537810",
	BananaSlip = "9113836375 9120972321 9113863640",
}

describe("MomentSounds", function()
	it("is shakoifish-dotcom's picks, layer by layer, with the pick on each source line, and nothing else", function()
		local ids = {}
		for name, sound in MomentSounds do
			expect(SoundManifest.Sounds[name]).toBe(sound)
			local layers: { string } = {}
			local day = if string.find(name, "Banana") then "2026-12-30 (#28)" else "2026-12-28 (#181)"
			for i, part in SoundManifest.parts(sound) do
				layers[i] = string.gsub(table.concat(part.ids, "/"), "rbxassetid://", "")
				expect(string.find(part.source, `by shakoifish-dotcom {day}`, 1, true) ~= nil).toBe(true)
			end
			ids[name] = table.concat(layers, " ")
		end
		expect(ids).toEqual(PICKS)
	end)

	it("lets a picked card land in the hand 0.3 s after the press, as the draft screen's card does", function()
		local parts = SoundManifest.parts(MomentSounds.CardPick)
		expect(parts[3].delay).toBeCloseTo(0.29)
		expect(parts[4].delay).toBeCloseTo(0.29)
	end)

	-- WeaponSounds times a reload's parts by the real reload, so none of them may bring its own fixed time.
	it("gives no part of a reload a delay of its own", function()
		for name, sound in MomentSounds do
			if string.find(name, "Reload") then
				for _, part in SoundManifest.parts(sound) do
					expect(part.delay).toBeNil()
				end
			end
		end
	end)
end)
