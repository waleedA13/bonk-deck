--!strict
-- When the client tells the server which device it plays on (#309): before a shot, and only when that changed.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local DeviceReport = require(StarterPlayer.StarterPlayerScripts.Client.Weapons.DeviceReport)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local INPUT, PREFERRED = Enum.UserInputType, Enum.PreferredInput
local QUIET = DeviceReport.QuietSeconds

describe("DeviceReport.due", function()
	it("names the device before the first shot, then stays quiet", function()
		local report = DeviceReport.new()
		expect(DeviceReport.due(report, INPUT.Touch, PREFERRED.Touch, 10)).toBe("Touch")
		expect(DeviceReport.due(report, INPUT.Touch, PREFERRED.Touch, 100)).toBe(nil)
	end)

	it("says it again when the player changes devices", function()
		local report = DeviceReport.new()
		expect(DeviceReport.due(report, INPUT.Keyboard, PREFERRED.KeyboardAndMouse, 10)).toBe("Mouse")
		expect(DeviceReport.due(report, INPUT.Gamepad1, PREFERRED.Gamepad, 20)).toBe("Gamepad")
	end)

	it("goes by the mouse when that aimed last, whatever else is plugged in", function()
		for _, input in { INPUT.MouseMovement, INPUT.MouseButton1, INPUT.MouseWheel } do
			local report = DeviceReport.new()
			expect(DeviceReport.due(report, input, PREFERRED.Touch, 10)).toBe("Mouse")
		end
	end)

	it("waits between two reports, and catches up with the next shot after that", function()
		local report = DeviceReport.new()
		DeviceReport.due(report, INPUT.Touch, PREFERRED.Touch, 10)
		expect(DeviceReport.due(report, INPUT.Gamepad1, PREFERRED.Gamepad, 10 + QUIET / 2)).toBe(nil)
		expect(DeviceReport.due(report, INPUT.Gamepad1, PREFERRED.Gamepad, 10 + QUIET)).toBe("Gamepad")
	end)
end)

return nil
