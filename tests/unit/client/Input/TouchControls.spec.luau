--!strict
-- The touch buttons show only on touch, even after another screen (the main menu) switches their ScreenGui back on,
-- and their words stay readable on the smallest button. The aim button (#313) shows only with a weapon that zooms.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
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
		local button = TouchControls.roundButton("Dodge", Instance.new("Frame"), text, UiStyle.Colors.Curse)
		local face = button:FindFirstChild("Face") :: Frame
		return button, face, face:FindFirstChild("Word") :: TextLabel
	end

	it("fits DODGE on the smallest button at the phone's smallest text size", function()
		local _, _, word = parts("DODGE")
		local limit = word:FindFirstChildOfClass("UITextSizeConstraint")
		local padding = word:FindFirstChildOfClass("UIPadding")
		assert(limit and padding, "the word has a text limit and padding")
		expect(limit.MinTextSize).toBe(UiStyle.MinText)
		-- 48 px: TouchLayout's smallest button. DODGE is 44 px wide in the house font at 14 px (measured in Studio).
		expect(48 * (1 - padding.PaddingLeft.Scale - padding.PaddingRight.Scale)).toBeGreaterThan(44)
	end)

	it("shows a sign over each word, for players who look at pictures (#18)", function()
		local seen = {}
		for _, text in { "FIRE", "JUMP", "DODGE" } do
			local _, face, word = parts(text)
			local sign = face:FindFirstChild("Sign") :: ImageLabel
			expect(sign.Image).toMatch("^rbxassetid://%d+$")
			expect(seen[sign.Image]).toBeNil() -- its own picture
			seen[sign.Image] = true
			expect(sign.Size).toEqual(UDim2.fromScale(1, 1)) -- drawn for the whole face, so it grows and sinks with it
			expect(word.Text).toBe(text)
			expect(word.Position.Y.Scale).toBeGreaterThan(0.5) -- under the sign, and still on the face
			expect(word.Position.Y.Scale + word.Size.Y.Scale / 2 <= 1).toBe(true)
			expect(word.Rotation).toBe(if text == "DODGE" then 0 else -3)
			local smallest = if text == "FIRE" then 72 else 48 -- px, from TouchLayout
			local tall = smallest * face.Size.Y.Scale + face.Size.Y.Offset
			expect(tall * word.Size.Y.Scale).toBeGreaterThan(UiStyle.MinText)
		end
	end)

	it("stands on a darker lip in its own colour, and keeps the whole button to press", function()
		local button, face, word = parts("DODGE")
		expect(face.BackgroundColor3).toEqual(UiStyle.Colors.Curse)
		expect(face.Size.Y.Offset).toBeLessThan(0) -- the lip shows under it
		local lip, top = button.BackgroundColor3, face.BackgroundColor3
		expect(lip.R + lip.G + lip.B).toBeLessThan(top.R + top.G + top.B)
		expect(word.Text).toBe("DODGE")
		expect(button.Rotation).toBe(0)
		for _, object in button:GetDescendants() do
			if object:IsA("GuiObject") then
				expect(if object.Active then object.Name else "").toBe("") -- it would swallow the finger
			end
		end
	end)

	it("leaves the swap button's face free for its picture", function()
		local _, face, word = parts("")
		expect(word).toBeNil()
		expect(face:FindFirstChild("Sign")).toBeNil()
	end)
end)

