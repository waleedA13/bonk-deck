--!strict
-- The draft screen (#17), option A approved by shakoifish-dotcom on 2026-12-15 (after Friends vs Friends): the
-- offer cards stand in a row on the left, a hanging "PICK n" sign above, the timer bar below, and your hand fans in
-- the bottom-left corner while the match stays in view. The card is drawn from DraftArt's sheet (look approved
-- 2026-12-16): a rim and a comic burst in the tier's colour, the picture, a name banner, a cream text area and a
-- tier badge (a Curse shows the slime skull instead). Every rule is in DraftModel; this file only draws and animates.
-- Motion (phone budget: tweens on UIScale and Position only, no particles): cards slide up with a small
-- overshoot, staggered; they grow on hover and on touch or gamepad focus, press down while held, and the picked
-- card pops. Reduced Motion skips the slide and the pop.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Cards = require(ReplicatedStorage.Shared.Cards)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local UiKit = require(script.Parent.Parent.UiKit)
local DraftArt = require(script.Parent.DraftArt)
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
local HOVER_SCALE = 1.12
local HOVER_DIM = 0.4 -- the cards you are not pointing at darken (the pick feel of ROUNDS, owner's call 2026-12-17)
local FLIP = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local FLY = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local FLY_AFTER = 0.4 -- s the picked card is held up before it flies to the hand
local PRESS_SCALE = 0.93
local POP_SCALE = 1.14

type Slot = { button: TextButton, scale: UIScale, card: Frame, stamp: ImageLabel, shade: Frame, home: UDim2 }

local MARGIN = DraftModel.MARGIN
local SIGN = Vector2.new(170, 77) -- px, the hanging sign with its chains
local LONG_NAME = 16 -- characters a name may have on one line
local SIGN_PLATE = 52 -- px, the sign's plate under the chains

export type Screen = {
	gui: ScreenGui,
	row: Frame,
	hand: Frame,
	handIds: { string },
	sign: ImageLabel,
	signText: TextLabel,
	bar: ImageLabel,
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

-- Ink text on yellow or cream: no text stroke.
local function inkText(label: TextLabel)
	label.TextColor3 = Colors.Ink
	local s = label:FindFirstChildOfClass("UIStroke")
	if s then
		s.Enabled = false
	end
end

-- shortcut: below MinText on a small phone's left-half cards, owner's call 2026-12-15
local function smallText(label: TextLabel)
	local limit = label:FindFirstChildOfClass("UITextSizeConstraint")
	if limit then
		limit.MinTextSize = 10
	end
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

	local sign = DraftArt.label("Sign", gui, "sign")
	sign.AnchorPoint = Vector2.new(0, 1)
	sign.Size = UDim2.fromOffset(SIGN.X, SIGN.Y)
	local signText = UiKit.label("Text", sign, 34)
	signText.AnchorPoint = Vector2.new(0.5, 0.5)
	signText.Position = UDim2.fromScale(0.5, 0.7) -- the plate's middle, between the chain rings
	signText.Size = UDim2.fromScale(0.62, 0.44)
	inkText(signText)

	local bar = DraftArt.label("Timer", gui, "holder")
	bar.AnchorPoint = Vector2.new(0, 0.5)
	-- The fill is drawn full length and uncovered from the left, so its round end never squashes.
	local fill = frame("Fill", bar)
	fill.BackgroundTransparency = 1
	fill.ClipsDescendants = true
	fill.Size = UDim2.fromScale(1, 1)
	local strip = DraftArt.label("Strip", fill, "fill")
	strip.AnchorPoint = Vector2.new(0, 0.5)
	strip.Position = UDim2.new(0, 5, 0.5, 0)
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
		sign = sign,
		signText = signText,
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

local function setSign(screen: Screen)
	local draft = screen.draft
	screen.sign.Visible = draft ~= nil
	screen.signText.Text = if draft then DraftModel.signText(draft) else ""
end

-- One comic card from DraftArt's sheet. The picture sits on CardArt's window, so a card without one still reads.
-- `full` adds the name banner and the text area; the hand fan leaves them out, they wouldn't be readable there.
local function comicCard(parent: Instance, cardId: string, info: DraftModel.CardInfo, full: boolean): Frame
	local rarity = UiStyle.rarity(info.tier)
	local isCurse = (Cards.get(cardId) or {} :: any).type == "Curse"
	local color = if isCurse then Colors.Curse else rarity.color
	local card = frame("Card", parent)
	card.BackgroundTransparency = 1
	card.Size = UDim2.fromScale(1, 1)

	local face = frame("Face", card)
	face.AnchorPoint = Vector2.new(0.5, 0.5)
	face.Position = UDim2.fromScale(0.5, 0.5)
	face.Size = UDim2.fromScale(0.9, 0.92) -- its edge hides under the rim
	face.BackgroundColor3 = UiStyle.World.CreamFloor
	corner(face, UDim.new(0.06, 0))

	local burst = DraftArt.label("Burst", card, "burst")
	burst.AnchorPoint = Vector2.new(0.5, 0)
	burst.Position = UDim2.fromScale(0.5, 0.05)
	burst.Size = UDim2.fromScale(0.89, if full then 0.5 else 0.89)
	burst.ImageColor3 = color

	local art = frame("ArtWindow", card)
	art.AnchorPoint = Vector2.new(0.5, 0)
	art.Position = UDim2.fromScale(0.5, if full then 0.07 else 0.14)
	art.Size = UDim2.fromScale(0.8, if full then 0.4 else 0.72)
	art.BackgroundColor3 = color -- CardArt shows this fill until the picture has loaded
	art.ZIndex = 2
	local picture = Instance.new("ImageLabel")
	picture.Name = "Art"
	picture.BackgroundTransparency = 1
	picture.Size = UDim2.fromScale(1, 1)
	picture.ScaleType = Enum.ScaleType.Fit
	picture.Parent = art
	CardArt.apply(art, cardId)

	local rim = DraftArt.label("Rim", card, "frame")
	rim.Size = UDim2.fromScale(1, 1)
	rim.ImageColor3 = color
	rim.ZIndex = 3
	if rarity.rainbow and not isCurse then
		for _, tinted in { burst, rim } do
			local rainbow = Instance.new("UIGradient")
			rainbow.Color = rarity.rainbow :: ColorSequence
			rainbow.Rotation = 45
			rainbow.Parent = tinted
		end
	end

	if full then
		local banner = DraftArt.label("Banner", card, "banner")
		banner.AnchorPoint = Vector2.new(0.5, 0.5)
		local long = #info.name > LONG_NAME -- two lines in a taller band, so it stays readable on a phone
		banner.Position = UDim2.fromScale(0.5, if long then 0.51 else 0.53)
		banner.Size = UDim2.fromScale(1.06, if long then 0.2 else 0.148)
		banner.Rotation = -2
		banner.ZIndex = 4
		local name = UiKit.label("Name", banner, 30)
		name.AnchorPoint = Vector2.new(0.5, 0.5)
		name.Position = UDim2.fromScale(0.5, 0.5)
		name.Size = UDim2.fromScale(0.86, 0.74)
		name.Text = info.name
		inkText(name)
		smallText(name)
		local effect = UiKit.label("Effect", card, 24)
		effect.AnchorPoint = Vector2.new(0.5, 0)
		effect.Position = UDim2.fromScale(0.5, 0.61)
		effect.Size = UDim2.fromScale(DraftModel.TEXT_WIDTH, DraftModel.EFFECT_HEIGHT)
		effect.Text = DraftModel.cardText(info)
		effect.TextWrapped = true
		effect.ZIndex = 4
		inkText(effect)
		smallText(effect)
	end

	local badge = DraftArt.label("Badge", card, if isCurse then "curse" else DraftArt.badge(rarity.tier))
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.Position = UDim2.fromScale(0.12, 0.08)
	badge.Size = UDim2.fromScale(0.36, 0.36 * DraftModel.CARD_ASPECT)
	badge.Rotation = -8
	badge.ZIndex = 5
	return card
end

DraftScreen.card = comicCard -- the match hand (CardBar, #109) draws the same card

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
		comicCard(holder, id, DraftModel.cardInfo(id, {}), false)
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
	-- Just over the row; on a short screen the chains run off the top, but the plate stays inside the safe area.
	screen.sign.Position = UDim2.fromOffset(MARGIN, math.max(top - 8, SIGN_PLATE))
	screen.bar.Position = UDim2.fromOffset(MARGIN, top + size.Y + 24)
	local barWidth = math.max(0, rowWidth - 52)
	screen.bar.Size = UDim2.fromOffset(barWidth, 24)
	local strip = screen.fill:FindFirstChild("Strip") :: ImageLabel
	strip.Size = UDim2.fromOffset(math.max(0, barWidth - 10), 14)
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
		for _, other in screen.slots do
			tween(other.shade, HOVER, { BackgroundTransparency = 1 })
		end
	end
	local function lift()
		if screen.draft and not DraftModel.done(screen.draft) then
			tween(slot.scale, HOVER, { Scale = HOVER_SCALE })
			for _, other in screen.slots do
				tween(other.shade, HOVER, { BackgroundTransparency = if other == slot then 1 else HOVER_DIM })
			end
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
		local card = comicCard(button, id, DraftModel.cardInfo(id, owned), true)
		local shade = frame("Shade", card)
		shade.AnchorPoint = Vector2.new(0.5, 0.5)
		shade.Position = UDim2.fromScale(0.5, 0.5)
		shade.Size = UDim2.fromScale(0.98, 0.98)
		shade.BackgroundColor3 = Colors.Ink
		shade.BackgroundTransparency = 1
		shade.ZIndex = 6
		corner(shade, UDim.new(0.09, 0)) -- follows the rim's cut corners
		local stamp = DraftArt.label("Picked", card, "tick")
		stamp.AnchorPoint = Vector2.new(0.5, 0.5)
		stamp.Position = UDim2.fromScale(0.5, 0.26)
		stamp.Size = UDim2.fromScale(0.62, 0.62 * DraftModel.CARD_ASPECT)
		stamp.Rotation = -8
		stamp.ZIndex = 7
		stamp.Visible = false
		local slot: Slot =
			{ button = button, scale = scale, card = card, stamp = stamp, shade = shade, home = UDim2.new() }
		table.insert(screen.slots, slot)
		wireSlot(screen, slot, i)
	end
	screen.gui.Enabled = true -- before layout, which reads the screen's size
	DraftScreen.layout(screen)
	setSign(screen)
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

-- Every pick is used, so the row clears at once and the fight is back in view: the cards you passed on flip shut
-- and drop, the ones you took are held up for a moment, then fly to your hand in the corner.
local function leave(screen: Screen, slot: Slot, picked: boolean)
	local button = slot.button
	local function gone()
		if button.Parent then
			button.Visible = false
		end
	end
	if screen.reducedMotion then
		if not picked then
			gone()
		end
		return
	end
	local size = button.AbsoluteSize
	local home = slot.home
	if picked then
		task.delay(FLY_AFTER, function()
			if button.Parent then
				-- the hand's corner, in the row's own coordinates (the button's parent)
				local corner = screen.gui.AbsolutePosition + Vector2.new(MARGIN, screen.gui.AbsoluteSize.Y - size.Y / 2)
				local at = corner - screen.row.AbsolutePosition
				local target = UDim2.fromOffset(at.X, at.Y)
				tween(button, FLY, { Position = target })
				tween(slot.scale, FLY, { Scale = 0.3 })
				task.delay(FLY.Time, gone)
			end
		end)
	else
		tween(slot.shade, FLIP, { BackgroundTransparency = HOVER_DIM })
		tween(button, FLIP, {
			Size = UDim2.fromOffset(0, size.Y),
			Position = home + UDim2.fromOffset(size.X / 2, size.Y * 0.15),
		})
		task.delay(FLIP.Time, gone)
	end
end

-- The card in `slot` was taken: stamp and pop it; once every pick is used, the row clears (leave).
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
			leave(screen, other, DraftModel.isPicked(draft, i))
		end
		if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(screen.gui) then
			GuiService.SelectedObject = nil
		end
	end
	setSign(screen)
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
