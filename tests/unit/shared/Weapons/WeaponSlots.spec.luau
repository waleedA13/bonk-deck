--!strict
-- Weapon slots (#177): the starter on key 1, a card weapon on key 2, every weapon on keys 1 to 3 in the range.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local WeaponSlots = require(ReplicatedStorage.Shared.Weapons.WeaponSlots)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("WeaponSlots", function()
	it("takes a card weapon only when it is a real weapon other than the starter", function()
		expect(WeaponSlots.cardWeapon("ChickenBlaster")).toBe("ChickenBlaster")
		expect(WeaponSlots.cardWeapon("NoodleSniper")).toBe("NoodleSniper")
		expect(WeaponSlots.cardWeapon(WeaponConfig.DefaultWeaponId)).toBe(nil)
		expect(WeaponSlots.cardWeapon("GoldenBazooka")).toBe(nil)
		expect(WeaponSlots.cardWeapon("")).toBe(nil)
		expect(WeaponSlots.cardWeapon(nil)).toBe(nil)
		expect(WeaponSlots.cardWeapon(7)).toBe(nil)
		expect(WeaponSlots.cardWeapon({ "NoodleSniper" })).toBe(nil)
	end)

	it("holds only the starter with no card weapon", function()
		expect(WeaponSlots.list(nil)).toEqual({ "StarterPistol" })
		expect(WeaponSlots.list("nonsense")).toEqual({ "StarterPistol" })
	end)

	it("puts the card weapon in slot 2, after the starter", function()
		expect(WeaponSlots.list("NoodleSniper")).toEqual({ "StarterPistol", "NoodleSniper" })
		expect(WeaponSlots.list("ChickenBlaster")).toEqual({ "StarterPistol", "ChickenBlaster" })
	end)

	it("holds every weapon in Order when all are held (the Practice Range)", function()
		expect(WeaponSlots.list(nil, true)).toEqual(WeaponConfig.Order)
		expect(WeaponSlots.list("NoodleSniper", true)).toEqual(WeaponConfig.Order)
	end)

	it("finds the weapon on a number key, nil for an empty slot", function()
		local slots = WeaponSlots.list("NoodleSniper")
		expect(WeaponSlots.forKey(slots, 1)).toBe("StarterPistol")
		expect(WeaponSlots.forKey(slots, 2)).toBe("NoodleSniper")
		expect(WeaponSlots.forKey(slots, 3)).toBe(nil)
		expect(WeaponSlots.forKey(WeaponSlots.list(nil), 2)).toBe(nil)
	end)

	it("cycles to the next held weapon (gamepad Y), staying put with one", function()
		local two = WeaponSlots.list("ChickenBlaster")
		expect(WeaponSlots.nextOf(two, "StarterPistol")).toBe("ChickenBlaster")
		expect(WeaponSlots.nextOf(two, "ChickenBlaster")).toBe("StarterPistol")
		expect(WeaponSlots.nextOf(two, "NoodleSniper")).toBe("StarterPistol") -- not held: back to the start
		expect(WeaponSlots.nextOf(WeaponSlots.list(nil), "StarterPistol")).toBe("StarterPistol")
		local all = WeaponSlots.list(nil, true)
		expect(WeaponSlots.nextOf(all, "NoodleSniper")).toBe("StarterPistol")
	end)
end)

return nil
