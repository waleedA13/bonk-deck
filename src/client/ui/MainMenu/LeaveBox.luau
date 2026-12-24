--!strict
-- LEAVE THE MATCH?: the small window between the MENU button (or M) and the main menu, so nobody leaves a fight by
-- accident. In the Settings window's look: cream in an ink outline, a tilted yellow tag, STAY first and yellow. It
-- only draws and says when it opens or closes; MenuController frees the mouse and turns combat off meanwhile.
-- Nothing moves, so Reduced Motion needs no other version.
-- Spec: tests/unit/client/ui/MainMenu/LeaveBox.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local UiKit = require(script.Parent.Parent.UiKit)
local MenuIcons = require(script.Parent.MenuIcons)

local LeaveBox = {}

local Colors = UiStyle.Colors

export type LeaveBox = {
	gui: ScreenGui,
	stay: TextButton, -- the first choice, for GuiService.SelectedObject on gamepad
	open: () -> (),
	close: () -> (), -- STAY, gamepad B or M again
	leave: () -> (),
}

-- Ink words without the kit's ink stroke, which would smear them.
local function words(name: string, parent: Instance, text: string, size: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.FontFace = UiStyle.Font
	label.Text = text
	label.TextColor3 = Colors.Ink
	label.TextSize = size
	label.TextWrapped = true
	label.Parent = parent
	return label
end

local function choice(name: string, parent: Instance, icon: MenuIcons.Name, x: number, onPress: () -> ()): TextButton
	local button = UiKit.button(name, parent, "", "Primary", onPress)
	button.Position = UDim2.fromOffset(x, 112)
	button.Size = UDim2.fromOffset(188, 64)
	local row = Instance.new("Frame")
	row.Name = "Face"
	row.BackgroundTransparency = 1
	row.Interactable = false
	row.Size = UDim2.fromScale(1, 1)
	row.Parent = button
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.Parent = row
	MenuIcons.add(row, icon).Size = UDim2.fromScale(0.9, 0.9)
	local label = words("Word", row, string.upper(name), 28)
	label.LayoutOrder = 1
	label.TextWrapped = false
	label.AutomaticSize = Enum.AutomaticSize.XY
	return button
end

-- `onChanged(open)` runs once for every real change, `onLeave` after the box has closed.
function LeaveBox.new(parent: Instance, onChanged: (open: boolean) -> (), onLeave: () -> ()): LeaveBox
	local gui = Instance.new("ScreenGui")
	gui.Name = "LeaveBox" -- CardBarController hides the hand behind it by this name
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ClipToDeviceSafeArea = false -- the dim reaches the screen's real edges
	gui.DisplayOrder = 23 -- over the draft, the map vote, the awards and Settings
	gui.Enabled = false

	local dim = Instance.new("Frame")
	dim.Name = "Dim"
	dim.Active = true -- takes the taps meant for the fight
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 0.45
	dim.BorderSizePixel = 0
	dim.AnchorPoint = Vector2.new(0.5, 0.5)
	dim.Position = UDim2.fromScale(0.5, 0.5)
	dim.Size = UDim2.fromScale(2, 2) -- also under the top bar and beside a notch
	dim.Parent = gui

	local window, holder = UiKit.sticker("Window", gui, UiStyle.World.CreamFloor, UDim.new(0, 16))
	holder.Interactable = true -- a sticker is for looking at; this one holds the buttons
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromOffset(420, 194)
	holder.ZIndex = 2
	window.SelectionGroup = true -- the D-pad stays on STAY and LEAVE
	for _, side in { "Up", "Down", "Left", "Right" } do
		(window :: any)[`SelectionBehavior{side}`] = Enum.SelectionBehavior.Stop
	end

	local function set(open: boolean)
		if gui.Enabled ~= open then
			window.Interactable = open -- a button that closes the box under the mouse would keep its hover shade
			gui.Enabled = open
			onChanged(open)
		end
	end
	local function close()
		set(false)
	end
	local function leave()
		if gui.Enabled then
			set(false)
			onLeave()
		end
	end

	local tag, tagHolder = UiKit.sticker("Tag", window, Colors.Action, UDim.new(0, 12))
	tagHolder.Position = UDim2.fromOffset(-8, -24)
	tagHolder.Size = UDim2.fromOffset(328, 46)
	tagHolder.Rotation = -2
	words("Title", tag, "LEAVE THE MATCH?", 28).Size = UDim2.fromScale(1, 1)

	local note = words("Note", window, "The match keeps going! If you leave, you lose your cards.", 22)
	note.Position = UDim2.fromOffset(20, 32)
	note.Size = UDim2.new(1, -40, 0, 66)

	local stay = choice("Stay", window, "Play", 16, close)
	local leaveButton = choice("Leave", window, "Home", 216, leave)
	leaveButton.BackgroundColor3 = Colors.Danger

	gui.Parent = parent
	return {
		gui = gui,
		stay = stay,
		open = function()
			set(true)
		end,
		close = close,
		leave = leave,
	}
end

return LeaveBox
