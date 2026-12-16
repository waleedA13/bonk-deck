--!strict
-- The title screen's own pieces (#52): the sky and grass backdrop, the BONK DECK logo with a weapon model
-- behind it, and the gamepad hint. Building only: MainMenu places and pages them, MenuMotion moves them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)

local Colors = UiStyle.Colors
local World = UiStyle.World

local MenuTitle = {}

-- Title-screen colours that are not in the shared style sheet (feel owner's call, 2026-12-13).
local ORANGE = Color3.fromRGB(255, 140, 40)
local SKY_LOW = Color3.fromRGB(190, 232, 255)
local GRASS = Color3.fromRGB(96, 200, 84)
local GRASS_FAR = Color3.fromRGB(150, 224, 110)
local WHITE = Color3.new(1, 1, 1)

local function block(name: string, parent: Instance, color: Color3): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.Active = false
	frame.Parent = parent
	return frame
end

local function fade(parent: Instance, top: Color3, bottom: Color3)
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(top, bottom)
	gradient.Rotation = 90
	gradient.Parent = parent
end

-- { x, y, width } in screen Scale; height follows the width so a cloud keeps its shape on any screen.
local CLOUDS = {
	{ 0.05, 0.1, 0.13 },
	{ 0.74, 0.06, 0.15 },
	{ 0.3, 0.22, 0.09 },
	{ 0.9, 0.26, 0.1 },
	-- the bank sitting on the horizon, half hidden by the grass
	{ -0.04, 0.44, 0.3 },
	{ 0.24, 0.47, 0.22 },
	{ 0.6, 0.46, 0.26 },
	{ 0.84, 0.43, 0.3 },
}

-- A cloud is stepped puffs, like a pixel-art cloud: a wide base and narrower steps going up.
local PUFFS = {
	{ 0, 0.62, 1, 0.38 },
	{ 0.08, 0.4, 0.8, 0.3 },
	{ 0.18, 0.2, 0.5, 0.3 },
	{ 0.5, 0.28, 0.3, 0.2 },
	{ 0.28, 0, 0.26, 0.3 },
}

-- Fills `gui` with sky on top, clouds, and grass below the horizon. Returns the clouds so they can drift.
-- The map goes here later: drop this call and the 3D world shows through again.
function MenuTitle.backdrop(gui: ScreenGui): { Frame }
	local sky = block("Sky", gui, WHITE)
	sky.Size = UDim2.fromScale(1, 1)
	fade(sky, World.SkyTable, SKY_LOW)
	local clouds = {}
	for i, spec in CLOUDS do
		local cloud = Instance.new("Frame")
		cloud.Name = `Cloud{i}`
		cloud.BackgroundTransparency = 1
		cloud.Position = UDim2.fromScale(spec[1], spec[2])
		cloud.Size = UDim2.fromScale(spec[3], spec[3] * 0.34)
		cloud.SizeConstraint = Enum.SizeConstraint.RelativeXX
		cloud.Active = false
		cloud.Parent = gui
		for _, puff in PUFFS do
			local p = block("Puff", cloud, WHITE)
			p.BackgroundTransparency = if spec[2] > 0.4 then 0 else 0.2 -- high clouds are fainter: they read as far
			p.Position = UDim2.fromScale(puff[1], puff[2])
			p.Size = UDim2.fromScale(puff[3], puff[4])
		end
		clouds[i] = cloud
	end
	local grass = block("Grass", gui, WHITE)
	grass.Position = UDim2.fromScale(0, 0.56)
	grass.Size = UDim2.fromScale(1, 0.44)
	fade(grass, GRASS_FAR, GRASS)
	return clouds
end

local function word(name: string, parent: Instance, text: string, y: number, color: Color3, stroke: number?): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, y)
	label.Size = UDim2.fromScale(2, 0.6)
	label.Text = text
	label.TextColor3 = color
	label.TextSize = 100 -- the engine's largest; the Words frame scales it up to the logo
	label.Active = false
	if stroke then
		local outline = Instance.new("UIStroke")
		outline.Color = color
		outline.Thickness = stroke
		outline.LineJoinMode = Enum.LineJoinMode.Miter
		outline.Parent = label
	end
	label.Parent = parent
	return label
end

