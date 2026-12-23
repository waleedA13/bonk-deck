--!strict
-- The UI kit: the only pieces the HUD and menus are built from, so every screen matches without hand-fixing.
-- Ported from ragdoll-meme-party's reviewed UiKit (src/client/ui/UiKit.luau, #140; vault Design/UI Kit.md) and
-- restyled to BONK DECK's style sheet (src/shared/UiStyle.luau): ink #1A1A2E, 3 px outlines on buttons and panels,
-- 2.5 px bevelled text strokes, FredokaOne. Drawn in code (UICorner, UIStroke), so phones load no textures.
-- Provenance, kept from the RMP kit's header: its buttons follow the slab construction of the licensed rmp-kit UI
-- ("Ink and Candy", ragdoll-meme-party third_party/rmp-kit/code/ui, licensed there, see its third_party/LICENSES.md)
-- and the folk-stud-ui skill: a lit face on a darker lip with a solid ink outline, flat when it can't be pressed.
-- No pack code is copied here; whether bonk-deck needs its own licence entry is an open question (HANDOFF).
-- Kept from the RMP kit: label, panel, slab button, setEnabled, closeButton. New here: number (fixed-size digits
-- for the timer, HP and ammo) and card (the comic card frame). Left in RMP until a screen needs them: tabs, price
-- tags, badges, icon and action buttons, menu blur. No button sounds yet: none is in AudioConfig with a source
-- line, so clicks stay silent until one is (#18 or #23); sound is never the only cue anyway.
-- Spec: tests/unit/client/ui/UiKit.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)

local UiKit = {}

export type ButtonKind = "Primary" | "Secondary"

export type CardInfo = {
	name: string,
	tier: string, -- a UiStyle tier; unknown falls back to Mid
	effect: string?, -- the one-line effect (card config, #5); omitted until it exists
}

export type CardOptions = {
	compact: boolean?, -- the small fan icon: fill, art window and pips only
	memeMode: boolean?, -- tier word: Mid..Brainrot when on (the default), Common..Mythic when off
}

UiKit.RADIUS = UDim.new(0.3, 0) -- scale, so pieces stay round at any size
UiKit.CARD_RADIUS = UDim.new(0, 8)
UiKit.LIP = 0.17 -- share of a button's height that is its darker lip

local Colors = UiStyle.Colors

local function rounded(object: GuiObject, radius: UDim?)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius or UiKit.RADIUS
	corner.Parent = object
end

local function stroke(object: GuiObject, thickness: number, border: boolean)
	local s = Instance.new("UIStroke")
	s.Color = Colors.Ink
	s.Thickness = thickness
	if border then
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	else
		s.LineJoinMode = Enum.LineJoinMode.Bevel -- Round fills the holes in O and 0; Miter spikes the corners
	end
	s.Parent = object
end

-- Read-only pieces never take input, so touches fall through to the thumbstick and camera.
local function passive(object: GuiObject)
	object.Active = false
	object.Interactable = false
end

local function text(name: string, parent: Instance): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.FontFace = UiStyle.Font
	label.TextColor3 = Colors.Text
	label.Text = ""
	passive(label)
	stroke(label, UiStyle.Outline.TextStroke, false)
	label.Parent = parent
	return label
end

-- White FredokaOne with an ink stroke, scaled to its box between MinText and maxSize. For words.
function UiKit.label(name: string, parent: Instance, maxSize: number): TextLabel
	local label = text(name, parent)
	label.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = maxSize
	limit.MinTextSize = UiStyle.MinText
	limit.Parent = label
	return label
end

-- A changing number (timer, HP, ammo) at a fixed text size in a box the caller sizes: FredokaOne's digits aren't
-- fixed width, so the box and size stay put and the digits don't make the HUD jump as they count (style sheet).
function UiKit.number(name: string, parent: Instance, textSize: number): TextLabel
	local label = text(name, parent)
	label.TextScaled = false
	label.TextSize = textSize
	label.AutomaticSize = Enum.AutomaticSize.None
	return label
end

-- The ink outline of a label, for words on a button.
function UiKit.outlineText(button: TextButton)
	stroke(button, UiStyle.Outline.TextStroke, false)
end

-- Logo lettering for a heading: the label itself becomes the thick ink outline and the deep bottom edge, and a copy
-- of its words in `color` sits a little higher on top. Keep using the label: its text and alignment carry over.
function UiKit.bubble(label: TextLabel, color: Color3)
	local face = label:Clone()
	face.Name = "Face"
	face:ClearAllChildren()
	local limit = label:FindFirstChildOfClass("UITextSizeConstraint")
	if limit then
		limit:Clone().Parent = face -- the same limits, so both copies scale to the same size
	end
	face.AnchorPoint = Vector2.zero
	face.Position = UDim2.fromScale(0, -0.06)
	face.Size = UDim2.fromScale(1, 1)
	face.TextColor3 = color
	local hue, saturation, value = color:ToHSV()
	label.TextColor3 = Color3.fromHSV(hue, math.min(saturation * 1.7, 1), value * 0.85)
	local line = label:FindFirstChildOfClass("UIStroke")
	if line then
		line.Thickness = UiStyle.Outline.CardFrame
	end
	for _, property in { "Text", "TextXAlignment" } do
		label:GetPropertyChangedSignal(property):Connect(function()
			(face :: any)[property] = (label :: any)[property]
		end)
	end
	face.Parent = label
end

UiKit.SHADOW = Vector2.new(3, 5) -- px, the hard ink shadow under a sticker

-- A sticker (comic look, the HUD timer and its tags): a flat fill in the 3 px ink outline over a hard ink shadow.
-- Returns the face to draw on and the holder to place; rotate the holder to tilt the whole sticker.
function UiKit.sticker(name: string, parent: Instance, fill: Color3, radius: UDim?): (Frame, Frame)
	local holder = Instance.new("Frame")
	holder.Name = name
	holder.BackgroundTransparency = 1
	passive(holder)
	local shadow = Instance.new("Frame")
	shadow.Name = "Shadow"
	shadow.BackgroundColor3 = Colors.Ink
	shadow.BorderSizePixel = 0
	shadow.Size = UDim2.fromScale(1, 1)
	shadow.Position = UDim2.fromOffset(UiKit.SHADOW.X, UiKit.SHADOW.Y)
	passive(shadow)
	rounded(shadow, radius)
	shadow.Parent = holder
	local face = Instance.new("Frame")
	face.Name = "Face"
	face.BackgroundColor3 = fill
	face.BorderSizePixel = 0
	face.Size = UDim2.fromScale(1, 1)
	passive(face)
	rounded(face, radius)
	stroke(face, UiStyle.Outline.Ui, true)
	face.Parent = holder
	holder.Parent = parent
	return face, holder
end

-- The dark navy rounded frame every menu, bar and HUD pill sits on.
function UiKit.panel(name: string, parent: Instance): Frame
	local panel = Instance.new("Frame")
	panel.Name = name
	panel.BackgroundColor3 = Colors.Panel
	panel.BackgroundTransparency = UiStyle.PanelTransparency
	passive(panel)
	rounded(panel)
	panel.Parent = parent
	return panel
end

-- The slab: one gradient over the button's own colour, lit at the top, then a hard step to a darker lip.
local SLAB = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
	ColorSequenceKeypoint.new(1 - UiKit.LIP - 0.001, Color3.new(0.86, 0.86, 0.86)),
	ColorSequenceKeypoint.new(1 - UiKit.LIP, Color3.new(0.58, 0.58, 0.58)),
	ColorSequenceKeypoint.new(1, Color3.new(0.58, 0.58, 0.58)),
})
local PRESSED = Vector2.new(0, UiKit.LIP * 0.7) -- the face sinks into the lip while held

