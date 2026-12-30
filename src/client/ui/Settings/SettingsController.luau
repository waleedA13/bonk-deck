--!strict
-- Settings in a match (#18): the gear in the top right (every device), P on a keyboard and the gamepad's View/Select
-- button open SettingsPanel over the game. While it is open the combat controls are off, the mouse is free (set
-- every frame after the camera, because first person locks it again) and gamepad B closes it. On PC in first
-- person the mouse is locked, so P is the way in there; the gear is for touch and for when the mouse is free.
-- In a match the window also has BACK TO MENU, the way out on a gamepad (setLeave).
-- Each value is a local Player attribute (SettingsModel.attribute) that the owning code reads: the HUD and draft
-- screen read Meme Mode, Input reads sensitivity and auto-fire, #23 reads the volumes. Field of view
-- and the mouse's sensitivity (UserInputService.MouseDeltaSensitivity) are applied here, and by Weapons/Scope while
-- scoped (with the scope sensitivity); touch and gamepad sensitivity in AimController.
-- shortcut: values last for the session; once #21's profile has the fields and a save remote, load them on join
-- and send changes (HANDOFF Known issues, hatimthegoat-ui).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local CombatInput = require(script.Parent.Parent.Parent.Weapons.CombatInput)
local TouchLayout = require(script.Parent.Parent.Parent.Input.TouchLayout)
local SettingsModel = require(script.Parent.SettingsModel)
local SettingsPanel = require(script.Parent.SettingsPanel)
local UiKit = require(script.Parent.Parent.UiKit)

local SettingsController = {}

local FREE_MOUSE = "BonkSettingsMouse"
local opened = false
local openFn: (() -> ())? = nil
local closeFn: (() -> ())? = nil
local opening: (() -> boolean)? = nil
local leave: (() -> ())? = nil

-- The current value of a setting (the local attribute, or its default).
function SettingsController.get(id: string): number
	return SettingsModel.read(id, Players.LocalPlayer:GetAttribute(SettingsModel.attribute(id)))
end

function SettingsController.isOpen(): boolean
	return opened
end

function SettingsController.open()
	if openFn then
		openFn()
	end
end

function SettingsController.close()
	if closeFn then
		closeFn()
	end
end

-- The main menu's side of BACK TO MENU: `onOpening` runs as the window opens and says whether the button shows (only
-- in a match), `onLeave` goes to the menu once the window has closed.
function SettingsController.setLeave(onOpening: () -> boolean, onLeave: () -> ())
	opening = onOpening
	leave = onLeave
end

local function apply(id: string, value: number)
	Players.LocalPlayer:SetAttribute(SettingsModel.attribute(id), value)
	if id == "Sensitivity" then
		UserInputService.MouseDeltaSensitivity = value
	elseif id == "FieldOfView" and workspace.CurrentCamera then
		workspace.CurrentCamera.FieldOfView = value
	end
end

function SettingsController.start()
	local player = Players.LocalPlayer
	for _, item in SettingsModel.ITEMS do
		apply(item.id, SettingsController.get(item.id))
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "Settings"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ClipToDeviceSafeArea = false -- the tap catcher reaches the screen's real edges
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 20 -- over the HUD and touch buttons

	-- The gear sits where TouchLayout keeps a space for it, on every device.
	local gear = UiKit.button("Gear", gui, "⚙", "Secondary", function()
		SettingsController.open()
	end)
	gear.AnchorPoint = Vector2.new(0.5, 0.5)
	local function placeGear()
		local spot = TouchLayout.compute(gui.AbsoluteSize, { left = 0, top = 0, right = 0, bottom = 0 }).Settings
		gear.Position = UDim2.fromOffset(spot.center.X, spot.center.Y)
		gear.Size = UDim2.fromOffset(spot.size, spot.size)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeGear)

	-- The window's place in the safe area, over a clear frame that takes the clicks meant for the game behind it.
	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.BackgroundTransparency = 1
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.Visible = false
	backdrop.Parent = gui
	-- Twice the safe area, so it also covers the strip under Roblox's top bar and beside a notch. Not a second gui:
	-- the main menu raises this one over itself, and the catcher has to come along. No film: the scene stays clear.
	local catcher = Instance.new("Frame")
	catcher.Name = "TapCatcher"
	catcher.Active = true
	catcher.BackgroundTransparency = 1
	catcher.AnchorPoint = Vector2.new(0.5, 0.5)
	catcher.Position = UDim2.fromScale(0.5, 0.5)
	catcher.Size = UDim2.fromScale(2, 2)
	catcher.ZIndex = 0
	catcher.Parent = backdrop

	local panel = SettingsPanel.new(backdrop, apply, function()
		SettingsController.close()
	end, function()
		SettingsController.close()
		if leave then
			leave()
		end
	end)

	local combat = CombatInput.get().Fire.Parent :: InputContext
	local iconWas = true -- the mouse cursor's state before the panel showed it
	local menu = Instance.new("InputContext")
	menu.Name = "Menu"
	local function action(name: string, keys: { Enum.KeyCode }): InputAction
		local a = Instance.new("InputAction")
		a.Name = name
		a.Type = Enum.InputActionType.Bool
		for _, key in keys do
			local binding = Instance.new("InputBinding")
			binding.KeyCode = key
			binding.Parent = a
		end
		a.Parent = menu
		return a
	end
	local toggleAction = action("ToggleSettings", { Enum.KeyCode.P, Enum.KeyCode.ButtonSelect })
	local closeAction = action("CloseSettings", { Enum.KeyCode.ButtonB })
	closeAction.Enabled = false
	menu.Parent = player:WaitForChild("PlayerScripts")

	openFn = function()
		if opened then
			return
		end
		opened = true
		local values = {}
		for _, item in SettingsModel.ITEMS do
			values[item.id] = SettingsController.get(item.id)
		end
		panel.show(values, opening ~= nil and opening())
		backdrop.Visible = true
		-- Turning combat off releases a held Scope too (checked in Studio). While it closes, the scope works the field of
		-- view and sensitivity out from these settings every frame, so a slider moved here counts at once.
		iconWas = UserInputService.MouseIconEnabled
		combat.Enabled = false
		closeAction.Enabled = true
		-- First person's camera locks the mouse again every frame (Modal alone doesn't free it there), so free it
		-- after the camera each frame while the panel is up.
		RunService:BindToRenderStep(FREE_MOUSE, Enum.RenderPriority.Camera.Value + 10, function()
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			UserInputService.MouseIconEnabled = true
		end)
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = panel.first
		end
	end
	closeFn = function()
		if not opened then
			return
		end
		opened = false
		backdrop.Visible = false
		combat.Enabled = true
		closeAction.Enabled = false
		RunService:UnbindFromRenderStep(FREE_MOUSE)
		UserInputService.MouseIconEnabled = iconWas
		if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(gui) then
			GuiService.SelectedObject = nil
		end
	end
	toggleAction.Pressed:Connect(function()
		if opened then
			SettingsController.close()
		else
			SettingsController.open()
		end
	end)
	closeAction.Pressed:Connect(function()
		SettingsController.close()
	end)

	gui.Parent = player:WaitForChild("PlayerGui")
	placeGear()
end

return SettingsController
