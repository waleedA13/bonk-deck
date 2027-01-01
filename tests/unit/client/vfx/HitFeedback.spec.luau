--!strict
-- The hitmarker (#23, #115): it sits where the shots go and stays solid under steady fire. Who sees which cue is HitFeel's spec.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local HitFeedback = require(StarterPlayer.StarterPlayerScripts.Client.vfx.HitFeedback)
local HitFeel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.HitFeel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local parent: Folder? = nil

afterEach(function()
	HitFeedback.stop()
	HitFeedback.guiParent = nil
	if parent then
		parent:Destroy()
		parent = nil
	end
end)

describe("HitFeedback.newScreen", function()
	it("covers the whole screen, notch included, so its centre is where the camera looks", function()
		local screen = HitFeedback.newScreen()
		expect(screen.ScreenInsets).toBe(Enum.ScreenInsets.None)
		screen:Destroy()
	end)
end)

describe("HitFeedback.showBadge", function()
	it("keeps the badge in the safe area, and stop() takes it away", function()
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		parent = folder
		HitFeedback.guiParent = folder
		HitFeedback.showBadge()
		local screen = folder:FindFirstChild(HitFeedback.BADGE_GUI_NAME) :: ScreenGui
		expect(screen.ScreenInsets).toBe(Enum.ScreenInsets.DeviceSafeInsets)
		expect((screen:FindFirstChild("Badge") :: ImageLabel).Visible).toBe(true)
		HitFeedback.stop()
		expect(#folder:GetChildren()).toBe(0)
	end)
end)

describe("HitFeedback.hideMarker", function()
	it("takes the X off early, but never the one of a newer hit", function()
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		parent = folder
		HitFeedback.guiParent = folder
		local hold = HitFeedback.MARKER_HOLD
		HitFeedback.MARKER_HOLD = 5 -- a slow test server must not end it by itself
		HitFeedback.hideMarker(0) -- before the first hit there is nothing to hide
		HitFeedback.showMarker(HitFeel.tier("Finisher"))
		local marker = folder:FindFirstChild("Marker", true) :: Frame
		HitFeedback.hideMarker(0.03)
		HitFeedback.showMarker(HitFeel.tier("ChickenBlaster"))
		task.wait(0.1)
		expect(marker.Visible).toBe(true)
		HitFeedback.hideMarker(0.03)
		task.wait(0.1)
		expect(marker.Visible).toBe(false)
		HitFeedback.MARKER_HOLD = hold
	end)
end)

describe("HitFeedback.showMarker", function()
	it("stays solid for a hit that lands while the last X fades (the Chicken Blaster: every 0.25 s)", function()
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		parent = folder
		HitFeedback.guiParent = folder
		HitFeedback.showMarker(HitFeel.tier("ChickenBlaster"))
		local marker = folder:FindFirstChild("Marker", true) :: Frame
		local bar = marker:FindFirstChild("Bar0") :: Frame
		local stroke = bar:FindFirstChildOfClass("UIStroke") :: UIStroke

		local deadline = os.clock() + 2
		while bar.BackgroundTransparency == 0 and os.clock() < deadline do
			task.wait()
		end
		expect(bar.BackgroundTransparency > 0 and bar.BackgroundTransparency < 1).toBe(true) -- caught mid-fade

		HitFeedback.showMarker(HitFeel.tier("ChickenBlaster"))
		local solid = true
		local start = os.clock()
		while os.clock() - start < 0.12 do -- past the first fade's end, before the second's start (MARKER_HOLD)
			solid = solid and marker.Visible and bar.BackgroundTransparency == 0 and stroke.Transparency == 0
			task.wait()
		end
		expect(solid).toBe(true)

		task.wait(0.1) -- its pop ends 0.12 s in
		local camera = workspace.CurrentCamera
		local rest = if camera then HitFeedback.markerScale(camera.ViewportSize.Y) else 1
		local scale = marker:FindFirstChildOfClass("UIScale") :: UIScale
		expect(math.abs(scale.Scale - rest) < 0.001).toBe(true) -- smaller on a phone
	end)
end)
