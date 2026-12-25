--!strict
-- The Practice Range has no rounds, no storm, no cards and no damage (#24): its server sets the Workspace attribute
-- PracticeRange, and the match HUD stays away.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local HudController = require(StarterPlayer.StarterPlayerScripts.Client.ui.HudController)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

describe("HudController.start", function()
	afterEach(function()
		HudController.stop()
		workspace:SetAttribute("PracticeRange", nil)
	end)

	it("builds no match HUD in the Practice Range", function()
		workspace:SetAttribute("PracticeRange", true)
		expect(function()
			HudController.start() -- building the HUD takes a LocalPlayer, which a test server doesn't have: it throws
		end).never.toThrow()
	end)

	it("still builds it in the main place, where the attribute is not set", function()
		expect(function()
			HudController.start() -- throws at the missing LocalPlayer: it went on to build
		end).toThrow()
	end)
end)
