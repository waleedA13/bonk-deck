--!strict
-- Which sound a weapon swap or a reload plays (#178). The sounds themselves are SoundManifest's (#181).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local client = StarterPlayer.StarterPlayerScripts.Client
local SoundManifest = require(client.sfx.SoundManifest)
local WeaponSounds = require(client.Weapons.WeaponSounds)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("WeaponSounds", function()
	it("plays the swap sound when the held weapon changes, not when the first one arrives", function()
		expect(WeaponSounds.forSwap("StarterPistol", "ChickenBlaster")).toBe("WeaponSwap")
		expect(WeaponSounds.forSwap(nil, "StarterPistol")).toBeNil()
		expect(WeaponSounds.forSwap("StarterPistol", "StarterPistol")).toBeNil()
		expect(WeaponSounds.forSwap("StarterPistol", nil)).toBeNil()
	end)

	it("plays the reload sound when the pistol starts one, not when it ends or for another weapon", function()
		expect(WeaponSounds.forReload("StarterPistol", 11.3, 10)).toBe("PistolReload")
		expect(WeaponSounds.forReload(nil, 11.3, 10)).toBe("PistolReload") -- the pistol until the server says
		expect(WeaponSounds.forReload("StarterPistol", 0, 10)).toBeNil()
		expect(WeaponSounds.forReload("ChickenBlaster", 11.3, 10)).toBeNil()
		expect(WeaponSounds.forReload("StarterPistol", "soon", 10)).toBeNil()
	end)

	it("names sounds that exist", function()
		for _, name in { "PistolFire", "PistolReload", "WeaponSwap" } do
			expect(SoundManifest.Sounds[name] ~= nil).toBe(true)
		end
	end)
end)
