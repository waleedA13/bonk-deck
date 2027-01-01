--!strict
-- What you look through with the Noodle Sniper (#312): the inside of its googly eye. A thick blue tube with a slanted lid
-- at the top closes in until it fills the screen's height, two thin lines cross in the middle, and once it has been
-- closed a while the screen outside darkens. The lid blinks at a shot and comes down in a reload, both only if you stay
-- zoomed in for it; the pink line inside the ring fills with the reload.
-- Only a picture: ScopeTiming says when, the server never reads it, and it takes no taps.
--   build   once, then parent `gui`
--   draw    once per frame, after ScopeTiming.step
-- All of it is frames, strokes and gradients: no image to load, and no new instances per frame.
-- The numbers are from the approved motion preview (rmp-vault, Assets/refs/bonk-deck/motion-preview: `AIM` in next.js and
-- `drawHud` in main.js), whose lines are drawn for a screen 360 px high. The thick tube and the lines from side to side
-- came later (hatimthegoat-ui, 2026-12-29); on touch the tube is thinner. Left out: there the ring also lights up for a
-- moment as a reload ends, and at a shot under Reduced Motion.
-- Weapons/Scope puts it in the game and hides the mouse cursor, which would sit in the middle of the cross.
-- Spec: tests/unit/client/vfx/Viewmodel/ScopeRing.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ScopeTiming = require(script.Parent.Parent.Parent.Weapons.ScopeTiming)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)

local ScopeRing = {}

local BLUE = Color3.fromHex("#3A9BE2") -- the sniper's own blue (`sniper_blue` in weapon_lib.py)
local PINK = Color3.fromHex("#FF7EB6") -- its own foam (`berry` in weapon_lib.py)
local INK = UiStyle.Colors.Ink
local UNDER = BLUE:Lerp(INK, 0.35) -- the tube's far side
local SHINE = BLUE:Lerp(UiStyle.Colors.Text, 0.45)

-- Shares of the screen's height.
local RADIUS = 0.45
local RADIUS_TOUCH = 0.47 -- a phone's screen is small: a thinner tube, so more glass (shakoifish-dotcom, 2026-12-29)
local HOP = 0.015 -- up on a blink
-- Shares of the radius.
local OPEN = 0.35 -- how much bigger the ring is when it appears
local SETTLE = 0.03 -- it closes a little too far, then gives
local KICK = 0.06 -- it jumps open on a blink
local SETTLE_SECONDS = 0.07
-- Shares of the eye's height, measured in the middle.
local LID = 0.06
local LID_SHUT = 0.25
local BLINK = 0.18

local SLANT = math.atan(0.16) -- the lid's edge climbs to the right
local STEP = 0.001 -- a hard edge in a gradient
local LINES = 360 -- px of screen height the widths below are for
local LID_INK = 5
local HAIR = 1.25
local HAIR_IN = 20 -- how far the lines go on under the ring, so a blink never shows their ends

ScopeRing.HOLE = 1 / 4.5 -- the hole's share of the shade, so the shade is over the corners of a 32:9 screen too

export type Look = {
	radius: number, -- of the eye, in screen heights
	up: number, -- how far it hops, in screen heights
	opacity: number, -- of the ring, lid and cross
	dark: number, -- over the screen outside
	lid: number, -- how much of the eye's height the lid covers
	line: number, -- how much of the pink line shows
}

-- One circle of the ring: its inner edge from the eye's, outwards, and its width, both in px at LINES.
export type Band =
	{ round: Frame, stroke: UIStroke, from: number, width: number, touchFrom: number, touchWidth: number }

export type View = {
	gui: ScreenGui,
	shade: Frame,
	eye: Frame,
	cross: Frame,
	hairs: Frame, -- the two lines through the middle
	lid: UIGradient,
	lidInk: UIGradient,
	line: UIGradient,
	bands: { Band }, -- the ring's circles
	edges: { UIStroke }, -- round the cross's ticks, 1 px at LINES
	faces: { Frame }, -- fade with the ring, like the strokes
	share: number, -- the line's share drawn last
}

