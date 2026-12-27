--!strict
-- The Practice Range's reset button (#24) on phones and tablets: big enough for a finger and out of the way of both
-- thumbs. A thumb that lands on it doesn't walk, and a short tap wipes the score.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Client = StarterPlayer.StarterPlayerScripts.Client
local CalloutRules = require(Client.ui.Callouts.CalloutRules)
local RangeView = require(Client.Range.RangeView)
local TouchLayout = require(Client.Input.TouchLayout)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local TOP_BAR = 58 -- px of Roblox's top bar: the board's gui runs under it, the thumb buttons' gui starts below it
local GAP = 8 -- px between two things to tap

-- `size`: the board's gui (the screen without its notch). `crosshair`: how far down it the crosshair is.
local SCREENS = {
	{ name = "568x320", size = Vector2.new(568, 320), crosshair = 160 },
	{ name = "Galaxy A06", size = Vector2.new(705, 338), crosshair = 179.5 },
	{ name = "iPhone 7", size = Vector2.new(667, 375), crosshair = 187.5 },
	{ name = "iPhone 17 Pro", size = Vector2.new(750, 381), crosshair = 180.5 },
	{ name = "iPad 1024x768", size = Vector2.new(1024, 768), crosshair = 384 },
	{ name = "iPad 1180x820", size = Vector2.new(1180, 820), crosshair = 410 },
	{ name = "iPad 1366x1024", size = Vector2.new(1366, 1024), crosshair = 512 },
	{ name = "iPad 1376x1032", size = Vector2.new(1376, 1032), crosshair = 516 },
}

-- Where `object`, a child of the view's root, is on the screen. By hand: nothing is drawn in a spec.
local function place(view: RangeView.View, object: GuiObject, screen: Vector2): Rect
	local scale = view.scale.Scale
	local position, size = object.Position, object.Size
	local px = Vector2.new(size.X.Offset, size.Y.Offset) * scale
	local at = Vector2.new(
		position.X.Scale * screen.X * view.root.Size.X.Scale + position.X.Offset,
		position.Y.Scale * screen.Y * view.root.Size.Y.Scale + position.Y.Offset
	) * scale - object.AnchorPoint * px
	return Rect.new(at, at + px)
end

-- px between two boxes; 0 or less: they touch or overlap.
local function gap(a: Rect, b: Rect): number
	return math.max(a.Min.X - b.Max.X, b.Min.X - a.Max.X, a.Min.Y - b.Max.Y, b.Min.Y - a.Max.Y)
end

describe("RangeView's reset button", function()
	for _, screen in SCREENS do
		local view = RangeView.new(Instance.new("Folder"), function() end)
		RangeView.applyScale(view, screen.size)
		local reset = place(view, view.reset, screen.size)

		it(`is big enough for a finger ({screen.name})`, function()
			expect(reset.Width).toBeGreaterThanOrEqual(UiStyle.MinTouch)
			expect(reset.Height).toBeGreaterThanOrEqual(UiStyle.MinTouch)
		end)

		it(`stays out of the area where a thumb starts to walk ({screen.name})`, function()
			-- Roblox's thumbstick listens in the left 40 % and the lower two thirds of the screen below the top bar
			local top = TOP_BAR + (screen.size.Y - TOP_BAR) / 3
			local stick = Rect.new(Vector2.new(0, top), Vector2.new(screen.size.X * 0.4, screen.size.Y))
			expect(gap(reset, stick)).toBeGreaterThanOrEqual(0)
		end)

		it(`covers no thumb button, board, line, top bar or crosshair ({screen.name})`, function()
			local below = Vector2.new(0, TOP_BAR)
			local none = { left = 0, top = 0, right = 0, bottom = 0 }
			for name, button in TouchLayout.compute(screen.size - below, none) do
				local reach = Vector2.new(button.size, button.size) / 2
				local near = gap(reset, Rect.new(button.center - reach + below, button.center + reach + below))
				expect(`{name}: free {near >= GAP}`).toBe(`{name}: free true`)
			end
			local board = view.root:FindFirstChild("Stats") :: GuiObject
			expect(gap(reset, place(view, board, screen.size))).toBeGreaterThanOrEqual(GAP)
			expect(gap(reset, place(view, view.far, screen.size))).toBeGreaterThanOrEqual(0)
			expect(reset.Min.Y).toBeGreaterThanOrEqual(TOP_BAR)
			expect(reset.Max.Y).toBeLessThanOrEqual(screen.crosshair - CalloutRules.CROSSHAIR_CLEAR)
		end)
	end
end)
