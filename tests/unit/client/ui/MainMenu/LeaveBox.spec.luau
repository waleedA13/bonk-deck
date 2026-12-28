--!strict
-- The LEAVE THE MATCH? box: it opens once, says so once, and only LEAVE leaves.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local LeaveBox = require(StarterPlayer.StarterPlayerScripts.Client.ui.MainMenu.LeaveBox)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

describe("LeaveBox", function()
	local parent: Folder
	local box: LeaveBox.LeaveBox
	local log: { string }

	beforeEach(function()
		log = {}
		parent = Instance.new("Folder")
		box = LeaveBox.new(parent, function(open)
			table.insert(log, if open then "open" else "closed")
		end, function()
			table.insert(log, "left")
		end)
	end)

	afterEach(function()
		parent:Destroy()
	end)

	it("starts closed", function()
		expect(box.gui.Enabled).toBe(false)
		expect(log).toEqual({})
	end)

	it("opens once when asked twice, so the mouse and controls are taken once", function()
		box.open()
		box.open()
		expect(box.gui.Enabled).toBe(true)
		expect(log).toEqual({ "open" })
	end)

	it("closes without leaving, and closing it again does nothing", function()
		box.open()
		box.close()
		box.close()
		expect(box.gui.Enabled).toBe(false)
		expect(log).toEqual({ "open", "closed" })
	end)

	it("gives the controls back before it leaves", function()
		box.open()
		box.leave()
		expect(log).toEqual({ "open", "closed", "left" })
	end)

	it("takes presses only while it is open, so no button keeps its hover shade", function()
		local window = box.stay.Parent :: GuiObject
		expect(window.Interactable).toBe(false)
		box.open()
		expect(window.Interactable).toBe(true)
		box.close()
		expect(window.Interactable).toBe(false)
	end)

	it("can't leave while it is closed", function()
		box.leave()
		expect(log).toEqual({})
	end)

	it("has thumb-sized STAY and LEAVE, with STAY in the green that means go", function()
		local stay, leave = box.stay, box.gui:FindFirstChild("Leave", true) :: GuiObject
		for _, button in { stay :: GuiObject, leave } do
			expect(button.Size.X.Offset >= UiStyle.MinTouch).toBe(true)
			expect(button.Size.Y.Offset >= UiStyle.MinTouch).toBe(true)
		end
		expect(stay.BackgroundColor3).toEqual(UiStyle.Menu.Paint.Green.face)
		expect(leave.BackgroundColor3).toEqual(UiStyle.Colors.Danger)
	end)

	it("lets both buttons be pressed: a sticker, and all that sits in it, can't be by default", function()
		box.open()
		for _, button in { box.stay :: Instance, box.gui:FindFirstChild("Leave", true) :: Instance } do
			local object: Instance = button
			while object ~= box.gui do
				expect((object :: GuiObject).Interactable).toBe(true)
				object = object.Parent :: Instance
			end
		end
	end)

	it("keeps a gamepad's selection on its two buttons", function()
		local window = (box.gui :: any).Window.Face :: Frame
		expect(box.stay:IsDescendantOf(window)).toBe(true)
		expect((box.gui:FindFirstChild("Leave", true) :: Instance):IsDescendantOf(window)).toBe(true)
		expect(window.SelectionGroup).toBe(true)
		for _, side in { "Up", "Down", "Left", "Right" } do
			expect((window :: any)[`SelectionBehavior{side}`]).toBe(Enum.SelectionBehavior.Stop)
		end
	end)

	it("takes the taps meant for the fight behind it, with no film over it", function()
		local catcher = box.gui:FindFirstChild("TapCatcher") :: Frame
		expect(catcher.Active).toBe(true)
		expect(catcher.BackgroundTransparency).toBe(1)
	end)
end)
