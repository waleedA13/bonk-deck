--!strict
-- The one settings screen (#18), in the main menu's cream look (the person's pick, 2026-12-15, replacing "arcade
-- navy"): a cream window lit from the top with ink words, in a 4 px ink outline on a hard ink shadow; a yellow SETTINGS tag tilted over its top-left corner (like the draft's PICK tag), the yellow and white
-- slab tabs on the top edge beside it and the red X over the top-right corner (all on the edge, so a phone's short
-- screen fits four lines), then a sunk strip per SettingsModel row: a white slider track in an ink outline with a yellow fill and a chunky
-- knob, or an ON/OFF switch whose live half is lit (gold ON, cream OFF; the word says which). Pressable things have a darker lip.
-- The match HUD's gear (SettingsController) and the main menu's Settings page (#52) both show this panel; the
-- caller decides what a change does. Built at one design size and fitted to the screen with a UIScale.
-- Rows, tabs and the X are 50 px at full size, so they stay at least 44 px for thumbs on a landscape phone, where the
-- window shrinks to about 0.9. A toggle row is one button from edge to edge.
-- In a match a BACK TO MENU slab stands beside the window, not in it: a fifth line would shrink the others on a phone.
-- It is square, and narrower on a phone too narrow for that, so its width never shrinks the rows under 44 px at 568.
-- On gamepad the D-pad moves between rows, and left and right change the selected slider (hold to keep going).

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local UiKit = require(script.Parent.Parent.UiKit)
local MenuIcons = require(script.Parent.Parent.MainMenu.MenuIcons)
local SettingsModel = require(script.Parent.SettingsModel)

local SettingsPanel = {}

local Colors = UiStyle.Colors
local CREAM = UiStyle.World.CreamFloor -- the window and every unchosen face, as on the main menu's buttons
local STRIP = CREAM:Lerp(Colors.Ink, 0.1) -- a row: a slot sunk into the window
local PILL = CREAM:Lerp(Colors.Ink, 0.3) -- the switch's well
local WINDOW = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.92, 0.92, 0.92)) -- lit from the top
local WIDTH = 520 -- design size; a UIScale fits it to the screen
local MARGIN = 24 -- real px kept free, both sides together
local TOP = 34 -- the tabs' lower half and a gap: the tag and tabs sit on the top edge
local ROW = 50
local GAP = 3
local BOTTOM = 10
local SIDE = 14
local KNOB = 28
local BACK = 128 -- the BACK TO MENU slab's height, and its width where there is room
local BACK_MIN = 74 -- its narrowest: "BACK TO" still fits on one line on a 568 px phone
local BACK_AIR = 20 -- the slab's gap to the window and its outline
local REPEAT_AFTER = 0.35 -- seconds a D-pad press is held before it repeats
local REPEAT_EVERY = 0.05

-- The lit face and darker lip every pressable piece has (UiKit's slab, for frames that aren't UiKit buttons).
local LIP = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
	ColorSequenceKeypoint.new(0.77, Color3.new(0.9, 0.9, 0.9)),
	ColorSequenceKeypoint.new(0.78, Color3.new(0.62, 0.62, 0.62)),
	ColorSequenceKeypoint.new(1, Color3.new(0.62, 0.62, 0.62)),
})

SettingsPanel.ROW = ROW

-- The window's design height for its longest tab. TOP, GAP and BOTTOM are as tight as four lines need to stay 44 px
-- tall on a 568x320 phone (spec).
function SettingsPanel.height(lines: number): number
	return TOP + lines * (ROW + GAP) - GAP + BOTTOM
end

-- How far a window that tall shrinks to fit `screen`, with `room` px beside it. Room for the tag and tabs above (25)
-- and the shadow below (7), plus a little air; never below 0.4, so a zero-sized screen at Play start can't hide it.
function SettingsPanel.scale(screen: Vector2, height: number, room: number): number
	return math.clamp(math.min((screen.X - MARGIN) / (WIDTH + room), (screen.Y - 38) / height), 0.4, 1)
end

export type Panel = {
	frame: Frame,
	first: GuiObject, -- the first control, for GuiService.SelectedObject on gamepad
	show: (values: { [string]: number }, canLeave: boolean) -> (), -- `canLeave`: BACK TO MENU shows
}

