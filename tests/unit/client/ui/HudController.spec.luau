--!strict
-- The Practice Range has no rounds, no storm, no cards and no damage (#24): its server sets the Workspace attribute
-- PracticeRange, and the match HUD stays away. And the storm's sound on your own health (#28).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local HudController = require(StarterPlayer.StarterPlayerScripts.Client.ui.HudController)
local Sfx = require(StarterPlayer.StarterPlayerScripts.Client.sfx.Sfx) :: any

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach
local beforeEach = JestGlobals.beforeEach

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

describe("HudController.lostHealth (#28)", function()
	local realPlay = Sfx.play
	local played: { string }

	beforeEach(function()
		played = {}
		Sfx.play = function(name: string): boolean
			table.insert(played, name)
			return true
		end
	end)
	afterEach(function()
		Sfx.play = realPlay
	end)

	it("hears the storm's first loss too, which comes just before the circle that caused it", function()
		local outside = false
		HudController.lostHealth(100, 95, function()
			return outside
		end)
		task.wait(0.05) -- a few frames, as over a real connection
		outside = true
		task.wait(0.2)
		expect(played).toEqual({ "StormHurt" })
	end)

	it("is heard at once, and once, when you already stand outside", function()
		HudController.lostHealth(100, 95, function()
			return true
		end)
		expect(played).toEqual({ "StormHurt" })
		task.wait(0.2)
		expect(#played).toBe(1)
	end)

	it("is silent for a loss inside the circle", function()
		HudController.lostHealth(100, 95, function()
			return false
		end)
		task.wait(0.2)
		expect(#played).toBe(0)
	end)
end)
