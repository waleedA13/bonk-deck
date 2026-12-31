--!strict
-- On touch the sniper's scope (#312) fills the middle of the screen, where a phone's HUD has its ammo, weapons and timer.
-- While you aim through it, these keep out of the glass:
--   WeaponBar        the ammo box goes to the right, over SWAP; the slots go (SWAP stays)
--   HudController    the health bar and the played cards end before the glass; the round timer goes
--   KillFeed         goes
-- It starts with the ring and lasts as long as you aim, so nothing jumps while the view is out for a shot or a reload.
-- All of it is back when you stop aiming, swap or get knocked out. On a computer and a gamepad the HUD stays as it is.
-- Spec: tests/unit/client/ui/ScopedHud.spec.luau

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ScopeRing = require(script.Parent.Parent.vfx.Viewmodel.ScopeRing)
local CombatInput = require(script.Parent.Parent.Weapons.CombatInput)
local ScopeTiming = require(script.Parent.Parent.Weapons.ScopeTiming)
local Crosshair = require(script.Parent.Crosshair)

local ScopedHud = {}

-- `was`: what it was a frame ago. `aiming`: the Scope action is down.
function ScopedHud.on(playerGui: Instance, input: Enum.PreferredInput, was: boolean, aiming: boolean): boolean
	return input == Enum.PreferredInput.Touch and (Crosshair.covered(playerGui, Crosshair.SCOPE) or (was and aiming))
end

-- Calls `changed` each time that turns on or off, a frame after the ring.
function ScopedHud.watch(changed: (on: boolean) -> ()): RBXScriptConnection
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local aim = CombatInput.get().Scope -- the aim button lifts it on a swap, a knockout and a round's start and end
	local combat = aim.Parent :: InputContext
	local was = false
	return RunService.Heartbeat:Connect(function()
		local aiming = combat.Enabled and aim:GetState() == true -- a menu's lift can come too late to count
		local on = ScopedHud.on(playerGui, UserInputService.PreferredInput, was, aiming)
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
