--!strict
-- The draft screen (#17), look approved by shakoifish-dotcom on 2026-12-13 (option B, comic): the offer cards
-- stand in a straight row on a dark band, a "PICK n" chip above, the timer bar below. Built from UiKit (the card
-- is UiKit.card, with a smaller art window so the effect line gets up to five lines, DraftModel). Every rule is
-- in DraftModel; this file only draws and animates.
-- Motion (phone budget: tweens on UIScale and Position only, no particles): cards slide up with a small
-- overshoot, staggered; they grow on hover and on touch or gamepad focus, press down while held, and the picked
-- card pops. Reduced Motion skips the slide and the pop.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Cards = require(ReplicatedStorage.Shared.Cards)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local UiKit = require(script.Parent.Parent.UiKit)
local DraftModel = require(script.Parent.DraftModel)
local CardArt = require(script.Parent.Parent.CardIcons.CardArt)

local DraftScreen = {}

local Colors = UiStyle.Colors

local SLIDE = TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local STAGGER = 0.06
local HOVER = TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local PRESS = TweenInfo.new(0.07, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local POP = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local HOVER_SCALE = 1.07
local PRESS_SCALE = 0.93
local POP_SCALE = 1.14
local WORDS = table.freeze({ pick = "PICK", curse = "CURSE" })

type Slot = { button: TextButton, scale: UIScale, card: Frame, stamp: TextLabel, shade: Frame, home: UDim2 }

export type Screen = {
	gui: ScreenGui,
	band: Frame,
	row: Frame,
	chip: TextLabel,
	bar: Frame,
	fill: Frame,
	seconds: TextLabel,
	slots: { Slot },
	draft: DraftModel.Draft?,
	shownSeconds: number?,
	reducedMotion: boolean,
	onPick: (slot: number) -> (),
}

local function frame(name: string, parent: Instance): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

local function corner(object: GuiObject, radius: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = object
end

local function inkBorder(object: GuiObject, thickness: number)
	local s = Instance.new("UIStroke")
	s.Color = Colors.Ink
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = object
end

function DraftScreen.new(parent: Instance, onPick: (slot: number) -> (), reducedMotion: boolean): Screen
	local gui = Instance.new("ScreenGui")
	gui.Name = "Draft"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 20 -- over the HUD (its card pop still shows after the draft closes)
	gui.Enabled = false

	-- Dims the match behind; oversized so it also covers the notch and the top bar outside the safe area.
	local dim = frame("Dim", gui)
	dim.AnchorPoint = Vector2.new(0.5, 0.5)
	dim.Position = UDim2.fromScale(0.5, 0.5)
	dim.Size = UDim2.new(1, 400, 1, 400)
	dim.BackgroundColor3 = Colors.Ink
	dim.BackgroundTransparency = 0.55

	local band = frame("Band", gui)
	band.AnchorPoint = Vector2.new(0.5, 0.5)
	band.Position = UDim2.fromScale(0.5, 0.5)
	band.Size = UDim2.new(1, 400, 0.8, 0)
	band.Rotation = -2
	band.BackgroundColor3 = Colors.Ink
	band.BackgroundTransparency = 0.35
	inkBorder(band, 5)

	local row = frame("Row", gui)
	row.BackgroundTransparency = 1
	row.AnchorPoint = Vector2.new(0.5, 0.5)
	row.Position = UDim2.fromScale(0.5, 0.5)

	local chip = UiKit.label("Chip", gui, 40)
	chip.AnchorPoint = Vector2.new(0.5, 0.5)
	chip.Position = UDim2.fromScale(0.5, 0.06)
	chip.Size = UDim2.fromOffset(170, 52)
	chip.Rotation = -3
	chip.BackgroundTransparency = 0
	chip.BackgroundColor3 = Colors.Action
	chip.TextColor3 = Colors.Ink
	corner(chip, UDim.new(0, 12))
	inkBorder(chip, UiStyle.Outline.Ui)
	local chipPad = Instance.new("UIPadding")
	chipPad.PaddingTop = UDim.new(0, 6)
	chipPad.PaddingBottom = UDim.new(0, 6)
	chipPad.Parent = chip
	local chipText = chip:FindFirstChildOfClass("UIStroke")
	if chipText and chipText.ApplyStrokeMode == Enum.ApplyStrokeMode.Contextual then
		chipText.Enabled = false -- ink text on yellow needs no text stroke
	end

	local bar = UiKit.panel("Timer", gui)
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Position = UDim2.fromScale(0.5, 0.95)
	bar.Size = UDim2.new(0.5, 0, 0, 18)
	bar.BackgroundTransparency = 0.1
	inkBorder(bar, UiStyle.Outline.Ui)
	bar.ClipsDescendants = true
	local fill = frame("Fill", bar)
	fill.BackgroundColor3 = Colors.Action
	fill.Size = UDim2.fromScale(1, 1)
	corner(fill, UiKit.RADIUS)
	local seconds = UiKit.number("Seconds", gui, 26)
	seconds.AnchorPoint = Vector2.new(0, 0.5)
	seconds.Position = UDim2.new(0.75, 12, 0.95, 0)
	seconds.Size = UDim2.fromOffset(40, 30)
	seconds.TextXAlignment = Enum.TextXAlignment.Left

	gui.Parent = parent
	return {
		gui = gui,
		band = band,
		row = row,
		chip = chip,
		bar = bar,
		fill = fill,
		seconds = seconds,
		slots = {},
		draft = nil,
		shownSeconds = nil,
		reducedMotion = reducedMotion,
		onPick = onPick,
	}
end

local function tween(object: Instance, info: TweenInfo, goal: { [string]: any })
	TweenService:Create(object, info, goal):Play()
end

local function setChip(screen: Screen)
	local draft = screen.draft
	local left = if draft then DraftModel.picksLeft(draft) else 0
	screen.chip.Visible = left > 0
	screen.chip.Text = `{WORDS.pick} {left}`
end

-- Restyle a UiKit card for the draft: a smaller art window and a tall effect box (DraftModel shares).
local function draftCard(
	name: string,
	parent: Instance,
	cardId: string,
	info: DraftModel.CardInfo,
	isCurse: boolean
): Frame
	local card = UiKit.card(name, parent, {
		name = info.name,
		tier = info.tier,
		effect = DraftModel.cardText(info),
	}, { memeMode = Players.LocalPlayer:GetAttribute("SettingMemeMode") ~= 0 }) -- the Meme Mode setting (#18)
	card.Size = UDim2.fromScale(1, 1)
	local art = assert(card:FindFirstChild("ArtWindow"), "UiKit.card builds ArtWindow") :: Frame
	art.Position = UDim2.fromScale(0.5, 0.18)
	art.Size = UDim2.fromScale(0.8, 0.25)
	CardArt.apply(art, cardId)
	local effect = assert(card:FindFirstChild("Effect"), "UiKit.card builds Effect") :: TextLabel
	effect.Position = UDim2.fromScale(0.5, 0.45) -- ends at 0.77, clear of the tier word (0.78)
	effect.Size = UDim2.fromScale(DraftModel.TEXT_WIDTH, DraftModel.EFFECT_HEIGHT)
	effect.TextWrapped = true
	effect.TextYAlignment = Enum.TextYAlignment.Top
	local limit = effect:FindFirstChildOfClass("UITextSizeConstraint")
	if limit then
		limit.MaxTextSize = 24
	end
	local banner = assert(card:FindFirstChild("Banner"), "UiKit.card builds Banner") :: TextLabel
	local bannerLimit = banner:FindFirstChildOfClass("UITextSizeConstraint")
	if bannerLimit then
		bannerLimit.MaxTextSize = 34
	end
	if isCurse then
		local tag = UiKit.label("CurseTag", card, 20)
		tag.AnchorPoint = Vector2.new(1, 0.5)
		tag.Position = UDim2.new(1, 8, 0, 0)
		tag.Size = UDim2.new(0.5, 0, 0, 26)
		tag.Rotation = 8
		tag.Text = WORDS.curse
		tag.TextColor3 = Colors.Ink
		tag.BackgroundTransparency = 0
		tag.BackgroundColor3 = Colors.Curse
		corner(tag, UDim.new(0, 6))
		inkBorder(tag, 2.5)
		local s = tag:FindFirstChildOfClass("UIStroke")
		if s and s.ApplyStrokeMode == Enum.ApplyStrokeMode.Contextual then
			s.Enabled = false
		end
	end
	return card
end

local function clearSlots(screen: Screen)
	for _, slot in screen.slots do
		slot.button:Destroy()
	end
	table.clear(screen.slots)
end

-- Place the cards for the current screen size (also on rotate or resize).
function DraftScreen.layout(screen: Screen)
	local count = #screen.slots
	if count == 0 then
		return
	end
	local size, gap = DraftModel.layout(count, screen.gui.AbsoluteSize)
	local rowWidth = size.X * count + gap * (count - 1)
	screen.row.Size = UDim2.fromOffset(rowWidth, size.Y)
	screen.band.Size = UDim2.new(1, 400, 0, size.Y + 150)
	for i, slot in screen.slots do
		slot.home = UDim2.fromOffset((i - 1) * (size.X + gap), 0)
		slot.button.Position = slot.home
		slot.button.Size = UDim2.fromOffset(size.X, size.Y)
	end
	screen.chip.Position = UDim2.new(0.5, 0, 0.5, -size.Y / 2 - 30)
	screen.bar.Position = UDim2.new(0.5, 0, 0.5, size.Y / 2 + 24)
	screen.seconds.Position = UDim2.new(0.75, 12, 0.5, size.Y / 2 + 24)
end

local function wireSlot(screen: Screen, slot: Slot, index: number)
	local button = slot.button
	local function rest()
		-- picked cards keep their pop, and once picks are done the others stay dimmed and small
		if screen.draft and (DraftModel.isPicked(screen.draft, index) or DraftModel.done(screen.draft)) then
			return
		end
		tween(slot.scale, HOVER, { Scale = 1 })
	end
	local function lift()
		if screen.draft and not DraftModel.done(screen.draft) then
			tween(slot.scale, HOVER, { Scale = HOVER_SCALE })
		end
	end
	button.MouseEnter:Connect(lift)
	button.MouseLeave:Connect(rest)
	button.SelectionGained:Connect(lift)
	button.SelectionLost:Connect(rest)
	button.InputBegan:Connect(function(input: InputObject)
		local t = input.UserInputType
		local draft = screen.draft
		local open = draft and not DraftModel.done(draft) and not DraftModel.isPicked(draft, index)
		if open and (t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch) then
			tween(slot.scale, PRESS, { Scale = PRESS_SCALE })
		end
	end)
	button.InputEnded:Connect(function(input: InputObject)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			rest()
		end
	end)
	button.Activated:Connect(function()
		screen.onPick(index)
	end)
end

-- Show a new draft. `owned` = copies of each card the player holds (for the total line).
function DraftScreen.show(screen: Screen, draft: DraftModel.Draft, owned: { [string]: number })
	clearSlots(screen)
	screen.draft = draft
	screen.shownSeconds = nil
	for i, id in draft.offers do
		local button = Instance.new("TextButton")
		button.Name = `Offer{i}`
		button.Text = ""
		button.BackgroundTransparency = 1
		button.AutoButtonColor = false
		button.Selectable = true
		button.Modal = true -- frees the mouse, which first person (#60) locks to the centre
		button.Parent = screen.row
		local scale = Instance.new("UIScale")
		scale.Parent = button
		local card =
			draftCard("Card", button, id, DraftModel.cardInfo(id, owned), (Cards.get(id) or {} :: any).type == "Curse")
		local shade = frame("Shade", card)
		shade.Size = UDim2.fromScale(1, 1)
		shade.BackgroundColor3 = Colors.Ink
		shade.BackgroundTransparency = 1
		shade.ZIndex = 5
		corner(shade, UiKit.CARD_RADIUS)
		local stamp = UiKit.label("Picked", card, 44)
		stamp.AnchorPoint = Vector2.new(0.5, 0.5)
		stamp.Position = UDim2.fromScale(0.5, 0.31)
		stamp.Size = UDim2.fromScale(1.1, 0.18)
		stamp.Rotation = -12
		stamp.Text = "✓"
		stamp.TextColor3 = Colors.Action
		stamp.ZIndex = 6
		stamp.Visible = false
		local ink = stamp:FindFirstChildOfClass("UIStroke")
		if ink then
			ink.Thickness = UiStyle.Outline.CardFrame -- yellow on the art window needs a heavy ink edge
		end
		local slot: Slot =
			{ button = button, scale = scale, card = card, stamp = stamp, shade = shade, home = UDim2.new() }
		table.insert(screen.slots, slot)
		wireSlot(screen, slot, i)
	end
	screen.gui.Enabled = true -- before layout, which reads the screen's size
	DraftScreen.layout(screen)
	setChip(screen)
	for i, slot in screen.slots do
		if not screen.reducedMotion then
			slot.button.Position = slot.home + UDim2.fromOffset(0, screen.gui.AbsoluteSize.Y)
			slot.button.Rotation = if i % 2 == 0 then 6 else -6
			task.delay((i - 1) * STAGGER, function()
				if slot.button.Parent then
					tween(slot.button, SLIDE, { Position = slot.home, Rotation = 0 })
				end
			end)
		end
	end
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad and screen.slots[1] then
		GuiService.SelectedObject = screen.slots[1].button
	end
end

-- The card in `slot` was taken: stamp and pop it; once every pick is used, dim the rest.
function DraftScreen.markPicked(screen: Screen, index: number)
	local slot = screen.slots[index]
	local draft = screen.draft
	if slot == nil or draft == nil then
		return
	end
	slot.stamp.Visible = true
	if screen.reducedMotion then
		slot.scale.Scale = 1
	else
		slot.scale.Scale = POP_SCALE
		tween(slot.scale, POP, { Scale = 1.04 })
	end
	if DraftModel.done(draft) then
		for i, other in screen.slots do
			other.button.Selectable = false
			if not DraftModel.isPicked(draft, i) then
				tween(other.shade, PRESS, { BackgroundTransparency = 0.45 })
				tween(other.scale, HOVER, { Scale = 0.94 })
			end
		end
		if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(screen.gui) then
			GuiService.SelectedObject = nil
		end
	end
	setChip(screen)
end

-- Per frame while shown: the bar and the seconds (text rewritten only when the whole second changes).
function DraftScreen.update(screen: Screen, now: number)
	local draft = screen.draft
	if draft == nil then
		return
	end
	screen.fill.Size = UDim2.fromScale(DraftModel.fraction(draft, now), 1)
	local whole = math.ceil(DraftModel.secondsLeft(draft, now))
	if whole ~= screen.shownSeconds then
		screen.shownSeconds = whole
		screen.seconds.Text = tostring(whole)
		screen.seconds.TextColor3 = if whole <= 3 then Colors.Danger else Colors.Text
	end
end

function DraftScreen.hide(screen: Screen)
	screen.gui.Enabled = false
	screen.draft = nil
	if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(screen.gui) then
		GuiService.SelectedObject = nil -- before clearSlots destroys the selected button
	end
	clearSlots(screen)
end

function DraftScreen.destroy(screen: Screen)
	DraftScreen.hide(screen)
	screen.gui:Destroy()
end

return DraftScreen
