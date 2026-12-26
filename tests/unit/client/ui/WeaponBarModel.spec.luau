--!strict
-- The weapon strip's logic (#82): one slot per weapon, shown with its key when held (#177), the held one marked, and
-- the ammo split into the big count, the magazine size and the weapon's name.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local HudModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.HudModel)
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

describe("WeaponBarModel sizes (#178, in screen px on a phone)", function()
	it("draws the held slot 76 x 46 and the others 60 x 36", function()
		local held = WeaponBarModel.HELD_SLOT * HudModel.MIN_SCALE
		local other = WeaponBarModel.SLOT * HudModel.MIN_SCALE
		expect(held.X).toBeCloseTo(76, 1)
		expect(held.Y).toBeCloseTo(46, 1)
		expect(other.X).toBeCloseTo(60, 1)
		expect(other.Y).toBeCloseTo(36, 1)
	end)

	it("gives every slot a tap area at least 44 px high", function()
		for _, held in { true, false } do
			local tap = WeaponBarModel.tapSize(held) * HudModel.MIN_SCALE
			expect(tap.X).toBeGreaterThanOrEqual(UiStyle.MinTouch)
			expect(tap.Y).toBeGreaterThanOrEqual(UiStyle.MinTouch)
		end
	end)
end)

describe("WeaponBarModel.emptySlot", function()
	it("shows slot 2 as empty until a weapon card fills it", function()
		expect(WeaponBarModel.emptySlot({ "StarterPistol" })).toBe(true)
		expect(WeaponBarModel.emptySlot({ "StarterPistol", "NoodleSniper" })).toBe(false)
		expect(WeaponBarModel.emptySlot(WeaponConfig.Order)).toBe(false)
	end)
end)

describe("WeaponBarModel.arrival", function()
	it("flies in a card weapon the bar has not shown yet, once", function()
		local fly, seen = WeaponBarModel.arrival("", "NoodleSniper", false)
		expect(fly).toBe("NoodleSniper")
		fly, seen = WeaponBarModel.arrival(seen, "NoodleSniper", false)
		expect(fly).toBeNil()
	end)

	it("flies in the weapon that replaces another", function()
		expect((WeaponBarModel.arrival("NoodleSniper", "ChickenBlaster", false))).toBe("ChickenBlaster")
	end)

	it("forgets the weapon when the slot empties, so the next match flies it in again", function()
		local fly, seen = WeaponBarModel.arrival("NoodleSniper", "", false)
		expect(fly).toBeNil()
		expect((WeaponBarModel.arrival(seen, "NoodleSniper", false))).toBe("NoodleSniper")
	end)

	it("flies nothing in the Practice Range or for a weapon that isn't one", function()
		expect((WeaponBarModel.arrival("", "NoodleSniper", true))).toBeNil()
		expect((WeaponBarModel.arrival("", "Nope", false))).toBeNil()
		expect((WeaponBarModel.arrival("", nil, false))).toBeNil()
	end)
end)

describe("WeaponBarModel.swapTo", function()
	it("is the weapon the swap button would pick", function()
		expect(WeaponBarModel.swapTo("StarterPistol", { "StarterPistol", "NoodleSniper" })).toBe("NoodleSniper")
		expect(WeaponBarModel.swapTo("NoodleSniper", { "StarterPistol", "NoodleSniper" })).toBe("StarterPistol")
	end)

	it("is nothing with one weapon, so the button hides", function()
		expect(WeaponBarModel.swapTo("StarterPistol", { "StarterPistol" })).toBeNil()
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

	it("puts the slots down in the keys' place on touch, and leaves them alone elsewhere", function()
		local keys = WeaponBarModel.tapSize(true).Y - WeaponBarModel.HELD_SLOT.Y
		expect(WeaponBarModel.drop(Enum.PreferredInput.Touch)).toBeCloseTo(keys)
		expect(WeaponBarModel.drop(Enum.PreferredInput.KeyboardAndMouse)).toBe(0)
	end)
end)
