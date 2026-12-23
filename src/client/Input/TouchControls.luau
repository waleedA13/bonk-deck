--!strict
-- Touch buttons (#18, layout A): fire, jump and dodge on an arc under the right thumb, with an empty fourth slot
-- kept for week 2's Gadget. Shown only while the player is on touch (UserInputService.PreferredInput): the device
-- decides the "Pad" frame they sit in, never the ScreenGui's Enabled, which other screens (the main menu) switch.
-- On the Input Action System, as CombatInput asks: an InputBinding with its UIButton on Combat.Fire and
-- Combat.Dodge, and Jump in a small "Touch" context of its own. Holding fire and sliding the finger also turns the
-- camera, so a player can shoot and aim with one thumb (the held button would otherwise swallow the drag).
-- The default jump button is hidden while ours shows (Roblox's thumbstick stays).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local CombatInput = require(script.Parent.Parent.Weapons.CombatInput)
local TouchLayout = require(script.Parent.TouchLayout)

-- Degrees the camera turns per pixel dragged on the fire button (about the default camera's touch rate on a
-- phone). The Sensitivity setting scales it afterwards in AimController, like any other touch turn.
local DRAG_DEGREES_PER_PIXEL = 0.25

local TouchControls = {}

-- What AimController needs to know: whether the player's own finger holds fire (auto-fire must not release it).
TouchControls.fireHeld = false
-- The JUMP button's action (Touch.Jump), set by start(): AirJumpController spends air jumps on its presses (#66).
TouchControls.jumpAction = nil :: InputAction?

-- Shows the buttons only on touch, and not while `watching` after a knockout: they do nothing then. Leaves
-- gui.Enabled alone, so a screen that turns it back on can't show them on PC.
function TouchControls.showFor(gui: ScreenGui, preferred: Enum.PreferredInput, watching: boolean?)
	(gui:FindFirstChild("Pad") :: Frame).Visible = preferred == Enum.PreferredInput.Touch and not watching
end

function TouchControls.roundButton(name: string, parent: Instance, text: string, color: Color3): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.AutoButtonColor = true
	button.BackgroundColor3 = color
	button.BackgroundTransparency = 0.15
	button.FontFace = UiStyle.Font
	button.Text = text
	button.TextColor3 = UiStyle.Colors.Ink
	button.TextScaled = true
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = button
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = UiStyle.Colors.Ink
	stroke.Thickness = UiStyle.Outline.Ui
	stroke.Parent = button
	local padding = Instance.new("UIPadding")
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0.3, 0), UDim.new(0.3, 0)
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0.03, 0), UDim.new(0.03, 0) -- DODGE at 14 px just fits 48 px
	padding.Parent = button
	local limit = Instance.new("UITextSizeConstraint")
	limit.MinTextSize = UiStyle.MinText
	limit.Parent = button
	button.Parent = parent
	return button
end

local function bindButton(action: InputAction, button: GuiButton)
	local binding = Instance.new("InputBinding")
	binding.Name = "Touch"
	binding.UIButton = button
	binding.Parent = action
end

-- Keeps Roblox's own jump button hidden: it would sit under our fire button.
-- shortcut: reaches into the default TouchGui by name; if Roblox renames it the old button simply shows again.
local function hideDefaultJump(playerGui: PlayerGui, hidden: () -> boolean)
	local function watch(button: Instance)
		if button.Name == "JumpButton" and button:IsA("GuiObject") then
			local function keep()
				if hidden() and button.Visible then
					button.Visible = false
				end
			end
			button:GetPropertyChangedSignal("Visible"):Connect(keep)
			keep()
		end
	end
	for _, d in playerGui:GetDescendants() do
		watch(d)
	end
	playerGui.DescendantAdded:Connect(watch)
end

