--!strict
-- The weapon strip's logic (#82): one slot per weapon, shown with its key when held (#177), the held one marked, and
-- the ammo split into the big count, the magazine size and the weapon's name.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local WeaponBarModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.WeaponBarModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("WeaponBarModel.slots", function()
	it("has one slot per weapon in WeaponConfig.Order, showing only the held ones, keyed by slot (#177)", function()
		local slots = WeaponBarModel.slots("StarterPistol", { "StarterPistol", "NoodleSniper" })
		expect(#slots).toBe(#WeaponConfig.Order)
		for i, id in WeaponConfig.Order do
			expect(slots[i].id).toBe(id)
		end
		expect(slots[1]).toEqual({ id = "StarterPistol", key = "1", held = true, shown = true })
		expect(slots[2]).toEqual({ id = "ChickenBlaster", key = "", held = false, shown = false })
		expect(slots[3]).toEqual({ id = "NoodleSniper", key = "2", held = false, shown = true })
	end)

	it("shows the pistol alone before a weapon card", function()
		local slots = WeaponBarModel.slots("StarterPistol", { "StarterPistol" })
		expect(slots[1].shown).toBe(true)
		expect(slots[2].shown).toBe(false)
		expect(slots[3].shown).toBe(false)
	end)

	it("shows all three on keys 1 to 3 in the Practice Range", function()
		local slots = WeaponBarModel.slots("ChickenBlaster", WeaponConfig.Order)
		for i, slot in slots do
			expect(slot.key).toBe(tostring(i))
			expect(slot.shown).toBe(true)
		end
		expect(slots[2].held).toBe(true)
	end)

	it("marks nothing held for an unknown weapon", function()
		for _, slot in WeaponBarModel.slots(nil, { "StarterPistol" }) do
			expect(slot.held).toBe(false)
		end
	end)
end)

describe("WeaponBarModel.ammo", function()
	it("splits the count and the magazine size", function()
		local count, mag = WeaponBarModel.ammo(7, 12)
		expect(count).toBe("7")
		expect(mag).toBe("12")
	end)

	it("shows dashes before the server sends ammo", function()
		local count, mag = WeaponBarModel.ammo(nil, nil)
		expect(count).toBe("-")
		expect(mag).toBe("-")
	end)

	it("rounds and floors odd values to whole rounds", function()
		local count, mag = WeaponBarModel.ammo(3.7, 6.2)
		expect(count).toBe("3")
		expect(mag).toBe("6")
		expect((WeaponBarModel.ammo(-2, 6))).toBe("0")
	end)
end)

describe("WeaponBarModel.name", function()
	it("uses the weapon's display name, and nothing for an unknown id", function()
		expect(WeaponBarModel.name("NoodleSniper")).toBe(WeaponConfig.Weapons.NoodleSniper.displayName)
		expect(WeaponBarModel.name("Nope")).toBe("")
		expect(WeaponBarModel.name(nil)).toBe("")
	end)
end)

describe("WeaponBarModel.lowAmmo", function()
	it("warns on the last quarter of the magazine and when empty", function()
		expect(WeaponBarModel.lowAmmo(12, 12)).toBe(false)
		expect(WeaponBarModel.lowAmmo(3, 12)).toBe(true)
		expect(WeaponBarModel.lowAmmo(0, 12)).toBe(true)
		expect(WeaponBarModel.lowAmmo(1, 4)).toBe(true)
		expect(WeaponBarModel.lowAmmo(2, 4)).toBe(false)
		expect(WeaponBarModel.lowAmmo(nil, nil)).toBe(false)
	end)
end)

describe("WeaponBarModel.showsKeys", function()
	it("hides the number keys on touch, where you tap the weapon instead", function()
		expect(WeaponBarModel.showsKeys(Enum.PreferredInput.Touch)).toBe(false)
		expect(WeaponBarModel.showsKeys(Enum.PreferredInput.KeyboardAndMouse)).toBe(true)
	end)
end)
