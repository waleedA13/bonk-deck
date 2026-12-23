--!strict
-- The empty cafeteria as a still picture: tiled wall, hatch and counter, cut from one Blender render. The awards
-- (#25) stand their winner in it. Placed in stage units: 16 x 9 round the middle of the hatch.
-- shortcut: the lunch counter menu (#52, PR #212) draws the same set itself, make it use this when it lands
-- Spec: tests/unit/client/ui/LunchSet.spec.luau

local LunchSet = {}

-- y in stage units
LunchSet.HATCH_TOP = -2.62
LunchSet.COUNTER_BACK = 0.714 -- the counter's far edge: whoever is in the hatch stands behind it

local SUNBURST = "rbxassetid://81492679456127"
local PIECES = { -- three a row, from the top left
	"rbxassetid://96915905804208",
	"rbxassetid://97583821738556",
	"rbxassetid://122829025760471",
	"rbxassetid://73311603795891",
	"rbxassetid://135881244418389",
	"rbxassetid://135296524130891",
}
local WALL = Color3.fromRGB(117, 215, 213) -- the set's own tile and counter colours, behind it while it loads
local COUNTER = Color3.fromRGB(66, 163, 253)
local STAGE = Vector2.new(16, 9)

export type LunchSet = { wall: Frame, stage: Frame, counter: Frame }

local function frame(name: string, parent: Instance): Frame
	local new = Instance.new("Frame")
	new.Name = name
	new.BorderSizePixel = 0
	new.Active = false
	new.Size = UDim2.fromScale(1, 1)
	new.Parent = parent
	return new
end

local function picture(name: string, stage: Frame, id: string, x: number, y: number, w: number, h: number)
	local image = Instance.new("ImageLabel")
	image.Name = name
	image.BackgroundTransparency = 1
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5 + x / STAGE.X, 0.5 + y / STAGE.Y)
	image.Size = UDim2.fromScale(w / STAGE.X, h / STAGE.Y)
	image.Image = id
	image.Active = false
	image.Parent = stage
end

function LunchSet.new(gui: ScreenGui): LunchSet
	local wall = frame("Wall", gui)
	wall.BackgroundColor3 = WALL
	local counter = frame("Counter", gui)
	counter.BackgroundColor3 = COUNTER
	local stage = frame("Stage", gui)
	stage.BackgroundTransparency = 1
	stage.AnchorPoint = Vector2.new(0.5, 0.5)

	picture("Sunburst", stage, SUNBURST, 0, -1.096, 12.002, 12.002)
	local tileW, tileH = 26 / 3, 745 / (3072 / 26)
	for i, id in PIECES do
		-- a hair bigger than its share, so no gap shows between two pictures
		local x, y = -13 + tileW * ((i - 1) % 3 + 0.5), -6.9 + tileH * ((i - 1) // 3 + 0.5)
		picture(`Set{i}`, stage, id, x, y, tileW + 0.02, tileH + 0.02)
	end
	return { wall = wall, stage = stage, counter = counter }
end

-- Fits the set: `unit` px a stage unit, `centre` in the full-screen gui's px.
function LunchSet.fit(set: LunchSet, centre: Vector2, unit: number)
	set.stage.Position = UDim2.fromOffset(centre.X, centre.Y)
	set.stage.Size = UDim2.fromOffset(STAGE.X * unit, STAGE.Y * unit)
	set.counter.Position = UDim2.fromOffset(0, centre.Y + unit)
end

return LunchSet
