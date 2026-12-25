--!strict
-- The Practice Range's settings (#24): the place ids per experience (HANDOFF §2) and the weapons.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local RangeConfig = require(ServerScriptService.Server.Range.RangeConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("RangeConfig", function()
	it("knows the start place of BONK DECK Test and Live", function()
		expect(RangeConfig.Places[Config.Experiences.TestUniverseId].Start).toBe(101870048148986)
		expect(RangeConfig.Places[Config.Experiences.LiveUniverseId].Start).toBe(73151685891485)
	end)

	it("knows the range place of BONK DECK Test, and has none for Live yet", function()
		expect(RangeConfig.Places[Config.Experiences.TestUniverseId].Range).toBe(73280510484346)
		expect(RangeConfig.Places[Config.Experiences.LiveUniverseId].Range).toBe(0)
	end)

	it("holds whole, non-negative place ids (0: that place isn't made yet)", function()
		for _, places in RangeConfig.Places do
			for _, id in { places.Start, places.Range } do
				expect(id >= 0 and id == math.floor(id)).toBe(true)
			end
		end
	end)

	it("sets the flag the client reads to keep the main menu and the match HUD closed", function()
		-- MenuController, HudController and RangeEntry each spell this Workspace attribute out
		expect(RangeConfig.StudioFlag).toBe("PracticeRange")
	end)

	it("spawns players with the default weapon, so the starter pistol (#177) takes over by itself", function()
		expect(RangeConfig.SpawnWeapon).toBe(WeaponConfig.DefaultWeaponId)
	end)

	it("puts only real weapons on the rack", function()
		expect(#RangeConfig.RackWeapons > 0).toBe(true)
		for _, id in RangeConfig.RackWeapons do
			expect(WeaponConfig.Weapons[id]).never.toBe(nil)
		end
	end)
end)
