--!strict
-- The touch buttons show only on touch, even after another screen (the main menu) switches their ScreenGui back on,
-- and their words stay readable on the smallest button.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local TouchControls = require(StarterPlayer.StarterPlayerScripts.Client.Input.TouchControls)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function screen(): (ScreenGui, Frame)
	local gui = Instance.new("ScreenGui")
	local pad = Instance.new("Frame")
	pad.Name = "Pad"
	pad.Parent = gui
	return gui, pad
end

describe("TouchControls.showFor", function()
	it("keeps the buttons hidden on mouse and keyboard when the menu turns the screen back on", function()
		local gui, pad = screen()
		TouchControls.showFor(gui, Enum.PreferredInput.KeyboardAndMouse)
		gui.Enabled = true -- the menu closing restores every HUD screen by name
		expect(gui.Enabled and pad.Visible).toBe(false)
	end)

	it("keeps them hidden on a gamepad", function()
		local gui, pad = screen()
		TouchControls.showFor(gui, Enum.PreferredInput.Gamepad)
		expect(pad.Visible).toBe(false)
	end)

	it("shows them on touch and leaves the screen's own switch to whoever owns it", function()
		local gui, pad = screen()
		gui.Enabled = false -- the menu is up
		pad.Visible = false -- hidden from an earlier mouse session
		TouchControls.showFor(gui, Enum.PreferredInput.Touch)
		expect(pad.Visible).toBe(true)
		expect(gui.Enabled).toBe(false)
	end)

	it("hides them while you watch someone else, and brings them back for your next round", function()
		local gui, pad = screen()
		TouchControls.showFor(gui, Enum.PreferredInput.Touch, true)
		expect(pad.Visible).toBe(false)
		TouchControls.showFor(gui, Enum.PreferredInput.Touch, false)
		expect(pad.Visible).toBe(true)
	end)
end)

describe("TouchControls.roundButton", function()
	it("fits DODGE on the smallest button at the phone's smallest text size", function()
		local button = TouchControls.roundButton("Dodge", Instance.new("Frame"), "DODGE", UiStyle.Colors.Curse)
		local limit = button:FindFirstChildOfClass("UITextSizeConstraint")
		local padding = button:FindFirstChildOfClass("UIPadding")
		assert(limit and padding, "a round button has a text limit and padding")
		expect(limit.MinTextSize).toBe(UiStyle.MinText)
		-- 48 px: TouchLayout's smallest button. DODGE is 44 px wide in the house font at 14 px (measured in Studio).
		expect(48 * (1 - padding.PaddingLeft.Scale - padding.PaddingRight.Scale)).toBeGreaterThan(44)
		expect(48 * (1 - padding.PaddingTop.Scale - padding.PaddingBottom.Scale)).toBeGreaterThan(UiStyle.MinText)
	end)
end)

describe("TouchControls.isPress", function()
	it("counts only a finger that lands on the button", function()
		expect(TouchControls.isPress(Enum.UserInputType.Touch, Enum.UserInputState.Begin)).toBe(true)
	end)

	it("ignores a finger that slides on from fire, a lift and a hovering mouse", function()
		expect(TouchControls.isPress(Enum.UserInputType.Touch, Enum.UserInputState.Change)).toBe(false)
		expect(TouchControls.isPress(Enum.UserInputType.Touch, Enum.UserInputState.End)).toBe(false)
		expect(TouchControls.isPress(Enum.UserInputType.MouseMovement, Enum.UserInputState.Change)).toBe(false)
	end)

	it("never takes the finger holding fire, whatever state it arrives in", function()
		expect(TouchControls.isPress(Enum.UserInputType.Touch, Enum.UserInputState.Begin, true)).toBe(false)
	end)
end)
