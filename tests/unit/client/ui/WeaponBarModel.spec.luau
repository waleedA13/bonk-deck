--!strict
-- The weapon strip's logic (#82): one slot per weapon in pick order with its key, the held one marked, the others
-- locked once picks close, and the ammo split into the big count, the magazine size and the weapon's name.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local WeaponBarModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.WeaponBarModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("WeaponBarModel.slots", function()
	it("has one slot per weapon in pick order, keyed 1, 2, ...", function()
		local slots = WeaponBarModel.slots("ChickenBlaster", true)
		expect(#slots).toBe(#WeaponConfig.PickOrder)
		for i, id in WeaponConfig.PickOrder do
			expect(slots[i].id).toBe(id)
			expect(slots[i].key).toBe(tostring(i))
		end
	end)

	it("marks the held weapon and leaves the others open while picks are open", function()
		local slots = WeaponBarModel.slots("NoodleSniper", true)
		expect(slots[1].held).toBe(false)
		expect(slots[1].locked).toBe(false)
		expect(slots[2].held).toBe(true)
		expect(slots[2].locked).toBe(false)
	end)

	it("locks every other weapon once picks close, never the held one", function()
		local slots = WeaponBarModel.slots("NoodleSniper", false)
		expect(slots[1].locked).toBe(true)
		expect(slots[2].locked).toBe(false)
	end)

	it("treats a missing picks flag as open (the default before the round loop sets it)", function()
		local slots = WeaponBarModel.slots("ChickenBlaster", nil)
		expect(slots[2].locked).toBe(false)
	end)

	it("marks nothing held for an unknown weapon", function()
		for _, slot in WeaponBarModel.slots(nil, true) do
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
