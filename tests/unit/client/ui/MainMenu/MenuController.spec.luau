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

	it("still builds it in the main place, where the attribute is false", function()
		workspace:SetAttribute("PracticeRange", false)
		expect(function()
			MenuController.start() -- throws at the missing LocalPlayer: it went on to build
		end).toThrow()
	end)
end)

describe("MenuController.showMatch", function()
	it("hides everything the match draws while the menu is up, the kill feed and Leader arrow too", function()
		local playerGui = Instance.new("Folder")
		for _, name in { "Hud", "HudEdge", "TouchControls", "KillFeed", "LeaderArrow" } do
			local gui = Instance.new("ScreenGui")
			gui.Name = name
			gui.Parent = playerGui
		end
		MenuController.showMatch(playerGui, false)
		for _, gui in playerGui:GetChildren() do
			expect(`{gui.Name} {(gui :: ScreenGui).Enabled}`).toBe(`{gui.Name} false`)
		end
		MenuController.showMatch(playerGui, true)
		for _, gui in playerGui:GetChildren() do
			expect(`{gui.Name} {(gui :: ScreenGui).Enabled}`).toBe(`{gui.Name} true`)
		end
		playerGui:Destroy()
	end)
end)
