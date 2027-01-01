--!strict
-- The Noodle Sniper's scope in the game (#312): ScopeTiming says how far it is up, this puts that on the camera, the
-- mouse and ScopeRing once per frame. Client only: the server never reads it, and nothing here delays a shot.
--   BlasterController  tells it about the press, the release, a shot, a swap and what ends it
--   AimController      reads `turnRatio` for touch and gamepad
--   Viewmodel          reads `amount`, `isUp` and `isZoomed`, to put the gun away
-- While zoomed, this is the only writer of the field of view and the mouse's sensitivity. Both are worked out from the
-- player's settings every frame, so there is no saved value that could be out of date when the scope ends.
-- Spec: tests/unit/client/Weapons/Scope.spec.luau

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local SettingsController = require(script.Parent.Parent.ui.Settings.SettingsController)
local ScopeRing = require(script.Parent.Parent.vfx.Viewmodel.ScopeRing)
local ScopeTiming = require(script.Parent.ScopeTiming)

local Scope = {}

-- Over the middle of the cross there is no cursor. An empty picture instead of MouseIconEnabled: the menus save that
-- switch when they open and put it back when they close, so one opened while scoped would lose the cursor for good.
local NO_CURSOR = "rbxasset://textures/Blank.png"

export type Mouse = { MouseDeltaSensitivity: number, MouseIcon: string }
export type Held = {
	shown: boolean, -- the gun is on screen: not knocked out, in a draft, in a menu or spectating
	reloadEndsAt: number, -- the held weapon's (0: none), as FireGate has it
	reloadSeconds: number,
}
export type Rig = {
	mouse: Mouse,
	setting: (id: string) -> number,
	ring: ScopeRing.View,
	cursor: string?, -- the cursor to put back; nil: not hidden
}

local timing = ScopeTiming.new()
local up = false
local zoomed = false -- at all, on the way in or out too
local turn = 1
local zoomedTo = 0 -- the held weapon's scope, degrees

-- `fieldOfView` is the weapon's `scopeFieldOfView`.
function Scope.press(fieldOfView: number)
	zoomedTo = fieldOfView
	ScopeTiming.press(timing)
end

function Scope.release()
	ScopeTiming.release(timing)
end

-- You fired at `now`, and the next shot is ready `wait` seconds later.
function Scope.shot(now: number, wait: number)
	ScopeTiming.shot(timing, now, wait)
end

function Scope.swapped()
	ScopeTiming.swapped(timing)
end

-- Knocked out, or a round starts: the normal view on the next frame.
function Scope.stop()
	ScopeTiming.stop(timing)
end

-- 0 the normal view, 1 the ring is closed.
function Scope.amount(): number
	return timing.amount
end

-- Whether you look through it or are on the way in; not while it is out for a shot or a reload.
function Scope.isUp(): boolean
	return up
end

-- Whether the view is zoomed at all, on the way in or out too. Not the same as a `turnRatio` under 1: the Scope
-- sensitivity setting can make up for the zoom.
function Scope.isZoomed(): boolean
	return zoomed
end

-- How much slower to turn than without the scope, 1 without it.
function Scope.turnRatio(): number
	return turn
end

function Scope.rig(mouse: Mouse, setting: (id: string) -> number): Rig
	return { mouse = mouse, setting = setting, ring = ScopeRing.build(), cursor = nil }
end

function Scope.step(rig: Rig, camera: Camera, now: number, dt: number, held: Held, reducedMotion: boolean)
	if not held.shown then
		local aiming = timing.held
		ScopeTiming.stop(timing)
		timing.held = aiming -- a phone's aim button stays on, so the scope comes back with the gun
	else
		ScopeTiming.step(timing, now, dt, held.reloadEndsAt, held.reloadSeconds, reducedMotion)
	end
	up = held.shown and timing.held and (reducedMotion or not timing.out)

	if timing.zoom > 0 or zoomed then -- once more at 0, to put everything back
		zoomed = timing.zoom > 0
		local normal = rig.setting("FieldOfView")
		turn = ScopeTiming.turnRatio(timing, normal, zoomedTo, rig.setting("ScopeSensitivity"))
		camera.FieldOfView = ScopeTiming.fieldOfView(timing, normal, zoomedTo)
		rig.mouse.MouseDeltaSensitivity = rig.setting("Sensitivity") * turn
	end

	ScopeRing.draw(rig.ring, timing, camera.ViewportSize.Y, reducedMotion, UserInputService.PreferredInput)
	if rig.ring.gui.Enabled then
		if not rig.cursor then
			rig.cursor = rig.mouse.MouseIcon
			rig.mouse.MouseIcon = NO_CURSOR
		end
	elseif rig.cursor then
		rig.mouse.MouseIcon = rig.cursor
		rig.cursor = nil
	end
end

-- `held` is asked once per frame.
function Scope.start(held: () -> Held)
	local rig = Scope.rig(UserInputService :: any, SettingsController.get)
	rig.ring.gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	-- Before Roblox's camera and AimController (Camera + 1), which turn at this frame's zoom.
	RunService:BindToRenderStep("BonkScope", Enum.RenderPriority.Camera.Value - 1, function(dt: number)
		local camera = workspace.CurrentCamera
		if camera then
			Scope.step(rig, camera, workspace:GetServerTimeNow(), dt, held(), GuiService.ReducedMotionEnabled)
		end
	end)
end

return Scope
