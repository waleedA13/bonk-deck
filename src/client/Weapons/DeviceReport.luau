--!strict
-- Which input device this client plays on, for the server's hit share log (#309). It goes out just before a shot, and
-- only when it changed, so the server knows it for the shot that follows. Nothing in the game depends on it.
-- Spec: tests/unit/client/Weapons/DeviceReport.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

local DeviceReport = {}

-- At least this long between two reports, so the server never drops one (CombatConfig.MaxDevicesPerSecond).
DeviceReport.QuietSeconds = 1

local NAMES: { [Enum.PreferredInput]: Types.InputDevice } = {
	[Enum.PreferredInput.Touch] = "Touch",
	[Enum.PreferredInput.Gamepad] = "Gamepad",
	[Enum.PreferredInput.KeyboardAndMouse] = "Mouse",
}

export type Report = { sent: Types.InputDevice?, sentAt: number }

function DeviceReport.new(): Report
	return { sent = nil, sentAt = -math.huge }
end

-- The device to tell the server now, or nil when it knows it already. The mouse counts when it was used last, even on a
-- touch laptop, the same as for auto-fire (AimController): that is what the shot was aimed with.
function DeviceReport.due(
	report: Report,
	lastInput: Enum.UserInputType,
	preferred: Enum.PreferredInput,
	now: number
): Types.InputDevice?
	local device: Types.InputDevice? = if string.find(lastInput.Name, "^Mouse") then "Mouse" else NAMES[preferred]
	if not device or device == report.sent or now - report.sentAt < DeviceReport.QuietSeconds then
		return nil
	end
	report.sent, report.sentAt = device, now
	return device
end

return DeviceReport