describe("TouchControls.showCharges", function()
	it("puts the charges on DODGE and dims it only when none is left", function()
		local folder = Instance.new("Folder")
		local player = Instance.new("Folder") -- stands in for the Player: only its attributes are read
		local button = TouchControls.roundButton("Dodge", folder, "DODGE", Color3.new(0, 1, 0))
		local face = button:FindFirstChild("Face") :: Frame
		TouchControls.showCharges(button, player)
		local pips = face:FindFirstChild("DodgePips") :: Frame
		local word = face:FindFirstChild("Word") :: TextLabel
		local tall = 48 + face.Size.Y.Offset -- the smallest button
		-- The letters are lower than their line, so 1 px of the line may reach the blocks.
		local wordEnds = tall * word.Position.Y.Scale + UiStyle.MinText / 2
		expect(wordEnds - (tall * pips.Position.Y.Scale - pips.Size.Y.Offset / 2)).toBeLessThan(1)
		expect(face.BackgroundTransparency).toBe(0) -- before the server has said anything
		player:SetAttribute("DodgeCharges", 0)
		task.wait()
		expect(face.BackgroundTransparency > 0).toBe(true)
		player:SetAttribute("DodgeCharges", 1)
		task.wait()
		expect(face.BackgroundTransparency).toBe(0)
		folder:Destroy()
		player:Destroy()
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

describe("TouchControls.canZoom", function()
	local function body(health: number): Humanoid
		local humanoid = Instance.new("Humanoid")
		humanoid.Health = health
		return humanoid
	end

	it("is true for the sniper only", function()
		for _, id in WeaponConfig.Order do
			expect(TouchControls.canZoom(id, body(100))).toBe(id == "NoodleSniper")
		end
	end)

	it("is false before the server has said which weapon you hold", function()
		expect(TouchControls.canZoom(nil, body(100))).toBe(false)
		expect(TouchControls.canZoom("NotAWeapon", body(100))).toBe(false)
	end)

	it("is false while you are knocked out or have no body, because the scope ignores you then", function()
		expect(TouchControls.canZoom("NoodleSniper", body(0))).toBe(false)
		expect(TouchControls.canZoom("NoodleSniper", nil)).toBe(false)
	end)
end)

describe("TouchControls.toggle", function()
	it("zooms in on a tap and out on the next", function()
		local said = {}
		local tap = TouchControls.toggle(function(on)
			table.insert(said, on)
		end)
		tap()
		tap()
		tap()
		expect(said).toEqual({ true, false, true })
	end)

	it("zooms in on the first tap after something else ended the zoom", function()
		local last: boolean? = nil
		local tap, out = TouchControls.toggle(function(on)
			last = on
		end)
		tap()
		out() -- a swap, a knockout, a menu
		expect(last).toBe(false)
		tap()
		expect(last).toBe(true)
	end)

	it("lets go only of a zoom it made, so a right mouse button holding the scope on PC keeps it", function()
		local said = {}
		local tap, out = TouchControls.toggle(function(on)
			table.insert(said, on)
		end)
		out()
		expect(#said).toBe(0)
		tap()
		out()
		out()
		expect(said).toEqual({ true, false })
	end)

	it("zooms back in on a tap while the zoom is out for a shot or a reload, and out on the next", function()
		local said = {}
		local seen = true
		local tap, out = TouchControls.toggle(function(on)
			table.insert(said, on)
		end, function()
			return seen
		end)
		tap()
		seen = false -- it dropped out by itself: a tap can only mean "back in"
		tap()
		expect(said).toEqual({ true, true })
		seen = true
		tap()
		expect(said).toEqual({ true, true, false })
		seen = false
		tap() -- a tap from the normal view still zooms in
		expect(said).toEqual({ true, true, false, true })
		out() -- and what ends a zoom ends it, seen or not
		expect(said).toEqual({ true, true, false, true, false })
	end)
end)

describe("TouchControls.aimFace", function()
	local function parts()
		local button = TouchControls.roundButton("Aim", Instance.new("Frame"), "", UiStyle.World.SkyTable)
		local show = TouchControls.aimFace(button)
		local function seen(name: string): boolean
			return (button:FindFirstChild(name, true) :: GuiObject).Visible
		end
		return button, show, seen
	end

	it("shows the arrows until you zoom, then the minus and the white ring", function()
		local _, show, seen = parts()
		expect({ seen("Arrows"), seen("Minus"), seen("Ring") }).toEqual({ true, false, false })
		show(true)
		expect({ seen("Arrows"), seen("Minus"), seen("Ring") }).toEqual({ false, true, true })
		show(false)
		expect({ seen("Arrows"), seen("Minus"), seen("Ring") }).toEqual({ true, false, false })
	end)

	it("needs no words, and nothing in it swallows the finger", function()
		local button = parts()
		for _, object in button:GetDescendants() do
			expect(object:IsA("TextLabel")).toBe(false)
			if object:IsA("GuiObject") then
				expect(if object.Active then object.Name else "").toBe("")
			end
		end
	end)
end)
