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

describe("TouchControls.idle", function()
	it("is on while a card pick is open, also for the player who won the round and never watches anyone", function()
		local player, playerGui = Instance.new("Folder"), Instance.new("Folder")
		expect(TouchControls.idle(player, playerGui)).toBe(false) -- no draft screen yet
		local draft = Instance.new("ScreenGui")
		draft.Name = "Draft"
		draft.Parent = playerGui
		expect(TouchControls.idle(player, playerGui)).toBe(true)
		draft.Enabled = false -- picked
		expect(TouchControls.idle(player, playerGui)).toBe(false)
		player:SetAttribute("Spectating", true)
		expect(TouchControls.idle(player, playerGui)).toBe(true)
	end)
end)

describe("TouchControls.roundButton", function()
	local function parts(text: string): (TextButton, Frame, TextLabel)
		local button = TouchControls.roundButton("Dodge", Instance.new("Frame"), text, UiStyle.Colors.Curse, 4)
		local face = button:FindFirstChild("Face") :: Frame
		return button, face, face:FindFirstChild("Word") :: TextLabel
	end

	it("fits DODGE on the smallest button at the phone's smallest text size", function()
		local _, face, word = parts("DODGE")
		local limit = word:FindFirstChildOfClass("UITextSizeConstraint")
		local padding = word:FindFirstChildOfClass("UIPadding")
		assert(limit and padding, "the word has a text limit and padding")
		expect(limit.MinTextSize).toBe(UiStyle.MinText)
		-- 48 px: TouchLayout's smallest button. DODGE is 44 px wide in the house font at 14 px (measured in Studio).
		expect(48 * (1 - padding.PaddingLeft.Scale - padding.PaddingRight.Scale)).toBeGreaterThan(44)
		local tall = 48 * face.Size.Y.Scale + face.Size.Y.Offset
		expect(tall * (1 - padding.PaddingTop.Scale - padding.PaddingBottom.Scale)).toBeGreaterThan(UiStyle.MinText)
	end)

	it("stands on a darker lip in its own colour, with a leaning word, and keeps the whole button to press", function()
		local button, face, word = parts("DODGE")
		expect(face.BackgroundColor3).toEqual(UiStyle.Colors.Curse)
		expect(face.Size.Y.Offset).toBeLessThan(0) -- the lip shows under it
		local lip, top = button.BackgroundColor3, face.BackgroundColor3
		expect(lip.R + lip.G + lip.B).toBeLessThan(top.R + top.G + top.B)
		expect(word.Text).toBe("DODGE")
		expect(word.Rotation).toBe(4)
		expect(button.Rotation).toBe(0)
		for _, object in button:GetDescendants() do
			if object:IsA("GuiObject") then
				expect(if object.Active then object.Name else "").toBe("") -- it would swallow the finger
			end
		end
	end)

	it("leaves the swap button's face free for its picture", function()
		local _, _, word = parts("")
		expect(word).toBeNil()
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
