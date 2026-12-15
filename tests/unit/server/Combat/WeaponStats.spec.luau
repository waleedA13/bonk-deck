--!strict
-- The one function the server reads weapon stats through (#4), so the card modifier stack (#5) can wrap it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local WeaponStats = require(ServerScriptService.Server.Combat.WeaponStats)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("WeaponStats", function()
	it("gives every combatant the Chicken Blaster until loadouts exist", function()
		expect(WeaponStats.equipped(123)).toBe("ChickenBlaster")
	end)

	it("returns the config's base stats with no cards", function()
		expect(WeaponStats.get(123, "ChickenBlaster")).toBe(WeaponConfig.Weapons.ChickenBlaster)
	end)

	it("hands back every card stat under its card engine name (the names #12 wraps with CardBuild.stat)", function()
		local stats = WeaponStats.get(123, "ChickenBlaster")
		assert(stats, "expected stats")
		for _, name in WeaponConfig.CardStats do
			expect(typeof((stats :: any)[name])).toBe("number")
		end
	end)

	it("returns nil for a weapon that doesn't exist", function()
		expect(WeaponStats.get(123, "NoSuchWeapon")).toBe(nil)
	end)
end)

return nil
