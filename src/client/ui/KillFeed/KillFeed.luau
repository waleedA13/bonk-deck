--!strict
-- The kill feed (#17), look approved by shakoifish-dotcom on 2026-12-13 (feed A): navy pills top-right, newest on
-- top, "attacker [weapon] victim"; lines with the local player get a yellow outline. Rules in KillFeedModel (spec).
-- Touched only when a line comes or goes (a Knockout, or prune once a second), a phone's pop-up or its words come or go
-- in the same corner, or the screen changes size, never per frame.
-- A gun is its real model (WeaponPicture), the launcher a picture (KillFeed.Images), anything else a badge of frames.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Types = require(ReplicatedStorage.Shared.Types)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Fighters = require(script.Parent.Parent.Parent.Fighters)
local Knockouts = require(script.Parent.Parent.Knockouts.Knockouts)
local ScopedHud = require(script.Parent.Parent.ScopedHud)
local UiKit = require(script.Parent.Parent.UiKit)
local WeaponPicture = require(script.Parent.Parent.WeaponPicture)
local KillFeedModel = require(script.Parent.KillFeedModel)

local KillFeed = {}

local Colors = UiStyle.Colors
local LINE_HEIGHT = KillFeedModel.LINE_HEIGHT
local ICON = 34 -- px wide
local PADDING, GAP = 10, 6 -- px in a line: at its ends and between its pieces
local ICON_COLORS = table.freeze({
	ChickenBlaster = UiStyle.World.RubberYellow,
	NoodleSniper = UiStyle.World.BerryMilk,
	FoodLauncher = UiStyle.World.BerryMilk, -- its ring and plate (LauncherFx.COLOR); its shape tells it from the sniper
	Generic = UiStyle.World.Steel,
	Storm = Colors.Danger,
})
-- Uploaded icon art by icon kind (#157: launcher_killfeed_icon.png, vault note for I-157). A kind that isn't here gets
-- its model, or without one the badge drawn from frames below.
KillFeed.Images = {
	FoodLauncher = "rbxassetid://76120731644584",
}

export type Namer = (userId: number) -> string
type Drawn = { [KillFeedModel.Line]: Frame }

type State = {
	feed: KillFeedModel.Feed,
	list: Frame,
	layout: KillFeedModel.Layout,
	keep: number?, -- fewer lines than fit, while the pop-up words share the corner
	name: Namer,
	drawn: Drawn,
	covered: boolean, -- a phone's pop-up is where the older lines are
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
function KillFeed.icon(parent: Instance, kind: string)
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
	local gun = WeaponPicture.new(kind, holder)
	if gun.CurrentCamera then
		holder.Parent = parent
		return
	end
	gun:Destroy() -- no model by that name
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

-- How many knockouts in a row (#315): the pop-up's burst with the number, over the line's left end. From 5 it has a
-- badge of its own.
local function tag(pill: Frame, streak: number)
	local spot = Instance.new("Frame") -- takes no room in the row
	spot.Name = "Tag"
	spot.BackgroundTransparency = 1
	spot.Size = UDim2.new()
	spot.Parent = pill
	local size = KillFeedModel.TAG
	local burst = Instance.new("ImageLabel")
	burst.Name = "Burst"
	burst.BackgroundTransparency = 1
	burst.Image = if streak >= 5 then Knockouts.Images.Five else Knockouts.Images.Bonk
	burst.ScaleType = Enum.ScaleType.Fit
	burst.AnchorPoint = Vector2.new(0, 0.5)
	burst.Position = UDim2.fromOffset(-(PADDING + KillFeedModel.TAG_ROOM - GAP) - KillFeedModel.TAG_OUT, 0)
	burst.Size = UDim2.fromOffset(size.X, size.Y)
	burst.Parent = spot
	local number = UiKit.number("Streak", burst, 24)
	number.Size = UDim2.fromScale(1, 1)
	number.Rotation = -6
	number.Text = tostring(streak)
	number.TextColor3 = Colors.Action
end

-- One line: "attacker [weapon] victim", with the tag of a streak on its left end.
function KillFeed.line(parent: Instance, line: KillFeedModel.Line, layout: KillFeedModel.Layout, name: Namer): Frame
	local pill = UiKit.panel("Line", parent)
	pill.AutomaticSize = Enum.AutomaticSize.X
	pill.Size = UDim2.fromOffset(0, LINE_HEIGHT)
	if line.mine then
		stroke(pill, Colors.Action, 2.5)
	end
	local streak = line.streak
	local pad = Instance.new("UIPadding")
	-- The tag takes no room, but the row leaves a gap after it.
	pad.PaddingLeft = UDim.new(0, PADDING + (if streak then KillFeedModel.TAG_ROOM - GAP else 0))
	pad.PaddingRight = UDim.new(0, PADDING)
	pad.Parent = pill
	local row = Instance.new("UIListLayout")
	row.FillDirection = Enum.FillDirection.Horizontal
	row.VerticalAlignment = Enum.VerticalAlignment.Center
	row.Padding = UDim.new(0, GAP)
	row.SortOrder = Enum.SortOrder.LayoutOrder
	row.Parent = pill
	if streak then
		tag(pill, streak)
	end
	local victim, attacker = KillFeedModel.names(line, name)
	local width = KillFeedModel.nameWidth(layout, streak ~= nil)
	if attacker then
		nameLabel(pill, attacker, 1, Enum.TextXAlignment.Right, width)
	end
	KillFeed.icon(pill, line.icon)
	nameLabel(pill, victim, 3, Enum.TextXAlignment.Left, width)
	return pill
end

-- Draws `lines` into `list`; `before` is what the last call gave back. A line that is still there keeps its frame: a
-- new gun picture takes two frames to show, so all of them blinked whenever a line came or went. `most`: only that many
-- of the newest show.
function KillFeed.show(
	list: Instance,
	lines: { KillFeedModel.Line },
	layout: KillFeedModel.Layout,
	name: Namer,
	before: Drawn,
	most: number?
): Drawn
	local drawn: Drawn = {}
	for i, line in lines do
		if i > layout.lines then
			break -- no room for the older ones on this screen
		end
		local pill = before[line] or KillFeed.line(list, line, layout, name)
		pill.LayoutOrder = i
		pill.Visible = most == nil or i <= most
		drawn[line] = pill
	end
	for line, pill in before do
		if not drawn[line] then
			pill:Destroy()
		end
	end
	return drawn
end

local function redraw(s: State)
	s.drawn = KillFeed.show(s.list, s.feed.lines, s.layout, s.name, s.drawn, if s.covered then 1 else s.keep)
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
		drawn = {},
		covered = false,
		running = true,
		connections = {},
	}
	state = s
	Knockouts.onCover.KillFeed = function(covered)
		s.covered = covered
		redraw(s)
	end
	local function fit()
		s.layout = KillFeedModel.layout(gui.AbsoluteSize)
		list.Position = UDim2.new(1, -KillFeedModel.RIGHT, 0, s.layout.top)
		list.Size = UDim2.fromOffset(
			KillFeedModel.lineWidth(s.layout.nameWidth),
			s.layout.lines * (LINE_HEIGHT + KillFeedModel.LINE_GAP)
		)
		s.drawn = KillFeed.show(list, {}, s.layout, s.name, s.drawn) -- other widths: every line anew
		redraw(s)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit) -- dies with the gui
	fit()
	table.insert(
		s.connections,
		ScopedHud.watch(function(on)
			list.Visible = not on -- its lines reach into the glass on a phone (#312)
		end)
	)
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
