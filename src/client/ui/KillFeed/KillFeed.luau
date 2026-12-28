--!strict
-- The kill feed (#17), look approved by shakoifish-dotcom on 2026-12-13 (feed A): navy pills top-right, newest on
-- top, "attacker [weapon] victim"; lines with the local player get a yellow outline. Rules in KillFeedModel (spec).
-- Redrawn only when a line comes or goes (a Knockout, or prune once a second), the pop-up words come or go on a phone
-- or the screen changes size, never per frame.
-- Weapon icons are drawn from frames until #10's art exists; the launcher's is a picture (KillFeed.Images).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Types = require(ReplicatedStorage.Shared.Types)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Fighters = require(script.Parent.Parent.Parent.Fighters)
local UiKit = require(script.Parent.Parent.UiKit)
local KillFeedModel = require(script.Parent.KillFeedModel)

local KillFeed = {}

local Colors = UiStyle.Colors
local LINE_HEIGHT = KillFeedModel.LINE_HEIGHT
local ICON = 34 -- px wide
local ICON_COLORS = table.freeze({
	ChickenBlaster = UiStyle.World.RubberYellow,
	NoodleSniper = UiStyle.World.BerryMilk,
	FoodLauncher = UiStyle.World.BerryMilk, -- its ring and plate (LauncherFx.COLOR); its shape tells it from the sniper
	Generic = UiStyle.World.Steel,
	Storm = Colors.Danger,
})
-- Uploaded icon art by icon kind (#157: launcher_killfeed_icon.png, vault note for I-157). A kind that isn't here gets
-- the badge drawn from frames below.
KillFeed.Images = {
	FoodLauncher = "rbxassetid://76120731644584",
}

export type Namer = (userId: number) -> string

type State = {
	feed: KillFeedModel.Feed,
	list: Frame,
	layout: KillFeedModel.Layout,
	keep: number?, -- fewer lines than fit, while the pop-up words share the corner
	name: Namer,
	running: boolean,
	connections: { RBXScriptConnection },
}

local state: State? = nil

local function current(): State
	return assert(state, "KillFeed.start() has not run")
end

local function defaultName(userId: number): string
	return Fighters.name(userId) or "Player"
end

local function stroke(object: GuiObject, color: Color3, thickness: number)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = object
end

local function nameLabel(parent: Instance, text: string, order: number, align: Enum.TextXAlignment, width: number)
	local label = UiKit.label(`Name{order}`, parent, 16)
	label.LayoutOrder = order
	label.Size = UDim2.fromOffset(width, LINE_HEIGHT - 8)
	label.TextXAlignment = align
	label.Text = if text == "" then "?" else text
	-- One line at 16 px, or 14 when the name is long. Not TextScaled: it wraps, and wrapped text can lose its "...".
	label.TextScaled = false
	label.TextWrapped = false
	label.TextSize = 16
	if label.TextBounds.X > width then
		label.TextSize = UiStyle.MinText
	end
	label.TextTruncate = Enum.TextTruncate.AtEnd
end

-- A small weapon badge: a coloured slab with an ink outline (Storm gets a jagged red bolt shape, the food
-- launcher a round jelly on a plate).
local function icon(parent: Instance, kind: string)
	local holder = Instance.new("Frame")
	holder.Name = `Icon{kind}`
	holder.LayoutOrder = 2
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(ICON, LINE_HEIGHT - 8)
	local image = KillFeed.Images[kind]
	if image and image ~= "" then
		local picture = Instance.new("ImageLabel")
		picture.Name = "Picture"
		picture.BackgroundTransparency = 1
		picture.AnchorPoint = Vector2.new(0.5, 0.5)
		picture.Position = UDim2.fromScale(0.5, 0.5)
		picture.Size = UDim2.fromOffset(LINE_HEIGHT - 4, LINE_HEIGHT - 4)
		picture.ScaleType = Enum.ScaleType.Fit
		picture.Image = image
		picture.Parent = holder
		holder.Parent = parent
		return
	end
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.AnchorPoint = Vector2.new(0.5, 0.5)
	body.Position = UDim2.fromScale(0.5, 0.5)
	body.BackgroundColor3 = ICON_COLORS[kind] or ICON_COLORS.Generic
	body.Size = if kind == "Storm"
		then UDim2.fromOffset(14, 14)
		elseif kind == "FoodLauncher" then UDim2.fromOffset(16, 16)
		else UDim2.fromOffset(ICON - 6, 10)
	body.Rotation = if kind == "Storm" then 45 else 0
	local c = Instance.new("UICorner")
	c.CornerRadius = if kind == "FoodLauncher" then UDim.new(0.5, 0) else UDim.new(0, 3)
	c.Parent = body
	stroke(body, Colors.Ink, 2)
	body.Parent = holder
	if kind == "FoodLauncher" then
		local plate = Instance.new("Frame")
		plate.Name = "Plate"
		plate.AnchorPoint = Vector2.new(0.5, 0)
		plate.Position = UDim2.new(0.5, 0, 0.5, 6)
		plate.Size = UDim2.fromOffset(ICON - 8, 4)
		plate.BackgroundColor3 = ICON_COLORS.Generic
		stroke(plate, Colors.Ink, 2)
		plate.Parent = holder
	elseif kind ~= "Storm" then
		local grip = Instance.new("Frame")
		grip.Name = "Grip"
		grip.AnchorPoint = Vector2.new(0, 0)
		grip.Position = UDim2.new(0.5, -10, 0.5, 3)
		grip.Size = UDim2.fromOffset(6, 9)
		grip.BackgroundColor3 = body.BackgroundColor3
		stroke(grip, Colors.Ink, 2)
		grip.Parent = holder
	end
	holder.Parent = parent
end

local function redraw(s: State)
	for _, child in s.list:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	for i, line in s.feed.lines do
		if i > (s.keep or s.layout.lines) then
			break -- no room for the older ones on this screen
		end
		local pill = UiKit.panel(`Line{i}`, s.list)
		pill.LayoutOrder = i
		pill.AutomaticSize = Enum.AutomaticSize.X
		pill.Size = UDim2.fromOffset(0, LINE_HEIGHT)
		if line.mine then
			stroke(pill, Colors.Action, 2.5)
		end
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 10)
		pad.PaddingRight = UDim.new(0, 10)
		pad.Parent = pill
		local row = Instance.new("UIListLayout")
		row.FillDirection = Enum.FillDirection.Horizontal
		row.VerticalAlignment = Enum.VerticalAlignment.Center
		row.Padding = UDim.new(0, 6)
		row.SortOrder = Enum.SortOrder.LayoutOrder
		row.Parent = pill
		local victim, attacker = KillFeedModel.names(line, s.name)
		if attacker then
			nameLabel(pill, attacker, 1, Enum.TextXAlignment.Right, s.layout.nameWidth)
		end
		icon(pill, line.icon)
		nameLabel(pill, victim, 3, Enum.TextXAlignment.Left, s.layout.nameWidth)
	end
end

function KillFeed.onKnockout(payload: Types.KnockoutPayload)
	local s = current()
	if KillFeedModel.push(s.feed, payload, Players.LocalPlayer.UserId, Workspace:GetServerTimeNow()) then
		redraw(s)
	end
end

-- Only the newest `lines` while the pop-up words are under them on a phone (ui/Callouts), nil: as many as fit.
function KillFeed.keep(lines: number?)
	local s = state
	if s and s.keep ~= lines then
		s.keep = lines
		redraw(s)
	end
end

-- For the preview: names for dummies.
function KillFeed.setNamer(name: Namer)
	current().name = name
end

function KillFeed.start()
	if state then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "KillFeed"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 4
	local list = Instance.new("Frame")
	list.Name = "Lines"
	list.BackgroundTransparency = 1
	list.AnchorPoint = Vector2.new(1, 0)
	local layout = Instance.new("UIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.Padding = UDim.new(0, KillFeedModel.LINE_GAP)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	list.Parent = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local s: State = {
		feed = KillFeedModel.new(),
		list = list,
		layout = KillFeedModel.layout(gui.AbsoluteSize),
		name = defaultName,
		running = true,
		connections = {},
	}
	state = s
	local function fit()
		s.layout = KillFeedModel.layout(gui.AbsoluteSize)
		list.Position = UDim2.new(1, -KillFeedModel.RIGHT, 0, s.layout.top)
		list.Size = UDim2.fromOffset(
			KillFeedModel.lineWidth(s.layout.nameWidth),
			s.layout.lines * (LINE_HEIGHT + KillFeedModel.LINE_GAP)
		)
		redraw(s)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit) -- dies with the gui
	fit()
	task.spawn(function()
		while s.running do
			task.wait(1)
			if KillFeedModel.prune(s.feed, Workspace:GetServerTimeNow()) then
				redraw(s)
			end
		end
	end)
	task.spawn(function()
		local Remotes = require(ReplicatedStorage.Shared.Remotes)
		if state ~= s then
			return
		end
		table.insert(s.connections, Remotes.Knockout.OnClientEvent:Connect(KillFeed.onKnockout))
	end)
end

return KillFeed
