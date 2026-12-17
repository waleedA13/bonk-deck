--!strict
-- The draft screen (#17), option A approved by shakoifish-dotcom on 2026-12-15 (after Friends vs Friends): the
-- offer cards stand in a row on the left, a "PICK n" chip above, the timer bar below, and your hand fans in the
-- bottom-left corner while the match stays in view. Comic cards: a cream face, a sunburst in the tier's colour
-- behind the picture, a tilted yellow name banner, a star with the tier and an ink drop shadow. Built on UiKit.card
-- (smaller art window, so the effect line gets up to five lines, DraftModel). Every rule is in DraftModel; this
-- file only draws and animates.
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

-- Quad, not Back: an overshoot made dealing cards overlap each other and the PICK sign (owner playtest, 16 Dec).
local DEAL = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local STAGGER = 0.06
local HOVER = TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local PRESS = TweenInfo.new(0.07, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local POP = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local HOVER_SCALE = 1.07
local PRESS_SCALE = 0.93
local POP_SCALE = 1.14
local WORDS = table.freeze({ curse = "CURSE" })

type Slot = { button: TextButton, scale: UIScale, card: Frame, stamp: TextLabel, shade: Frame, home: UDim2 }

local MARGIN = DraftModel.MARGIN
local RAYS = 8 -- sunburst rays behind a card's picture
local SHADOW = 6 -- px, the ink drop shadow's offset

export type Screen = {
	gui: ScreenGui,
	row: Frame,
	hand: Frame,
	handIds: { string },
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
	dim.BackgroundTransparency = 0.72 -- light: the match stays readable on the right

	local row = frame("Row", gui)
	row.BackgroundTransparency = 1

	local hand = frame("Hand", gui)
	hand.BackgroundTransparency = 1
	hand.Size = UDim2.fromScale(1, 1)

	local chip = UiKit.label("Chip", gui, 40)
	chip.AnchorPoint = Vector2.new(0, 0.5)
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
	bar.AnchorPoint = Vector2.new(0, 0.5)
	bar.BackgroundTransparency = 0.1
	inkBorder(bar, UiStyle.Outline.Ui)
	bar.ClipsDescendants = true
	local fill = frame("Fill", bar)
	fill.BackgroundColor3 = Colors.Action
	fill.Size = UDim2.fromScale(1, 1)
	corner(fill, UiKit.RADIUS)
	local seconds = UiKit.number("Seconds", gui, 26)
	seconds.AnchorPoint = Vector2.new(0, 0.5)
	seconds.Size = UDim2.fromOffset(40, 30)
	seconds.TextXAlignment = Enum.TextXAlignment.Left

	gui.Parent = parent
	return {
		gui = gui,
		row = row,
		hand = hand,
		handIds = {},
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
	screen.chip.Visible = draft ~= nil
	screen.chip.Text = if draft then DraftModel.signText(draft) else ""
end

local GOLD = Color3.fromHex("#FFAD19")

-- The comic sunburst: a panel in the tier's colour with white rays, just under the art window. A sibling, not the
-- window itself, because CardArt hides the window's own fill once the picture loads. A tilted card (the hand fan)
-- gets no rays: a rotated parent doesn't clip its children, so they would stick out past the card.
local function burst(card: Frame, art: Frame, color: Color3, rays: boolean)
	local back = frame("Burst", card)
	back.AnchorPoint = art.AnchorPoint
	back.Position = art.Position
	back.Size = art.Size
	back.BackgroundColor3 = color
	back.ClipsDescendants = true
	back.ZIndex = 0 -- under the art window, still over the card face
	corner(back, UDim.new(0, 4))
	inkBorder(back, UiStyle.Outline.ArtWindow)
	for i = 1, if rays then RAYS else 0 do
		local ray = frame(`Ray{i}`, back)
		ray.AnchorPoint = Vector2.new(0.5, 0.5)
		ray.Position = UDim2.fromScale(0.5, 0.55)
		ray.Size = UDim2.fromScale(0.16, 3)
		ray.Rotation = (i - 1) * 180 / RAYS
		ray.BackgroundColor3 = Color3.new(1, 1, 1)
		ray.BackgroundTransparency = 0.7
	end
end

-- Ink text on the cream face: no white text stroke.
local function inkText(label: TextLabel)
	label.TextColor3 = Colors.Ink
	local s = label:FindFirstChildOfClass("UIStroke")
	if s and s.ApplyStrokeMode == Enum.ApplyStrokeMode.Contextual then
		s.Enabled = false
	end
end

-- Restyle a UiKit card for the draft: comic face, a smaller art window and a tall effect box (DraftModel shares).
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
	local tierColor = if isCurse then Colors.Curse else card.BackgroundColor3
	card.BackgroundColor3 = UiStyle.World.CreamFloor
	local art = assert(card:FindFirstChild("ArtWindow"), "UiKit.card builds ArtWindow") :: Frame
	art.Position = UDim2.fromScale(0.5, 0.05)
	art.Size = UDim2.fromScale(0.86, 0.34)
	burst(card, art, tierColor, true)
	CardArt.apply(art, cardId)
	local effect = assert(card:FindFirstChild("Effect"), "UiKit.card builds Effect") :: TextLabel
	effect.Position = UDim2.fromScale(0.5, 0.56) -- ends at 0.88, above the tier star's middle
	effect.Size = UDim2.fromScale(DraftModel.TEXT_WIDTH, DraftModel.EFFECT_HEIGHT)
	inkText(effect)
	effect.TextWrapped = true
	effect.TextYAlignment = Enum.TextYAlignment.Top
	local limit = effect:FindFirstChildOfClass("UITextSizeConstraint")
	if limit then
		limit.MaxTextSize = 24
		limit.MinTextSize = 10 -- shortcut: below MinText on a small phone's left-half cards, owner's call 2026-12-15
	end
	local banner = assert(card:FindFirstChild("Banner"), "UiKit.card builds Banner") :: TextLabel
	local bannerLimit = banner:FindFirstChildOfClass("UITextSizeConstraint")
	if bannerLimit then
		bannerLimit.MaxTextSize = 30
	end
	banner.Position = UDim2.fromScale(0.5, 0.4)
	banner.Size = UDim2.fromScale(1.06, 0.13)
	banner.Rotation = -3
	banner.BackgroundTransparency = 0
	banner.BackgroundColor3 = Colors.Action
	inkText(banner)
	inkBorder(banner, UiStyle.Outline.Ui)
	local pips = card:FindFirstChild("Pips")
	if pips and pips:IsA("GuiObject") then
		pips.Visible = false -- the star says the tier
	end
	local tier = card:FindFirstChild("Tier")
	if tier and tier:IsA("TextLabel") then
		local star = frame("Star", card)
		star.BackgroundTransparency = 1
		star.AnchorPoint = Vector2.new(0.5, 0.5)
		star.Position = UDim2.fromScale(0.86, 0.96)
		star.Size = UDim2.fromScale(0.34, 0.34 * DraftModel.CARD_ASPECT)
		star.ZIndex = 4
		for i, angle in { 0, 45 } do
			local point = frame(`Point{i}`, star)
			point.AnchorPoint = Vector2.new(0.5, 0.5)
			point.Position = UDim2.fromScale(0.5, 0.5)
			point.Size = UDim2.fromScale(0.72, 0.72)
			point.Rotation = angle
			point.BackgroundColor3 = GOLD
			point.ZIndex = 4
			inkBorder(point, 2.5)
		end
		tier.AnchorPoint = Vector2.new(0.5, 0.5)
		tier.Position = UDim2.fromScale(0.5, 0.5)
		tier.Size = UDim2.fromScale(1.5, 0.5)
		tier.Rotation = -8
		tier.ZIndex = 5
		inkText(tier)
		tier.Parent = star
	end
	if isCurse then
		local tag = UiKit.label("CurseTag", card, 20)
		tag.AnchorPoint = Vector2.new(1, 0)
		tag.Position = UDim2.new(1, -4, 0, 4) -- inside the card: above it, the PICK sign covered it
		tag.Size = UDim2.new(0.5, 0, 0, 24)
		tag.Rotation = 6
		tag.ZIndex = 6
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

-- Fan the hand cards for the current screen size (DraftModel.fan).
function DraftScreen.layoutHand(screen: Screen)
	local size, places = DraftModel.fan(#screen.handIds, screen.gui.AbsoluteSize)
	for i, place in places do
		local holder = screen.hand:FindFirstChild(`Hand{i}`)
		if holder and holder:IsA("Frame") then
			holder.Position = UDim2.fromOffset(MARGIN / 2 + place.position.X, place.position.Y)
			holder.Size = UDim2.fromOffset(size.X, size.Y)
			holder.Rotation = place.rotation
		end
	end
end

-- Show the cards you hold (copies of each id) in the corner fan; redrawn only when the hand changes.
function DraftScreen.setHand(screen: Screen, owned: { [string]: number })
	local ids = DraftModel.handIds(owned)
	if table.concat(ids, ",") == table.concat(screen.handIds, ",") then
		return
	end
	screen.handIds = ids
	screen.hand:ClearAllChildren()
	for i, id in ids do
		local holder = frame(`Hand{i}`, screen.hand)
		holder.BackgroundTransparency = 1
		local card = UiKit.card("Card", holder, DraftModel.cardInfo(id, {}), { compact = true })
		card.Size = UDim2.fromScale(1, 1)
		local tierColor = card.BackgroundColor3
		card.BackgroundColor3 = UiStyle.World.CreamFloor
		local art = card:FindFirstChild("ArtWindow")
		if art and art:IsA("Frame") then
			burst(card, art, tierColor, false)
			CardArt.apply(art, id)
		end
	end
	DraftScreen.layoutHand(screen)
end

-- Place the cards for the current screen size (also on rotate or resize).
function DraftScreen.layout(screen: Screen)
	local count = #screen.slots
	if count == 0 then
		return
	end
	local area = screen.gui.AbsoluteSize
	local size, gap, top, showHand = DraftModel.place(count, area)
	local rowWidth = size.X * count + gap * (count - 1)
	screen.row.Position = UDim2.fromOffset(MARGIN, top)
	screen.row.Size = UDim2.fromOffset(rowWidth, size.Y)
	screen.hand.Visible = showHand
	DraftScreen.layoutHand(screen)
	for i, slot in screen.slots do
		slot.home = UDim2.fromOffset((i - 1) * (size.X + gap), 0)
		slot.button.Position = slot.home
		slot.button.Size = UDim2.fromOffset(size.X, size.Y)
	end
	screen.chip.Position = UDim2.fromOffset(MARGIN, math.max(top - 34, 26)) -- 26: half the chip, inside the safe area
	screen.bar.Position = UDim2.fromOffset(MARGIN, top + size.Y + 24)
	screen.bar.Size = UDim2.fromOffset(math.max(0, rowWidth - 52), 18)
	screen.seconds.Position = UDim2.fromOffset(MARGIN + rowWidth - 40, top + size.Y + 24)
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
		local shadow = frame("Shadow", button)
		shadow.Position = UDim2.fromOffset(SHADOW, SHADOW)
		shadow.Size = UDim2.fromScale(1, 1)
		shadow.BackgroundColor3 = Colors.Ink
		shadow.ZIndex = 0
		corner(shadow, UiKit.CARD_RADIUS)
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
			-- Grow in place, so a dealing card never crosses its neighbours, the timer bar or the sign.
			slot.scale.Scale = 0
			task.delay((i - 1) * STAGGER, function()
				if slot.button.Parent then
					tween(slot.scale, DEAL, { Scale = 1 })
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
			other.button.Modal = false -- locked in: give the mouse back to the fight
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
