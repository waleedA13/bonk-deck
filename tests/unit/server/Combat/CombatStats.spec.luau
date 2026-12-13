--!strict
-- Per-player combat stats for later anti-cheat checks (#4): hit rate, snap speed and reject reasons. Log only:
-- nothing here punishes anyone.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CombatStats = require(ServerScriptService.Server.Combat.CombatStats)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function yawDirection(degrees: number): Vector3
	local r = math.rad(degrees)
	return Vector3.new(math.sin(r), 0, -math.cos(r))
end

describe("CombatStats", function()
	it("counts shots and hits into a hit rate", function()
		local stats = CombatStats.new()
		for i = 1, 4 do
			CombatStats.recordShot(stats, yawDirection(0), i)
		end
		CombatStats.recordHit(stats)
		local summary = CombatStats.summary(stats)
		expect(summary.shots).toBe(4)
		expect(summary.hits).toBe(1)
		expect(summary.hitRate).toBe(0.25)
	end)

	it("has a hit rate of 0 before any shot", function()
		expect(CombatStats.summary(CombatStats.new()).hitRate).toBe(0)
	end)

	it("measures snap speed as the turn between consecutive shots per second", function()
		local stats = CombatStats.new()
		CombatStats.recordShot(stats, yawDirection(0), 10)
		CombatStats.recordShot(stats, yawDirection(90), 10.25) -- 90 degrees in 0.25 s
		CombatStats.recordShot(stats, yawDirection(100), 10.5) -- 10 degrees in 0.25 s
		local summary = CombatStats.summary(stats)
		expect(summary.maxSnapDegPerSecond).toBeCloseTo(360, 1)
		expect(summary.meanSnapDegPerSecond).toBeCloseTo(200, 1)
	end)

	it("skips snaps across a long pause, where a turn says nothing about aim", function()
		local stats = CombatStats.new()
		CombatStats.recordShot(stats, yawDirection(0), 10)
		CombatStats.recordShot(stats, yawDirection(180), 20)
		expect(CombatStats.summary(stats).maxSnapDegPerSecond).toBe(0)
	end)

	it("doesn't blow up on shots that arrive at the same moment", function()
		local stats = CombatStats.new()
		CombatStats.recordShot(stats, yawDirection(0), 10)
		CombatStats.recordShot(stats, yawDirection(10), 10)
		local snap = CombatStats.summary(stats).maxSnapDegPerSecond
		expect(snap < math.huge).toBe(true)
		expect(snap > 0).toBe(true)
	end)

	it("counts rejects by reason", function()
		local stats = CombatStats.new()
		CombatStats.recordReject(stats, "TooFast")
		CombatStats.recordReject(stats, "TooFast")
		CombatStats.recordReject(stats, "OriginFar")
		local summary = CombatStats.summary(stats)
		expect(summary.rejects.TooFast).toBe(2)
		expect(summary.rejects.OriginFar).toBe(1)
	end)
end)

return nil
