--!strict
-- The one place the server reads a combatant's weapon and its stats (#4), with the card build wrapped in (#12).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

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
	WeaponStats.forget(ID)
	LeaderCurses.reset()
end)

describe("WeaponStats", function()
	it("gives a combatant the Chicken Blaster until they pick", function()
		expect(WeaponStats.equipped(ID)).toBe("ChickenBlaster")
	end)

	it("keeps a combatant's pick, and forgets it when they leave", function()
		expect(WeaponStats.choose(ID, "NoodleSniper")).toBe(true)
		expect(WeaponStats.equipped(ID)).toBe("NoodleSniper")
		expect(WeaponStats.equipped(ID + 1)).toBe("ChickenBlaster")
		WeaponStats.forget(ID)
		expect(WeaponStats.equipped(ID)).toBe("ChickenBlaster")
	end)

	it("refuses a weapon id that isn't in the config", function()
		expect(WeaponStats.choose(ID, "GoldenBazooka")).toBe(false)
		expect(WeaponStats.equipped(ID)).toBe("ChickenBlaster")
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
		WeaponStats.setBuild(ID, CardBuild.new({ Cards.get("SpamClicker"), Cards.get("RocketNoodles") } :: any))
		local base = WeaponConfig.Weapons.NoodleSniper
		local stats = WeaponStats.get(ID, "NoodleSniper")
		assert(stats, "expected stats")
		expect(stats.FireRate).toBeCloseTo(base.FireRate * 1.25, 6)
		expect(stats.ReloadTime).toBeCloseTo(base.ReloadTime * 1.15, 6)
		expect(stats.Damage).toBe(base.Damage)
		expect(stats.ProjectileSpeed).toBeCloseTo(base.ProjectileSpeed * 1.5, 6)
		expect(stats.MagSize).toBe(base.MagSize)
		expect(stats.lastShotMultiplier).toBe(base.lastShotMultiplier)
		expect(stats.maxRange).toBe(base.maxRange)
		-- Another combatant has no cards.
		expect(WeaponStats.get(ID + 1, "NoodleSniper")).toBe(base)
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

	it("returns nil for a weapon that doesn't exist", function()
		expect(WeaponStats.get(ID, "NoSuchWeapon")).toBe(nil)
	end)
end)

return nil
