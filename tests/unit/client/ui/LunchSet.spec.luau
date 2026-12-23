--!strict
-- The still cafeteria (#25): seven uploaded pictures that fit any screen.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local LunchSet = require(StarterPlayer.StarterPlayerScripts.Client.ui.LunchSet)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("LunchSet", function()
	it("builds the sunburst and six pictures, and fits them round a point", function()
		local gui = Instance.new("ScreenGui")
		local set = LunchSet.new(gui)
		LunchSet.fit(set, Vector2.new(400, 100), 30)
		local pictures = set.stage:GetChildren()
		expect(#pictures).toBe(7)
		for _, picture in pictures do
			expect((string.find((picture :: ImageLabel).Image, "^rbxassetid://%d+$"))).never.toBeNil()
		end
		expect(set.stage.Position).toEqual(UDim2.fromOffset(400, 100))
		expect(set.stage.Size).toEqual(UDim2.fromOffset(480, 270))
		expect(set.counter.Position).toEqual(UDim2.fromOffset(0, 130))
		gui:Destroy()
	end)
end)
