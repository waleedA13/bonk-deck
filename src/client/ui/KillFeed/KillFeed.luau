--!strict
-- The kill feed (#17), look approved by shakoifish-dotcom on 2026-12-13 (feed A): navy pills top-right, newest on
-- top, "attacker [weapon] victim"; lines with the local player get a yellow outline. Rules in KillFeedModel (spec).
-- Redrawn only when a line comes or goes (a Knockout, or prune once a second), never per frame.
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
local LINE_HEIGHT = 30 -- px
local ICON = 34 -- px wide
local NAME_WIDTH = 104 -- px, fits NAME_MAX at 16 px on a phone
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

local function nameLabel(parent: Instance, text: string, order: number, align: Enum.TextXAlignment)
	local label = UiKit.label(`Name{order}`, parent, 16)
	label.LayoutOrder = order
	label.Size = UDim2.fromOffset(NAME_WIDTH, LINE_HEIGHT - 8)
	label.TextXAlignment = align
	label.Text = KillFeedModel.name(text)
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
		if line.attacker then
			nameLabel(pill, s.name(line.attacker), 1, Enum.TextXAlignment.Right)
		end
		icon(pill, line.icon)
		nameLabel(pill, s.name(line.victim), 3, Enum.TextXAlignment.Left)
	end
end

function KillFeed.onKnockout(payload: Types.KnockoutPayload)
	local s = current()
	if KillFeedModel.push(s.feed, payload, Players.LocalPlayer.UserId, Workspace:GetServerTimeNow()) then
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
	list.Position = UDim2.new(1, -10, 0, 64) -- under the HUD's top row
	list.Size = UDim2.fromOffset(2 * NAME_WIDTH + ICON + 40, KillFeedModel.MAX_LINES * (LINE_HEIGHT + 5))
	local layout = Instance.new("UIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.Padding = UDim.new(0, 5)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	list.Parent = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local s: State = { feed = KillFeedModel.new(), list = list, name = defaultName, running = true, connections = {} }
	state = s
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
