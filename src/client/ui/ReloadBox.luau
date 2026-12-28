--!strict
-- The ammo count on touch (#347): a box over the weapon slots that reloads when you tap it. Always there, so nothing
-- pops up in a fight. The look picked on 2026-12-26 (vault Design/Bonk Deck Tap to Reload, Plan):
--   Full       a faint box; a tap does nothing
--   Missing    solid, with a magazine and a white edge, which always means "you can tap"
--   Reloading  a ring fills until the server's reload ends, both numbers grey; a tap does nothing
-- From the Player attributes `Ammo`, `MagSize` and `ReloadEndsAt`. The box never takes a finger from the camera: one
-- that lands on it and slides turns it, as anywhere on the glass. One that lifts where it landed is a tap, which presses
-- the action it is given (#351's Reload).
-- WeaponBar places it. States and sizes: WeaponBarModel. Spec: tests/unit/client/ui/ReloadBox.spec.luau

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local TouchControls = require(script.Parent.Parent.Input.TouchControls)
local ViewmodelMath = require(script.Parent.Parent.vfx.Viewmodel.ViewmodelMath)
local UiKit = require(script.Parent.UiKit)
local WeaponBarModel = require(script.Parent.WeaponBarModel)

local Colors = UiStyle.Colors

local ReloadBox = {}

-- Design px (3/4 of it on a phone).
local COUNT_TEXT, MAG_TEXT = 46, 19 -- as in the strip on a computer
local MAG_HEIGHT = 29 -- the small number's box: its top is level with the big one's
local RADIUS, OUTLINE, EDGE, LIP = 13, 4, 3, 4 -- like the thumb buttons: an ink outline and a darker lip
local LEFT = 10 -- from the outline to the icon or the ring
local RING, RING_THICK = 34, 6
local INK = 2 -- the ink line round the icon and the ring
local TO_GO = Colors.PanelLight:Lerp(Colors.Text, 0.25) -- the ring's part still to go: in ink it sank into the box
local MAG_COLOR = Colors.DisabledText:Lerp(Colors.Text, 0.5) -- lighter than in the strip: the box is dark
local PAIR_X = 85 -- from the outline to the middle of the two numbers
local FAINT = 0.6 -- transparency of a full gun's box
local SLIP = 10 -- screen px a tapping thumb may slip; further, it turned the camera
local FADE_IN = TweenInfo.new(0.08)
local FADE_OUT = TweenInfo.new(0.12)

-- The ring's colours `level` (0 to 1) of the way round.
function ReloadBox.sweep(level: number): ColorSequence
	local at = math.clamp(level, 0.001, 0.998)
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, Colors.Action),
		ColorSequenceKeypoint.new(at, Colors.Action),
		ColorSequenceKeypoint.new(at + 0.001, TO_GO),
		ColorSequenceKeypoint.new(1, TO_GO),
	})
end

-- Follows the finger that landed on the box: `tapped` when it lifts there, never once it slid, `sink` when the face
-- goes down and comes up. `canTap` counts when it lands and when it lifts: a thumb that rests on a full gun's box while
-- a shot goes off is no tap. Returns what to tell every touch to. Cancel forgets the finger, and a new one takes over,
-- so a lift the game never heard of can't block the box.
function ReloadBox.follow(
	canTap: () -> boolean,
	tapped: () -> (),
	sink: (down: boolean) -> ()
): (finger: any, at: Vector3, phase: Enum.UserInputState) -> ()
	local thumb: any, from = nil, Vector3.zero
	return function(finger, at, phase)
		if phase == Enum.UserInputState.Begin then
			if canTap() then
				thumb, from = finger, at
				sink(true)
			end
			return
		end
		local slid = (at - from).Magnitude > SLIP
		if phase == Enum.UserInputState.Cancel or finger == thumb and (slid or phase == Enum.UserInputState.End) then
			thumb = nil
			sink(false)
			if phase == Enum.UserInputState.End and not slid and canTap() then
				tapped()
			end
		end
	end
end

-- A whole press at once: the finger is already up.
function ReloadBox.press(binding: InputBinding)
	binding:Fire(true)
	binding:Fire(false)
end

local function rounded(object: GuiObject, radius: UDim)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = object
end