-- Primary: HUD yellow with ink text (one per screen, the main action). Secondary: light panel, white text.
function UiKit.button(name: string, parent: Instance, label: string, kind: ButtonKind, onPress: () -> ()): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.AutoButtonColor = true
	button.BackgroundColor3 = if kind == "Primary" then Colors.Action else Colors.PanelLight
	button.FontFace = UiStyle.Font
	button.Text = label
	button.TextColor3 = if kind == "Primary" then Colors.Ink else Colors.Text
	button.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MinTextSize = UiStyle.MinText
	limit.MaxTextSize = 40
	limit.Parent = button
	rounded(button)
	local size = Instance.new("UISizeConstraint")
	size.MinSize = Vector2.one * UiStyle.MinTouch
	size.Parent = button
	stroke(button, UiStyle.Outline.Ui, true)
	local slab = Instance.new("UIGradient")
	slab.Name = "Slab"
	slab.Color = SLAB
	slab.Rotation = 90
	slab.Parent = button
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0.06, 0)
	padding.PaddingBottom = UDim.new(UiKit.LIP + 0.04, 0)
	padding.Parent = button
	button.InputBegan:Connect(function(input: InputObject)
		if slab.Enabled and input.UserInputState == Enum.UserInputState.Begin then
			local t = input.UserInputType
			if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
				slab.Offset = PRESSED
			end
		end
	end)
	-- Lift the face however the press ends: released here, the pointer left, or the button was hidden.
	local function lift()
		slab.Offset = Vector2.zero
	end
	button.InputEnded:Connect(lift)
	button.MouseLeave:Connect(lift)
	button:GetPropertyChangedSignal("Visible"):Connect(lift)
	button.Activated:Connect(onPress)
	button.Parent = parent
	return button
end

-- Grey and untappable while disabled; restores the button's own colours after. Flat (no lip) means unpressable.
function UiKit.setEnabled(button: TextButton, enabled: boolean)
	local disabled = button:GetAttribute("KitDisabled") == true
	if enabled == not disabled then
		return
	end
	if enabled then
		button:SetAttribute("KitDisabled", nil)
		button.BackgroundColor3 = button:GetAttribute("KitBackground") :: Color3
		button.TextColor3 = button:GetAttribute("KitText") :: Color3
	else
		button:SetAttribute("KitBackground", button.BackgroundColor3)
		button:SetAttribute("KitText", button.TextColor3)
		button:SetAttribute("KitDisabled", true)
		button.BackgroundColor3 = Colors.Disabled
		button.TextColor3 = Colors.DisabledText
	end
	button.Interactable = enabled
	button.AutoButtonColor = enabled
	local slab = button:FindFirstChild("Slab")
	if slab and slab:IsA("UIGradient") then
		slab.Enabled = enabled
		slab.Offset = Vector2.zero
	end
