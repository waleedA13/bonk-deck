--!strict
-- The Settings window's BACK TO MENU button: there in a match, gone in the main menu.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Settings = StarterPlayer.StarterPlayerScripts.Client.ui.Settings
local SettingsModel = require(Settings.SettingsModel)
local SettingsPanel = require(Settings.SettingsPanel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("SettingsPanel", function()
	it("shows BACK TO MENU only when it is opened in a match", function()
		local parent = Instance.new("Frame")
		local panel = SettingsPanel.new(parent, function() end, function() end, function() end)
		local back = panel.frame:FindFirstChild("BackToMenu", true) :: TextButton

		expect(back.Visible).toBe(false)
		panel.show(SettingsModel.defaults(), true)
		expect(back.Visible).toBe(true)
		expect(back.Size.X.Offset >= UiStyle.MinTouch).toBe(true)
		panel.show(SettingsModel.defaults(), false)
		expect(back.Visible).toBe(false)
		parent:Destroy()
	end)

	it("keeps a gamepad's selection inside the window", function()
		local parent = Instance.new("Frame")
		SettingsPanel.new(parent, function() end, function() end, function() end)
		local window = parent:FindFirstChild("Window", true) :: Frame

		expect(window.SelectionGroup).toBe(true)
		for _, side in { "Up", "Down", "Left", "Right" } do
			expect((window :: any)[`SelectionBehavior{side}`]).toBe(Enum.SelectionBehavior.Stop)
		end
		parent:Destroy()
	end)

	it("makes room for the button by moving the window over, and moves it back after", function()
		local parent = Instance.new("Frame")
		local panel = SettingsPanel.new(parent, function() end, function() end, function() end)

		panel.show(SettingsModel.defaults(), true)
		expect(panel.frame.Position.X.Offset < 0).toBe(true)
		panel.show(SettingsModel.defaults(), false)
		expect(panel.frame.Position.X.Offset).toBe(0)
		parent:Destroy()
	end)
end)
