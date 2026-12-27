--!strict
-- BotBody (#158): the pure part of a bot's locomotion playback. The server sets a walk or run track's speed only
-- when it changes by a whole step, so a running bot doesn't replicate a new speed on every Humanoid.Running event
-- (which also cut a client's hit-stop freeze short).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local BotBody = require(ServerScriptService.Server.Bots.BotBody)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function near(actual: number?, expected: number)
	assert(actual, "expected a speed")
	expect(math.abs(actual - expected) < 1e-6).toBe(true)
end

describe("BotBody.locomotionSpeed", function()
	it("matches the body's speed to the clip's pace, rounded to a 0.05 step, when the clip just started", function()
		near(BotBody.locomotionSpeed(16, 16, nil), 1)
		near(BotBody.locomotionSpeed(13.7, 16, nil), 0.85) -- 0.856
		near(BotBody.locomotionSpeed(6.1, 8, nil), 0.75) -- 0.7625
	end)

	it("clamps to 0.5 .. 1.5", function()
		near(BotBody.locomotionSpeed(1, 8, nil), 0.5)
		near(BotBody.locomotionSpeed(40, 16, nil), 1.5)
	end)

	it("leaves a playing track alone while the rounded speed stays on its step", function()
		expect(BotBody.locomotionSpeed(16.2, 16, 1)).toBe(nil)
		expect(BotBody.locomotionSpeed(15.7, 16, 1)).toBe(nil) -- 0.981 rounds to 1
		expect(BotBody.locomotionSpeed(40, 16, 1.5)).toBe(nil)
	end)

	it("changes a playing track once the rounded speed moves a whole step, even by float noise", function()
		near(BotBody.locomotionSpeed(14.4, 16, 1), 0.9)
		-- 17 * 0.05 and 18 * 0.05 differ by a hair under 0.05 in floating point
		near(BotBody.locomotionSpeed(14.4, 16, 17 * 0.05), 0.9)
		near(BotBody.locomotionSpeed(13.6, 16, 18 * 0.05), 0.85)
	end)

	it("plays at 1 for a broken speed or pace", function()
		near(BotBody.locomotionSpeed(0 / 0, 16, nil), 1)
		near(BotBody.locomotionSpeed(math.huge, 16, nil), 1)
		near(BotBody.locomotionSpeed(8, 0, nil), 1)
		expect(BotBody.locomotionSpeed(0 / 0, 16, 1)).toBe(nil)
	end)
end)

describe("BotBody.attributeChanged", function()
	it("puts the card signals for effects on the bot's model (#138, #205), and nothing else it is passed", function()
		local model = BotBody.new(-12346, "Signal Bot", 1, CFrame.new(0, 500, 0))
		assert(model, "expected a bot body")
		BotBody.attributeChanged(-12346, "Healing", true)
		BotBody.attributeChanged(-12346, "UnderdogBonus", 0.15)
		BotBody.attributeChanged(-12346, "Shield", 30)
		expect(model:GetAttribute("Healing")).toBe(true)
		expect(model:GetAttribute("UnderdogBonus")).toBe(0.15)
		expect(model:GetAttribute("Shield")).toBe(30)
		BotBody.attributeChanged(-12346, "Shield", 0) -- broken: the number follows down to 0
		expect(model:GetAttribute("Shield")).toBe(0)
		-- Gravity Is Optional does nothing for a bot: the slow fall runs on a player's own client
		BotBody.attributeChanged(-12346, "FallSpeedCut", 0.75)
		expect(model:GetAttribute("FallSpeedCut")).toBeNil()
		model:Destroy()
		BotBody.reset()
	end)
end)

describe("BotBody.hit", function()
	it("does nothing for an id with no body (a player, or a bot already gone)", function()
		expect(function()
			BotBody.hit(-12345, Vector3.zero, false)
			BotBody.hit(-12345, Vector3.zero, true)
		end).never.toThrow()
	end)
end)

return nil