function ScopeRing.look(scope: ScopeTiming.Scope, reducedMotion: boolean, touch: boolean?): Look
	local shut = math.clamp(scope.amount * 2 - 1, 0, 1) -- the gun has the first half to itself
	local settling = scope.closedFor / SETTLE_SECONDS
	local settle = if settling < 1 and not reducedMotion then math.sin(math.pi * settling) else 0
	return {
		radius = (if touch then RADIUS_TOUCH else RADIUS)
			* (1 + OPEN * (1 - shut * shut) - SETTLE * settle + KICK * scope.blink),
		up = HOP * scope.blink,
		opacity = math.min(shut * 4, 1),
		dark = scope.dark * shut,
		lid = LID + (LID_SHUT - LID) * scope.lid + BLINK * scope.blink * (1 - scope.lid),
		line = scope.reload or 1,
	}
end

-- On touch the phone's crosshair (#254) is there already.
function ScopeRing.crosses(input: Enum.PreferredInput): boolean
	return input ~= Enum.PreferredInput.Touch
end

-- Drawn up to `at`, and nothing after it, or the other way round.
local function step(at: number, first: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, first),
		NumberSequenceKeypoint.new(at, first),
		NumberSequenceKeypoint.new(at + STEP, 1 - first),
		NumberSequenceKeypoint.new(1, 1 - first),
	})
end

local function lineTo(share: number): NumberSequence
	if share <= STEP then
		return NumberSequence.new(1)
	elseif share >= 1 - 2 * STEP then
		return NumberSequence.new(0)
	end
	return step(share, 0)
end

local function frame(name: string, parent: Instance, color: Color3, zIndex: number): Frame
	local made = Instance.new("Frame")
	made.Name = name
	made.AnchorPoint = Vector2.new(0.5, 0.5)
	made.Position = UDim2.fromScale(0.5, 0.5)
	made.Size = UDim2.fromScale(1, 1)
	made.BackgroundColor3 = color
	made.BorderSizePixel = 0
	made.Active = false
	made.Interactable = false
	made.ZIndex = zIndex
	made.Parent = parent
	return made
end

local function circle(name: string, parent: Instance, color: Color3, zIndex: number): Frame
	local made = frame(name, parent, color, zIndex)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = made
	return made
end

