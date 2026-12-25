--!strict
-- The title screen's own pieces (#52): the BONK DECK logo and the gamepad hint. Building only: MainMenu places and pages them, MenuMotion moves them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)

local Colors = UiStyle.Colors

local MenuTitle = {}

local function block(name: string, parent: Instance, color: Color3): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.Active = false
	frame.Parent = parent
	return frame
end

local LOGO = "rbxassetid://105109586476161" -- the Splat logo, picked 2026-12-16; twice as wide as tall

-- The BONK DECK logo: one picture, fitted inside the size MainMenu gives it.
function MenuTitle.logo(parent: Instance): ImageLabel
	local logo = Instance.new("ImageLabel")
	logo.Name = "Logo"
	logo.BackgroundTransparency = 1
	logo.Image = LOGO
	logo.ScaleType = Enum.ScaleType.Fit
	logo.AnchorPoint = Vector2.new(0.5, 0.5)
	logo.Active = false
	logo.Parent = parent
	return logo
end

-- Prompt for gamepad players, under SETTINGS (PLAY has the bottom-right): a round (A) and the word SELECT. MainMenu shows it only on gamepad.
function MenuTitle.hint(parent: Instance): Frame
	local hint = Instance.new("Frame")
	hint.Name = "Hint"
	hint.BackgroundTransparency = 1
	hint.AnchorPoint = Vector2.new(1, 0) -- MainMenu places it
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
		label.FontFace = UiStyle.Font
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
