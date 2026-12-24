--!strict
-- What restarts a healing card's wait (#105): the server's own samples of the body, and accepted shots.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CombatConfig = require(ServerScriptService.Server.Combat.CombatConfig)
local HealClock = require(ServerScriptService.Server.Combat.HealClock)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local DT = 1 / CombatConfig.HistoryHz
local RADIUS = CombatConfig.StillRadius
local AT = Vector3.new(100, 5, -40)

-- Samples `path(seconds)` at the history's rate from `from` for `seconds`. Returns the time of the last sample.
local function follow(clock: HealClock.Clock, from: number, seconds: number, path: (number) -> Vector3): number
	local t = from
	for i = 0, math.floor(seconds / DT) do
		t = from + i * DT
		HealClock.sample(clock, path(i * DT), t)
	end
	return t
end

describe("HealClock standing still", function()
	it("counts from the character's start when it never moves", function()
		local clock = HealClock.new(50)
		follow(clock, 50, 3, function()
			return AT
		end)
		expect(clock.movedAt).toBe(50)
	end)

	it("keeps restarting while the body walks, at any walk speed down to a thumbstick's slowest", function()
		for _, speed in { 16, 4, 1 } do
			local clock = HealClock.new(0)
			local last = follow(clock, 0, 4, function(s)
				return AT + Vector3.new(speed * s, 0, 0)
			end)
			expect(`{speed} studs/s: {last - clock.movedAt <= RADIUS / speed + DT + 1e-6}`).toBe(
				`{speed} studs/s: true`
			)
		end
	end)

	it("counts up and down too: a jump on the spot is not standing still", function()
		local clock = HealClock.new(0)
		follow(clock, 0, 1, function()
			return AT
		end)
		HealClock.sample(clock, AT + Vector3.new(0, 3, 0), 1.2)
		expect(clock.movedAt).toBe(1.2)
	end)

	it("forgives jitter: rocking inside the radius never restarts the wait", function()
		local rng = Random.new(105)
		local clock = HealClock.new(0)
		follow(clock, 0, 10, function(s)
			return if s == 0 then AT else AT + rng:NextUnitVector() * RADIUS * 0.95
		end)
		expect(clock.movedAt).toBe(0)
	end)

	it("restarts at most once more when the body stops right at the edge of the radius and jitters there", function()
		local clock = HealClock.new(0)
		HealClock.sample(clock, AT, 0)
		local restarts, last = 0, clock.movedAt
		for i = 1, 300 do
			local wobble = if i % 2 == 0 then 0.02 else -0.02
			HealClock.sample(clock, AT + Vector3.new(RADIUS + wobble, 0, 0), i * DT)
			if clock.movedAt ~= last then
				restarts += 1
				last = clock.movedAt
			end
		end
		expect(restarts).toBe(1)
	end)

	it("starts again from where the body stopped", function()
		local clock = HealClock.new(0)
		local stop = follow(clock, 0, 1, function(s)
			return AT + Vector3.new(16 * s, 0, 0)
		end)
		local spot = AT + Vector3.new(16, 0, 0)
		follow(clock, stop + DT, 2, function()
			return spot
		end)
		expect(math.abs(clock.movedAt - stop) <= DT + 1e-6).toBe(true)
	end)
end)

describe("HealClock shooting", function()
	it("restarts on a shot, and moving doesn't touch it", function()
		local clock = HealClock.new(10)
		expect(clock.shotAt).toBe(10)
		HealClock.shot(clock, 12)
		HealClock.sample(clock, AT, 13)
		HealClock.sample(clock, AT + Vector3.new(9, 0, 0), 14)
		expect(clock.shotAt).toBe(12)
		expect(clock.movedAt).toBe(14)
	end)
end)

return nil