function ScopeRing.build(): View
	local gui = Instance.new("ScreenGui")
	gui.Name = "BonkScope"
	gui.ScreenInsets = Enum.ScreenInsets.None -- the whole glass, so its middle is where the shots go
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 1 -- under the red edge (3) and all of the HUD (a phone's weapon strip is 2)
	gui.Enabled = false

	local shade = frame("Shade", gui, INK, 1)
	shade.SizeConstraint = Enum.SizeConstraint.RelativeYY
	local hole = Instance.new("UIGradient")
	hole.Type = Enum.GradientType.Radial
	hole.Transparency = step(ScopeRing.HOLE, 1)
	hole.Parent = shade

	local hairs = frame("Hairs", gui, INK, 2) -- where the shots go, like the cross: they never hop
	hairs.SizeConstraint = Enum.SizeConstraint.RelativeYY
	hairs.BackgroundTransparency = 1
	local across, down = frame("Across", hairs, INK, 1), frame("Down", hairs, INK, 1)
	across.Size, down.Size = UDim2.fromScale(1, HAIR / LINES), UDim2.fromScale(HAIR / LINES, 1)

	local eye = frame("Eye", gui, INK, 3)
	eye.SizeConstraint = Enum.SizeConstraint.RelativeYY
	eye.BackgroundTransparency = 1

	-- The lid is a whole circle, seen only above its edge. A turned circle is the same circle, so only the edge slants.
	local function lid(name: string, color: Color3, zIndex: number): (Frame, UIGradient)
		local face = circle(name, eye, color, zIndex)
		face.Rotation = -math.deg(SLANT)
		local edge = Instance.new("UIGradient")
		edge.Rotation = 90
		edge.Transparency = step(0.5, 0)
		edge.Parent = face
		return face, edge
	end
	local lidInkFace, lidInk = lid("LidInk", INK, 1)
	local lidFace, lidEdge = lid("Lid", BLUE, 2)

	-- `from` and `width` on PC and gamepad, then on touch.
	local bands: { Band } = {}
	local function band(
		name: string,
		color: Color3,
		zIndex: number,
		from: number,
		width: number,
		touchFrom: number,
		touchWidth: number
	): UIStroke
		local round = circle(name, eye, color, zIndex)
		round.BackgroundTransparency = 1
		local stroke = Instance.new("UIStroke")
		stroke.Color = color
		stroke.Parent = round
		table.insert(bands, {
			round = round,
			stroke = stroke,
			from = from,
			width = width,
			touchFrom = touchFrom,
			touchWidth = touchWidth,
		})
		return stroke
	end
	band("Rim", INK, 3, -2, 46, -2, 30)
	band("Ring", BLUE, 4, 0.5, 40.5, 0.5, 25.5)
	band("Under", UNDER, 5, 28, 13, 18, 8)
	band("Shine", SHINE, 6, 13, 5, 9, 3)
	band("Track", INK, 7, 0, 5, 0, 5) -- from under the ink, or a hairline of the blue shows beside the line
	local line = Instance.new("UIGradient")
	line.Type = Enum.GradientType.Conical
	line.Rotation = -90 -- from the top, clockwise
	line.Parent = band("Line", PINK, 8, 1, 4, 1, 4)

	local cross = frame("Cross", gui, INK, 4) -- in the middle of the screen, where the shots go: it never hops
	cross.SizeConstraint = Enum.SizeConstraint.RelativeYY
	cross.Size = UDim2.fromScale(18 / LINES, 18 / LINES)
	cross.BackgroundTransparency = 1
	local faces = { lidInkFace, lidFace, across, down }
	local edges: { UIStroke } = {}
	for _, side in { Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(-1, 0), Vector2.new(0, -1) } do
		local tick = frame("Tick", cross, UiStyle.Colors.Text, 1)
		local middle = side * 6.5 / 18
		tick.Position = UDim2.fromScale(0.5 + middle.X, 0.5 + middle.Y)
		tick.Size = if side.X ~= 0 then UDim2.fromScale(5 / 18, 2 / 18) else UDim2.fromScale(2 / 18, 5 / 18)
		local stroke = Instance.new("UIStroke")
		stroke.Color = INK
		stroke.Parent = tick
		table.insert(edges, stroke)
		table.insert(faces, tick)
	end

	return {
		gui = gui,
		shade = shade,
		eye = eye,
		cross = cross,
		hairs = hairs,
		lid = lidEdge,
		lidInk = lidInk,
		line = line,
		bands = bands,
		edges = edges,
		faces = faces,
		share = -1,
	}
end

-- `height` is the screen's, in px: gui.AbsoluteSize.Y. `input` is the player's PreferredInput now.
function ScopeRing.draw(
	view: View,
	scope: ScopeTiming.Scope,
	height: number,
	reducedMotion: boolean,
	input: Enum.PreferredInput
)
	local touch = input == Enum.PreferredInput.Touch
	local look = ScopeRing.look(scope, reducedMotion, touch)
	view.gui.Enabled = look.opacity > 0
	if look.opacity <= 0 then
		return
	end
	local px = height / LINES
	local across = 2 * look.radius
	local middle = UDim2.fromScale(0.5, 0.5 - look.up)
	view.eye.Position, view.shade.Position = middle, middle
	view.eye.Size = UDim2.fromScale(across, across)
	view.shade.Size = UDim2.fromScale(across / ScopeRing.HOLE, across / ScopeRing.HOLE)
	view.shade.BackgroundTransparency = 1 - look.dark
	local reach = across + 2 * HAIR_IN / LINES
	view.hairs.Size = UDim2.fromScale(reach, reach)

	local clear = 1 - look.opacity
	for _, band in view.bands do
		local size = 2 * (if touch then band.touchFrom else band.from) * px
		band.round.Size = UDim2.new(1, size, 1, size)
		band.stroke.Thickness = (if touch then band.touchWidth else band.width) * px
		band.stroke.Transparency = clear
	end
	for _, stroke in view.edges do
		stroke.Thickness = px
		stroke.Transparency = clear
	end
	for _, face in view.faces do
		face.BackgroundTransparency = clear
	end

	-- The gradient runs across the turned circle, so what the lid covers shrinks by the slant's cosine.
	local edge = (look.lid - 0.5) * math.cos(SLANT)
	local ink = LID_INK / 2 / (LINES * across)
	view.lid.Offset = Vector2.new(0, edge - ink)
	view.lidInk.Offset = Vector2.new(0, edge + ink)

	if look.line ~= view.share then
		view.share = look.line
		view.line.Transparency = lineTo(look.line)
	end
	view.cross.Visible = ScopeRing.crosses(input)
end

return ScopeRing
