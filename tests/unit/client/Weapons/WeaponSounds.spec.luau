--!strict
-- Which sound a weapon swap or a reload plays (#178), and when each part of a reload does. The sounds themselves are
-- SoundManifest's (#181).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local client = StarterPlayer.StarterPlayerScripts.Client
local SoundManifest = require(client.sfx.SoundManifest)
local ViewmodelReload = require(client.vfx.Viewmodel.ViewmodelReload)
local WeaponSounds = require(client.Weapons.WeaponSounds)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

describe("WeaponSounds", function()
	it("plays the swap sound when the held weapon changes, not when the first one arrives", function()
		expect(WeaponSounds.forSwap("StarterPistol", "ChickenBlaster")).toBe("WeaponSwap")
		expect(WeaponSounds.forSwap(nil, "StarterPistol")).toBeNil()
		expect(WeaponSounds.forSwap("StarterPistol", "StarterPistol")).toBeNil()
		expect(WeaponSounds.forSwap("StarterPistol", nil)).toBeNil()
	end)

	it("plays the held gun's reload when one starts, not when it ends or for a gun without one", function()
		local pistol = { { at = 0, name = "PistolReload" } }
		expect(WeaponSounds.forReload("StarterPistol", 1.3)).toEqual(pistol)
		expect(WeaponSounds.forReload(nil, 1.3)).toEqual(pistol) -- the pistol until the server says
		expect(#WeaponSounds.forReload("ChickenBlaster", 1.6)).toBe(4)
		expect(#WeaponSounds.forReload("NoodleSniper", 2.2)).toBe(4)
		expect(WeaponSounds.forReload("StarterPistol", 0)).toEqual({})
		expect(WeaponSounds.forReload("Banana", 1.3)).toEqual({})
	end)

	it("plays each part when the gun gets there, also in a reload a card made shorter or longer", function()
		-- The key times of what you see: the pop, the shove; the throw, the chomp, the hand back on the gun
		local seen = {
			NoodleSniper = { 0, 0.31, 0.65, 0.94 },
			ChickenBlaster = { 0, 0.43, 0.55, 0.935 },
		} :: { [string]: { number } }
		for weaponId, keys in seen do
			local reload = ViewmodelReload.of(weaponId)
			for _, times in { 0.5, 1, 2 } do
				local seconds = reload.base * times
				for i, part in WeaponSounds.forReload(weaponId, seconds) do
					expect(ViewmodelReload.keyTime(reload, part.at / seconds, seconds)).toBeCloseTo(keys[i], 4)
				end
			end
		end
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
		for _, name in { "PistolFire", "WeaponSwap" } do
			expect(SoundManifest.Sounds[name] ~= nil).toBe(true)
		end
		for _, weaponId in { "StarterPistol", "ChickenBlaster", "NoodleSniper" } do
			for _, part in WeaponSounds.forReload(weaponId, 2) do
				expect(SoundManifest.Sounds[part.name] ~= nil).toBe(true)
			end
		end
	end)
end)

-- The food guns' reload is a few sounds, each when the gun gets there in the reload the server gave: Butter Fingers doubles it.
describe("WeaponSounds.watch during a food gun's reload", function()
	local player: Folder
	local connections: { RBXScriptConnection }
	local heard: { { name: string, at: number } }
	local gunShows: boolean

	beforeEach(function()
		player = Instance.new("Folder")
		player:SetAttribute("Weapon", "ChickenBlaster")
		player:SetAttribute("ReloadEndsAt", 0)
		heard, gunShows = {}, true
		connections = WeaponSounds.watch(player, function(name: string)
			table.insert(heard, { name = name, at = os.clock() })
		end, function()
			return gunShows
		end)
	end)

	afterEach(function()
		for _, connection in connections do
			connection:Disconnect()
		end
		player:Destroy()
	end)

	local function reload(seconds: number): number
		local endsAt = Workspace:GetServerTimeNow() + seconds
		player:SetAttribute("ReloadEndsAt", endsAt)
		return endsAt
	end

	local function names(): string
		local list = {}
		for i, sound in heard do
			list[i] = sound.name
		end
		return table.concat(list, " ")
	end

	it("plays every part in order, later in a longer reload", function()
		local waits = {}
		for i, seconds in { 0.4, 0.8 } do
			table.clear(heard)
			local from = os.clock()
			reload(seconds)
			task.wait(seconds + 0.1)
			expect(names()).toBe("ChickenReloadGrab ChickenReloadSqueak ChickenReloadSeat ChickenReloadReady")
			waits[i] = heard[4].at - from
			for n, part in WeaponSounds.forReload("ChickenBlaster", seconds) do
				expect(heard[n].at - from >= part.at - 0.02).toBe(true)
			end
		end
		expect(waits[2] - waits[1] > 0.25).toBe(true) -- 0.36 s apart, less what a slow test machine takes away
	end)

	it("drops what is left when the reload is gone: a swap to another gun, or a new life", function()
		reload(0.4)
		task.wait()
		player:SetAttribute("Weapon", "NoodleSniper")
		player:SetAttribute("ReloadEndsAt", 0)
		task.wait(0.5)
		expect(names()).toBe("ChickenReloadGrab WeaponSwap")
	end)

	it("goes on from where the reload is when the gun comes back, with no second grab", function()
		local endsAt = reload(0.8)
		task.wait()
		player:SetAttribute("Weapon", "NoodleSniper")
		player:SetAttribute("ReloadEndsAt", 0)
		task.wait()
		player:SetAttribute("Weapon", "ChickenBlaster")
		player:SetAttribute("ReloadEndsAt", endsAt)
		task.wait(0.9)
		expect(names()).toBe(
			"ChickenReloadGrab WeaponSwap WeaponSwap ChickenReloadSqueak ChickenReloadSeat ChickenReloadReady"
		)
	end)

	it("goes silent once no gun shows: a knockout and the match end leave the reload running", function()
		reload(0.4)
		task.wait()
		gunShows = false
		task.wait(0.5)
		expect(names()).toBe("ChickenReloadGrab")
	end)
end)
