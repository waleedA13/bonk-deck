--!strict
-- The curse handler (#5): a Curse card's effects on the Leader, for some seconds or some uses. #16 picks the Leader,
-- starts the curse and clears it at round end; this spec covers what a running curse does.
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Curse = require(ServerScriptService.Server.Cards.Curse)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function curseCard(id: string, effects: { any }): any
	return { id = id, name = id, rarity = "Based", type = "Curse", target = "Leader", text = id, effects = effects }
end

-- Shaped like the plan's Butter Fingers and Sauce Trail (#16 writes the real ones).
local SLOW_RELOADS = curseCard("SlowReloads", { { kind = "curse", stat = "ReloadTime", mul = 1.5, uses = 2 } })
local TRAIL = curseCard("Trail", { { kind = "curse", mark = "SauceTrail", seconds = 10 } })

describe("Curse.start", function()
	it("starts one running curse per effect, tagged with its card", function()
		local curses = Curse.start(SLOW_RELOADS, 100)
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
			text = "x",
			effects = { { kind = "stat", stat = "MoveSpeed", mul = 1.2 } },
		}
		expect(function()
			Curse.start(upgrade :: any, 0)
		end).toThrow()
	end)
end)

describe("Curse.modify (uses)", function()
	it("changes the stat for the next uses, then stops", function()
		local curses = Curse.start(SLOW_RELOADS, 0)
		expect(Curse.modify(curses, "ReloadTime", 2, 1)).toBeCloseTo(3, 6)
		expect(Curse.modify(curses, "ReloadTime", 2, 2)).toBeCloseTo(3, 6)
		expect(Curse.modify(curses, "ReloadTime", 2, 3)).toBe(2)
		expect(Curse.isActive(curses[1], 3)).toBe(false)
	end)

	it("leaves other stats alone and doesn't spend a use on them", function()
		local curses = Curse.start(SLOW_RELOADS, 0)
		expect(Curse.modify(curses, "Damage", 20, 1)).toBe(20)
		expect(curses[1].usesLeft).toBe(2)
	end)

	it("stacks two curses on the same stat", function()
		local curses = Curse.start(SLOW_RELOADS, 0)
		for _, other in Curse.start(SLOW_RELOADS, 0) do
			table.insert(curses, other)
		end
		expect(Curse.modify(curses, "ReloadTime", 2, 1)).toBeCloseTo(2 * 1.5 * 1.5, 6)
	end)
end)

describe("Curse (seconds)", function()
	it("shows its mark until the time runs out", function()
		local curses = Curse.start(TRAIL, 50)
		expect(Curse.marks(curses, 50)).toEqual({ "SauceTrail" })
		expect(Curse.marks(curses, 59.9)).toEqual({ "SauceTrail" })
		expect(Curse.marks(curses, 60)).toEqual({})
	end)

	it("changes a stat while it runs, without spending anything", function()
		local curses =
			Curse.start(curseCard("Heavy", { { kind = "curse", stat = "MoveSpeed", add = -4, seconds = 5 } }), 0)
		expect(Curse.modify(curses, "MoveSpeed", 16, 1)).toBe(12)
		expect(Curse.modify(curses, "MoveSpeed", 16, 4)).toBe(12)
		expect(Curse.modify(curses, "MoveSpeed", 16, 5)).toBe(16)
	end)

	it("treats a NaN time as over", function()
		local curses = Curse.start(TRAIL, 0)
		expect(Curse.isActive(curses[1], 0 / 0)).toBe(false)
	end)
end)

return nil
