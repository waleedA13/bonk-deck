--!strict
-- The Practice Range's stats board (#24): a panel on the left with one row per stat, each an icon drawn from
-- frames and a number, plus a reset button. No words (Lucas): icons, numbers and key names only, except one line beside
-- the board: how weak the gun in hand gets far away (#310). The starter pistol has no card to say it on.
--   rows: Crosshair accuracy %, Target knockdowns, Dodge dodges, Clock timed test (live, then the last time),
--   gold Clock best test time
--   reset: a circular-arrow button with the device's key chip (T, gamepad L3); touch taps it
-- Scaled with the HUD (HudModel.scale), like every other screen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local HudModel = require(script.Parent.Parent.ui.HudModel)
local UiKit = require(script.Parent.Parent.ui.UiKit)

local RangeView = {}

export type Row = "Accuracy" | "Downs" | "Dodges" | "Time" | "Best"

export type View = {
	gui: ScreenGui,
	root: Frame,
	scale: UIScale,
	values: { [string]: TextLabel },
	reset: TextButton,
	resetChip: TextLabel,
	far: TextLabel,
}

local Colors = UiStyle.Colors
local ROW = 40 -- px per row at HUD scale 1
local WIDTH = 150
local FAR_SIZE = 19 -- text px at HUD scale 1: still 14 on the smallest phone (HudModel.MIN_SCALE)
local POP = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local ROWS: { Row } = { "Accuracy", "Downs", "Dodges", "Time", "Best" }

local function frame(name: string, parent: Instance, size: UDim2, position: UDim2, color: Color3?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Size = size
	f.Position = position
	f.BackgroundColor3 = color or Colors.Text
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

local function corner(object: GuiObject, scale: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(scale, 0)
	c.Parent = object
end

local function ink(object: GuiObject, thickness: number)
	local s = Instance.new("UIStroke")
	s.Color = Colors.Ink
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = object
end

local function ring(parent: Frame, size: number, color: Color3, thickness: number): Frame
	local r = frame("Ring", parent, UDim2.fromScale(size, size), UDim2.fromScale(0.5, 0.5))
	r.BackgroundTransparency = 1
	corner(r, 0.5)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Parent = r
	return r
end

-- A crosshair: white ring and four ticks around an action-colour dot.
local function crosshair(parent: Frame)
	ring(parent, 0.62, Colors.Text, 4)
	for i, at in { Vector2.new(0.5, 0.08), Vector2.new(0.5, 0.92), Vector2.new(0.08, 0.5), Vector2.new(0.92, 0.5) } do
		local tall = i <= 2
		local tick = frame(
			"Tick",
			parent,
			if tall then UDim2.fromScale(0.09, 0.22) else UDim2.fromScale(0.22, 0.09),
			UDim2.fromScale(at.X, at.Y)
		)
		ink(tick, 1)
	end
	corner(frame("Dot", parent, UDim2.fromScale(0.14, 0.14), UDim2.fromScale(0.5, 0.5), Colors.Action), 0.5)
end

-- A target board: Berry and cream rings, like the range's lunch-tray targets.
local function target(parent: Frame)
	local outer = frame("Outer", parent, UDim2.fromScale(0.9, 0.9), UDim2.fromScale(0.5, 0.5), UiStyle.World.BerryMilk)
	corner(outer, 0.5)
	ink(outer, 2)
	corner(frame("Mid", parent, UDim2.fromScale(0.55, 0.55), UDim2.fromScale(0.5, 0.5), UiStyle.World.CreamFloor), 0.5)
	corner(frame("Eye", parent, UDim2.fromScale(0.25, 0.25), UDim2.fromScale(0.5, 0.5), UiStyle.World.BerryMilk), 0.5)
end

-- A dash: a little body with speed lines behind it.
local function dodge(parent: Frame)
	local body = frame("Body", parent, UDim2.fromScale(0.32, 0.62), UDim2.fromScale(0.68, 0.5))
	corner(body, 0.35)
	ink(body, 2)
	for i, y in { 0.3, 0.5, 0.7 } do
		local line = frame("Speed", parent, UDim2.fromScale(0.34 - i * 0.04, 0.09), UDim2.fromScale(0.28, y))
		corner(line, 0.5)
		ink(line, 1)
	end
end

-- A clock face with two hands; gold for the best time.
local function clock(parent: Frame, gold: boolean)
	local face = frame(
		"Face",
		parent,
		UDim2.fromScale(0.82, 0.82),
		UDim2.fromScale(0.5, 0.5),
		if gold then Colors.Action else Colors.Text
	)
	corner(face, 0.5)
	ink(face, 2)
	local minute = frame("Minute", face, UDim2.fromScale(0.08, 0.36), UDim2.fromScale(0.5, 0.33), Colors.Ink)
	minute.BorderSizePixel = 0
	local hour = frame("Hour", face, UDim2.fromScale(0.26, 0.08), UDim2.fromScale(0.62, 0.5), Colors.Ink)
	hour.BorderSizePixel = 0
end

local ICONS: { [string]: (Frame) -> () } = {
	Accuracy = crosshair,
	Downs = target,
	Dodges = dodge,
	Time = function(parent)
		clock(parent, false)
	end,
	Best = function(parent)
		clock(parent, true)
	end,
}

local function keyChip(parent: Instance): TextLabel
	local chip = UiKit.label("Key", parent, 16)
	chip.AnchorPoint = Vector2.new(0.5, 0)
	chip.Position = UDim2.new(0.5, 0, 1, 6)
	chip.Size = UDim2.fromOffset(64, 24)
	chip.BackgroundTransparency = 0
	chip.BackgroundColor3 = Colors.Text
	chip.TextColor3 = Colors.Ink
	chip.Visible = false
	corner(chip, 0.3)
	ink(chip, 2)
	return chip
end

function RangeView.new(parent: Instance, onReset: () -> ()): View
	local gui = Instance.new("ScreenGui")
	gui.Name = "PracticeRange"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 5 -- over the HUD, under the settings screen
	gui.Enabled = false
	gui.Parent = parent

	local root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = root

	local margin = HudModel.Sizes.Margin
	local panel = UiKit.panel("Stats", root)
	panel.AnchorPoint = Vector2.new(0, 0.5)
	panel.Position = UDim2.new(0, margin, 0.45, 0)
	panel.Size = UDim2.fromOffset(WIDTH, #ROWS * ROW + 12)

	local values: { [string]: TextLabel } = {}
	for i, row in ROWS do
		local y = 6 + (i - 1) * ROW + ROW / 2
		local icon = frame(row, panel, UDim2.fromOffset(28, 28), UDim2.fromOffset(24, y))
		icon.BackgroundTransparency = 1
		ICONS[row](icon)
		local value = UiKit.number(row .. "Value", panel, 24)
		value.AnchorPoint = Vector2.new(0, 0.5)
		value.Position = UDim2.fromOffset(48, y)
		value.Size = UDim2.fromOffset(WIDTH - 56, ROW - 6)
		value.TextXAlignment = Enum.TextXAlignment.Left
		value.Text = "-"
		values[row] = value
	end

	-- beside the board, not over it: on a small phone that is where Roblox's own buttons are
	local far = UiKit.label("Far", root, FAR_SIZE)
	far.Position = UDim2.new(0, margin + WIDTH + 8, 0.45, -(#ROWS * ROW / 2 + 6))
	far.Size = UDim2.fromOffset(WIDTH, 52)
	far.TextXAlignment = Enum.TextXAlignment.Left
	far.TextYAlignment = Enum.TextYAlignment.Top
	far.TextWrapped = true
	far.Visible = false

	local reset = UiKit.button("Reset", root, "", "Secondary", onReset)
	-- A drawn circular arrow: FredokaOne has no ↺ glyph.
	local arrow = frame("Arrow", reset, UDim2.fromScale(0.62, 0.62), UDim2.fromScale(0.5, 0.45))
	arrow.BackgroundTransparency = 1
	ring(arrow, 0.8, Colors.Text, 4)
	local head = frame("Head", arrow, UDim2.fromScale(0.3, 0.3), UDim2.fromScale(0.86, 0.18))
	head.Rotation = 45
	ink(head, 2)
	reset.AnchorPoint = Vector2.new(0, 0)
	-- at the top, right of the far line: under the board is where a thumb starts to walk
	reset.Position = UDim2.new(0, margin + 2 * (WIDTH + 8), 0.45, -(#ROWS * ROW / 2 + 6))

	return {
		gui = gui,
		root = root,
		scale = scale,
		values = values,
		reset = reset,
		resetChip = keyChip(reset),
		far = far,
	}
end

function RangeView.applyScale(view: View, safeArea: Vector2)
	local s = HudModel.scale(safeArea)
	view.scale.Scale = s
	view.root.Size = UDim2.fromScale(1 / s, 1 / s)
	local tap = math.max(UiStyle.MinTouch + 4, math.ceil(UiStyle.MinTouch / s)) -- never under MinTouch on the screen
	view.reset.Size = UDim2.fromOffset(tap, tap)
end

-- Writes every row: accuracy as a percent ("-" before the first shot), counts, and times already formatted.
function RangeView.show(
	view: View,
	accuracy: number?,
	downs: number,
	dodges: number,
	time: string,
	best: string,
	resetKey: string?
)
	view.values.Accuracy.Text = if accuracy then `{accuracy}%` else "-"
	view.values.Downs.Text = tostring(downs)
	view.values.Dodges.Text = tostring(dodges)
	view.values.Time.Text = time
	view.values.Best.Text = best
	view.resetChip.Text = resetKey or ""
	view.resetChip.Visible = resetKey ~= nil
end

-- The line for the gun in hand ("40% damage past 80 studs"); nil hides it.
function RangeView.setFar(view: View, line: string?)
	view.far.Text = line or ""
	view.far.Visible = line ~= nil
end

-- Only the test time, for the live timer while a test runs.
function RangeView.setTime(view: View, time: string)
	view.values.Time.Text = time
end

-- The reward beat for a finished test: the time pops (skipped under reduced motion).
function RangeView.beat(view: View, row: Row, reducedMotion: boolean)
	local label = view.values[row]
	if reducedMotion then
		return
	end
	local pop = Instance.new("UIScale")
	pop.Scale = 1.5
	pop.Parent = label
	local tween = TweenService:Create(pop, POP, { Scale = 1 })
	tween.Completed:Once(function()
		pop:Destroy()
	end)
	tween:Play()
end

return RangeView
