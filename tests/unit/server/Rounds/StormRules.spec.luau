--!strict
-- The Brainrot Storm (#13): full size until StormStartSeconds into the round, then it shrinks to its end radius as
-- the round ends; anyone standing outside the circle takes damage.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local StormRules = require(ServerScriptService.Server.Rounds.StormRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local S = Config.Storm
local START = Config.Round.StormStartSeconds
local ROUND = Config.Round.RoundSeconds

describe("StormRules.radiusAt", function()
	it("stays at full size until the storm starts", function()
		expect(StormRules.radiusAt(0)).toBe(S.StartRadius)
		expect(StormRules.radiusAt(START)).toBe(S.StartRadius)
	end)

	it("shrinks steadily to the end radius when the round ends, and no further", function()
		local mid = StormRules.radiusAt((START + ROUND) / 2)
		expect(math.abs(mid - (S.StartRadius + S.EndRadius) / 2) < 1e-6).toBe(true)
		expect(StormRules.radiusAt(ROUND)).toBe(S.EndRadius)
		expect(StormRules.radiusAt(ROUND + 30)).toBe(S.EndRadius)
	end)

	it(
		"covers the whole Cafeteria from every storm point at the start, and leaves a small circle at the end",
		function()
			-- The hall is 144 x 112 round the origin; #6's storm points are (0, 8), (-24, 34) and (16, -26). Whichever
			-- one a round picks, no corner (so no spawn pad) may start outside the circle.
			local far = 0
			for _, c in { Vector2.new(0, 8), Vector2.new(-24, 34), Vector2.new(16, -26) } do
				for _, corner in
					{ Vector2.new(72, 56), Vector2.new(-72, 56), Vector2.new(72, -56), Vector2.new(-72, -56) }
				do
					far = math.max(far, (corner - c).Magnitude)
				end
			end
			expect(far > 131 and far < 132).toBe(true)
			expect(S.StartRadius >= far).toBe(true)
			expect(S.EndRadius > 0 and S.EndRadius <= 12).toBe(true)
		end
	)

	it("treats a broken time as the start", function()
		expect(StormRules.radiusAt(0 / 0)).toBe(S.StartRadius)
	end)
end)

describe("StormRules.outside", function()
	local centre = Vector3.new(10, 5, -10)

	it("measures on the floor plane, so height never matters", function()
		expect(StormRules.outside(Vector3.new(10, 500, -10), centre, 20)).toBe(false)
		expect(StormRules.outside(Vector3.new(10 + 19.9, -3, -10), centre, 20)).toBe(false)
		expect(StormRules.outside(Vector3.new(10 + 20.1, 5, -10), centre, 20)).toBe(true)
	end)
end)

describe("StormRules.damage", function()
	it("deals DamagePerSecond spread over each tick", function()
		expect(StormRules.damage(0.5)).toBe(S.DamagePerSecond * 0.5)
		expect(S.DamagePerSecond > 0).toBe(true)
	end)
end)

describe("StormRules.pickCentre", function()
	it("picks one of the tagged points, and the world middle when the map has none", function()
		local points = { Vector3.new(1, 0, 0), Vector3.new(2, 0, 0), Vector3.new(3, 0, 0) }
		local rng = Random.new(7)
		for _ = 1, 20 do
			local c = StormRules.pickCentre(points, rng)
			expect(table.find(points, c) ~= nil).toBe(true)
		end
		expect(StormRules.pickCentre({}, rng)).toBe(Vector3.zero)
	end)
end)

describe("StormRules.belowKillFloor", function()
	it("knocks out anything that falls to the kill floor's top or below", function()
		expect(StormRules.belowKillFloor(-38.9, -39)).toBe(false)
		expect(StormRules.belowKillFloor(-39, -39)).toBe(true)
		expect(StormRules.belowKillFloor(-200, -39)).toBe(true)
		expect(StormRules.belowKillFloor(-200, nil)).toBe(false) -- no kill floor in the map
	end)
end)
