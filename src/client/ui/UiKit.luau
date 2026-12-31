--!strict
-- The UI kit: the only pieces the HUD and menus are built from, so every screen matches without hand-fixing.
-- Ported from ragdoll-meme-party's reviewed UiKit (src/client/ui/UiKit.luau, #140; vault Design/UI Kit.md) and
-- restyled to BONK DECK's style sheet (src/shared/UiStyle.luau): ink #1A1A2E, 3 px outlines on buttons and panels,
-- 2.5 px bevelled text strokes, FredokaOne. Drawn in code (UICorner, UIStroke), so phones load no textures
-- (except the pictures behind full cards).
-- Provenance, kept from the RMP kit's header: its buttons follow the slab construction of the licensed rmp-kit UI
-- ("Ink and Candy", ragdoll-meme-party third_party/rmp-kit/code/ui, licensed there, see its third_party/LICENSES.md)
-- and the folk-stud-ui skill: a lit face on a darker lip with a solid ink outline, flat when it can't be pressed.
-- No pack code is copied here; whether bonk-deck needs its own licence entry is an open question (HANDOFF).
-- Kept from the RMP kit: label, panel, slab button, setEnabled, closeButton. New here: number (fixed-size digits
-- for the timer, HP and ammo) and card (the comic card frame). Left in RMP until a screen needs them: tabs, price
-- tags, badges, icon and action buttons, menu blur. A press sounds like the main menu's; it is never the only cue.
-- Spec: tests/unit/client/ui/UiKit.spec.luau

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Sfx = require(script.Parent.Parent.sfx.Sfx)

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
-- The designed card backgrounds (approved by waleedA13, 2026-12-21), one whole-card picture per tier. An empty id
-- keeps the flat fill. Aura Farmer and Brainrot have none yet.
UiKit.CARD_PICTURES = {
	Common = "rbxassetid://72975115583885",
	Rare = "rbxassetid://86861387704772",
	Epic = "rbxassetid://109933084793235",
} :: { [string]: string }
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

-- A drawn arrow head pointing right: two round-ended bars over the same two in ink. Turn it with Rotation.
function UiKit.arrow(name: string, parent: Instance, color: Color3): Frame
	local arrow = Instance.new("Frame")
	arrow.Name = name
	arrow.BackgroundTransparency = 1
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	passive(arrow)
	local square = Instance.new("UIAspectRatioConstraint")
	square.Parent = arrow
	for layer, look in { { color = Colors.Ink, edge = 0.14 }, { color = color, edge = 0 } } do
		for _, side in { -1, 1 } do
			local bar = Instance.new("Frame")
			bar.Name = if side < 0 then "Top" else "Bottom"
			bar.BackgroundColor3 = look.color
			bar.BorderSizePixel = 0
			bar.AnchorPoint = Vector2.new(0.5, 0.5)
			bar.Position = UDim2.fromScale(0.5, 0.5 + side * 0.19)
			bar.Size = UDim2.fromScale(0.74 + look.edge, 0.2 + look.edge)
			bar.Rotation = -45 * side
			bar.ZIndex = layer
			passive(bar)
			rounded(bar, UDim.new(0.5, 0))
			bar.Parent = arrow
		end
	end
	arrow.Parent = parent
	return arrow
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

-- Gives a button its own face and lip colours: the slab's grey shade turns white to mud. Also for a piece that is no
-- kit button (the menu's page tabs, a slider's knob), which gets a slab.
function UiKit.paint(button: GuiObject, paint: UiStyle.Paint)
	button.BackgroundColor3 = paint.face
	local slab = button:FindFirstChild("Slab") :: UIGradient?
	if not slab then
		local new = Instance.new("UIGradient")
		new.Name = "Slab"
		new.Rotation = 90
		new.Parent = button
		slab = new
	end
	-- A gradient multiplies the face, so the lip goes in as the share of the face that gives its colour.
	local function share(face: number, lip: number): number
		return if face > 0 then math.min(lip / face, 1) else 1
	end
	local lip =
		Color3.new(share(paint.face.R, paint.lip.R), share(paint.face.G, paint.lip.G), share(paint.face.B, paint.lip.B))
	local top = Color3.new(1, 1, 1);
	(slab :: UIGradient).Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, top),
		ColorSequenceKeypoint.new(1 - UiKit.LIP - 0.001, top:Lerp(lip, 0.1)),
		ColorSequenceKeypoint.new(1 - UiKit.LIP, lip),
		ColorSequenceKeypoint.new(1, lip),
	})
end

-- Primary: HUD yellow with ink text (one per screen, the main action). Secondary: light panel, white text.
-- `quiet`: its screen plays the press itself.
function UiKit.button(
	name: string,
	parent: Instance,
	label: string,
	kind: ButtonKind,
	onPress: () -> (),
	quiet: boolean?
): TextButton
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
	button.Activated:Connect(function()
		if not quiet then
			Sfx.play("MenuPress")
		end
		onPress()
	end)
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

local loaded: { [string]: boolean } = {} -- pictures drawn all session by warmPictures, so a new card starts with its own