local function corner(parent: GuiObject, radius: UDim)
	local round = Instance.new("UICorner")
	round.CornerRadius = radius
	round.Parent = parent
end

local function outline(parent: GuiObject, thickness: number)
	local line = Instance.new("UIStroke")
	line.Color = Colors.Ink
	line.Thickness = thickness
	line.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	line.Parent = parent
end

local function lip(parent: GuiObject)
	local gradient = Instance.new("UIGradient")
	gradient.Name = "Lip"
	gradient.Color = LIP
	gradient.Rotation = 90
	gradient.Parent = parent
end

local function box(name: string, parent: Instance, color: Color3): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.Parent = parent
	return frame
end

-- The bar (white track in an ink outline), its yellow fill and the chunky yellow knob. `onMove(fraction)` while
-- dragged or tapped, `onStep(delta)` from a gamepad. Returns the function that draws a 0..1 place.
local function slider(row: Frame, onMove: (number) -> (), onStep: (number) -> ()): (number) -> ()
	local hit = Instance.new("TextButton")
	hit.Name = "Slider"
	hit.Text = ""
	hit.BackgroundTransparency = 1
	hit.Position = UDim2.fromScale(0.4, 0)
	hit.Size = UDim2.new(0.6, -76, 1, 0)
	hit.Parent = row
	hit.NextSelectionLeft = hit
	hit.NextSelectionRight = hit

	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.Interactable = false
	bar.BackgroundColor3 = Colors.Text
	bar.BorderSizePixel = 0
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Position = UDim2.fromScale(0.5, 0.5)
	bar.Size = UDim2.new(1, -KNOB, 0, 14)
	corner(bar, UDim.new(0.5, 0))
	outline(bar, 3)
	bar.Parent = hit
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = Colors.Action
	fill.BorderSizePixel = 0
	corner(fill, UDim.new(0.5, 0))
	fill.Parent = bar
	local knob = Instance.new("Frame")
	knob.Name = "Knob"
	knob.BackgroundColor3 = Colors.Action
	knob.BorderSizePixel = 0
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Size = UDim2.fromOffset(KNOB, KNOB)
	corner(knob, UDim.new(0.5, 0))
	outline(knob, 3)
	lip(knob)
	knob.Parent = bar

	local dragging = false -- one finger (or the mouse) moves a slider at a time
	local presses = 0 -- the D-pad press a repeat belongs to; a newer press ends the older repeat
	-- A finger down when the app goes to the background never ends: free the slider for the next touch.
	UserInputService.WindowFocusReleased:Connect(function()
		dragging = false
	end)
	local function moveTo(input: InputObject)
		onMove((input.Position.X - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1))
	end
	local function held(input: InputObject): boolean
		return input.UserInputState ~= Enum.UserInputState.End and input.UserInputState ~= Enum.UserInputState.Cancel
	end
	hit.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if (kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch) and not dragging then
			dragging = true
			-- Follow this finger (or the mouse) until it lifts, also when it slides off the bar.
			moveTo(input)
			local moveKind = if kind == Enum.UserInputType.Touch then kind else Enum.UserInputType.MouseMovement
			local moved = UserInputService.InputChanged:Connect(function(change: InputObject)
				if change.UserInputType == moveKind and (moveKind ~= kind or change == input) then
					moveTo(change)
				end
			end)
			local ended: RBXScriptConnection
			ended = input.Changed:Connect(function()
				if not held(input) then
					dragging = false
					moved:Disconnect()
					ended:Disconnect()
				end
			end)
		elseif input.KeyCode == Enum.KeyCode.DPadLeft or input.KeyCode == Enum.KeyCode.DPadRight then
			local delta = if input.KeyCode == Enum.KeyCode.DPadLeft then -1 else 1
			presses += 1
			local press = presses
			onStep(delta)
			task.wait(REPEAT_AFTER)
			-- Stops on release, on a newer press, and once this slider isn't selected (moved off, panel closed).
			while held(input) and press == presses and GuiService.SelectedObject == hit do
				onStep(delta)
				task.wait(REPEAT_EVERY)
			end
		end
	end)

	return function(place: number)
		fill.Size = UDim2.fromScale(place, 1)
		knob.Position = UDim2.fromScale(place, 0.5)
	end
