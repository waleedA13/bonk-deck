--!strict
-- The weapon strip (#82), Rivals-style, bottom right while the weapon is in your hands:
--   the ammo count big with the magazine size small beside it and the weapon's name under it, then one slot per
--   held weapon (WeaponPicture, the real model side on) with its number key. #177: only held weapons show (the
--   starter pistol, the weapon card's weapon, all three in the Practice Range).
-- The look (#178, agreed 2026-12-22): the held slot is bigger, cream and lit with a yellow key; the others are blue
-- and faded; slot 2 is a dashed outline until a weapon card fills it. That card then flies into the slot, which
-- settles; with Reduced Motion the slot changes at once.
-- On touch (#304) the slots start right of Roblox's thumbstick, so the strip ends before the hand on the gun; the name
-- doesn't show, and three weapons draw smaller. The ammo is in a box above them, and a tap on it reloads (#347,
-- ReloadBox). A tap on a weapon picks it, through an InputBinding with its UIButton on CombatInput's Weapon action (the
-- #18 pattern); no number keys there. While you look through the scope the box is beside it and the slots go (#312).
-- Your dodge charges sit above the ammo (#23), except on touch, where they are on the DODGE button.
-- Shows and hides with the first-person weapon (Viewmodel.isShown). Logic and its spec: WeaponBarModel.

local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Cards = require(ReplicatedStorage.Shared.Cards)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local WeaponSlots = require(ReplicatedStorage.Shared.Weapons.WeaponSlots)
local CombatInput = require(script.Parent.Parent.Weapons.CombatInput)
local HudModel = require(script.Parent.HudModel)
local UiKit = require(script.Parent.UiKit)
local CardArt = require(script.Parent.CardIcons.CardArt)
local DodgePips = require(script.Parent.DodgePips)
local ReloadBox = require(script.Parent.ReloadBox)
local ScopedHud = require(script.Parent.ScopedHud)
local Viewmodel = require(script.Parent.Parent.vfx.Viewmodel.Viewmodel)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local WeaponBarModel = require(script.Parent.WeaponBarModel)
local WeaponPicture = require(script.Parent.WeaponPicture)

local Colors = UiStyle.Colors

local WeaponBar = {}

-- Design sizes (px at HUD scale 1, like HudModel.Sizes); text stays at UiStyle.MinText or more at MIN_SCALE.
WeaponBar.SIZE = Vector2.new(360, 92)
WeaponBar.TEXT = table.freeze({ Count = 46, Mag = 19, Name = 19 })
local FADED = 0.4 -- transparency of a weapon you can swap to
local RADIUS = 10
local DASH, DASH_THICK, DASH_STEP = 9, 3, 15 -- the empty slot's outline
-- The card that flies into slot 2, and where it starts from the slot's middle: up and left, where your cards are.
local CARD_SIZE = Vector2.new(48, 66)
local CARD_FROM = Vector2.new(-150, -70)
local FLY = TweenInfo.new(WeaponBarModel.FLY_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local SETTLE = TweenInfo.new(WeaponBarModel.SETTLE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local SETTLE_FROM = 1.15

type SlotView = {
	button: TextButton,
	face: Frame,
	settle: UIScale,
	viewport: ViewportFrame,
	key: TextLabel,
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

local function rounded(object: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = object
end

local function slotView(id: string, order: number, parent: Instance): SlotView
	local button = Instance.new("TextButton")
	button.Name = id
	button.Text = ""
	button.AutoButtonColor = false
	button.BackgroundTransparency = 1
	button.LayoutOrder = order
	button.Parent = parent
	local face = empty("Face", button)
	face.AnchorPoint = Vector2.new(0.5, 0.5)
	rounded(face, RADIUS)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Colors.Ink
	stroke.Thickness = UiStyle.Outline.Ui
	stroke.Parent = face
	local settle = Instance.new("UIScale")
	settle.Parent = face
	local viewport = WeaponPicture.new(id, face)
	viewport.AnchorPoint = Vector2.new(0.5, 0.5)
	viewport.Position = UDim2.fromScale(0.5, 0.5)
	local key = UiKit.number("Key", button, WeaponBarModel.KEY_TEXT)
	key.AnchorPoint = Vector2.new(0.5, 1)
	key.Position = UDim2.fromScale(0.5, 1)
	key.Size = UDim2.new(1, 0, 0, WeaponBarModel.KEY_TEXT)
	key.Text = tostring(order)
	local tap = Instance.new("InputBinding")
	tap.Name = "WeaponBarTap"
	tap.UIButton = button
	return { button = button, face = face, settle = settle, viewport = viewport, key = key, tap = tap }
end

-- Slot 2 before a weapon card (#178): a dashed outline with a faint card in it. Not a button: there is nothing to pick.
local function emptyView(parent: Instance): Frame
	local size = WeaponBarModel.SLOT
	local view = empty("Empty", parent)
	view.LayoutOrder = #WeaponConfig.Order + 1
	local face = empty("Face", view)
	face.Size = UDim2.fromOffset(size.X, size.Y)
	local function dash(x: number, y: number, w: number, h: number)
		local mark = empty("Dash", face)
		mark.BackgroundColor3 = Colors.Text
		mark.BackgroundTransparency = 0.35
		mark.AnchorPoint = Vector2.new(0.5, 0.5)
		mark.Position = UDim2.fromOffset(x, y)
		mark.Size = UDim2.fromOffset(w, h)
	end
	for _, across in { true, false } do
		local length = if across then size.X else size.Y
		local count = math.floor(length / DASH_STEP)
		for i = 1, count do
			local at = length * (i - 0.5) / count
			if across then
				dash(at, 0, DASH, DASH_THICK)
				dash(at, size.Y, DASH, DASH_THICK)
			else
				dash(0, at, DASH_THICK, DASH)
				dash(size.X, at, DASH_THICK, DASH)
			end
		end
	end
	local card = empty("Card", face)
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromOffset(22, 30)
	card.Rotation = 8
	card.BackgroundColor3 = Colors.Text
	card.BackgroundTransparency = 0.65
	rounded(card, 4)
	return view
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
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local root = empty("Root", gui)
	local scale = Instance.new("UIScale")
	scale.Parent = root

	local strip = empty("Strip", root)
	strip.AnchorPoint = Vector2.new(1, 1)
	-- Rivals' soft backing: ink fading in from the left, so the white text reads on any wall. Not on touch: the reload
	-- box is dark itself, and this would stand out behind it as a square.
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
	slotsFrame.Position = UDim2.new(1, -6, 1, -WeaponBarModel.BOTTOM)
	slotsFrame.AutomaticSize = Enum.AutomaticSize.X
	slotsFrame.Size = UDim2.fromOffset(0, WeaponBar.SIZE.Y)
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Right
	list.VerticalAlignment = Enum.VerticalAlignment.Bottom
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = slotsFrame

	local actions = CombatInput.get() :: any
	local views: { [string]: SlotView } = {}
	for i, slot in WeaponBarModel.slots(nil, {}) do
		views[slot.id] = slotView(slot.id, i, slotsFrame)
	end
	local emptySlot = emptyView(slotsFrame)
	local flying: string? = nil -- the weapon whose card is on its way: its slot still looks empty
	local seen = "" -- the card weapon the bar last showed

	-- Count, magazine size and name, right-aligned against the slots. On touch the reload box takes their place.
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
	local dodge = UiKit.number("Dodge", info, WeaponBar.TEXT.Name)
	dodge.AnchorPoint = Vector2.new(1, 1)
	dodge.Size = UDim2.fromOffset(80, WeaponBar.TEXT.Name)
	dodge.Text = "DODGE"
	dodge.TextXAlignment = Enum.TextXAlignment.Right
	local pips = DodgePips.new(dodge, player)
	pips.AnchorPoint = Vector2.new(0, 0.5)
	pips.Position = UDim2.new(1, 8, 0.5, 0)
	dodge.Position = UDim2.new(1, -pips.Size.X.Offset - 8, 0, -6)
	local reload = ReloadBox.new(strip, player, actions.Reload)
	reload.AnchorPoint = Vector2.new(0, 1)
	local scoped = false -- you look through the scope on touch (ScopedHud)
	local curseSpot = empty("CurseSpot", count) -- CurseFx hangs your own Butter Fingers icon here

	-- The strip and the info block, around the slots however wide they are.
	local function place()
		local slots = slotsFrame.AbsoluteSize.X / scale.Scale
		local margin = HudModel.Sizes.Margin
		if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
			strip.Size = UDim2.fromOffset(slots + 12, WeaponBarModel.TOUCH_HEIGHT)
			strip.Position = UDim2.new(WeaponBarModel.TOUCH_LEFT, slots + 6, 1, -margin)
		else
			strip.Size = UDim2.fromOffset(WeaponBar.SIZE.X, WeaponBar.SIZE.Y)
			strip.Position = UDim2.new(1, -margin, 1, -margin)
			info.Position = UDim2.new(1, -slots - 14, 1, -2)
		end
	end

	local function refresh()
		local input = UserInputService.PreferredInput
		list.Padding = UDim.new(0, WeaponBarModel.gap(input))
		local held = player:GetAttribute("Weapon")
		local heldId = if typeof(held) == "string" then held else nil
		local heldList =
			WeaponSlots.list(player:GetAttribute("CardWeapon"), Workspace:GetAttribute("AllWeaponsHeld") == true)
		local small = WeaponBarModel.small(input, heldList)
		for _, slot in WeaponBarModel.slots(heldId, heldList) do
			local view = views[slot.id]
			local shown = slot.shown and slot.id ~= flying
			view.button.Visible = shown
			view.key.Text = slot.key
			view.tap.Parent = if shown then actions["Weapon" .. slot.key] else nil
			local size = WeaponBarModel.slotSize(slot.held, small)
			local tapSize = WeaponBarModel.tapSize(slot.held, small, input)
			view.button.Size = UDim2.fromOffset(tapSize.X, tapSize.Y)
			view.face.Size = UDim2.fromOffset(size.X, size.Y)
			view.face.Position =
				UDim2.fromOffset(tapSize.X / 2, WeaponBarModel.drop(slot.held, small, input) + size.Y / 2)
			view.face.BackgroundColor3 = if slot.held then UiStyle.World.RubberYellow else UiStyle.World.SlateCheck
			view.face.BackgroundTransparency = if slot.held then 0 else FADED
			local height = WeaponBarModel.pictureHeight(size, WeaponPicture.ASPECT)
			view.viewport.Size = UDim2.fromScale(0.88, 0.88 * height)
			view.viewport.ImageTransparency = if slot.held then 0 else FADED
			view.key.TextColor3 = if slot.held then Colors.Action else Colors.Text
			view.button.Active = shown
		end
		emptySlot.Size = UDim2.fromOffset(WeaponBarModel.SLOT.X, WeaponBarModel.tapSize(false, false, input).Y)
		local emptyFace = emptySlot:FindFirstChild("Face") :: Frame
		emptyFace.Position = UDim2.fromOffset(0, WeaponBarModel.drop(false, false, input))
		emptySlot.Visible = flying ~= nil or WeaponBarModel.emptySlot(heldList)
		local ammo, magSize = player:GetAttribute("Ammo"), player:GetAttribute("MagSize")
		local countText, magText = WeaponBarModel.ammo(ammo, magSize)
		count.Text = countText
		count.TextColor3 = if WeaponBarModel.lowAmmo(ammo, magSize) then Colors.Danger else Colors.Text
		mag.Text = magText
		name.Text = WeaponBarModel.name(heldId)
		place()
	end

	-- The weapon card flies into the empty slot, then the weapon shows and settles. Each arrival checks it is still
	-- the one on its way, so a quick second card never leaves the slot empty.
	local function flyIn(weaponId: string)
		flying = weaponId
		refresh()
		RunService.Heartbeat:Wait() -- the empty slot has its place after this frame's layout
		local slot = emptySlot:FindFirstChild("Face") :: Frame
		local s = scale.Scale
		local target = (slot.AbsolutePosition + slot.AbsoluteSize / 2 - strip.AbsolutePosition) / s
		local cardInfo = HudModel.cardInfo(weaponId, Cards.get(weaponId), 1) -- a weapon card has its weapon's id
		local card = UiKit.card("FlyingCard", strip, cardInfo, { compact = true })
		CardArt.apply(card:FindFirstChild("ArtWindow") :: GuiObject, weaponId)
		card.AnchorPoint = Vector2.new(0.5, 0.5)
		card.Size = UDim2.fromOffset(CARD_SIZE.X, CARD_SIZE.Y)
		card.Position = UDim2.fromOffset(target.X + CARD_FROM.X, target.Y + CARD_FROM.Y)
		card.Rotation = -25
		TweenService:Create(card, FLY, { Position = UDim2.fromOffset(target.X, target.Y), Rotation = 8 }):Play()
		task.wait(WeaponBarModel.FLY_SECONDS)
		card:Destroy()
		if flying ~= weaponId then
			return
		end
		flying = nil
		refresh()
		local settle = views[weaponId].settle
		settle.Scale = SETTLE_FROM
		TweenService:Create(settle, SETTLE, { Scale = 1 }):Play()
	end

	-- Call while the bar shows: flies in a card weapon it has not shown yet.
	local function checkArrival()
		if not gui.Enabled then
			return
		end
		local fly
		fly, seen = WeaponBarModel.arrival(
			seen,
			player:GetAttribute("CardWeapon"),
			Workspace:GetAttribute("AllWeaponsHeld") == true
		)
		if seen == "" then
			flying = nil -- the slot emptied with its card on the way
			refresh()
		end
		if fly and not GuiService.ReducedMotionEnabled then
			task.spawn(flyIn, fly)
		end
	end

	local function fit()
		local s = HudModel.scale(gui.AbsoluteSize)
		scale.Scale = s
		root.Size = UDim2.fromScale(1 / s, 1 / s)
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		reload.Visible = touch
		info.Visible = not touch
		backing.Visible = not touch
		curseSpot.Parent = if touch then reload else count
		curseSpot.Position = WeaponBarModel.curseSpot(touch, scoped)
		slotsFrame.Visible = not scoped
		if scoped then
			local corner = WeaponBarModel.scopedReload(gui.AbsoluteSize) / s
			reload.Position = UDim2.fromOffset(corner.X, corner.Y)
			reload.Parent = root
		else
			reload.Position = UDim2.new(0, 6 + WeaponBarModel.RELOAD_LEFT, 1, -WeaponBarModel.RELOAD_UP) -- the slots start at 6
			reload.Parent = strip
		end
		-- With the HUD. On touch under the mark of a hit from behind (HitSide, 3), which points down over the box.
		gui.DisplayOrder = if touch then 2 else 10
		local keys = WeaponBarModel.showsKeys(UserInputService.PreferredInput)
		for _, view in views do
			view.key.Visible = keys
		end
		refresh()
	end

	for _, attribute in { "Weapon", "CardWeapon", "Ammo", "MagSize" } do
		player:GetAttributeChangedSignal(attribute):Connect(refresh)
	end
	Workspace:GetAttributeChangedSignal("AllWeaponsHeld"):Connect(refresh)
	player:GetAttributeChangedSignal("CardWeapon"):Connect(checkArrival)
	slotsFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(refresh)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(fit)
	fit()
	ScopedHud.watch(function(on)
		scoped = on
		fit()
	end)

	-- Shows exactly when the first-person weapon does (dead, ragdolled, spectating, draft, menus: hidden).
	RunService.Heartbeat:Connect(function()
		local on = Viewmodel.isShown()
		if gui.Enabled ~= on then
			gui.Enabled = on
			checkArrival()
		end
	end)
end

return WeaponBar
