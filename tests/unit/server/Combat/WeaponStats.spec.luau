--!strict
-- The one place the server reads a combatant's weapon and its stats (#4), with the card build wrapped in (#12).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local AimedCurses = require(ServerScriptService.Server.Combat.AimedCurses)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local Cards = require(ReplicatedStorage.Shared.Cards)
local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local LeaderCurses = require(ServerScriptService.Server.Cards.LeaderCurses)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local WeaponStats = require(ServerScriptService.Server.Combat.WeaponStats)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local ID = 123

afterEach(function()
	WeaponStats.setAllHeld(false)
	WeaponStats.forget(ID)
	LeaderCurses.reset()
	AimedCurses.reset()
end)

describe("WeaponStats", function()
	it("gives a combatant the starter pistol and nothing else with no weapon card (#177)", function()
		expect(WeaponStats.equipped(ID)).toBe("StarterPistol")
		expect(WeaponStats.cardWeapon(ID)).toBe(nil)
		expect(WeaponStats.holds(ID, "StarterPistol")).toBe(true)
		expect(WeaponStats.holds(ID, "ChickenBlaster")).toBe(false)
		expect(WeaponStats.holds(ID, "NoodleSniper")).toBe(false)
	end)

	it("refuses to equip a card weapon the combatant holds no card for (#177)", function()
		expect(WeaponStats.choose(ID, "NoodleSniper")).toBe(false)
		expect(WeaponStats.equipped(ID)).toBe("StarterPistol")
	end)

	it("holds the weapon of a weapon card in the build, in slot 2, and lets it be equipped", function()
		WeaponStats.setBuild(ID, CardBuild.new({ Cards.get("NoodleSniper") :: any }))
		expect(WeaponStats.cardWeapon(ID)).toBe("NoodleSniper")
		expect(WeaponStats.holds(ID, "NoodleSniper")).toBe(true)
		expect(WeaponStats.holds(ID, "ChickenBlaster")).toBe(false)
		expect(WeaponStats.choose(ID, "NoodleSniper")).toBe(true)
		expect(WeaponStats.equipped(ID)).toBe("NoodleSniper")
		expect(WeaponStats.choose(ID, "ChickenBlaster")).toBe(false)
		expect(WeaponStats.equipped(ID)).toBe("NoodleSniper")
		expect(WeaponStats.choose(ID, "StarterPistol")).toBe(true)
		expect(WeaponStats.equipped(ID)).toBe("StarterPistol")
		expect(WeaponStats.equipped(ID + 1)).toBe("StarterPistol")
	end)

	it("falls back to the starter once the card weapon is gone, and forgets everything on leave", function()
		WeaponStats.setBuild(ID, CardBuild.new({ Cards.get("ChickenBlaster") :: any }))
		WeaponStats.choose(ID, "ChickenBlaster")
		WeaponStats.setBuild(ID, CardBuild.new({}))
		expect(WeaponStats.equipped(ID)).toBe("StarterPistol")
		WeaponStats.setBuild(ID, CardBuild.new({ Cards.get("ChickenBlaster") :: any }))
		WeaponStats.choose(ID, "ChickenBlaster")
		WeaponStats.forget(ID)
		expect(WeaponStats.equipped(ID)).toBe("StarterPistol")
		expect(WeaponStats.cardWeapon(ID)).toBe(nil)
	end)

	it("holds every weapon while all weapons are held (the Practice Range)", function()
		WeaponStats.setAllHeld(true)
		expect(WeaponStats.holds(ID, "ChickenBlaster")).toBe(true)
		expect(WeaponStats.choose(ID, "NoodleSniper")).toBe(true)
		expect(WeaponStats.equipped(ID)).toBe("NoodleSniper")
		WeaponStats.setAllHeld(false)
		expect(WeaponStats.holds(ID, "NoodleSniper")).toBe(false)
		expect(WeaponStats.equipped(ID)).toBe("StarterPistol")
	end)

	it("refuses a weapon id that isn't in the config", function()
		WeaponStats.setAllHeld(true)
		expect(WeaponStats.choose(ID, "GoldenBazooka")).toBe(false)
		WeaponStats.setAllHeld(false)
		expect(WeaponStats.equipped(ID)).toBe("StarterPistol")
	end)

	it("returns the config's base stats with no cards", function()
		expect(WeaponStats.get(ID, "ChickenBlaster")).toBe(WeaponConfig.Weapons.ChickenBlaster)
	end)

	it("hands back every card stat under its card engine name", function()
		local stats = WeaponStats.get(ID, "NoodleSniper")
		assert(stats, "expected stats")
		for _, name in WeaponConfig.CardStats do
			expect(typeof((stats :: any)[name])).toBe("number")
		end
	end)

	it("runs each card stat through the combatant's card build, and leaves the other fields alone", function()
		WeaponStats.setBuild(ID, CardBuild.new({ Cards.get("SpamClicker"), Cards.get("BiggerMag") } :: any))
		local base = WeaponConfig.Weapons.NoodleSniper
		local stats = WeaponStats.get(ID, "NoodleSniper")
		assert(stats, "expected stats")
		expect(stats.FireRate).toBeCloseTo(base.FireRate * 1.25, 6)
		expect(stats.ReloadTime).toBeCloseTo(base.ReloadTime * 1.15, 6)
		expect(stats.Damage).toBe(base.Damage)
		expect(stats.MagSize).toBeCloseTo(base.MagSize * 1.5, 6)
		expect(stats.lastShotMultiplier).toBe(base.lastShotMultiplier)
		expect(stats.maxRange).toBe(base.maxRange)
		-- Another combatant has no cards.
		expect(WeaponStats.get(ID + 1, "NoodleSniper")).toBe(base)
	end)

	-- #310, the order in the issue: the gun's damage at that distance, then cards (Rocket Noodles among them).
	it("gives the damage at a distance with the combatant's cards on it", function()
		local function at(weaponId: string, studs: number): number
			return WeaponStats.damageAt(ID, weaponId, studs)
		end
		WeaponStats.setBuild(ID, CardBuild.new({}))
		expect(at("ChickenBlaster", 40)).toBeCloseTo(20, 6)
		expect(at("ChickenBlaster", 90)).toBeCloseTo(8, 6)
		WeaponStats.setBuild(ID, CardBuild.new({ Cards.get("ExtraCrispy") } :: any))
		expect(at("ChickenBlaster", 90)).toBeCloseTo(8 * 1.15, 6)
		WeaponStats.setBuild(ID, CardBuild.new({ Cards.get("ExtraCrispy"), Cards.get("RocketNoodles") } :: any))
		expect(at("ChickenBlaster", 70)).toBeCloseTo(20 * 0.64 * 1.15, 6)
		expect(at("ChickenBlaster", 90)).toBeCloseTo(8 * 1.15 * 1.45, 6)
		expect(at("NoodleSniper", 120)).toBeCloseTo(35 * 1.15 * 1.45, 6)
	end)

	it("adds a card's flat damage after the distance, not before", function()
		local flat: any = { id = "Flat", type = "Upgrade", effects = { { kind = "stat", stat = "Damage", add = 10 } } }
		WeaponStats.setBuild(ID, CardBuild.new({ flat }))
		expect(WeaponStats.damageAt(ID, "ChickenBlaster", 90)).toBeCloseTo(18, 6)
	end)

	it("gives max health through the card build (100 HP base, Thicc Skin +15)", function()
		expect(WeaponStats.maxHealth(ID)).toBe(100)
		WeaponStats.setBuild(ID, CardBuild.new({ Cards.get("ThiccSkin") } :: any))
		expect(WeaponStats.maxHealth(ID)).toBe(115)
	end)

	it("hands back an empty build for a combatant with no cards", function()
		local build = WeaponStats.buildOf(ID)
		expect(CardBuild.roundStartShield(build)).toBe(0)
		expect(CardBuild.healOnHit(build, 50)).toBe(0)
	end)

	it("puts the Leader's curses on top of their cards: the cursed ReloadTime is 2x, nobody else's changes", function()
		WeaponStats.setBuild(ID, CardBuild.new({ Cards.get("FastHands") } :: any))
		LeaderCurses.set(ID, { Cards.get("ButterFingers") } :: any, 100, 160)
		local base = WeaponConfig.Weapons.ChickenBlaster
		local cursed = WeaponStats.get(ID, "ChickenBlaster", 101)
		assert(cursed, "expected stats")
		expect(cursed.ReloadTime).toBeCloseTo(base.ReloadTime * 0.5 * 2, 6)
		expect(cursed.Damage).toBe(base.Damage)
		expect(WeaponStats.get(ID + 1, "ChickenBlaster", 101)).toBe(base)
		local after = WeaponStats.get(ID, "ChickenBlaster", 160)
		assert(after, "expected stats")
		expect(after.ReloadTime).toBeCloseTo(base.ReloadTime * 0.5, 6)
	end)

	it("curses a Leader with no cards too", function()
		LeaderCurses.set(ID, { Cards.get("ButterFingers") } :: any, 100, 160)
		local cursed = WeaponStats.get(ID, "NoodleSniper", 101)
		assert(cursed, "expected stats")
		expect(cursed.ReloadTime).toBeCloseTo(WeaponConfig.Weapons.NoodleSniper.ReloadTime * 2, 6)
	end)

	it("an aimed Butter Fingers doubles the reload time on top of cards (#106)", function()
		WeaponStats.setBuild(ID, CardBuild.new({ Cards.get("FastHands") } :: any))
		local base = WeaponConfig.Weapons.ChickenBlaster
		AimedCurses.land(ID, Cards.get("ButterFingers") :: any, ID + 1, 100, 160)
		local cursed = WeaponStats.get(ID, "ChickenBlaster", 101)
		assert(cursed, "expected stats")
		expect(cursed.ReloadTime).toBeCloseTo(base.ReloadTime * 0.5 * 2, 6)
		expect(WeaponStats.get(ID + 1, "ChickenBlaster", 101)).toBe(base)
	end)

	it("returns nil for a weapon that doesn't exist", function()
		expect(WeaponStats.get(ID, "NoSuchWeapon")).toBe(nil)
	end)
end)

return nil
