--!strict
-- Hit feedback (#23): the hitmarker sits where the shots go.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect

local HitFeedback = require(StarterPlayer.StarterPlayerScripts.Client.vfx.HitFeedback)

describe("HitFeedback.newScreen", function()
	it("covers the whole screen, notch included, so its centre is where the camera looks", function()
		local screen = HitFeedback.newScreen()
		expect(screen.ScreenInsets).toBe(Enum.ScreenInsets.None)
		screen:Destroy()
	end)
end)