-- Swaps a full card's flat look for its picture, which has its own outline, art window and panels for the words.
function UiKit.showPicture(card: Frame)
	local picture = card:FindFirstChild("Picture") :: ImageLabel
	local art = card:FindFirstChild("ArtWindow") :: Frame
	local banner, effect = card:FindFirstChild("Banner") :: TextLabel, card:FindFirstChild("Effect") :: TextLabel
	picture.ImageTransparency = 0
	card.BackgroundTransparency = 1
	for _, piece in { card, art } do
		local edge = piece:FindFirstChildOfClass("UIStroke")
		if edge then
			edge:Destroy()
		end
	end
	-- CardArt fills the window white again while its icon loads; a clear gradient hides any fill.
	local clear = Instance.new("UIGradient")
	clear.Transparency = NumberSequence.new(1)
	clear.Parent = art
	art.Size = UDim2.fromScale(0.8, 0.4)
	banner.Size = UDim2.fromScale(0.84, 0.13)
	effect.Position, effect.Size = UDim2.fromScale(0.5, 0.6), UDim2.fromScale(0.84, 0.18)
	-- The picture's badge fills the middle of the bottom: the rank word goes on its left, the pips on its right.
	local tier, row = card:FindFirstChild("Tier") :: TextLabel, card:FindFirstChild("Pips") :: Frame
	tier.AnchorPoint, row.AnchorPoint = Vector2.new(0.5, 0.5), Vector2.new(0.5, 0.5)
	tier.Position, tier.Size = UDim2.fromScale(0.19, 0.88), UDim2.fromScale(0.26, 0.1)
	row.Position, row.Size = UDim2.fromScale(0.81, 0.88), UDim2.fromScale(0.26, 0.045)
	-- shortcut: below MinText on a small phone, as the draft cards (owner's call 2026-12-15). The rank also shows in the
	-- badge, the frame and the pips, so its word may go smallest; so may the effect, as its panel must never be empty.
	for line, smallest in { [banner] = 8, [effect] = 8, [tier] = 7 } do
		local limit = line:FindFirstChildOfClass("UITextSizeConstraint")
		if limit then
			limit.MinTextSize = smallest
		end
	end
end

-- Downloads a picture: false if it never loads. On UiKit so a spec can stand in for the network.
function UiKit.fetch(picture: ImageLabel): boolean
	local ready = false
	pcall(ContentProvider.PreloadAsync, ContentProvider, { picture }, function(_, status)
		ready = ready or status == Enum.AssetFetchStatus.Success
	end)
	return ready
end

-- Downloads a picture and has it drawn, as good as unseen: it is blank the first time, and at 1 it wouldn't be drawn.
local function load(picture: ImageLabel): boolean
	local ready = UiKit.fetch(picture)
	if ready then
		picture.ImageTransparency = 0.98
		task.wait(0.1)
	end
	return ready
end

-- Loads every tier's picture ahead of the first card, which else starts flat and changes on screen. They sit 2 px small
-- in their own gui, as the HUD's is off while the menu is open, and stay there so the pictures stay in memory.
-- `more`: other pictures that show for a moment only, so they can't load while they show ("" is skipped).
function UiKit.warmPictures(parent: Instance, more: { string }?)
	if parent:FindFirstChild("CardPictures") then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "CardPictures"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -100
	gui.Parent = parent
	local function warm(name: string, id: string)
		local picture = Instance.new("ImageLabel")
		picture.Name = name
		picture.BackgroundTransparency = 1
		picture.Image = id
		picture.ImageTransparency = 1
		picture.Size = UDim2.fromOffset(2, 2)
		passive(picture)
		picture.Parent = gui
		task.spawn(function()
			loaded[id] = load(picture)
		end)
	end
	for tier, id in UiKit.CARD_PICTURES do
		warm(tier, id)
	end
	local moments: { string } = more or {}
	for _, id in moments do
		if id ~= "" then
			warm("Moment", id)
		end
	end
end

-- Puts a tier's picture behind everything on a full card, unseen until it has loaded: a slow or failed load leaves
-- the flat card.
local function dress(card: Frame, id: string)
	local picture = Instance.new("ImageLabel")
	picture.Name = "Picture"
	picture.BackgroundTransparency = 1
	picture.Image = id
	picture.ImageTransparency = 1
	picture.Size = UDim2.fromScale(1, 1)
	picture.ZIndex = 0
	passive(picture)
	picture.Parent = card
	if loaded[id] then
		UiKit.showPicture(card)
		return
	end
	task.spawn(function()
		if load(picture) and picture.Parent then -- a card pop can be gone by now
			UiKit.showPicture(card)
		end
	end)
end

-- The comic card frame (style sheet "Cards and HUD"): the tier's picture, or a flat rarity-colour fill in a 4 px ink
-- outline on small cards and tiers without one; a white art window with a 3 px outline, the name on a top banner, and
-- the tier word with 1 to 5 pips at the bottom.
-- Brainrot gets the rainbow as a UIGradient named "Rainbow" (callers may spin it). Art comes from #10: until then
-- the window stays white. The caller sizes and places the card.
function UiKit.card(name: string, parent: Instance, info: CardInfo, options: CardOptions): Frame
	local rarity = UiStyle.rarity(info.tier)
	local compact = options.compact == true
	local picture = if compact then "" else UiKit.CARD_PICTURES[rarity.tier] or ""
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
	if picture ~= "" then
		dress(card, picture)
	end
	card.Parent = parent
	return card
end

return UiKit
