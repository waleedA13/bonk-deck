--!strict
-- Which sound a weapon swap or a reload plays (#178). The sounds themselves are SoundManifest's (#181).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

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

	it("follows the server's attributes: a reload sounds once, a swap only while a gun shows", function()
		local player = Instance.new("Folder")
		player:SetAttribute("Weapon", "StarterPistol")
		player:SetAttribute("ReloadEndsAt", 0)
		local heard: { string } = {}
		local gunShows = true
		local connections = WeaponSounds.watch(player, function(name: string)
			table.insert(heard, name)
		end, function()
			return gunShows
		end)
		local function set(name: string, value: any)
			player:SetAttribute(name, value)
			task.wait()
		end
		local endsAt = Workspace:GetServerTimeNow() + 30
		set("ReloadEndsAt", endsAt)
		expect(table.concat(heard, " ")).toBe("PistolReload")

		-- Away and back while the pistol reloads on: the same end time comes back, the sound doesn't.
		set("Weapon", "ChickenBlaster")
		set("ReloadEndsAt", 0)
		set("Weapon", "StarterPistol")
		set("ReloadEndsAt", endsAt)
		expect(table.concat(heard, " ")).toBe("PistolReload WeaponSwap WeaponSwap")

		set("ReloadEndsAt", 0)
		set("ReloadEndsAt", endsAt + 5)
		expect(heard[4]).toBe("PistolReload")

		-- Between matches and before a spawn the weapon changes with no gun on screen.
		gunShows = false
		set("Weapon", "NoodleSniper")
		expect(#heard).toBe(4)
		for _, connection in connections do
			connection:Disconnect()
		end
		player:Destroy()
	end)

	it("names sounds that exist", function()
		for _, name in { "PistolFire", "PistolReload", "WeaponSwap" } do
			expect(SoundManifest.Sounds[name] ~= nil).toBe(true)
		end
	end)
end)
