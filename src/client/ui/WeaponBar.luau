--!strict
-- The weapon strip (#82), Rivals-style, bottom right while the weapon is in your hands:
--   the ammo count big with the magazine size small beside it and the weapon's name under it, then one slot per
--   held weapon (a side-on picture of the real model in a ViewportFrame) with its number key. The held weapon is
--   bigger and lit with a yellow key; the others are dimmer. #177: only held weapons show (the starter pistol, the
--   weapon card's weapon, all three in the Practice Range); #178 restyles the bar.
-- On touch the strip sits left of #18's jump button (where the HUD's ammo used to be) and a tap on a weapon picks
-- it, through an InputBinding with its UIButton on CombatInput's Weapon action (the #18 pattern).
-- Shows and hides with the first-person weapon (Viewmodel.isShown). Logic and its spec: WeaponBarModel.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local WeaponSlots = require(ReplicatedStorage.Shared.Weapons.WeaponSlots)
local CombatInput = require(script.Parent.Parent.Weapons.CombatInput)
local HudModel = require(script.Parent.HudModel)
local TouchLayout = require(script.Parent.Parent.Input.TouchLayout)
local UiKit = require(script.Parent.UiKit)
local StandInPistol = require(script.Parent.Parent.Weapons.StandInPistol)
local Viewmodel = require(script.Parent.Parent.vfx.Viewmodel.Viewmodel)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local WeaponBarModel = require(script.Parent.WeaponBarModel)

local Colors = UiStyle.Colors

local WeaponBar = {}

-- Design sizes (px at HUD scale 1, like HudModel.Sizes); text stays at UiStyle.MinText or more at MIN_SCALE.
WeaponBar.SIZE = Vector2.new(360, 92)
WeaponBar.HELD_ICON = Vector2.new(96, 54)
WeaponBar.ICON = Vector2.new(74, 42)
WeaponBar.TEXT = table.freeze({ Count = 46, Mag = 19, Name = 19, Key = 19 })
local DIM = Color3.fromRGB(150, 150, 166) -- a weapon you can swap to
local ICON_FOV = 20 -- narrow, so the side view looks flat like a sticker

type SlotView = {
	button: TextButton,
	viewport: ViewportFrame,
	key: TextLabel,
	lock: Frame,
	tap: InputBinding, -- the tap on touch, moved to the Weapon<key> action of the slot the weapon is in
}

local function empty(name: string, parent: Instance): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Parent = parent
	return frame
end

-- A side-on picture of the weapon's real model, barrel to the left. Drawn once; the ViewportFrame only redraws
-- when its contents change.
local function picture(id: string, parent: Instance): ViewportFrame
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "Picture"
	viewport.BackgroundTransparency = 1
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.Ambient = Color3.fromRGB(190, 190, 200)
	viewport.LightColor = Color3.new(1, 1, 1)
	viewport.LightDirection = Vector3.new(0.4, -1, -0.6)
	viewport.Parent = parent
	local folder = ReplicatedStorage:FindFirstChild("Weapons")
	local source = folder and folder:FindFirstChild(id)
	local model: Model
	if source and source:IsA("Model") then
		model = source:Clone()
	elseif id == WeaponConfig.DefaultWeaponId then
		model = StandInPistol.model() -- #177: until #176's pistol is in ReplicatedStorage.Weapons
	else
		return viewport
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BaseScript") then
			d:Destroy()
		end
	end
	model.Parent = viewport
	local box, size = model:GetBoundingBox()
	local camera = Instance.new("Camera")
	camera.FieldOfView = ICON_FOV
	local aspect = WeaponBar.HELD_ICON.X / WeaponBar.HELD_ICON.Y
	local half = math.max(size.Y / 2, size.Z / 2 / aspect) * 1.08
	local distance = half / math.tan(math.rad(ICON_FOV / 2)) + size.X / 2
	-- From the weapon's left (-X) looking right: its barrel (-Z) points left on screen, like Rivals' icons.
	camera.CFrame = CFrame.lookAt((box * CFrame.new(-distance, 0, 0)).Position, box.Position, box.UpVector)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	return viewport
end

local function lockIcon(parent: Instance): Frame
	local lock = empty("Lock", parent)
	lock.AnchorPoint = Vector2.new(1, 0)
	lock.Position = UDim2.new(1, -2, 0, 2)
	lock.Size = UDim2.fromOffset(22, 24)
	local shackle = empty("Shackle", lock)
	shackle.AnchorPoint = Vector2.new(0.5, 0)
	shackle.Position = UDim2.fromScale(0.5, 0)
	shackle.Size = UDim2.fromOffset(12, 16)
	local ring = Instance.new("UICorner")
	ring.CornerRadius = UDim.new(0.5, 0)
	ring.Parent = shackle
	local ringStroke = Instance.new("UIStroke")
	ringStroke.Color = Colors.Text
	ringStroke.Thickness = 3
	ringStroke.Parent = shackle
	local body = empty("Body", lock)
	body.AnchorPoint = Vector2.new(0, 1)
	body.Position = UDim2.fromScale(0, 1)
	body.Size = UDim2.fromOffset(22, 15)
	body.BackgroundTransparency = 0
	body.BackgroundColor3 = Colors.Text
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = body
	local bodyStroke = Instance.new("UIStroke")
	bodyStroke.Color = Colors.Ink
	bodyStroke.Thickness = UiStyle.Outline.TextStroke
	bodyStroke.Parent = body
	return lock
end

local function slotView(id: string, order: number, parent: Instance): SlotView
	local button = Instance.new("TextButton")
	button.Name = id
	button.Text = ""
	button.AutoButtonColor = false
	button.BackgroundTransparency = 1
	button.LayoutOrder = order
	button.Size = UDim2.fromOffset(WeaponBar.ICON.X, WeaponBar.SIZE.Y)
	button.Parent = parent
	local frame = empty("Icon", button)
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Position = UDim2.new(0.5, 0, 1, -WeaponBar.TEXT.Key - 2)
	local viewport = picture(id, frame)
	local key = UiKit.number("Key", button, WeaponBar.TEXT.Key)
	key.AnchorPoint = Vector2.new(0.5, 1)
	key.Position = UDim2.fromScale(0.5, 1)
	key.Size = UDim2.new(1, 0, 0, WeaponBar.TEXT.Key)
	key.Text = tostring(order)
	local lock = lockIcon(frame)
	lock.Visible = false
	local tap = Instance.new("InputBinding")
	tap.Name = "WeaponBarTap"
	tap.UIButton = button
	return { button = button, viewport = viewport, key = key, lock = lock, tap = tap }
end

local started = false

-- Builds the strip under the local player's PlayerGui and keeps it current. Call once from the client entry point.
function WeaponBar.start()
	if started then
		return
	end
	started = true
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "WeaponBar"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 10 -- with the HUD
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local root = empty("Root", gui)
	local scale = Instance.new("UIScale")
	scale.Parent = root

	local strip = empty("Strip", root)
	strip.AnchorPoint = Vector2.new(1, 1)
	strip.Size = UDim2.fromOffset(WeaponBar.SIZE.X, WeaponBar.SIZE.Y)
	-- Rivals' soft backing: ink fading in from the left, so the white text reads on any wall.
	local backing = empty("Backing", strip)
	backing.Size = UDim2.fromScale(1, 1)
	backing.BackgroundTransparency = 0
	backing.BackgroundColor3 = Colors.Ink
	local fade = Instance.new("UIGradient")
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.4, 0.45),
		NumberSequenceKeypoint.new(1, 0.4),
	})
	fade.Parent = backing

	local slotsFrame = empty("Slots", strip)
	slotsFrame.AnchorPoint = Vector2.new(1, 1)
	slotsFrame.Position = UDim2.new(1, -6, 1, -2)
	slotsFrame.AutomaticSize = Enum.AutomaticSize.X
	slotsFrame.Size = UDim2.fromOffset(0, WeaponBar.SIZE.Y)
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Right
	list.VerticalAlignment = Enum.VerticalAlignment.Bottom
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 8)
	list.Parent = slotsFrame

	local actions = CombatInput.get() :: any
	local views: { [string]: SlotView } = {}
	for i, slot in WeaponBarModel.slots(nil, {}) do
		views[slot.id] = slotView(slot.id, i, slotsFrame)
	end

	-- Count, magazine size and name, right-aligned against the slots.
	local info = empty("Info", strip)
	info.AnchorPoint = Vector2.new(1, 1)
	info.Size = UDim2.fromOffset(170, WeaponBar.SIZE.Y)
	local count = UiKit.number("Count", info, WeaponBar.TEXT.Count)
	count.AnchorPoint = Vector2.new(1, 1)
	count.Position = UDim2.new(1, -30, 1, -WeaponBar.TEXT.Name - 2)
	count.Size = UDim2.fromOffset(120, WeaponBar.TEXT.Count)
	count.TextXAlignment = Enum.TextXAlignment.Right
	local mag = UiKit.number("Mag", info, WeaponBar.TEXT.Mag)
	mag.AnchorPoint = Vector2.new(1, 1)
	mag.Position = UDim2.new(1, 0, 1, -WeaponBar.TEXT.Name - WeaponBar.TEXT.Count + 10)
	mag.Size = UDim2.fromOffset(28, WeaponBar.TEXT.Mag)
	mag.TextXAlignment = Enum.TextXAlignment.Left
	mag.TextColor3 = Colors.DisabledText
	local name = UiKit.number("Name", info, WeaponBar.TEXT.Name)
	name.AnchorPoint = Vector2.new(1, 1)
	name.Position = UDim2.fromScale(1, 1)
	name.Size = UDim2.fromOffset(260, WeaponBar.TEXT.Name)
	name.TextXAlignment = Enum.TextXAlignment.Right

	local function refresh()
		local held = player:GetAttribute("Weapon")
		local heldId = if typeof(held) == "string" then held else nil
		local heldList =
			WeaponSlots.list(player:GetAttribute("CardWeapon"), Workspace:GetAttribute("AllWeaponsHeld") == true)
		for _, slot in WeaponBarModel.slots(heldId, heldList) do
			local view = views[slot.id]
			view.button.Visible = slot.shown
			view.key.Text = slot.key
			view.tap.Parent = if slot.shown then actions["Weapon" .. slot.key] else nil
			local size = if slot.held then WeaponBar.HELD_ICON else WeaponBar.ICON
			view.button.Size = UDim2.fromOffset(size.X, WeaponBar.SIZE.Y)
			local icon = view.viewport.Parent :: Frame
			icon.Size = UDim2.fromOffset(size.X, size.Y)
			view.viewport.ImageColor3 = if slot.held then Color3.new(1, 1, 1) else DIM
			view.key.TextColor3 = if slot.held then Colors.Action else Colors.Text
			view.lock.Visible = false
			view.button.Active = slot.shown
		end
		local ammo, magSize = player:GetAttribute("Ammo"), player:GetAttribute("MagSize")
		local countText, magText = WeaponBarModel.ammo(ammo, magSize)
		count.Text = countText
		count.TextColor3 = if WeaponBarModel.lowAmmo(ammo, magSize) then Colors.Danger else Colors.Text
		mag.Text = magText
		name.Text = WeaponBarModel.name(heldId)
		-- The info block sits just left of the slots, however wide they are.
		info.Position = UDim2.new(1, -slotsFrame.AbsoluteSize.X / scale.Scale - 14, 1, -2)
	end

	local function fit()
		local size = gui.AbsoluteSize
		local s = HudModel.scale(size)
		scale.Scale = s
		root.Size = UDim2.fromScale(1 / s, 1 / s)
		local m = HudModel.Sizes.Margin
		if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
			-- Left of the jump button, where the HUD's ammo sits on touch.
			local jump = TouchLayout.compute(size, { left = 0, top = 0, right = 0, bottom = 0 }).Jump
			local clearRight = size.X - (jump.center.X - jump.size / 2) + m * s
			strip.Position = UDim2.new(1, -clearRight / s, 1, -m)
		else
			strip.Position = UDim2.new(1, -m, 1, -m)
		end
		refresh()
	end

	for _, attribute in { "Weapon", "CardWeapon", "Ammo", "MagSize" } do
		player:GetAttributeChangedSignal(attribute):Connect(refresh)
	end
	Workspace:GetAttributeChangedSignal("AllWeaponsHeld"):Connect(refresh)
	slotsFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(refresh)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(fit)
	fit()

	-- Shows exactly when the first-person weapon does (dead, ragdolled, spectating, draft, menus: hidden).
	RunService.Heartbeat:Connect(function()
		local on = Viewmodel.isShown()
		if gui.Enabled ~= on then
			gui.Enabled = on
		end
	end)
end

return WeaponBar