-- A flat piece that takes no input.
local function piece(name: string, parent: Instance, color: Color3, position: UDim2, size: UDim2, radius: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Active = false
	frame.Interactable = false
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.Position = position
	frame.Size = size
	rounded(frame, UDim.new(0, radius))
	frame.Parent = parent
	return frame
end

-- A tilted magazine and an arrow up, for the middle of `parent`'s left side. Returns the pieces, to fade them.
local function magazineIcon(parent: Instance): { Frame }
	local pieces: { Frame } = {}
	local function add(name: string, on: Instance, color: Color3, x: number, y: number, w: number, h: number, r: number)
		table.insert(pieces, piece(name, on, color, UDim2.fromOffset(x, y), UDim2.fromOffset(w, h), r))
	end
	local function inked(
		name: string,
		on: Instance,
		color: Color3,
		x: number,
		y: number,
		w: number,
		h: number,
		r: number
	)
		add("Ink", on, Colors.Ink, x - INK, y - INK, w + 2 * INK, h + 2 * INK, r + INK)
		add(name, on, color, x, y, w, h, r)
	end
	local function group(name: string, on: Instance, position: UDim2, w: number, h: number): Frame
		local frame = piece(name, on, Colors.Text, position, UDim2.fromOffset(w, h), 0)
		frame.BackgroundTransparency = 1
		return frame
	end
	local holder = group("Icon", parent, UDim2.new(0, LEFT, 0.5, 0), 36, 32)
	holder.AnchorPoint = Vector2.new(0, 0.5)

	local tilted = group("Tilted", holder, UDim2.new(), 18, 32)
	tilted.Rotation = 10
	inked("Tip", tilted, Colors.Action, 3, 0, 5, 14, 2)
	inked("Tip", tilted, Colors.Action, 10, 0, 5, 14, 2)
	inked("Magazine", tilted, Colors.Text, 2, 8, 14, 23, 3)
	add("Slot", tilted, Colors.Ink, 5, 13, 8, 3, 1)
	add("Slot", tilted, Colors.Ink, 5, 18, 8, 3, 1)
	inked("Base", tilted, Colors.Text, 0, 26, 18, 6, 2)

	-- the arrow's head: the top half of a turned square, once in ink and once in white
	local function head(color: Color3, side: number, height: number)
		local half = group("Head", holder, UDim2.fromOffset(27, 11 + height), 24, 14)
		half.AnchorPoint = Vector2.new(0.5, 1)
		half.ClipsDescendants = true
		add("Point", half, color, 12, 14 - height, side, side, 0)
		local point = pieces[#pieces]
		point.AnchorPoint = Vector2.new(0.5, 0.5)
		point.Rotation = 45
	end
	head(Colors.Ink, 14, INK)
	inked("Shaft", holder, Colors.Text, 24, 10, 6, 18, 1)
	head(Colors.Text, 10, 0)
	return pieces
end

-- `player` holds the attributes, `action` is what a tap presses. The caller places the box. Destroying it ends it.
function ReloadBox.new(parent: Instance, player: Instance, action: InputAction): Frame
	local box = Instance.new("Frame") -- not a button, which would take the finger from the camera
	box.Name = "Reload"
	box.Active = false
	box.BackgroundColor3 = Colors.Ink
	box.BackgroundTransparency = FAINT
	box.BorderSizePixel = 0
	box.Size = UDim2.fromOffset(WeaponBarModel.RELOAD.X, WeaponBarModel.RELOAD.Y)
	rounded(box, UDim.new(0, RADIUS))

	local function inset(by: number): (UDim2, UDim2)
		return UDim2.fromOffset(by, by), UDim2.new(1, -2 * by, 1, -2 * by)
	end
	local at, size = inset(OUTLINE)
	local lip = piece("Lip", box, Colors.PanelLight:Lerp(Colors.Ink, 0.4), at, size, RADIUS - OUTLINE)
	local face = piece("Face", lip, Colors.PanelLight, UDim2.new(), UDim2.new(1, 0, 1, -LIP), RADIUS - OUTLINE)
	at, size = inset(EDGE)
	local line = piece("Line", lip, Colors.Text, at, size, RADIUS - OUTLINE - EDGE)
	line.BackgroundTransparency = 1
	line.ZIndex = 2
	local edge = Instance.new("UIStroke")
	edge.Name = "Edge"
	edge.Color = Colors.Text
	edge.Thickness = EDGE
	edge.Transparency = 1
	edge.Parent = line
	local solid, icon = { lip, face }, magazineIcon(face)
	for _, group in { solid, icon } do
		for _, frame in group do
			frame.BackgroundTransparency = 1
		end
	end

	local ring = piece("Ring", face, Colors.Text, UDim2.new(0, LEFT, 0.5, 0), UDim2.fromOffset(RING, RING), RING)
	ring.AnchorPoint = Vector2.new(0, 0.5)
	ring.Visible = false
	local sweep = Instance.new("UIGradient")
	sweep.Name = "Sweep"
	sweep.Type = Enum.GradientType.Conical
	sweep.Rotation = -90 -- from the top, clockwise
	sweep.Parent = ring
	at, size = inset(RING_THICK)
	piece("Hole", ring, Colors.PanelLight, at, size, RING)
	local ringInk = Instance.new("UIStroke")
	ringInk.Color = Colors.Ink
	ringInk.Thickness = INK
	ringInk.Parent = ring

	local pair = piece("Pair", face, Colors.Text, UDim2.new(0, PAIR_X, 0.5, 0), UDim2.fromOffset(0, COUNT_TEXT), 0)
	pair.AnchorPoint = Vector2.new(0.5, 0.5)
	pair.AutomaticSize = Enum.AutomaticSize.X
	pair.BackgroundTransparency = 1
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = pair
	local count, mag = UiKit.number("Count", pair, COUNT_TEXT), UiKit.number("Mag", pair, MAG_TEXT)
	count.Size, mag.Size = UDim2.fromOffset(0, COUNT_TEXT), UDim2.fromOffset(0, MAG_HEIGHT)
	count.AutomaticSize, mag.AutomaticSize = Enum.AutomaticSize.X, Enum.AutomaticSize.X
	count.LayoutOrder, mag.LayoutOrder = 1, 2

	local starts: { [number]: number } = {} -- of each reload still running, by its end: a gun put away keeps its own
	local turning: RBXScriptConnection? = nil
	local function rest()
		if turning then
			turning:Disconnect()
			turning = nil
		end
	end
	local function turn()
		local endsAt = player:GetAttribute("ReloadEndsAt") :: number
		local now = Workspace:GetServerTimeNow()
		local from = ViewmodelMath.reloadStart(starts, endsAt, now)
		sweep.Color = ReloadBox.sweep(ViewmodelMath.reloadAlpha(now, from, endsAt) or 1)
		if now >= endsAt then
			rest() -- full until the server gives the shots back
		end
	end

	local function fade(object: Instance, property: string, shown: boolean, hidden: number?)
		local goal = if shown then 0 else hidden or 1
		if GuiService.ReducedMotionEnabled then
			(object :: any)[property] = goal
		else
			TweenService:Create(object, if shown then FADE_IN else FADE_OUT, { [property] = goal }):Play()
		end
	end
	local state: WeaponBarModel.ReloadState = "Full"
	local tap = Instance.new("InputBinding")
	tap.Name = "TouchReload"
	tap.Type = Enum.InputBindingType.Scriptable
	tap.Parent = action
	local follow = ReloadBox.follow(function()
		return state == "Missing"
	end, function()
		ReloadBox.press(tap)
	end, function(down: boolean)
		face.Position = UDim2.fromOffset(0, if down then LIP - 1 else 0)
	end)

	local function draw()
		local ammo, magSize = player:GetAttribute("Ammo"), player:GetAttribute("MagSize")
		local was = state
		state = WeaponBarModel.reloadState(ammo, magSize, player:GetAttribute("ReloadEndsAt"))
		local reloading, missing = state == "Reloading", state == "Missing"
		count.Text, mag.Text = WeaponBarModel.ammo(ammo, magSize)
		list.Padding = UDim.new(0, WeaponBarModel.pairGap(count.Text, mag.Text))
		count.TextColor3 = if reloading
			then Colors.DisabledText
			elseif WeaponBarModel.lowAmmo(ammo, magSize) then Colors.Danger
			else Colors.Text
		mag.TextColor3 = if reloading then Colors.DisabledText else MAG_COLOR
		if reloading then
			turn()
			turning = turning or RunService.Heartbeat:Connect(turn)
		else
			rest()
		end
		if state == was then
			return
		end
		ring.Visible = reloading
		follow(nil, Vector3.zero, Enum.UserInputState.Cancel) -- a finger still on it landed on another state
		fade(box, "BackgroundTransparency", state ~= "Full", FAINT)
		for _, frame in solid do
			fade(frame, "BackgroundTransparency", state ~= "Full")
		end
		for _, frame in icon do
			fade(frame, "BackgroundTransparency", missing)
		end
		fade(edge, "Transparency", missing)
	end

	local connections = {
		player:GetAttributeChangedSignal("Ammo"):Connect(draw),
		player:GetAttributeChangedSignal("MagSize"):Connect(draw),
		player:GetAttributeChangedSignal("ReloadEndsAt"):Connect(draw),
		box.InputBegan:Connect(function(input: InputObject)
			if TouchControls.isPress(input.UserInputType, input.UserInputState) then
				follow(input, input.Position, Enum.UserInputState.Begin)
			end
		end),
		UserInputService.TouchMoved:Connect(function(input: InputObject)
			follow(input, input.Position, Enum.UserInputState.Change)
		end),
		UserInputService.TouchEnded:Connect(function(input: InputObject)
			follow(input, input.Position, input.UserInputState)
		end),
		-- TouchEnded never comes for a finger that was down when the app went to the background.
		UserInputService.WindowFocusReleased:Connect(function()
			follow(nil, Vector3.zero, Enum.UserInputState.Cancel)
		end),
	}
	box.Destroying:Connect(function()
		tap:Destroy()
		rest()
		for _, connection in connections do
			connection:Disconnect()
		end
	end)
	draw()
	box.Parent = parent
	return box
end

return ReloadBox