end

-- The ON/OFF switch: a dark pill holding both words, the live one on a lit, lipped half (green ON, red OFF).
-- The whole row is its button, so a thumb can't miss it. Returns it and the function that draws a value.
local function switch(row: Frame, onPress: () -> ()): (TextButton, (boolean) -> ())
	local button = Instance.new("TextButton")
	button.Name = "Switch"
	button.Text = ""
	button.BackgroundTransparency = 1
	button.Size = UDim2.fromScale(1, 1)
	button.Activated:Connect(onPress)
	button.Parent = row
	local pill = box("Pill", button, PILL)
	pill.Interactable = false
	pill.AnchorPoint = Vector2.new(1, 0.5)
	pill.Position = UDim2.new(1, -10, 0.5, 0)
	pill.Size = UDim2.fromOffset(132, 38)
	corner(pill, UDim.new(0, 10))
	outline(pill, 3)

	local live = box("Live", pill, Colors.Action)
	live.Interactable = false
	live.Size = UDim2.new(0.5, -3, 1, -6)
	corner(live, UDim.new(0, 7))
	lip(live)
	local words: { TextLabel } = {}
	for i, word in { "ON", "OFF" } do
		local label = UiKit.label(word, pill, 18)
		label.Text = word
		label.ZIndex = 2
		label.Position = UDim2.fromScale((i - 1) / 2, 0.12)
		label.Size = UDim2.fromScale(0.5, 0.66)
		words[i] = label
	end

	return button,
		function(on: boolean)
			live.Position = if on then UDim2.fromOffset(3, 3) else UDim2.new(0.5, 0, 0, 3)
			live.BackgroundColor3 = if on then Colors.Action else CREAM
			words[1].TextTransparency = if on then 0 else 0.35
			words[2].TextTransparency = if on then 0.35 else 0
		end
end