function TouchControls.start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local combat = CombatInput.get()
	local colors = UiStyle.Colors

	local gui = Instance.new("ScreenGui")
	gui.Name = "TouchControls"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 10
	local pad = Instance.new("Frame")
	pad.Name = "Pad"
	pad.BackgroundTransparency = 1
	pad.Size = UDim2.fromScale(1, 1)
	pad.Parent = gui

	local buttons: { [string]: GuiObject } = {
		Fire = TouchControls.roundButton("Fire", pad, "FIRE", colors.Danger),
		Jump = TouchControls.roundButton("Jump", pad, "JUMP", colors.Action),
		Dodge = TouchControls.roundButton("Dodge", pad, "DODGE", colors.Curse),
	}
	-- The kept-free 4th slot: an empty dashed-looking ring, not tappable, for week 2's Gadget.
	local gadget = Instance.new("Frame")
	gadget.Name = "Gadget"
	gadget.AnchorPoint = Vector2.new(0.5, 0.5)
	gadget.BackgroundTransparency = 1
	local ring = Instance.new("UIStroke")
	ring.Color = colors.Text
	ring.Transparency = 0.6
	ring.Thickness = 2
	ring.Parent = gadget
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = gadget
	gadget.Parent = pad
	buttons.Gadget = gadget

	local function place()
		local layout = TouchLayout.compute(gui.AbsoluteSize, { left = 0, top = 0, right = 0, bottom = 0 })
		for id, object in buttons do
			local spot = layout[id]
			object.Position = UDim2.fromOffset(spot.center.X, spot.center.Y)
			object.Size = UDim2.fromOffset(spot.size, spot.size)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)

	bindButton(combat.Fire, buttons.Fire :: GuiButton)
	bindButton(combat.Dodge, buttons.Dodge :: GuiButton)
	local touch = Instance.new("InputContext")
	touch.Name = "Touch"
	local jump = Instance.new("InputAction")
	jump.Name = "Jump"
	jump.Type = Enum.InputActionType.Bool
	jump.Parent = touch
	bindButton(jump, buttons.Jump :: GuiButton)
	TouchControls.jumpAction = jump
	touch.Parent = player:WaitForChild("PlayerScripts")
	-- Roblox's ControlModule rewrites humanoid.Jump every frame at Input priority without seeing this button, so
	-- set it right after, for as long as JUMP is held (holding repeats, like the default button).
	RunService:BindToRenderStep("BonkTouchJump", Enum.RenderPriority.Input.Value + 1, function()
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid and jump:GetState() == true then
			humanoid.Jump = true
		end
	end)
	-- The combat context going off (settings open) turns the touch jump off with it.
	local combatContext = combat.Fire.Parent :: InputContext
	combatContext:GetPropertyChangedSignal("Enabled"):Connect(function()
		touch.Enabled = combatContext.Enabled
	end)

	-- Drag to aim while holding fire: the finger that pressed fire turns the camera as it slides.
	local fire = buttons.Fire :: GuiButton
	local held: InputObject? = nil
	fire.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch and not held then
			held = input
			TouchControls.fireHeld = true
		end
	end)
	UserInputService.TouchMoved:Connect(function(input: InputObject)
		local camera = workspace.CurrentCamera
		-- Only while combat runs on the normal camera (not with settings open, in the draft or a cutscene).
		if input ~= held or not camera or camera.CameraType ~= Enum.CameraType.Custom or not combatContext.Enabled then
			return
		end
		local d = input.Delta * DRAG_DEGREES_PER_PIXEL
		local turned = CFrame.Angles(0, math.rad(-d.X), 0)
			* camera.CFrame.Rotation
			* CFrame.Angles(math.rad(-d.Y), 0, 0)
		local look = turned.LookVector
		if math.abs(look.Y) < 0.97 then -- stop short of straight up or down
			camera.CFrame = CFrame.lookAt(camera.CFrame.Position, camera.CFrame.Position + look)
		end
	end)
	local function letGo()
		held = nil
		TouchControls.fireHeld = false
	end
	UserInputService.TouchEnded:Connect(function(input: InputObject)
		if input == held then
			letGo()
		end
	end)
	-- TouchEnded never comes for a finger that was down when the app went to the background.
	UserInputService.WindowFocusReleased:Connect(letGo)

	local function onTouch(): boolean
		return UserInputService.PreferredInput == Enum.PreferredInput.Touch
	end
	local function showForDevice()
		TouchControls.showFor(gui, UserInputService.PreferredInput, player:GetAttribute("Spectating") == true)
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(showForDevice)
	player:GetAttributeChangedSignal("Spectating"):Connect(showForDevice)
	showForDevice()
	hideDefaultJump(playerGui, onTouch)

	gui.Parent = playerGui
	place()
end

return TouchControls
