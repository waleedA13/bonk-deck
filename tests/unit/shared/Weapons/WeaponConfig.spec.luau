--!strict
-- Weapon config (#4): one frozen entry per weapon, every stat a positive finite number.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local NUMBER_FIELDS = {
	"Damage",
	"FireRate",
	"ProjectileSpeed",
	"MagSize",
	"ReloadTime",
	"projectileRadius",
	"maxRange",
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
			expect(stats.MagSize).toBe(math.floor(stats.MagSize))
			expect(stats.projectileGravity >= 0).toBe(true)
		end
	end)

	it("names its card stats exactly as the card engine does, so the modifier stack resolves them by name", function()
		local known = {}
		for _, name in CardTypes.Stats do
			known[name] = true
		end
		expect(#WeaponConfig.CardStats > 0).toBe(true)
		for _, name in WeaponConfig.CardStats do
			expect(`{name} is a card stat={known[name] == true}`).toBe(`{name} is a card stat=true`)
			for id, stats in WeaponConfig.Weapons do
				expect(`{id}.{name} type={typeof((stats :: any)[name])}`).toBe(`{id}.{name} type=number`)
			end
		end
		for _, name in { "Damage", "FireRate", "MagSize", "ReloadTime", "ProjectileSpeed" } do
			expect(table.find(WeaponConfig.CardStats, name) ~= nil).toBe(true)
		end
	end)

	it("keeps FireRate in shots per second, as cards count it", function()
		expect(WeaponConfig.Weapons.ChickenBlaster.FireRate).toBe(4)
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
