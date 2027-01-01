--!strict
-- What a map piece does to you, on the edge of your own screen (#102), because in first person you see neither your feet
-- nor the floor under them: ice in the corners, some of it while the Kitchen's fridge is about to freeze you and all of it
-- while it holds you; a frame that closes in while the toaster's tray is about to throw you. The middle stays clear to aim.
-- And one green glow as Snack Break begins to heal you (#207).
-- Flat shapes with an ink or white edge like the rest, under the HUD, no taps taken.
-- Spec: tests/unit/client/vfx/ScreenEdge.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)

local ScreenEdge = {}

ScreenEdge.CORNER = 0.5 -- side of a corner's box when all of its ice is there, as a share of the screen's height

local GLOW = 0.14 -- how far the glow reaches in, as a share of the screen's height
local WHITE = Color3.new(1, 1, 1)
local PALE, DEEP = Color3.fromRGB(225, 246, 255), Color3.fromRGB(104, 188, 240) -- deep under pale: shows on any wall
local FRAME = 0.055 -- how far the frame closes in, as a share of the screen's height
local LINE = 0.009 -- its white line

-- One corner's ice, as shares of its box from the corner: the middle of each square, its side and its turn.
local SHARDS = table.freeze({
	{ x = 0.5, y = -0.02, side = 0.16, turn = 38, color = PALE },
	{ x = 0.32, y = 0, side = 0.27, turn = 57, color = DEEP },
	{ x = -0.02, y = 0.56, side = 0.15, turn = 50, color = PALE },
	{ x = 0, y = 0.35, side = 0.25, turn = 33, color = DEEP },
	{ x = 0.05, y = 0.06, side = 0.38, turn = 47, color = PALE },
})

local guis: { [string]: ScreenGui } = {}

local function clear(name: string)
	local gui = guis[name]
	if gui then
		gui:Destroy()
		guis[name] = nil
	end
end

local function screen(name: string, parent: Instance): ScreenGui
	clear(name)
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ScreenInsets = Enum.ScreenInsets.None -- all the way to the glass, past a notch
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Global
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 3 -- with the red edge (HurtFlash): over a phone's weapon strip (2), under the rest of the HUD
	gui.Parent = parent
	guis[name] = gui
	return gui
end

local function box(color: Color3, layer: number, parent: Instance): Frame
	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.Active = false
	frame.Interactable = false
	frame.ZIndex = layer
	frame.Parent = parent
	return frame
end

local function buildFrost(parent: Instance): ScreenGui
	local gui = screen("BonkFrostEdge", parent)
	for corner = 0, 3 do
		local right, low = corner % 2, corner // 2
		local holder = box(WHITE, 1, gui)
		holder.Name = `Corner{corner + 1}`
		holder.BackgroundTransparency = 1
		holder.AnchorPoint = Vector2.new(right, low)
		holder.Position = UDim2.fromScale(right, low)
		holder.SizeConstraint = Enum.SizeConstraint.RelativeYY
		for i, shard in SHARDS do
			local ice = box(shard.color, i, holder)
			ice.Name = `Shard{i}`
			ice.AnchorPoint = Vector2.new(0.5, 0.5)
			ice.Position = UDim2.fromScale(right + (1 - 2 * right) * shard.x, low + (1 - 2 * low) * shard.y)
			ice.Size = UDim2.fromScale(shard.side, shard.side)
			ice.Rotation = if right == low then shard.turn else -shard.turn
			local ink = Instance.new("UIStroke")
			ink.Color = UiStyle.Colors.Ink
			ink.Thickness = 3
			ink.Parent = ice
		end
	end
	return gui
end

-- Ice in the corners. `level`: 0 none, 1 all of it. Does nothing without a PlayerGui to draw in.
function ScreenEdge.frost(parent: Instance?, level: number)
	if level <= 0 or not parent then
		return clear("BonkFrostEdge")
	end
	local gui = guis.BonkFrostEdge
	if not gui or gui.Parent ~= parent then
		gui = buildFrost(parent)
	end
	local side = ScreenEdge.CORNER * math.min(level, 1) -- not a UIScale: that thins the ink too
	for _, corner in gui:GetChildren() do
		if corner:IsA("Frame") then
			corner.Size = UDim2.fromScale(side, side)
		end
	end
end

local function buildFrame(parent: Instance, color: Color3): ScreenGui
	local gui = screen("BonkThrowEdge", parent)
	for i, name in { "Top", "Bottom", "Left", "Right" } do
		local far = (i - 1) % 2 -- 1 for the bottom and the right
		local upright = i > 2
		local bar = box(color, 2, gui)
		bar.Name = name
		bar.AnchorPoint = if upright then Vector2.new(far, 0) else Vector2.new(0, far)
		bar.Position = if upright then UDim2.fromScale(far, 0) else UDim2.fromScale(0, far)
		bar.SizeConstraint = if upright then Enum.SizeConstraint.RelativeYY else Enum.SizeConstraint.RelativeXY
		local line = box(WHITE, 1, bar) -- just past the bar, and under the other bars where two meet
		line.Name = "Line"
		line.AnchorPoint = if upright then Vector2.new(far, 0) else Vector2.new(0, far)
		line.Position = if upright then UDim2.fromScale(1 - far, 0) else UDim2.fromScale(0, 1 - far)
	end
	return gui
end

-- A frame of `color` that closes in behind a white line. `level`: 0 nothing, 1 now.
function ScreenEdge.charge(parent: Instance?, level: number, color: Color3)
	if level <= 0 or not parent then
		return clear("BonkThrowEdge")
	end
	local gui = guis.BonkThrowEdge
	if not gui or gui.Parent ~= parent then
		gui = buildFrame(parent, color)
	end
	local deep = FRAME * math.clamp(level, 0.05, 1)
	for _, bar in gui:GetChildren() do
		local upright = bar.Name == "Left" or bar.Name == "Right"
		local line = bar:FindFirstChild("Line")
		if bar:IsA("Frame") and line and line:IsA("Frame") then
			bar.Size = if upright then UDim2.fromScale(deep, 1) else UDim2.fromScale(1, deep)
			line.Size = if upright then UDim2.fromScale(LINE / deep, 1) else UDim2.fromScale(1, LINE / deep)
		end
	end
end

local function buildGlow(parent: Instance, color: Color3): ScreenGui
	local gui = screen("BonkHealEdge", parent)
	for i, name in { "Top", "Bottom", "Left", "Right" } do
		local far = (i - 1) % 2 -- 1 for the bottom and the right
		local upright = i > 2
		local bar = box(color, 1, gui)
		bar.Name = name
		bar.AnchorPoint = if upright then Vector2.new(far, 0) else Vector2.new(0, far)
		bar.Position = if upright then UDim2.fromScale(far, 0) else UDim2.fromScale(0, far)
		bar.Size = if upright then UDim2.fromScale(GLOW, 1) else UDim2.fromScale(1, GLOW)
		bar.SizeConstraint = if upright then Enum.SizeConstraint.RelativeYY else Enum.SizeConstraint.RelativeXY
		local fade = Instance.new("UIGradient") -- from the glass inwards
		fade.Rotation = (if upright then 0 else 90) + 180 * far
		fade.Parent = bar
	end
	return gui
end

-- A soft edge of `color`, `level` strong at the glass: 0 nothing, 1 solid.
function ScreenEdge.glow(parent: Instance?, level: number, color: Color3)
	if level <= 0 or not parent then
		return clear("BonkHealEdge")
	end
	local gui = guis.BonkHealEdge
	if not gui or gui.Parent ~= parent then
		gui = buildGlow(parent, color)
	end
	local clearness = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1 - level),
		NumberSequenceKeypoint.new(0.35, 1 - 0.57 * level),
		NumberSequenceKeypoint.new(0.7, 1 - 0.21 * level),
		NumberSequenceKeypoint.new(1, 1),
	})
	for _, bar in gui:GetChildren() do
		local fade = bar:FindFirstChildOfClass("UIGradient")
		if fade then
			fade.Transparency = clearness
		end
	end
end

function ScreenEdge.clear()
	clear("BonkHealEdge")
	clear("BonkFrostEdge")
	clear("BonkThrowEdge")
end

return ScreenEdge
