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

	it("counts the shots fired leaving cover apart from the others (#309)", function()
		local stats = CombatStats.new()
		expect(CombatStats.summary(stats).coverShots).toBe(0)
		CombatStats.recordShot(stats, yawDirection(0), 1)
		CombatStats.recordLeavingCover(stats)
		local summary = CombatStats.summary(stats)
		expect(summary.coverShots).toBe(1)
		expect(summary.shots).toBe(1)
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

describe("CombatStats timing (evidence for the fairness check, never a punishment)", function()
	it(
		"reports how late shots arrive past half the ping, the 95th percentile and how often the fire time was clamped",
		function()
			local stats = CombatStats.new()
			for i = 1, 20 do
				CombatStats.recordTiming(stats, i / 100, i > 18, 0.2)
			end
			local timing = CombatStats.summary(stats).timing
			expect(timing.count).toBe(20)
			expect(timing.meanLateSeconds).toBeCloseTo(0.105, 5)
			expect(timing.p95LateSeconds).toBeCloseTo(0.19, 5)
			expect(timing.clamped).toBe(2)
			expect(timing.meanRewindSeconds).toBeCloseTo(0.2, 5)
		end
	)

	it("keeps a bounded window of samples however long the player stays", function()
		local stats = CombatStats.new()
		for i = 1, 5000 do
			CombatStats.recordTiming(stats, if i > 4000 then 1 else 0, false, 0.1)
		end
		local timing = CombatStats.summary(stats).timing
		expect(timing.count).toBe(5000)
		expect(#stats.lateWindow <= 256).toBe(true)
		-- The percentile reads the recent window: the last 1000 samples were all 1 s late.
		expect(timing.p95LateSeconds).toBe(1)
	end)

	it("reports zeros before any shot", function()
		local timing = CombatStats.summary(CombatStats.new()).timing
		expect(timing.count).toBe(0)
		expect(timing.meanLateSeconds).toBe(0)
		expect(timing.p95LateSeconds).toBe(0)
		expect(timing.outOfRange).toBe(0)
	end)

	-- #169: a modified client's firedAt = -1.7e308 makes lateSeconds about 1.7e308; two of them summed to inf.
	it("keeps the stats finite when a client sends huge fire times, and counts those samples", function()
		local stats = CombatStats.new()
		CombatStats.recordTiming(stats, 1.7e308, true, 0.1)
		CombatStats.recordTiming(stats, 1.7e308, true, 0.1)
		CombatStats.recordTiming(stats, -1.7e308, false, 0.1)
		local timing = CombatStats.summary(stats).timing
		expect(timing.count).toBe(3)
		expect(math.abs(timing.meanLateSeconds) < math.huge).toBe(true)
		expect(timing.meanLateSeconds).toBeCloseTo(CombatStats.MaxLateSeconds / 3, 5)
		expect(timing.p95LateSeconds).toBe(CombatStats.MaxLateSeconds)
		expect(timing.outOfRange).toBe(3)
	end)

	it("logs honest shots exactly as before: nothing out of range, values kept as they are", function()
		local stats = CombatStats.new()
		CombatStats.recordTiming(stats, 0.033, false, 0.1)
		CombatStats.recordTiming(stats, -0.01, false, 0.1)
		CombatStats.recordTiming(stats, CombatStats.MaxLateSeconds, true, 0.1)
		local timing = CombatStats.summary(stats).timing
		expect(timing.meanLateSeconds).toBeCloseTo((0.033 - 0.01 + CombatStats.MaxLateSeconds) / 3, 9)
		expect(timing.outOfRange).toBe(0)
	end)

	it("counts dodges and the ones with no movement after them, for review only", function()
		local stats = CombatStats.new()
		CombatStats.recordDodge(stats, 12)
		CombatStats.recordDodge(stats, 0.5)
		local summary = CombatStats.summary(stats)
		expect(summary.dodges).toBe(2)
		expect(summary.stillDodges).toBe(1)
	end)
end)

return nil