-- Builds the panel under `parent` with the default values until `show` is called. `onChange(id, value)` runs for
-- every change with the new value; `onClose` for the X, `onLeave` for BACK TO MENU.
function SettingsPanel.new(
	parent: GuiObject,
	onChange: (string, number) -> (),
	onClose: () -> (),
	onLeave: () -> ()
): Panel
	-- The holder is the design-size box the UIScale shrinks; the hard shadow and the window sit in it.
	local holder = Instance.new("Frame")
	holder.Name = "Settings"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Parent = parent
	local fitScale = Instance.new("UIScale")
	fitScale.Parent = holder

	local shadow = box("Shadow", holder, Colors.Ink)
	shadow.Position = UDim2.fromOffset(0, 7)
	shadow.Size = UDim2.fromScale(1, 1)
	corner(shadow, UDim.new(0, 16))
	local frame = box("Window", holder, CREAM)
	local light = Instance.new("UIGradient")
	light.Color = WINDOW
	light.Rotation = 90
	light.Parent = frame
	frame.Active = true -- a tap on the window never reaches the game behind it
	frame.SelectionGroup = true -- and a gamepad can't wander to the weapon slots or the menu behind it
	for _, side in { "Up", "Down", "Left", "Right" } do
		(frame :: any)[`SelectionBehavior{side}`] = Enum.SelectionBehavior.Stop
	end
	frame.Size = UDim2.fromScale(1, 1)
	corner(frame, UDim.new(0, 16))
	outline(frame, 4)

	-- The tag, tilted over the top-left corner.
	local tag = Instance.new("Frame")
	tag.Name = "Tag"
	tag.BackgroundTransparency = 1
	tag.AnchorPoint = Vector2.new(0, 0.5)
	tag.Position = UDim2.fromOffset(-6, 0)
	tag.Size = UDim2.fromOffset(196, 46)
	tag.Rotation = -2
	tag.ZIndex = 3
	tag.Parent = frame
	local tagShadow = box("Shadow", tag, Colors.Ink)
	tagShadow.Position = UDim2.fromOffset(0, 4)
	tagShadow.Size = UDim2.fromScale(1, 1)
	corner(tagShadow, UDim.new(0, 12))
	local tagFace = box("Face", tag, Colors.Action)
	tagFace.Size = UDim2.fromScale(1, 1)
	corner(tagFace, UDim.new(0, 12))
	outline(tagFace, 4)
	local tagText = Instance.new("TextLabel")
	tagText.Name = "Title"
	tagText.BackgroundTransparency = 1
	tagText.FontFace = UiStyle.Font
	tagText.Text = "SETTINGS"
	tagText.TextColor3 = Colors.Ink
	tagText.TextSize = 30
	tagText.Size = UDim2.fromScale(1, 1)
	tagText.Parent = tagFace

	local close = UiKit.closeButton(frame, onClose)
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.new(1, -8, 0, 8) -- over the corner
	close.ZIndex = 3
	close.Size = UDim2.fromOffset(ROW, ROW) -- 44 px or more after the phone fit

	local back = UiKit.button("BackToMenu", frame, "", "Secondary", onLeave)
	back.BackgroundColor3 = CREAM
	back.Position = UDim2.new(1, BACK_AIR - 4, 0, 60) -- under the X
	back.Size = UDim2.fromOffset(BACK, BACK)
	back.Visible = false
	local backIcon = MenuIcons.add(back, "Home")
	backIcon.AnchorPoint = Vector2.new(0.5, 0)
	backIcon.Position = UDim2.fromScale(0.5, 0)
	backIcon.Size = UDim2.fromScale(0.5, 0.5)
	local backText = UiKit.label("Label", back, 20)
	backText.Text = "Back to menu"
	backText.TextWrapped = true
	backText.Position = UDim2.fromScale(0.06, 0.52)
	backText.Size = UDim2.fromScale(0.88, 0.48)
	back.NextSelectionUp = close

	local values = SettingsModel.defaults()
	local draw: { [string]: () -> () } = {}
	local function change(item: SettingsModel.Item, value: number)
		if value ~= values[item.id] then
			values[item.id] = value
			draw[item.id]()
			onChange(item.id, value)
		end
	end

	local tabs: { [string]: { button: TextButton, page: Frame } } = {}
	local touchRows: { Frame } = {}

	-- Size the window to the longest tab, so it doesn't jump when the tabs switch, and fit it on the screen (never
	-- bigger than the design size).
	local function fit()
		local rows = 0
		for _, parts in tabs do
			local shown = 0
			for _, row in parts.page:GetChildren() do
				if row:IsA("Frame") then
					shown += 1
				end
			end
			rows = math.max(rows, shown)
		end
		local height = SettingsPanel.height(rows)
		holder.Size = UDim2.fromOffset(WIDTH, height)
		local room = 0
		if back.Visible then
			-- What the window alone leaves beside it.
			local free = (parent.AbsoluteSize.X - MARGIN) / SettingsPanel.scale(parent.AbsoluteSize, height, 0) - WIDTH
			local width = math.clamp(math.floor(free) - BACK_AIR, BACK_MIN, BACK)
			back.Size = UDim2.fromOffset(width, BACK)
			room = width + BACK_AIR
		end
		fitScale.Scale = SettingsPanel.scale(parent.AbsoluteSize, height, room)
		-- Window and slab centred together, 6 px low: the tag and tabs stick out more above than the shadow below.
		holder.Position = UDim2.new(0.5, -room / 2 * fitScale.Scale, 0.5, 6)
	end

	local function openTab(name: string)
		for tab, parts in tabs do
			local on = tab == name
			parts.page.Visible = on
			parts.button.BackgroundColor3 = if on then Colors.Action else CREAM
		end
	end

	for index, tab in SettingsModel.TABS do
		local button = UiKit.button(tab, frame, string.upper(tab), "Secondary", function()
			openTab(tab)
		end)
		button.TextColor3 = Colors.Ink
		button.AutoButtonColor = false -- hover would dull the yellow; the face still sinks when pressed
		button.AnchorPoint = Vector2.new(0, 0.5)
		button.Position = UDim2.fromOffset(214 + (index - 1) * 122, 0) -- on the top edge, right of the tag
		button.Size = UDim2.fromOffset(112, ROW)
		button.ZIndex = 2
		local textLimit = button:FindFirstChildOfClass("UITextSizeConstraint")
		if textLimit then
			textLimit.MaxTextSize = 22
		end

		local page = Instance.new("Frame")
		page.Name = tab .. "Page"
		page.BackgroundTransparency = 1
		page.Position = UDim2.fromOffset(SIDE, TOP)
		page.Size = UDim2.new(1, -SIDE * 2, 1, -TOP - BOTTOM)
		page.Parent = frame
		tabs[tab] = { button = button, page = page }
		local list = Instance.new("UIListLayout")
		list.SortOrder = Enum.SortOrder.LayoutOrder
		list.Padding = UDim.new(0, GAP)
		list.Parent = page

		-- Every row a device could show; touch-only rows hide on the others (showRows). They share the line of the
		-- toggle before them, so a phone's short screen never needs a fifth line.
		local line: Frame
		for order, item in SettingsModel.itemsIn(tab, Enum.PreferredInput.Touch) do
			if not item.touchOnly then
				line = Instance.new("Frame")
				line.Name = `Line{order}`
				line.BackgroundTransparency = 1
				line.LayoutOrder = order
				line.Size = UDim2.new(1, 0, 0, ROW)
				line.Parent = page
			end
			local row = box(item.id, line, STRIP)
			row.Size = UDim2.fromScale(1, 1)
			corner(row, UDim.new(0, 10))
			outline(row, 3)
			if item.touchOnly then
				row.AnchorPoint = Vector2.new(1, 0)
				row.Position = UDim2.fromScale(1, 0)
				table.insert(touchRows, row)
			end

			local label = UiKit.label("Label", row, 20)
			label.Text = item.label
			label.TextXAlignment = Enum.TextXAlignment.Left
			-- The row's full height, so a long name wraps to two lines on a phone.
			label.Position = UDim2.fromOffset(12, 3)
			label.Size = UDim2.new(0.4, -16, 1, -6)

			if item.kind == "Toggle" then
				local _, paint = switch(row, function()
					change(item, SettingsModel.step(item, values[item.id], 1))
				end)
				draw[item.id] = function()
					paint(values[item.id] == 1)
				end
			else
				local number = UiKit.number("Value", row, 20)
				number.AnchorPoint = Vector2.new(1, 0)
				number.Position = UDim2.new(1, -12, 0, 0)
				number.Size = UDim2.new(0, 52, 1, 0)
				number.TextXAlignment = Enum.TextXAlignment.Right
				local place = slider(row, function(fraction)
					change(item, SettingsModel.fromFraction(item, fraction))
				end, function(delta)
					change(item, SettingsModel.step(item, values[item.id], delta))
				end)
				draw[item.id] = function()
					number.Text = SettingsModel.text(item, values[item.id])
					place(SettingsModel.fraction(item, values[item.id]))
				end
			end
			draw[item.id]()
		end
	end

	local function showRows()
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		for _, row in touchRows do
			row.Visible = touch
			for _, half in (row.Parent :: Frame):GetChildren() do
				(half :: Frame).Size = if touch then UDim2.new(0.5, -5, 1, 0) else UDim2.fromScale(1, 1)
			end
		end
		fit()
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(showRows)
	parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	-- Every word in ink capitals, as on the menu's cream buttons; the X keeps the kit's own look. The kit's
	-- ink text outline is off: on ink letters it fills the gaps and smears them into blobs.
	for _, object in frame:GetDescendants() do
		if
			(object:IsA("TextLabel") or object:IsA("TextButton"))
			and not object:IsDescendantOf(close)
			and object ~= close
		then
			local text = object :: any -- the type checker can't assign through the two-class union
			text.TextColor3 = Colors.Ink
			text.Text = string.upper(text.Text)
			for _, line in object:GetChildren() do
				if line:IsA("UIStroke") and line.ApplyStrokeMode == Enum.ApplyStrokeMode.Contextual then
					line.Enabled = false
				end
			end
		end
	end
	openTab("Game")
	showRows()

	return {
		frame = holder,
		first = tabs.Game.button,
		show = function(new: { [string]: number }, canLeave: boolean)
			back.Visible = canLeave
			local x = close :: any -- the type checker refuses nil here, the engine does not
			x.NextSelectionDown = if canLeave then back else nil
			for id, value in new do
				if draw[id] then
					values[id] = value
					draw[id]()
				end
			end
			fit()
		end,
	}
end

return SettingsPanel
