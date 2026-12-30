--!strict
-- Touch buttons (#18, layout A): fire, jump and dodge on an arc under the right thumb, and weapon swap above fire
-- (#178), which shows the weapon it swaps to and hides while there is none. Shown only while the player is on touch (UserInputService.PreferredInput): the device
-- decides the "Pad" frame they sit in, never the ScreenGui's Enabled, which other screens (the main menu) switch.
-- On the Input Action System, as CombatInput asks: an InputBinding with its UIButton on Combat.Fire and
-- Combat.Dodge, and Jump in a small "Touch" context of its own. Holding fire and sliding the finger also turns the
-- camera, so a player can shoot and aim with one thumb (the held button would otherwise swallow the drag).
-- Swap takes no InputBinding: only a finger that lands on it swaps, never one that slides over from fire. Nor does
-- Aim (#313), left of dodge and only there with the Noodle Sniper: a tap zooms in and the next one out, because
-- holding it would take the thumb that turns the camera.
-- The default jump button is hidden while ours shows (Roblox's thumbstick stays).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local WeaponSlots = require(ReplicatedStorage.Shared.Weapons.WeaponSlots)
local CombatInput = require(script.Parent.Parent.Weapons.CombatInput)
local Scope = require(script.Parent.Parent.Weapons.Scope)
local DodgePips = require(script.Parent.Parent.ui.DodgePips)
local WeaponBarModel = require(script.Parent.Parent.ui.WeaponBarModel)
local WeaponPicture = require(script.Parent.Parent.ui.WeaponPicture)
local TouchLayout = require(script.Parent.TouchLayout)

-- Degrees the camera turns per pixel dragged on the fire button (about the default camera's touch rate on a
-- phone). The Sensitivity setting scales it afterwards in AimController, like any other touch turn.
local DRAG_DEGREES_PER_PIXEL = 0.25
local ARROW_RING = 0.8 -- the swap arrows' ring, as a share of the button
local LIP = 4 -- px of darker edge under a button's face; it sinks into it while held
local SPENT = 0.6 -- transparency of the DODGE face with no charge left
local AIM_LINE = 2.5 -- px: the scope's ink outline, and the white ring while zoomed
local AIM_GLASS = Color3.fromHex("#174E86") -- the scope's glass, from the picture shakoifish-dotcom picked (#313)
local AIM_POP = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- The sign over each word, drawn for the whole face by tools/art/hud/touch_signs.py (group-owned Images, Risotto Games),
-- and its word: tilt in degrees, middle and height as shares of the face, so both grow with the button on a tablet.
local SIGNS = {
	FIRE = { image = "rbxassetid://79124340069467", tilt = -3, middle = 0.78, height = 0.32 },
	JUMP = { image = "rbxassetid://129155814367692", tilt = -3, middle = 0.71, height = 0.35 }, -- taller, and the J leaves the round face
	DODGE = { image = "rbxassetid://107851584019240", tilt = 0, middle = 0.54, height = 0.36 },
}

local TouchControls = {}

-- What AimController needs to know: whether the player's own finger holds fire (auto-fire must not release it).
TouchControls.fireHeld = false
-- The JUMP button's action (Touch.Jump), set by start(): AirJumpController spends air jumps on its presses (#66).
TouchControls.jumpAction = nil :: InputAction?

-- Shows the buttons only on touch, and not while `idle` (below). Leaves gui.Enabled alone, so a screen that turns it
-- back on can't show them on PC.
function TouchControls.showFor(gui: ScreenGui, preferred: Enum.PreferredInput, idle: boolean?)
	(gui:FindFirstChild("Pad") :: Frame).Visible = preferred == Enum.PreferredInput.Touch and not idle
end

-- Whether the buttons have nothing to do: you watch someone after a knockout, or a card pick is open. The draft's gui
-- is read by name, as the menu reads the HUD's.
function TouchControls.idle(player: Instance, playerGui: Instance): boolean
	local draft = playerGui:FindFirstChild("Draft")
	return player:GetAttribute("Spectating") == true or (draft ~= nil and draft:IsA("ScreenGui") and draft.Enabled)
end

-- Whether an input on a button is a new press on it. A finger already down that slides on arrives as Change
-- (Studio, simulated touch); `holdsFire` rules out the finger on FIRE whatever a real phone sends.
function TouchControls.isPress(inputType: Enum.UserInputType, state: Enum.UserInputState, holdsFire: boolean?): boolean
	return inputType == Enum.UserInputType.Touch and state == Enum.UserInputState.Begin and not holdsFire
end

local function round(object: GuiObject)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = object
end

-- A round sticker button: a coloured face on a darker lip in the ink outline, with a sign over its word. The face
-- sinks into the lip while a finger is on it. The button itself never moves or turns, so its tap area doesn't either.
function TouchControls.roundButton(name: string, parent: Instance, text: string, color: Color3): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.AutoButtonColor = false -- it would tint only the lip
	button.BackgroundColor3 = color:Lerp(UiStyle.Colors.Ink, 0.4)
	button.Text = ""
	round(button)
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = UiStyle.Colors.Ink
	stroke.Thickness = UiStyle.Outline.Ui
	stroke.Parent = button

	local face = Instance.new("Frame")
	face.Name = "Face"
	face.Active = false
	face.BackgroundColor3 = color
	face.Size = UDim2.new(1, 0, 1, -LIP)
	round(face)
	local sign = SIGNS[text]
	if sign then
		local picture = Instance.new("ImageLabel")
		picture.Name = "Sign"
		picture.Active = false
		picture.BackgroundTransparency = 1
		picture.Image = sign.image
		picture.Size = UDim2.fromScale(1, 1)
		picture.Parent = face
		local word = Instance.new("TextLabel")
		word.Name = "Word"
		word.Active = false
		word.AnchorPoint = Vector2.new(0.5, 0.5)
		word.BackgroundTransparency = 1
		word.FontFace = UiStyle.Font
		word.Position = UDim2.fromScale(0.5, sign.middle)
		word.Rotation = sign.tilt
		word.Size = UDim2.fromScale(1, sign.height)
		word.Text = text
		word.TextColor3 = UiStyle.Colors.Ink
		word.TextScaled = true
		local padding = Instance.new("UIPadding")
		padding.PaddingLeft, padding.PaddingRight = UDim.new(0.03, 0), UDim.new(0.03, 0) -- DODGE at 14 px just fits 48 px
		padding.Parent = word
		local limit = Instance.new("UITextSizeConstraint")
		limit.MinTextSize = UiStyle.MinText
		limit.Parent = word
		word.Parent = face
	end
	face.Parent = button

	-- The face follows the last finger that pressed it, even when that finger slides off (dragging FIRE to aim).
	-- A new press always takes over, so a lift the game never heard of can't leave the face stuck down.
	local finger: InputObject? = nil
	local function press(input: InputObject?)
		finger = input
		face.Position = UDim2.fromOffset(0, if input then LIP - 1 else 0)
		face.BackgroundColor3 = if input then color:Lerp(UiStyle.Colors.Ink, 0.15) else color
	end
	button.InputBegan:Connect(function(input: InputObject)
		if TouchControls.isPress(input.UserInputType, input.UserInputState) then
			press(input)
		end
	end)
	UserInputService.TouchEnded:Connect(function(input: InputObject)
		if input == finger then
			press(nil)
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		press(nil) -- TouchEnded never comes for a finger that was down then
	end)
	button.Parent = parent
	return button
end

-- The swap button's face: the other weapon inside two curved arrows. Returns a function that shows a weapon.
local function swapFace(button: TextButton): (id: string) -> ()
	local face = button:FindFirstChild("Face") :: Frame
	local ring = Instance.new("Frame")
	ring.Name = "Arrows"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.BackgroundTransparency = 1
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromScale(ARROW_RING, ARROW_RING)
	ring.SizeConstraint = Enum.SizeConstraint.RelativeYY -- a circle: the face is less tall than wide
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = ring
	local line = Instance.new("UIStroke")
	line.Color = UiStyle.Colors.Text
	line.Thickness = 2
	line.Parent = ring
	-- One ring with its left and right sides see-through: an arc over the weapon and one under it.
	local gap = Instance.new("UIGradient")
	gap.Rotation = 90
	gap.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.24, 0),
		NumberSequenceKeypoint.new(0.25, 1),
		NumberSequenceKeypoint.new(0.75, 1),
		NumberSequenceKeypoint.new(0.76, 0),
		NumberSequenceKeypoint.new(1, 0),
	})
	gap.Parent = line
	for _, side in { 1, -1 } do -- the arcs end 30 degrees above and below the middle, pointing clockwise
		local head = Instance.new("TextLabel")
		head.Name = "Head"
		head.AnchorPoint = Vector2.new(0.5, 0.5)
		head.BackgroundTransparency = 1
		head.FontFace = UiStyle.Font
		head.Position = UDim2.fromScale(0.5 + side * 0.433, 0.5 - side * 0.25)
		head.Rotation = if side > 0 then 60 else 240
		head.Size = UDim2.fromScale(0.36, 0.36)
		head.Text = ">"
		head.TextColor3 = UiStyle.Colors.Text
		head.TextScaled = true
		head.Parent = ring
	end
	ring.Parent = face
	local pictures: { [string]: ViewportFrame } = {}
	for _, id in WeaponConfig.Order do
		local picture = WeaponPicture.new(id, face)
		picture.AnchorPoint = Vector2.new(0.5, 0.5)
		picture.Position = UDim2.fromScale(0.5, 0.5)
		picture.Size = UDim2.fromScale(0.7, 0.4)
		pictures[id] = picture
	end
	return function(shown: string)
		for id, picture in pictures do
			picture.Visible = id == shown
		end
	end
end

-- The aim button shows only with a weapon that zooms, the Noodle Sniper (#313), and only while you are up: the scope
-- ignores a knocked out player, so the button would show a zoom that isn't there.
function TouchControls.canZoom(weaponId: any, humanoid: Humanoid?): boolean
	local stats = WeaponConfig.Weapons[weaponId or ""]
	return stats ~= nil and stats.scopeFieldOfView ~= nil and humanoid ~= nil and humanoid.Health > 0
end

-- Tap to zoom in, tap again to zoom out. Returns the tap, and the way out for whatever else ends a zoom. The way out
-- says nothing unless a tap zoomed in: a lift would also cut a right mouse button that holds the zoom on PC.
-- `seen`: whether you look through the scope now. It drops out by itself after a shot and in a reload (#312), and a tap
-- then means "back in", not "out".
function TouchControls.toggle(set: (on: boolean) -> (), seen: (() -> boolean)?): (() -> (), () -> ())
	local on = false
	return function()
		on = not on or (seen ~= nil and not seen())
		set(on)
	end, function()
		if on then
			on = false
			set(false)
		end
	end
end

-- The aim button's face: the scope seen from the front. Two arrows: tap to zoom in. A minus and a white ring:
-- zoomed, tap to go back. Returns a function that shows either.
function TouchControls.aimFace(button: TextButton): (zoomed: boolean) -> ()
	local face = button:FindFirstChild("Face") :: Frame
	local function part(name: string, parent: Instance, size: UDim2, color: Color3?): Frame
		local object = Instance.new("Frame")
		object.Name = name
		object.AnchorPoint = Vector2.new(0.5, 0.5)
		object.BackgroundColor3 = color or UiStyle.Colors.Text
		object.BackgroundTransparency = if color then 0 else 1
		object.BorderSizePixel = 0
		object.Position = UDim2.fromScale(0.5, 0.5)
		object.Size = size
		round(object)
		object.Parent = parent
		return object
	end
	local function outline(object: Frame, color: Color3)
		local stroke = Instance.new("UIStroke")
		stroke.Color = color
		stroke.Thickness = AIM_LINE
		stroke.Parent = object
	end
	local white = UiStyle.Colors.Text
	local ring = part("Ring", face, UDim2.new(1, -2 * AIM_LINE, 1, -2 * AIM_LINE))
	outline(ring, white)
	local scope = part("Scope", face, UDim2.fromScale(0.69, 0.69), white)
	scope.SizeConstraint = Enum.SizeConstraint.RelativeYY -- a circle: the face is less tall than wide
	outline(scope, UiStyle.Colors.Ink)
	local scale = Instance.new("UIScale")
	scale.Parent = scope
	local glass = part("Glass", scope, UDim2.fromScale(0.86, 0.86), AIM_GLASS)
	local arrows = part("Arrows", glass, UDim2.fromScale(1, 1))
	for _, side in { 1, -1 } do -- up right, then down left: a shaft and two edges each
		for _, bar in { { 0.16, -0.16, -45 }, { 0.14, -0.26, 0 }, { 0.26, -0.14, 90 } } do
			local line = part("Line", arrows, UDim2.fromScale(0.35, 0.12), white)
			line.Position = UDim2.fromScale(0.5 + side * bar[1], 0.5 + side * bar[2])
			line.Rotation = bar[3]
		end
	end
	local minus = part("Minus", glass, UDim2.fromScale(0.63, 0.16), white)
	minus.Visible, ring.Visible = false, false

	return function(zoomed: boolean)
		arrows.Visible, minus.Visible, ring.Visible = not zoomed, zoomed, zoomed
		local rest = if zoomed then 0.92 else 1
		if GuiService.ReducedMotionEnabled then
			scale.Scale = rest
		else
			scale.Scale = 0.82
			TweenService:Create(scale, AIM_POP, { Scale = rest }):Play()
		end
	end
end

-- The dodge charges you have left, under the word on the DODGE button. With none left the face lets its dark lip through.
function TouchControls.showCharges(button: TextButton, player: Instance)
	local face = button:FindFirstChild("Face") :: Frame
	local pips = DodgePips.new(face, player) -- on the face, so they sink with it
	pips.AnchorPoint = Vector2.new(0.5, 0.5)
	pips.Position = UDim2.fromScale(0.5, 0.8) -- under the word; the button's art leaves this place free
	local function dim()
		face.BackgroundTransparency = if player:GetAttribute("DodgeCharges") == 0 then SPENT else 0
	end
	player:GetAttributeChangedSignal("DodgeCharges"):Connect(dim)
	dim()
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
		Swap = TouchControls.roundButton("Swap", pad, "", colors.PanelLight),
		Aim = TouchControls.roundButton("Aim", pad, "", UiStyle.World.SkyTable),
	}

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
	TouchControls.showCharges(buttons.Dodge :: TextButton, player)

	-- Swap presses NextWeapon, the same action as gamepad Y, while the finger that landed on it stays down.
	local swap = buttons.Swap :: TextButton
	local showSwap = swapFace(swap)
	local function refreshSwap()
		local held = player:GetAttribute("Weapon")
		local list =
			WeaponSlots.list(player:GetAttribute("CardWeapon"), Workspace:GetAttribute("AllWeaponsHeld") == true)
		local other = if typeof(held) == "string" then WeaponBarModel.swapTo(held, list) else nil
		swap.Visible = other ~= nil
		if other then
			showSwap(other)
		end
	end
	for _, attribute in { "Weapon", "CardWeapon" } do
		player:GetAttributeChangedSignal(attribute):Connect(refreshSwap)
	end
	Workspace:GetAttributeChangedSignal("AllWeaponsHeld"):Connect(refreshSwap)
	refreshSwap()
	local swapPress = Instance.new("InputBinding")
	swapPress.Name = "TouchSwap"
	swapPress.Type = Enum.InputBindingType.Scriptable
	swapPress.Parent = combat.NextWeapon
	local held: InputObject? = nil -- the finger on FIRE
	local swapFinger: InputObject? = nil
	local function letGoSwap()
		if swapFinger then
			swapFinger = nil
			swapPress:Fire(false)
		end
	end
	swap.InputBegan:Connect(function(input: InputObject)
		if not swapFinger and TouchControls.isPress(input.UserInputType, input.UserInputState, input == held) then
			swapFinger = input
			swapPress:Fire(true)
		end
	end)
	UserInputService.TouchEnded:Connect(function(input: InputObject)
		if input == swapFinger then
			letGoSwap()
		end
	end)
	UserInputService.WindowFocusReleased:Connect(letGoSwap)

	-- Aim presses Scope, the action the sniper's zoom already follows (BlasterController).
	local aim = buttons.Aim :: TextButton
	local showZoom = TouchControls.aimFace(aim)
	local scopePress = Instance.new("InputBinding")
	scopePress.Name = "TouchAim"
	scopePress.Type = Enum.InputBindingType.Scriptable
	scopePress.Parent = combat.Scope
	local tapAim, zoomOut = TouchControls.toggle(function(on: boolean)
		scopePress:Fire(false) -- first on the way in too: a lift sent while the controls were off may be lost
		if on then
			scopePress:Fire(true)
		end
		showZoom(on)
	end, Scope.isUp)
	aim.InputBegan:Connect(function(input: InputObject)
		if TouchControls.isPress(input.UserInputType, input.UserInputState, input == held) then
			tapAim()
		end
	end)
	-- No finger holds the zoom, so everything that ends it has to say so: a swap, a knockout, a round's start and end.
	local function refreshAim()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		aim.Visible = TouchControls.canZoom(player:GetAttribute("Weapon"), humanoid)
		zoomOut()
	end
	player:GetAttributeChangedSignal("Weapon"):Connect(refreshAim)
	player:GetPropertyChangedSignal("Character"):Connect(refreshAim) -- leaving a match takes your body, not your weapon
	refreshAim()
	player:GetAttributeChangedSignal("InRound"):Connect(zoomOut)
	local function watchBody(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10)
		refreshAim()
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.Died:Connect(refreshAim)
		end
	end
	player.CharacterAdded:Connect(watchBody)
	if player.Character then
		task.spawn(watchBody, player.Character)
	end
	UserInputService.WindowFocusReleased:Connect(zoomOut)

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
		zoomOut()
	end)

	-- Drag to aim while holding fire: the finger that pressed fire turns the camera as it slides.
	local fire = buttons.Fire :: GuiButton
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
		TouchControls.showFor(gui, UserInputService.PreferredInput, TouchControls.idle(player, playerGui))
		zoomOut()
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(showForDevice)
	player:GetAttributeChangedSignal("Spectating"):Connect(showForDevice)
	task.spawn(function()
		local draft = playerGui:WaitForChild("Draft") :: ScreenGui
		draft:GetPropertyChangedSignal("Enabled"):Connect(showForDevice)
	end)
	showForDevice()
	hideDefaultJump(playerGui, onTouch)

	gui.Parent = playerGui
	place()
end

return TouchControls
