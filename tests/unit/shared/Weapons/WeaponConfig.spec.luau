--!strict
-- Weapon config (#4): one frozen entry per weapon, every stat a positive finite number.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local NUMBER_FIELDS = {
	"damage",
	"fireInterval",
	"projectileSpeed",
	"projectileRadius",
	"maxRange",
	"magSize",
	"reloadSeconds",
}

describe("WeaponConfig", function()
	it("has the Rubber Chicken Blaster as the default weapon", function()
		expect(WeaponConfig.DefaultWeaponId).toBe("ChickenBlaster")
		expect(WeaponConfig.Weapons.ChickenBlaster).toBeDefined()
		expect(WeaponConfig.Weapons.ChickenBlaster.displayName).toBe("Rubber Chicken Blaster")
	end)

	it("gives every weapon positive, finite stats and a whole-number magazine", function()
		for id, stats in WeaponConfig.Weapons do
			for _, field in NUMBER_FIELDS do
				local value = (stats :: any)[field]
				local ok = typeof(value) == "number" and value == value and value > 0 and value < math.huge
				expect(`{id}.{field} ok={ok}`).toBe(`{id}.{field} ok=true`)
			end
			expect(stats.magSize).toBe(math.floor(stats.magSize))
			expect(stats.projectileGravity >= 0).toBe(true)
		end
	end)

	it("marks numbers the plan doesn't give as placeholders for the balance pass (#26)", function()
		expect(WeaponConfig.Weapons.ChickenBlaster.placeholder).toBe(true)
	end)

	it("is frozen all the way down, so no code changes weapon stats at runtime", function()
		expect(table.isfrozen(WeaponConfig :: any)).toBe(true)
		expect(table.isfrozen(WeaponConfig.Weapons :: any)).toBe(true)
		for id, stats in WeaponConfig.Weapons do
			expect(`{id} frozen={table.isfrozen(stats :: any)}`).toBe(`{id} frozen=true`)
		end
	end)
end)

return nil
