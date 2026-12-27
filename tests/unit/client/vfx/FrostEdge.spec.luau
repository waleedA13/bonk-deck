--!strict
-- The frost on your own screen while the fridge holds your feet (#102).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect, beforeEach, afterEach =
	JestGlobals.describe, JestGlobals.it, JestGlobals.expect, JestGlobals.beforeEach, JestGlobals.afterEach

local FrostEdge = require(StarterPlayer.StarterPlayerScripts.Client.vfx.FrostEdge)

describe("FrostEdge", function()
	local parent: Folder

	beforeEach(function()
		parent = Instance.new("Folder")
	end)
	afterEach(function()
		FrostEdge.clear()
		parent:Destroy()
	end)

	local function sides(): { Frame }
		local gui = parent:FindFirstChild(FrostEdge.GUI_NAME)
		return if gui then gui:GetChildren() :: any else {}
	end

	it("lines all four sides, takes no taps, and leaves the middle of the screen clear to shoot", function()
		FrostEdge.show(parent, 1)
		expect(#sides()).toBe(4)
		for _, side in sides() do
			expect(side.BackgroundTransparency).toBe(0)
			expect(side.Active).toBe(false)
			expect(math.min(side.Size.X.Scale, side.Size.Y.Scale)).toBeLessThan(0.2)
			local gradient = side:FindFirstChildOfClass("UIGradient")
			assert(gradient, "no gradient")
			local fade = gradient.Transparency.Keypoints
			expect(fade[1].Value).toBeGreaterThan(0.1)
			expect(fade[#fade].Value).toBe(1)
		end
	end)

	it("thins out with the thaw and leaves nothing behind", function()
		FrostEdge.show(parent, 1)
		FrostEdge.show(parent, 0.4)
		expect(sides()[1].BackgroundTransparency).toBeCloseTo(0.6)
		expect(#parent:GetChildren()).toBe(1)
		FrostEdge.show(parent, 0)
		expect(#parent:GetChildren()).toBe(0)
	end)

	it("does nothing without a screen to draw on", function()
		FrostEdge.show(nil, 1)
		expect(#parent:GetChildren()).toBe(0)
	end)
end)
