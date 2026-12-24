--!strict
-- The Practice Range is its own place with no main menu (#24): its server sets the Workspace attribute PracticeRange.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local MenuController = require(StarterPlayer.StarterPlayerScripts.Client.ui.MainMenu.MenuController)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

describe("MenuController.start", function()
	afterEach(function()
		MenuController.stop()
		workspace:SetAttribute("PracticeRange", nil)
	end)

	it("builds no menu in the Practice Range", function()
		workspace:SetAttribute("PracticeRange", true)
		expect(function()
			MenuController.start() -- building the menu takes a LocalPlayer, which a test server doesn't have: it throws
		end).never.toThrow()
	end)
end)
