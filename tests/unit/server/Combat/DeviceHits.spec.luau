--!strict
-- The hit share per input device (#309): touch against gamepad and mouse, for the log only. Read from the log line,
-- because that is where a tester reads it.
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local DeviceHits = require(ServerScriptService.Server.Combat.DeviceHits)

local beforeEach = JestGlobals.beforeEach
local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local ANN, BO, BOT = 1, 2, -1001

local function shots(id: number, count: number, hits: number)
	for i = 1, count do
		DeviceHits.shot(id)
		if i <= hits then
			DeviceHits.hit(id)
		end
	end
end

describe("DeviceHits", function()
	beforeEach(DeviceHits.reset)

	it("adds up shots, hits and players for each device", function()
		DeviceHits.set(ANN, "Touch")
		DeviceHits.set(BO, "Touch")
		shots(ANN, 6, 3)
		shots(BO, 2, 1)
		expect(DeviceHits.line()).toBe(
			"[Combat] hit share by device: touch 4 of 8 (50%), 2 players; gamepad 0 of 0 (0%), 0 players; "
				.. "mouse 0 of 0 (0%), 0 players"
		)
	end)

	it("counts a player who changes devices under the one they were on for each shot", function()
		DeviceHits.set(ANN, "Mouse")
		shots(ANN, 3, 1)
		DeviceHits.set(ANN, "Gamepad")
		shots(ANN, 4, 0)
		expect(DeviceHits.line()).toBe(
			"[Combat] hit share by device: touch 0 of 0 (0%), 0 players; gamepad 0 of 4 (0%), 1 players; "
				.. "mouse 1 of 3 (33%), 1 players"
		)
	end)

	it("leaves out bots, and players who never said what they play on", function()
		local empty = DeviceHits.line()
		shots(BOT, 5, 5)
		shots(ANN, 5, 5)
		expect(DeviceHits.line()).toBe(empty)
	end)

	it("keeps what a player who left did, and forgets their device", function()
		DeviceHits.set(ANN, "Touch")
		shots(ANN, 2, 2)
		local before = DeviceHits.line()
		DeviceHits.forget(ANN)
		shots(ANN, 1, 0)
		expect(DeviceHits.line()).toBe(before)
	end)
end)

return nil