end

-- Red-orange square "X", top-right of its parent.
function UiKit.closeButton(parent: Instance, onPress: () -> ()): TextButton
	local close = UiKit.button("Close", parent, "X", "Secondary", onPress)
	close.BackgroundColor3 = Colors.Danger
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -6, 0, 6)
	close.Size = UDim2.fromOffset(UiStyle.MinTouch, UiStyle.MinTouch)
	Instance.new("UIAspectRatioConstraint").Parent = close
	return close
end

local function pips(parent: Instance, count: number, height: UDim2, position: UDim2)
	local row = Instance.new("Frame")
	row.Name = "Pips"
	row.BackgroundTransparency = 1
	row.AnchorPoint = Vector2.new(0.5, 1)
	row.Position = position
	row.Size = height
	passive(row)
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0.04, 0)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = row
	for i = 1, count do
		local pip = Instance.new("Frame")
		pip.Name = `Pip{i}`
		pip.LayoutOrder = i
		pip.BackgroundColor3 = Colors.Text
		pip.Size = UDim2.fromScale(1, 0.8)
		pip.SizeConstraint = Enum.SizeConstraint.RelativeYY
		passive(pip)
		rounded(pip, UDim.new(0.5, 0))
		stroke(pip, 1.5, true)
		pip.Parent = row
	end
	row.Parent = parent
end

-- The comic card frame (style sheet "Cards and HUD"): a flat rarity-colour fill in a 4 px ink outline, a white
-- art window with a 3 px outline, the name on a top banner, and the tier word with 1 to 5 pips at the bottom.
-- Brainrot gets the rainbow as a UIGradient named "Rainbow" (callers may spin it). Art comes from #10: until then
-- the window stays white. The caller sizes and places the card.
function UiKit.card(name: string, parent: Instance, info: CardInfo, options: CardOptions): Frame
	local rarity = UiStyle.rarity(info.tier)
	local compact = options.compact == true
	local card = Instance.new("Frame")
	card.Name = name
	card.BackgroundColor3 = rarity.color
	passive(card)
	rounded(card, UiKit.CARD_RADIUS)
	stroke(card, UiStyle.Outline.CardFrame, true)
	if rarity.rainbow then
		local rainbow = Instance.new("UIGradient")
		rainbow.Name = "Rainbow"
		rainbow.Color = rarity.rainbow :: ColorSequence
		rainbow.Rotation = 45
		rainbow.Parent = card
	end

	local art = Instance.new("Frame")
	art.Name = "ArtWindow"
	art.BackgroundColor3 = Color3.new(1, 1, 1)
	art.AnchorPoint = Vector2.new(0.5, 0)
	art.Position = UDim2.fromScale(0.5, if compact then 0.1 else 0.19)
	art.Size = UDim2.fromScale(0.8, if compact then 0.62 else 0.45)
	passive(art)
	rounded(art, UDim.new(0, 4))
	stroke(art, UiStyle.Outline.ArtWindow, true)
	art.Parent = card
	local image = Instance.new("ImageLabel")
	image.Name = "Art"
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.ScaleType = Enum.ScaleType.Fit
	passive(image)
	image.Parent = art

	if compact then
		pips(card, rarity.pips, UDim2.fromScale(0.9, 0.16), UDim2.fromScale(0.5, 0.96))
	else
		local banner = UiKit.label("Banner", card, 28)
		banner.AnchorPoint = Vector2.new(0.5, 0)
		banner.Position = UDim2.fromScale(0.5, 0.04)
		banner.Size = UDim2.fromScale(0.92, 0.13)
		banner.Text = info.name
		local effect = UiKit.label("Effect", card, 18)
		effect.AnchorPoint = Vector2.new(0.5, 0)
		effect.Position = UDim2.fromScale(0.5, 0.655)
		effect.Size = UDim2.fromScale(0.92, 0.1)
		effect.Text = info.effect or ""
		local tier = UiKit.label("Tier", card, 18)
		-- Every text box is at least a tenth of the card: 21 design px on the 210 px pop, 15.75 px drawn at the
		-- smallest scale, so MinText (14) fits (Hud spec).
		tier.AnchorPoint = Vector2.new(0.5, 1)
		tier.Position = UDim2.fromScale(0.5, 0.88)
		tier.Size = UDim2.fromScale(0.92, 0.1)
		tier.Text = UiStyle.tierName(rarity.tier, options.memeMode ~= false)
		pips(card, rarity.pips, UDim2.fromScale(0.9, 0.08), UDim2.fromScale(0.5, 0.98))
	end
	card.Parent = parent
	return card
end

return UiKit
