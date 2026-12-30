--!strict
-- On touch the sniper's scope (#312) fills the middle of the screen, where a phone's HUD has its ammo, weapons and timer.
-- While you look through it, nothing of the HUD lies in the glass:
--   WeaponBar        the ammo box goes to the right, between the settings gear and SWAP; the slots go (SWAP stays)
--   HudController    the health bar and the played cards end before the glass; the round timer goes
--   KillFeed         goes
-- It follows the ring itself, so all of it is back when you stop aiming, swap or get knocked out. On a computer and a
-- gamepad the HUD stays as it is. Spec: tests/unit/client/ui/ScopedHud.spec.luau

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ScopeRing = require(script.Parent.Parent.vfx.Viewmodel.ScopeRing)
local ScopeTiming = require(script.Parent.Parent.Weapons.ScopeTiming)

local ScopedHud = {}

local RING = "BonkScope" -- ScopeRing's gui, enabled only while the ring is drawn; read by name, as TouchControls reads the draft's

function ScopedHud.on(playerGui: Instance, input: Enum.PreferredInput, _was: boolean, _aiming: boolean): boolean
	local ring = playerGui:FindFirstChild(RING)
	return input == Enum.PreferredInput.Touch and ring ~= nil and ring:IsA("ScreenGui") and ring.Enabled
end

-- Calls `changed` each time that turns on or off, a frame after the ring.
function ScopedHud.watch(changed: (on: boolean) -> ()): RBXScriptConnection
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local was = false
	return RunService.Heartbeat:Connect(function()
		local on = ScopedHud.on(playerGui, UserInputService.PreferredInput, was, false)
		if on ~= was then
			was = on
			changed(on)
		end
	end)
end

-- The closed glass's radius in px on a screen this high, from the ring's own numbers.
function ScopedHud.glass(height: number): number
	local closed = ScopeTiming.new()
	closed.amount, closed.closedFor = 1, 1
	local look: any = ScopeRing.look -- its third argument, touch, comes with the thinner ring on phones
	return look(closed, true, true).radius * height
end

return table.freeze(ScopedHud)
