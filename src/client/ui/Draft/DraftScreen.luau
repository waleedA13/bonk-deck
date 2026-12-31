--!strict
-- The draft screen (#17), option A approved by shakoifish-dotcom on 2026-12-15 (after Friends vs Friends): the
-- offer cards stand in a row on the left, a hanging "PICK n" sign above, and your hand fans in
-- the bottom-left corner while the match stays in view. The card is drawn from DraftArt's sheet (look approved
-- 2026-12-16): a rim and a comic burst in the tier's colour, the picture, a name banner, a cream text area and a
-- tier badge (a Curse shows the slime skull instead). Every rule is in DraftModel; this file only draws and animates.
-- Motion (phone budget: tweens on UIScale and Position only, no particles): cards slide up with a small
-- overshoot, staggered; they grow on hover and on touch or gamepad focus, press down while held, and a picked card
-- snaps up and flies to your cards. Reduced Motion skips the slide and the flight. A phone's cards are taller
-- (DraftModel.place, #256). The last pick closes the screen at once (owner's call, 2026-12-24). Taps don't count for
-- the first half second, and the sign counts the last 3 seconds (owner's call, 2026-12-25).

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Cards = require(ReplicatedStorage.Shared.Cards)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Sfx = require(script.Parent.Parent.Parent.sfx.Sfx)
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
local HOVER_DIM = 0.4 -- the cards you are not pointing at darken (the pick feel of ROUNDS, owner's call 2026-12-17)
local FLIP = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
-- A picked card: snap up with a white edge, then fly to your cards, 0.3 s together. It leaves fast and lands softly:
-- a slow start read as a wait before the pick counted.
local SNAP = TweenInfo.new(0.05, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local FLY = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local FLASH = TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local PUNCH = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local PRESS_SCALE = 0.93
local SNAP_LIFT = 1.06 -- of the scale it has while pointed at
local PUNCH_SCALE = 1.07

type Slot = {
	button: TextButton,
	scale: UIScale,
	card: Frame,
	name: string,
	effect: string,
	shade: Frame,
	home: UDim2,
	pressedAt: number?, -- os.clock() when a finger or the mouse last went down on it
}

local MARGIN = DraftModel.MARGIN
local SIGN = Vector2.new(170, 77) -- px, the hanging sign with its chains
local SIGN_PLATE = 52 -- px, the sign's plate under the chains
local COUNT = 22 -- px, the 3, 2, 1 on the plate, right of its text
-- The corners a taller card's drawn parts keep, px in DraftArt's sheet.
local FRAME_CORNER = Vector2.new(60, 70)
local BANNER_CORNER = Vector2.new(34, 20)
local TALL_RIM = 0.75 -- a taller card's rim is this much of the PC one, so DraftModel.face's text box stays inside it

export type Screen = {
	gui: ScreenGui,
	dim: Frame,
	row: Frame,
	hand: Frame,
	handIds: { string },
	sign: ImageLabel,
	signText: TextLabel,
	signScale: UIScale,
	count: Frame,
	countText: TextLabel,
	slots: { Slot },
	draft: DraftModel.Draft?,
	shownAt: number, -- os.clock() when the cards could last be tapped from (DraftModel.tapCounts)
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

local function smallText(label: TextLabel)
	local limit = label:FindFirstChildOfClass("UITextSizeConstraint")
	if limit then
		limit.MinTextSize = DraftModel.SMALL_TEXT
	end
end

function DraftScreen.new(parent: Instance, onPick: (slot: number) -> (), reducedMotion: boolean): Screen
	local gui = Instance.new("ScreenGui")
	gui.Name = "Draft"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 20 -- over the HUD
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
	local signScale = Instance.new("UIScale")
	signScale.Parent = sign
	local count = frame("Count", sign)
	count.AnchorPoint = Vector2.new(0.5, 0.5)
	count.Position = UDim2.fromScale(0.87, 0.7)
	count.Size = UDim2.fromOffset(COUNT, COUNT)
	count.BackgroundColor3 = Colors.Ink
	count.Visible = false
	corner(count, UDim.new(0.5, 0))
	local countText = UiKit.number("Text", count, UiStyle.MinText)
	countText.Size = UDim2.fromScale(1, 1)

	gui.Parent = parent
	return {
		gui = gui,
		dim = dim,
		row = row,
		hand = hand,
		handIds = {},
		sign = sign,
		signText = signText,
		signScale = signScale,
		count = count,
		countText = countText,
		slots = {},
		draft = nil,
		shownAt = 0,
		reducedMotion = reducedMotion,
		onPick = onPick,
	}
end

local function tween(object: Instance, info: TweenInfo, goal: { [string]: any })
	TweenService:Create(object, info, goal):Play()
end

local function setSign(screen: Screen)
	local draft = screen.draft
	local open = draft ~= nil and not DraftModel.done(draft)
	screen.sign.Visible = open
	screen.dim.Visible = open
	screen.signText.Text = if draft then DraftModel.signText(draft) else ""
end

-- The last seconds before the server picks for you, on the sign; no motion, so Reduced Motion needs no other way.
function DraftScreen.setCount(screen: Screen, now: number)
	local left = if screen.draft then DraftModel.countdown(screen.draft, now) else nil
	screen.count.Visible = left ~= nil
	screen.countText.Text = if left then tostring(left) else ""
end

-- Stretch a drawn part but keep its corners, drawn at `scale` screen px per sheet px.
local function slice(label: ImageLabel, on: boolean, partName: string, keep: Vector2, scale: number)
	if not on then
		label.ScaleType = Enum.ScaleType.Stretch
		return
	end
	local rect = DraftArt.PARTS[partName]
	label.ScaleType = Enum.ScaleType.Slice
	label.SliceCenter = Rect.new(keep, rect.Max - rect.Min - keep)
	label.SliceScale = scale
end

-- Put a full card's parts where DraftModel.face wants them for a card of `size` px.
function DraftScreen.arrange(card: Frame, name: string, size: Vector2, fit: DraftModel.Fit?)
	DraftScreen.setFace(card, DraftModel.face(name, size, fit), size)
end

function DraftScreen.setFace(card: Frame, face: DraftModel.Face, size: Vector2)
	local aspect = size.X / size.Y
	local function find(child: string): any
		return card:FindFirstChild(child)
	end
	-- The cream ends under the rim, which is as thick as the card is wide.
	find("Face").Size = UDim2.fromScale(0.9, if face.tall then 1 - 0.1 * aspect else 0.92)
	find("Burst").Position = UDim2.fromScale(0.5, face.artTop - 0.02)
	find("Burst").Size = UDim2.fromScale(0.89, face.artHeight + 0.1)
	find("ArtWindow").Position = UDim2.fromScale(0.5, face.artTop)
	find("ArtWindow").Size = UDim2.fromScale(face.artWidth, face.artHeight)
	local banner = find("Banner")
	banner.Position = UDim2.fromScale(0.5, face.bannerMiddle)
	banner.Size = UDim2.fromScale(face.bannerWidth, face.bannerHeight)
	banner:FindFirstChild("Name").Size =
		UDim2.fromScale(face.name.X / face.bannerWidth, face.name.Y / face.bannerHeight)
	find("Effect").Position = UDim2.fromScale(0.5, face.effectTop)
	find("Effect").Size = UDim2.fromScale(face.effect.X, face.effect.Y)
	find("Effect"):FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize = face.effectMost
	find("Badge").Position = UDim2.fromScale(face.badge / 3, face.badge * 2 / 9 * aspect / DraftModel.CARD_ASPECT)
	find("Badge").Size = UDim2.fromScale(face.badge, face.badge * aspect)
	local stamp = find("Picked")
	if stamp then
		stamp.Position = UDim2.fromScale(0.5, face.artTop + face.artHeight / 2 - 0.01)
		stamp.Size = UDim2.fromScale(0.62, 0.62 * aspect)
	end
	local shadow = find("Shadow")
	if shadow then
		shadow.Visible = face.tall
	end
	slice(find("Rim"), face.tall, "frame", FRAME_CORNER, TALL_RIM * size.X / DraftArt.PARTS.frame.Width)
	slice(banner, face.tall, "banner", BANNER_CORNER, size.Y * face.bannerHeight / 2 / DraftArt.PARTS.banner.Height)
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
	burst.Size = UDim2.fromScale(0.89, 0.89)
	burst.ImageColor3 = color

	local art = frame("ArtWindow", card)
	art.AnchorPoint = Vector2.new(0.5, 0)
	art.Position = UDim2.fromScale(0.5, 0.14)
	art.Size = UDim2.fromScale(0.8, 0.72)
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
		banner.Rotation = -2
		banner.ZIndex = 4
		local name = UiKit.label("Name", banner, 30)
		name.AnchorPoint = Vector2.new(0.5, 0.5)
		name.Position = UDim2.fromScale(0.5, 0.5)
		name.Text = info.name
		inkText(name)
		smallText(name)
		local effect = UiKit.label("Effect", card, 24)
		effect.AnchorPoint = Vector2.new(0.5, 0)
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
	if full then
		DraftScreen.arrange(card, info.name, Vector2.new(DraftModel.CARD_ASPECT, 1)) -- the PC shape until laid out
	end
	return card
end

DraftScreen.card = comicCard -- the match hand (CardBar, #109) draws the same card

local function clearSlots(screen: Screen)
	if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(screen.gui) then
		GuiService.SelectedObject = nil -- before the selected button is destroyed
	end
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
	local size, gap, top, showHand, left = DraftModel.place(count, area)
	local rowWidth = size.X * count + gap * (count - 1)
	screen.row.Position = UDim2.fromOffset(left, top)
	screen.row.Size = UDim2.fromOffset(rowWidth, size.Y)
	screen.hand.Visible = showHand
	DraftScreen.layoutHand(screen)
	-- every card dealt, picked or not: the split must not move while the row is up
	local effects = {}
	for _, slot in screen.slots do
		table.insert(effects, slot.effect)
	end
	local fits = DraftModel.fitRow(effects, size)
	for i, slot in screen.slots do
		slot.home = UDim2.fromOffset((i - 1) * (size.X + gap), 0)
		slot.button.Position = slot.home
		slot.button.Size = UDim2.fromOffset(size.X, size.Y)
		DraftScreen.arrange(slot.card, slot.name, size, fits[i])
	end
	-- Just over the row; on a short screen the chains run off the top, but the plate stays inside the safe area.
	-- A phone centres it over the row, clear of the first card's badge; a narrow one has it smaller, so it fits
	-- between the cards you own and the clock.
	local signLeft, signWidth = left, SIGN.X
	if DraftModel.face("", size).tall then
		signWidth = DraftModel.signWidth(area, SIGN.X)
		signLeft = math.max(left, math.min(left + (rowWidth - signWidth) / 2, DraftModel.clockLeft(area) - signWidth))
	end
	screen.sign.Size = UDim2.fromOffset(signWidth, SIGN.Y * signWidth / SIGN.X)
	screen.sign.Position = UDim2.fromOffset(signLeft, math.max(top - 8, SIGN_PLATE))
end

-- How far a card grows while pointed at, for the size layout gave it.
local function liftOf(slot: Slot): number
	local size = slot.button.Size
	return DraftModel.face(slot.name, Vector2.new(size.X.Offset, size.Y.Offset)).lift
end

local function isPointer(inputType: Enum.UserInputType): boolean
	return inputType == Enum.UserInputType.MouseButton1 or inputType == Enum.UserInputType.Touch
end

-- A finger or the mouse button went down on a card.
function DraftScreen.press(screen: Screen, index: number, now: number)
	local slot = screen.slots[index]
	local draft = screen.draft
	slot.pressedAt = now
	local open = draft and not DraftModel.done(draft) and not DraftModel.isPicked(draft, index)
	if open and DraftModel.tapCounts(screen.shownAt, now) then
		tween(slot.scale, PRESS, { Scale = PRESS_SCALE })
	end
end

-- A card was activated: a finger or mouse counts from when it went down, a gamepad's A or a key from now.
function DraftScreen.release(screen: Screen, index: number, inputType: Enum.UserInputType, now: number)
	local pressedAt = if isPointer(inputType) then screen.slots[index].pressedAt else now
	if DraftModel.tapCounts(screen.shownAt, pressedAt) then
		screen.onPick(index)
	end
end

local function wireSlot(screen: Screen, slot: Slot, index: number)
	local button = slot.button
	local function rest()
		-- a picked card is flying, and once picks are done the others are leaving
		if screen.draft and (DraftModel.isPicked(screen.draft, index) or DraftModel.done(screen.draft)) then
			return
		end
		tween(slot.scale, HOVER, { Scale = 1 })
		for _, other in screen.slots do
			tween(other.shade, HOVER, { BackgroundTransparency = 1 })
		end
	end
	local function lift()
		if screen.draft and not DraftModel.done(screen.draft) and not DraftModel.isPicked(screen.draft, index) then
			tween(slot.scale, HOVER, { Scale = liftOf(slot) })
			for i, other in screen.slots do
				if not DraftModel.isPicked(screen.draft, i) then
					tween(other.shade, HOVER, { BackgroundTransparency = if other == slot then 1 else HOVER_DIM })
				end
			end
		end
	end
	button.MouseEnter:Connect(lift)
	button.MouseLeave:Connect(rest)
	button.SelectionGained:Connect(lift)
	button.SelectionLost:Connect(rest)
	button.InputBegan:Connect(function(input: InputObject)
		-- a finger already down that slides on arrives as Change (TouchControls.isPress)
		if isPointer(input.UserInputType) and input.UserInputState == Enum.UserInputState.Begin then
			DraftScreen.press(screen, index, os.clock())
		end
	end)
	button.InputEnded:Connect(function(input: InputObject)
		if isPointer(input.UserInputType) then
			rest()
		end
	end)
	button.Activated:Connect(function(input: InputObject)
		DraftScreen.release(screen, index, input.UserInputType, os.clock())
	end)
end

-- Show a new draft. `owned` = copies of each card the player holds (for the total line).
function DraftScreen.show(screen: Screen, draft: DraftModel.Draft, owned: { [string]: number })
	clearSlots(screen)
	screen.draft = draft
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
		local info = DraftModel.cardInfo(id, owned)
		local card = comicCard(button, id, info, true)
		local shadow = frame("Shadow", card) -- a phone's cards stand close together; this sets them apart
		shadow.Position = UDim2.fromScale(0.035, 0.018)
		shadow.Size = UDim2.fromScale(1, 1)
		shadow.BackgroundColor3 = Colors.Ink
		shadow.BackgroundTransparency = 0.25
		shadow.ZIndex = 0
		corner(shadow, UDim.new(0.09, 0))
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
		stamp.Rotation = -8
		stamp.ZIndex = 7
		stamp.Visible = false
		local slot: Slot = {
			button = button,
			scale = scale,
			card = card,
			name = info.name,
			effect = DraftModel.cardText(info),
			shade = shade,
			home = UDim2.new(),
		}
		table.insert(screen.slots, slot)
		wireSlot(screen, slot, i)
	end
	screen.gui.Enabled = true -- before layout, which reads the screen's size
	screen.shownAt = os.clock()
	screen.count.Visible = false
	DraftScreen.layout(screen)
	setSign(screen)
	for i, slot in screen.slots do
		if not screen.reducedMotion then
			-- Grow in place, so a dealing card never crosses its neighbours or the sign.
			slot.scale.Scale = 0
			task.delay((i - 1) * STAGGER, function()
				if slot.button.Parent then
					tween(slot.scale, DEAL, { Scale = 1 })
				end
			end)
		end
	end
end

-- A card leaves the row: one you took snaps up and flies to your cards, one you passed on flips shut and
-- drops.
local function leave(screen: Screen, slot: Slot, picked: boolean)
	local button = slot.button
	local size = button.AbsoluteSize
	if not picked then
		tween(slot.shade, FLIP, { BackgroundTransparency = HOVER_DIM })
		tween(button, FLIP, {
			Size = UDim2.fromOffset(0, size.Y),
			Position = slot.home + UDim2.fromOffset(size.X / 2, size.Y * 0.15),
		})
		task.delay(FLIP.Time, function()
			button.Visible = false
		end)
		return
	end
	button.ZIndex = 2 -- over the cards it flies past, without taking their taps
	button.Active = false
	button.Interactable = false
	local edge = Instance.new("UIStroke")
	edge.Color = Colors.Text
	edge.Thickness = math.max(2, 0.045 * size.X)
	edge.Parent = slot.shade
	tween(edge, FLASH, { Transparency = 1 })
	local snap = liftOf(slot) * SNAP_LIFT
	tween(slot.scale, SNAP, { Scale = snap })
	local full = Vector2.new(button.Size.X.Offset, button.Size.Y.Offset)
	if DraftModel.face(slot.name, full).tall then
		local shift = DraftModel.snapShift(full, snap)
		tween(button, SNAP, { Position = slot.home + UDim2.fromOffset(shift.X, shift.Y) })
	end
	task.delay(SNAP.Time, function()
		if button.Parent == nil then
			return
		end
		-- in the row's own coordinates (the button's parent)
		local spot = DraftModel.flyTo(screen.gui.AbsoluteSize, size.Y, screen.hand.Visible)
		local at = screen.gui.AbsolutePosition + spot - screen.row.AbsolutePosition
		tween(button, FLY, { Position = UDim2.fromOffset(at.X, at.Y), Rotation = -12 })
		tween(slot.scale, FLY, { Scale = 0.3 })
		task.wait(FLY.Time)
		button.Visible = false
	end)
end

-- The first card still on offer, for a gamepad to stand on.
function DraftScreen.openButton(screen: Screen): TextButton?
	for i, slot in screen.slots do
		if screen.draft and not DraftModel.isPicked(screen.draft, i) then
			return slot.button
		end
	end
	return nil
end

-- The card in `index` was taken: it goes to your hand at once. The last pick clears the others too and closes the
-- screen; before that they stay where they are, ready for the next tap.
function DraftScreen.markPicked(screen: Screen, index: number)
	local slot = screen.slots[index]
	local draft = screen.draft
	if slot == nil or draft == nil then
		return
	end
	Sfx.play("CardPick")
	local done = DraftModel.done(draft)
	setSign(screen)
	if screen.reducedMotion and done then
		DraftScreen.hide(screen)
		return
	end
	(slot.card:FindFirstChild("Picked") :: ImageLabel).Visible = true
	for i, other in screen.slots do
		if done or i == index then
			other.button.Selectable = false
			other.button.Modal = false -- after the last pick the mouse goes back to the fight
		else
			tween(other.shade, if screen.reducedMotion then TweenInfo.new(0) else HOVER, { BackgroundTransparency = 1 })
		end
	end
	if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(screen.gui) then
		GuiService.SelectedObject = if done then nil else DraftScreen.openButton(screen)
	end
	if screen.reducedMotion then
		slot.button.Visible = false
		return
	end
	leave(screen, slot, true)
	if not done then
		screen.signScale.Scale = PUNCH_SCALE
		tween(screen.signScale, PUNCH, { Scale = 1 })
		return
	end
	for i, other in screen.slots do
		if not DraftModel.isPicked(draft, i) then
			leave(screen, other, false)
		end
	end
	task.delay(SNAP.Time + FLY.Time, function()
		if screen.draft == draft then -- not a newer draft
			DraftScreen.hide(screen)
		end
	end)
end

function DraftScreen.hide(screen: Screen)
	screen.gui.Enabled = false
	screen.draft = nil
	clearSlots(screen)
end

function DraftScreen.destroy(screen: Screen)
	DraftScreen.hide(screen)
	screen.gui:Destroy()
end

return DraftScreen
