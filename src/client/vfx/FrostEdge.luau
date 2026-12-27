--!strict
-- Frost on the edge of your own screen while the Kitchen's fridge holds your feet (#102): in first person you don't see
-- them. The middle stays clear, because you can still aim and shoot. Sits under the HUD and takes no taps.
-- Spec: tests/unit/client/vfx/FrostEdge.spec.luau

local FrostEdge = {}

FrostEdge.GUI_NAME = "BonkFrostEdge"
FrostEdge.COLOR = Color3.fromRGB(205, 240, 255)
FrostEdge.DEEP = 0.16 -- how far it reaches in, as a share of the screen's height
FrostEdge.STRENGTH = 0.8 -- at the very edge, so an enemy there still shows through

local gui: ScreenGui? = nil
local sides: { Frame } = {}

-- One side: a strip whose colour runs out towards the middle. `turned` is the gradient's angle.
local function side(parent: Instance, name: string, anchor: Vector2, size: UDim2, turned: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.AnchorPoint = anchor
	frame.Position = UDim2.fromScale(anchor.X, anchor.Y)
	frame.Size = size
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = FrostEdge.COLOR
	frame.Active = false
	frame.Interactable = false
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = turned
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1 - FrostEdge.STRENGTH),
		NumberSequenceKeypoint.new(0.35, 0.65),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = frame
	frame.Parent = parent
	return frame
end

local function build(parent: Instance)
	FrostEdge.clear()
	local screen = Instance.new("ScreenGui")
	screen.Name = FrostEdge.GUI_NAME
	screen.ScreenInsets = Enum.ScreenInsets.None -- all the way to the glass, past a notch
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 3 -- with the red edge (HurtFlash), under everything else on the HUD
	local deep = FrostEdge.DEEP
	sides = {
		side(screen, "Top", Vector2.new(0.5, 0), UDim2.fromScale(1, deep), 90),
		side(screen, "Bottom", Vector2.new(0.5, 1), UDim2.fromScale(1, deep), -90),
		side(screen, "Left", Vector2.new(0, 0.5), UDim2.fromScale(deep * 0.6, 1), 0),
		side(screen, "Right", Vector2.new(1, 0.5), UDim2.fromScale(deep * 0.6, 1), 180),
	}
	screen.Parent = parent
	gui = screen
end

-- `level`: 0 none, 1 all of it. Does nothing without a PlayerGui to draw in.
function FrostEdge.show(parent: Instance?, level: number)
	if level <= 0 or not parent then
		FrostEdge.clear()
		return
	end
	if not gui or gui.Parent ~= parent then
		build(parent)
	end
	for _, frame in sides do
		frame.BackgroundTransparency = 1 - math.min(level, 1)
	end
end

function FrostEdge.clear()
	if gui then
		gui:Destroy()
		gui = nil
	end
	table.clear(sides)
end

return FrostEdge