-- The logo: a weapon model slanting from top-left to bottom-right, with the name over it in two lines of
-- yellow-to-orange letters, a thick ink outline and a white border outside that (three stacked copies).
function MenuTitle.logo(parent: Instance): (Frame, ViewportFrame)
	local logo = Instance.new("Frame")
	logo.Name = "Logo"
	logo.BackgroundTransparency = 1
	logo.AnchorPoint = Vector2.new(0.5, 0.5)
	logo.Active = false
	logo.Parent = parent
	local view = Instance.new("ViewportFrame")
	view.Name = "Weapon"
	view.BackgroundTransparency = 1
	view.AnchorPoint = Vector2.new(0.5, 0.5)
	view.Position = UDim2.fromScale(0.5, 0.5)
	view.Size = UDim2.fromScale(1.5, 1.5)
	view.Ambient = WHITE -- flat and bright: the model's own colours, no dark side
	view.LightColor = WHITE
	view.Active = false
	view.Parent = logo
	-- Text stops at size 100, too small for a title, so the words are drawn at 100 and a UIScale grows them
	-- with the logo's height.
	local words = Instance.new("Frame")
	words.Name = "Words"
	words.BackgroundTransparency = 1
	words.AnchorPoint = Vector2.new(0.5, 0.5)
	words.Position = UDim2.fromScale(0.5, 0.5)
	words.Active = false
	words.Parent = logo
	local grow = Instance.new("UIScale")
	grow.Parent = words
	local function fit()
		local scale = math.max(logo.Size.Y.Offset, 1) * 0.62 / 100
		grow.Scale = scale
		words.Size = UDim2.fromScale(1 / scale, 1 / scale)
	end
	logo:GetPropertyChangedSignal("Size"):Connect(fit)
	fit()
	local lines = { { text = "BONK", y = 0.27 }, { text = "DECK", y = 0.75 } }
	for _, line in lines do
		word("Border", words, line.text, line.y, WHITE, 5)
	end
	for _, line in lines do
		word("Outline", words, line.text, line.y, Colors.Ink, 3)
		fade(word("Word", words, line.text, line.y, WHITE), Colors.Action, ORANGE)
	end
	return logo, view
end

-- Shows a still copy of `model` in the logo, centred and slanted. nil clears it (the word stands alone).
function MenuTitle.setModel(view: ViewportFrame, model: Model?)
	view:ClearAllChildren()
	if not model then
		return
	end
	local copy = model:Clone()
	local box = copy:GetBoundingBox()
	-- Weapons point along -Z. Seen from +X that is screen-right; the tilt drops the muzzle to the bottom-right.
	copy:PivotTo(CFrame.Angles(math.rad(-20), 0, 0) * box:Inverse() * copy:GetPivot())
	copy.Parent = view
	local camera = Instance.new("Camera")
	camera.FieldOfView = 20
	-- Far enough back that the slanted model fits the frame's height, whatever its size.
	local _, size = copy:GetBoundingBox()
	camera.CFrame = CFrame.lookAt(Vector3.new(size.Magnitude * 0.27 / math.tan(math.rad(10)), 0, 0), Vector3.zero)
	camera.Parent = view
	view.CurrentCamera = camera
end

-- Bottom-right prompt for gamepad players: a round (A) and the word SELECT. MainMenu shows it only on gamepad.
function MenuTitle.hint(parent: Instance): Frame
	local hint = Instance.new("Frame")
	hint.Name = "Hint"
	hint.BackgroundTransparency = 1
	hint.AnchorPoint = Vector2.new(1, 1)
	hint.Position = UDim2.new(1, -20, 1, -14)
	hint.Size = UDim2.fromOffset(170, 40)
	hint.Visible = false
	hint.Active = false
	hint.Parent = parent
	local key = block("Key", hint, Colors.Curse)
	key.Size = UDim2.fromScale(1, 1)
	key.SizeConstraint = Enum.SizeConstraint.RelativeYY
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = key
	local ring = Instance.new("UIStroke")
	ring.Color = Colors.Ink
	ring.Thickness = UiStyle.Outline.Ui
	ring.Parent = key
	local function text(name: string, host: Instance, value: string): TextLabel
		local label = Instance.new("TextLabel")
		label.Name = name
		label.BackgroundTransparency = 1
		label.Text = value
		label.TextColor3 = Colors.Text
		label.TextScaled = true
		label.Active = false
		local outline = Instance.new("UIStroke")
		outline.Color = Colors.Ink
		outline.Thickness = UiStyle.Outline.TextStroke
		outline.Parent = label
		label.Parent = host
		return label
	end
	local letter = text("Letter", key, "A")
	letter.AnchorPoint = Vector2.new(0.5, 0.5)
	letter.Position = UDim2.fromScale(0.5, 0.5)
	letter.Size = UDim2.fromScale(0.6, 0.6)
	local label = text("Word", hint, "SELECT")
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Position = UDim2.new(0, 52, 0.15, 0)
	label.Size = UDim2.new(1, -52, 0.7, 0)
	return hint
end

return MenuTitle
