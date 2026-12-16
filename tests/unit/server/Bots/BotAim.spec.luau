--!strict
-- BotAim (#22): bots react late and aim with an error that starts wide and narrows while they keep a target, down
-- to a floor, so they land shots but stay below a good player and never feel like an aimbot (BigCheese).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local BotAim = require(ServerScriptService.Server.Bots.BotAim)
local BotConfig = require(ServerScriptService.Server.Bots.BotConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local AIM = BotConfig.Aim

describe("BotAim.acquire", function()
	it("waits a human reaction time before the first shot at a new target, never under 0.15 s", function()
		local rng = Random.new(1)
		for _ = 1, 100 do
			local aim = BotAim.new()
			BotAim.acquire(aim, 7, 10, rng)
			expect(BotAim.canFire(aim, 10)).toBe(false)
			expect(BotAim.canFire(aim, 10 + 0.15)).toBe(false)
			expect(aim.readyAt >= 10 + AIM.ReactionMin and aim.readyAt <= 10 + AIM.ReactionMax).toBe(true)
			expect(BotAim.canFire(aim, 10 + AIM.ReactionMax)).toBe(true)
		end
		expect(AIM.ReactionMin >= 0.15).toBe(true)
	end)

	it("keeps the same target without a new delay or a wider error", function()
		local rng = Random.new(2)
		local aim = BotAim.new()
		BotAim.acquire(aim, 7, 10, rng)
		BotAim.settle(aim, 3)
		local narrowed = aim.errorDeg
		BotAim.acquire(aim, 7, 13, rng)
		expect(aim.errorDeg).toBe(narrowed)
		expect(BotAim.canFire(aim, 13)).toBe(true)
	end)

	it("starts wide again on a new target", function()
		local rng = Random.new(3)
		local aim = BotAim.new()
		BotAim.acquire(aim, 7, 10, rng)
		BotAim.settle(aim, 5)
		BotAim.acquire(aim, 8, 15, rng)
		expect(aim.errorDeg).toBe(AIM.StartErrorDeg)
		expect(BotAim.canFire(aim, 15)).toBe(false)
	end)
end)

describe("BotAim.settle and disturb", function()
	it("narrows the error toward the floor and never below it", function()
		local aim = BotAim.new()
		BotAim.acquire(aim, 7, 0, Random.new(4))
		local last = aim.errorDeg
		for _ = 1, 50 do
			BotAim.settle(aim, 0.1)
			expect(aim.errorDeg <= last).toBe(true)
			expect(aim.errorDeg >= AIM.FloorErrorDeg).toBe(true)
			last = aim.errorDeg
		end
		BotAim.settle(aim, 1000)
		expect(math.abs(aim.errorDeg - AIM.FloorErrorDeg) < 1e-6).toBe(true)
	end)

	it("halves the distance to the floor every half-life", function()
		local aim = BotAim.new()
		BotAim.acquire(aim, 7, 0, Random.new(5))
		BotAim.settle(aim, AIM.HalfLifeSeconds)
		local expected = AIM.FloorErrorDeg + (AIM.StartErrorDeg - AIM.FloorErrorDeg) / 2
		expect(math.abs(aim.errorDeg - expected) < 0.01).toBe(true)
	end)

	it("widens the error when the bot is hit", function()
		local aim = BotAim.new()
		BotAim.acquire(aim, 7, 0, Random.new(6))
		BotAim.settle(aim, 100)
		BotAim.disturb(aim)
		expect(aim.errorDeg).toBe(AIM.HitErrorDeg)
		BotAim.disturb(aim) -- never stacks past the hit error
		expect(aim.errorDeg).toBe(AIM.HitErrorDeg)
	end)
end)

describe("BotAim.direction", function()
	it("returns a unit vector inside the error cone around the aim point", function()
		local rng = Random.new(7)
		local from = Vector3.new(0, 5, 0)
		local at = Vector3.new(40, 5, 30)
		local forward = (at - from).Unit
		local widest = 0
		for _ = 1, 500 do
			local dir = BotAim.direction(from, at, 6, rng)
			expect(math.abs(dir.Magnitude - 1) < 1e-4).toBe(true)
			local angle = math.deg(math.acos(math.clamp(dir:Dot(forward), -1, 1)))
			expect(angle <= 6 + 1e-3).toBe(true)
			widest = math.max(widest, angle)
		end
		expect(widest > 3).toBe(true) -- it really spreads
	end)

	it("aims straight at a point with no error", function()
		local dir = BotAim.direction(Vector3.zero, Vector3.new(0, 0, -10), 0, Random.new(8))
		expect((dir - Vector3.new(0, 0, -1)).Magnitude < 1e-6).toBe(true)
	end)
end)
