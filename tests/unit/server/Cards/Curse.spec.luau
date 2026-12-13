--!strict
-- The curse handler (#5): a Curse card's effects on the Leader, for some seconds or some uses, never past the round.
-- #16 picks the Leader and calls Curse.apply; combat reads Curse.value and calls Curse.spend once per real reload.
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Curse = require(ServerScriptService.Server.Cards.Curse)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function curseCard(id: string, effects: { any }): any
	return { id = id, name = id, rarity = "Based", type = "Curse", target = "Leader", effects = effects }
end

-- Shaped like the plan's Butter Fingers and Sauce Trail (#16 writes the real ones).
local SLOW_RELOADS = curseCard("SlowReloads", { { kind = "curse", stat = "ReloadTime", mul = 1.5, uses = 2 } })
local TRAIL = curseCard("Trail", { { kind = "curse", mark = "SauceTrail", seconds = 10 } })

local ROUND_END = 1000

local function applied(card: any, now: number, roundEndsAt: number?): { Curse.ActiveCurse }
	local curses = {}
	Curse.apply(curses, card, now, roundEndsAt or ROUND_END)
	return curses
end

describe("Curse.apply", function()
	it("adds one running curse per effect, tagged with its card", function()
		local curses = applied(SLOW_RELOADS, 100)
		expect(#curses).toBe(1)
		expect(curses[1].cardId).toBe("SlowReloads")
		expect(Curse.isActive(curses[1], 100)).toBe(true)
	end)

	it("refuses an Upgrade card", function()
		local upgrade = {
			id = "Zoom",
			name = "Zoom",
			rarity = "Mid",
			type = "Upgrade",
			target = "Self",
			effects = { { kind = "stat", stat = "MoveSpeed", mul = 1.2 } },
		}
		expect(function()
			applied(upgrade, 0)
		end).toThrow()
	end)

	it("refreshes a repeated curse instead of stacking it: uses reset, strength stays one copy", function()
		local curses = applied(SLOW_RELOADS, 0)
		Curse.spend(curses, "ReloadTime", 1)
		expect(curses[1].usesLeft).toBe(1)
		Curse.apply(curses, SLOW_RELOADS, 2, ROUND_END)
		expect(#curses).toBe(1)
		expect(curses[1].usesLeft).toBe(2)
		expect(Curse.value(curses, "ReloadTime", 2, 3)).toBeCloseTo(3, 6)
	end)

	it("refreshes a repeated timed curse's timer", function()
		local curses = applied(TRAIL, 0)
		Curse.apply(curses, TRAIL, 8, ROUND_END)
		expect(#curses).toBe(1)
		expect(Curse.marks(curses, 17.9)).toEqual({ "SauceTrail" })
		expect(Curse.marks(curses, 18)).toEqual({})
	end)
end)

describe("Curse.value and Curse.spend (uses)", function()
	it("reads the cursed stat without spending a use", function()
		local curses = applied(SLOW_RELOADS, 0)
		expect(Curse.value(curses, "ReloadTime", 2, 1)).toBeCloseTo(3, 6)
		expect(Curse.value(curses, "ReloadTime", 2, 1)).toBeCloseTo(3, 6)
		expect(curses[1].usesLeft).toBe(2)
	end)

	it("stops after its uses are spent, one per real reload", function()
		local curses = applied(SLOW_RELOADS, 0)
		Curse.spend(curses, "ReloadTime", 1)
		expect(Curse.value(curses, "ReloadTime", 2, 1)).toBeCloseTo(3, 6)
		Curse.spend(curses, "ReloadTime", 2)
		expect(Curse.value(curses, "ReloadTime", 2, 3)).toBe(2)
		expect(Curse.isActive(curses[1], 3)).toBe(false)
	end)

	it("leaves other stats alone and doesn't spend a use on them", function()
		local curses = applied(SLOW_RELOADS, 0)
		expect(Curse.value(curses, "Damage", 20, 1)).toBe(20)
		Curse.spend(curses, "Damage", 1)
		expect(curses[1].usesLeft).toBe(2)
	end)

	it("ends at round end even with uses left (one round at most)", function()
		local curses = applied(SLOW_RELOADS, 50, 60)
		expect(Curse.value(curses, "ReloadTime", 2, 59.9)).toBeCloseTo(3, 6)
		expect(Curse.value(curses, "ReloadTime", 2, 60)).toBe(2)
		expect(Curse.isActive(curses[1], 60)).toBe(false)
	end)

	it("combines different curses on one stat in any order: (base + sum(add)) * product(mul)", function()
		local a = curseCard("A", { { kind = "curse", stat = "ReloadTime", add = 2, seconds = 30 } })
		local b = curseCard("B", { { kind = "curse", stat = "ReloadTime", mul = 3, seconds = 30 } })
		local ab = applied(a, 0)
		Curse.apply(ab, b, 0, ROUND_END)
		local ba = applied(b, 0)
		Curse.apply(ba, a, 0, ROUND_END)
		expect(Curse.value(ab, "ReloadTime", 10, 1)).toBe(36)
		expect(Curse.value(ba, "ReloadTime", 10, 1)).toBe(36)
	end)
end)

describe("Curse (seconds)", function()
	it("shows its mark until the time runs out", function()
		local curses = applied(TRAIL, 50)
		expect(Curse.marks(curses, 50)).toEqual({ "SauceTrail" })
		expect(Curse.marks(curses, 59.9)).toEqual({ "SauceTrail" })
		expect(Curse.marks(curses, 60)).toEqual({})
	end)

	it("never outlasts the round", function()
		local curses = applied(TRAIL, 55, 60)
		expect(Curse.marks(curses, 59.9)).toEqual({ "SauceTrail" })
		expect(Curse.marks(curses, 60)).toEqual({})
	end)

	it("changes a stat while it runs, without spending anything", function()
		local heavy = curseCard("Heavy", { { kind = "curse", stat = "MoveSpeed", add = -4, seconds = 5 } })
		local curses = applied(heavy, 0)
		Curse.spend(curses, "MoveSpeed", 1)
		expect(Curse.value(curses, "MoveSpeed", 16, 1)).toBe(12)
		expect(Curse.value(curses, "MoveSpeed", 16, 4)).toBe(12)
		expect(Curse.value(curses, "MoveSpeed", 16, 5)).toBe(16)
	end)

	it("treats a NaN time as over", function()
		local curses = applied(TRAIL, 0)
		expect(Curse.isActive(curses[1], 0 / 0)).toBe(false)
	end)
end)

return nil
