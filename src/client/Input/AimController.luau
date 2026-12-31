--!strict
-- Camera turning on touch and gamepad (#18), right after Roblox's camera has moved each frame:
--   the Sensitivity setting (the mouse gets it through MouseDeltaSensitivity instead)
--   the scope's zoom ratio, so a gamepad turns as slowly as the mouse does while the Noodle Sniper is scoped
--     and full speed again once the scope ends; the Scope sensitivity setting on top, for the mouse too
--   auto-fire on touch (AutoFire setting): presses Combat.Fire, through its own Scriptable binding, while the
--     crosshair is on a visible target.
-- It works on the turn the camera already made (Roblox's camera reads its own CFrame each frame), so it needs no
-- custom camera and never turns the mouse's view. Nothing here is sent to the server: the server still checks every
-- shot, and a modified client gains nothing it couldn't do by moving its own camera.
-- Targets: other players' and bots' (#22) living characters that aren't ragdolled, and in the Practice Range (#24)
-- whatever stands there.
-- Spec (targets): tests/unit/client/Input/AimController.spec.luau

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local SpinRules = require(ReplicatedStorage.Shared.Movement.SpinRules)
local Fighters = require(script.Parent.Parent.Fighters)
local CombatInput = require(script.Parent.Parent.Weapons.CombatInput)
local SettingsController = require(script.Parent.Parent.ui.Settings.SettingsController)
local AimRules = require(script.Parent.AimRules)
local TouchControls = require(script.Parent.TouchControls)

local CHEST_HEIGHT = 1 -- above the root part: the point auto-fire checks on a target
local BODY_WIDTH = AimRules.Config.BodyWidth
local SCOPE_TOLERANCE = 0.5 -- degrees of field of view: scoped means at the weapon's scope zoom
-- A mouse turned the camera last, even if PreferredInput still says Touch or Gamepad (a touch laptop, a pad
-- plugged into a PC): no turn scaling and no auto-fire for it.
local MOUSE_INPUTS = {
	[Enum.UserInputType.MouseMovement] = true,
	[Enum.UserInputType.MouseButton1] = true,
	[Enum.UserInputType.MouseButton2] = true,
	[Enum.UserInputType.MouseButton3] = true,
	[Enum.UserInputType.MouseWheel] = true,
}

local AimController = {}

export type PracticeTarget = { model: Model, at: Vector3, width: number } -- where to aim and how wide it is, in studs

-- The Practice Range's targets that stand right now: RangeController sets this, nil elsewhere.
AimController.practiceTargets = nil :: (() -> { PracticeTarget })?

local function addTarget(positions: { Vector3 }, models: { Model }, widths: { number }, character: Model?)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if
		character
		and root
		and root:IsA("BasePart")
		and humanoid
		and humanoid.Health > 0
		and character:GetAttribute("Ragdolled") ~= true
	then
		table.insert(positions, root.Position + Vector3.new(0, CHEST_HEIGHT, 0))
		table.insert(models, character)
		table.insert(widths, BODY_WIDTH)
	end
end

function AimController.targetsOf(me: Player): ({ Vector3 }, { Model }, { number })
	local positions, models, widths = {}, {}, {}
	for _, other in Players:GetPlayers() do
		if other ~= me then
			addTarget(positions, models, widths, other.Character)
		end
	end
	for _, body in Fighters.bots() do
		addTarget(positions, models, widths, body)
	end
	local practiceTargets = AimController.practiceTargets
	if practiceTargets then
		for _, target in practiceTargets() do
			table.insert(positions, target.at)
			table.insert(models, target.model)
			table.insert(widths, target.width)
		end
	end
	return positions, models, widths
end

function AimController.start()
	local player = Players.LocalPlayer
	local fire = CombatInput.get().Fire
	local autoFire = Instance.new("InputBinding")
	autoFire.Name = "AutoFire"
	autoFire.Type = Enum.InputBindingType.Scriptable
	autoFire.Parent = fire
	local sight = RaycastParams.new()
	sight.FilterType = Enum.RaycastFilterType.Exclude
	local lastLook: Vector3? = nil
	local autoPressed = false

	-- The action follows whichever binding changed last (checked in Studio): letting go here would also cut a
	-- finger still holding FIRE, so a held finger keeps it pressed.
	-- Stays pending until the finger lifts: the finger's own press may already be gone (settings closed while it
	-- held), and then nothing else would ever let go.
	local function release()
		if autoPressed and not TouchControls.fireHeld then
			autoPressed = false
			autoFire:Fire(false)
		end
	end

	RunService:BindToRenderStep("BonkAim", Enum.RenderPriority.Camera.Value + 1, function()
		local camera = workspace.CurrentCamera
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if
			not camera
			or camera.CameraType ~= Enum.CameraType.Custom -- a scripted camera (the draft, a cutscene) is left alone
			or not character
			or not humanoid
			or humanoid.Health <= 0
			or not (fire.Parent :: InputContext).Enabled -- Settings, LEAVE THE MATCH? or the menu is open
		then
			lastLook = nil
			release()
			return
		end
		local device = if MOUSE_INPUTS[UserInputService:GetLastInputType()]
			then Enum.PreferredInput.KeyboardAndMouse
			else UserInputService.PreferredInput
		local weaponId = player:GetAttribute("Weapon")
		local stats = WeaponConfig.Weapons[if typeof(weaponId) == "string" then weaponId else ""]
			or WeaponConfig.Weapons[WeaponConfig.DefaultWeaponId]
		local scoped = stats.scopeFieldOfView ~= nil
			and math.abs(camera.FieldOfView - stats.scopeFieldOfView) < SCOPE_TOLERANCE
		-- How much slower to turn while zoomed in: the zoom ratio, times the Scope sensitivity setting.
		local scopeRatio = if scoped
			then camera.FieldOfView / SettingsController.get("FieldOfView") * SettingsController.get("ScopeSensitivity")
			else 1
		if scoped then
			-- BlasterController set the zoom ratio and puts the normal value back when the scope ends.
			UserInputService.MouseDeltaSensitivity = SettingsController.get("Sensitivity") * scopeRatio
		end

		local origin = camera.CFrame.Position
		local look = camera.CFrame.LookVector
		-- A banana peel spin (#66) turns the camera itself: never scale that as the player's own turn. With Reduced
		-- Motion on nothing turns it, so the player's own turn keeps its scaling.
		local spinning = SpinRules.holdsAim(
			character:GetAttribute("SpinEndsAt"),
			workspace:GetServerTimeNow(),
			GuiService.ReducedMotionEnabled
		)
		if lastLook and not spinning and device ~= Enum.PreferredInput.KeyboardAndMouse then
			local scale = AimRules.turnScale(device, SettingsController.get("Sensitivity"), scopeRatio)
			look = AimRules.scaleTurn(lastLook, look, scale)
			camera.CFrame = CFrame.lookAt(origin, origin + look)
		end
		lastLook = if spinning then nil else look

		-- Auto-fire: only on touch with the setting on, so other devices never pay for the target search.
		local auto = false
		if device == Enum.PreferredInput.Touch and SettingsController.get("AutoFire") == 1 then
			local positions, models, widths = AimController.targetsOf(player)
			-- shortcut: a body behind cover hides a farther one in the open; pick again past it if players notice
			local index, angle = AimRules.pickTarget(origin, look, positions, stats.maxRange, widths)
			if index then
				sight.FilterDescendantsInstances = { character }
				local hit = workspace:Raycast(origin, positions[index] - origin, sight)
				local visible = not hit or hit.Instance:IsDescendantOf(models[index]) -- never through cover
				auto = visible
					and AimRules.shouldAutoFire(
						device,
						true,
						angle,
						(positions[index] - origin).Magnitude,
						widths[index]
					)
			end
		end
		if auto then
			autoPressed = true
			if fire:GetState() ~= true then
				-- Off, or a finger on FIRE just let go: press again. The binding may still be down, so lift it first.
				autoFire:Fire(false)
				autoFire:Fire(true)
			end
		else
			release()
		end
	end)
end

return AimController
