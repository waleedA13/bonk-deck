--!strict
-- LEAVE THE MATCH?: the small window between the MENU button (or M) and the main menu, so nobody leaves a fight by
-- accident. A pink lunch tray, as the Settings window is a blue one: the question on its rim, STAY first and green. It
-- only draws and says when it opens or closes; MenuController frees the mouse and turns combat off meanwhile.
-- Nothing moves, so Reduced Motion needs no other version.
-- Spec: tests/unit/client/ui/MainMenu/LeaveBox.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local UiKit = require(script.Parent.Parent.UiKit)
local MenuIcons = require(script.Parent.MenuIcons)

local LeaveBox = {}

local Colors = UiStyle.Colors
local Paint = UiStyle.Menu.Paint
local HEIGHT = 222 -- design px of the box; its panel starts under the rim that holds the question
local RIM = 46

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
	button.Position = UDim2.fromOffset(x, HEIGHT - 86)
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
	gui.ClipToDeviceSafeArea = false -- the tap catcher reaches the screen's real edges
	gui.DisplayOrder = 23 -- over the draft, the map vote, the awards and Settings
	gui.Enabled = false

	local catcher = Instance.new("Frame")
	catcher.Name = "TapCatcher"
	catcher.Active = true -- takes the taps meant for the fight
	catcher.BackgroundTransparency = 1 -- no film: the fight stays clear, and it goes on
	catcher.AnchorPoint = Vector2.new(0.5, 0.5)
	catcher.Position = UDim2.fromScale(0.5, 0.5)
	catcher.Size = UDim2.fromScale(2, 2) -- also under the top bar and beside a notch
	catcher.Parent = gui

	local window, holder = UiKit.sticker("Window", gui, Paint.Pink.face, UDim.new(0, 16))
	holder.Interactable = true -- a sticker is for looking at; this one holds the buttons
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromOffset(420, HEIGHT)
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

	local title = UiKit.label("Title", window, 34)
	title.Text = "LEAVE THE MATCH?"
	title.Position = UDim2.fromOffset(12, 4)
	title.Size = UDim2.new(1, -24, 0, RIM - 6)
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.BackgroundColor3 = UiStyle.Menu.Panel
	panel.Position = UDim2.fromOffset(8, RIM)
	panel.Size = UDim2.new(1, -16, 1, -RIM - 10)
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0, 13)
	round.Parent = panel
	local edge = Instance.new("UIStroke")
	edge.Color = Colors.Ink
	edge.Thickness = UiStyle.Outline.ArtWindow
	edge.Parent = panel
	panel.Parent = window

	local note = words("Note", window, "The match keeps going! If you leave, you lose your cards.", 22)
	note.Position = UDim2.fromOffset(20, RIM + 10)
	note.Size = UDim2.new(1, -40, 0, 66)

	local stay = choice("Stay", window, "Play", 16, close)
	local leaveButton = choice("Leave", window, "Home", 216, leave)
	UiKit.paint(stay, Paint.Green)
	UiKit.paint(leaveButton, Paint.Red)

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
