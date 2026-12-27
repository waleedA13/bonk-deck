--!strict
-- Streaks (#314): what counts as hits, headshots and knockouts in a row, and what ends each of them. The rules are
-- waleedA13's table in the issue. That a dodge, spawn protection or a map piece changes nothing is combat's side
-- (tests/integration/CombatService.spec.luau): it doesn't report those here.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CombatConfig = require(ServerScriptService.Server.Combat.CombatConfig)
local Streaks = require(ServerScriptService.Server.Combat.Streaks)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local WINDOW = CombatConfig.HitStreakSeconds

describe("Streaks: hits in a row", function()
	it("counts every hit, body or head", function()
		local line = Streaks.new()
		expect((Streaks.hit(line, 10, false))).toBe(1)
		expect((Streaks.hit(line, 11, true))).toBe(2)
		expect((Streaks.hit(line, 12, false))).toBe(3)
	end)

	it("starts over after a miss", function()
		local line = Streaks.new()
		Streaks.hit(line, 10, false)
		Streaks.hit(line, 11, false)
		Streaks.miss(line)
		expect((Streaks.hit(line, 11.5, false))).toBe(1)
	end)

	it("lasts 4 s after a hit, and starts over later than that", function()
		expect(WINDOW).toBe(4)
		local line = Streaks.new()
		Streaks.hit(line, 100, false)
		expect((Streaks.hit(line, 104, false))).toBe(2)
		expect((Streaks.hit(line, 108.01, false))).toBe(1)
		expect((Streaks.hit(line, 109, false))).toBe(2)
	end)
end)

describe("Streaks: headshots in a row", function()
	local function heads(line: Streaks.Line, at: number, headshot: boolean): number
		local _, count = Streaks.hit(line, at, headshot)
		return count
	end

	it("counts headshots, however long the time between them", function()
		local line = Streaks.new()
		expect(heads(line, 10, true)).toBe(1)
		expect(heads(line, 11, true)).toBe(2)
		expect(heads(line, 60, true)).toBe(3)
	end)

	it("starts over after a hit on the body, and after a miss", function()
		local line = Streaks.new()
		heads(line, 10, true)
		heads(line, 11, true)
		expect(heads(line, 12, false)).toBe(0)
		expect(heads(line, 13, true)).toBe(1)
		heads(line, 14, true)
		Streaks.miss(line)
		expect(heads(line, 15, true)).toBe(1)
	end)
end)

describe("Streaks: knockouts in a row", function()
	it("counts them through misses, body hits and any amount of time", function()
		local line = Streaks.new()
		expect(Streaks.knockout(line)).toBe(1)
		Streaks.miss(line)
		Streaks.hit(line, 500, false)
		expect(Streaks.knockout(line)).toBe(2)
		expect(Streaks.knockout(line)).toBe(3)
	end)
end)

describe("Streaks: being knocked out", function()
	it("ends all three", function()
		local line = Streaks.new()
		Streaks.hit(line, 10, true)
		Streaks.hit(line, 11, true)
		Streaks.knockout(line)
		Streaks.knockout(line)
		Streaks.knockedOut(line)
		expect({ Streaks.hit(line, 11.5, true) }).toEqual({ 1, 1 })
		expect(Streaks.knockout(line)).toBe(1)
	end)

	it("keeps players apart", function()
		local a, b = Streaks.new(), Streaks.new()
		Streaks.knockout(a)
		Streaks.knockedOut(b)
		expect(Streaks.knockout(a)).toBe(2)
		expect(Streaks.knockout(b)).toBe(1)
	end)
end)

describe("Streaks.shown", function()
	it("leaves a count below 2 out of the messages", function()
		expect(Streaks.shown(0)).toBe(nil)
		expect(Streaks.shown(1)).toBe(nil)
		expect(Streaks.shown(2)).toBe(2)
		expect(Streaks.shown(7)).toBe(7)
	end)
end)
