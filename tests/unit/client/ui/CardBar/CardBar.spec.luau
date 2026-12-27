--!strict
-- The card bar's reason line (#109): on a phone it lies over the played cards, so it has to draw above the HUD.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardBar = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardBar.CardBar)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("CardBar's reason line", function()
	it("draws over the HUD and the knockout card, and goes away with the bar", function()
		local holder = Instance.new("Folder")
		local bar = CardBar.new(holder, function() end, true)
		local layer = bar.reason:FindFirstAncestorOfClass("ScreenGui") :: ScreenGui
		expect(layer.DisplayOrder).toBeGreaterThan(11) -- Hud 10, Knockouts 11
		expect(layer.DisplayOrder).toBeLessThan(17) -- the awards
		expect(layer.ScreenInsets).toBe(bar.gui.ScreenInsets)
		bar.gui.Enabled = true
		task.wait()
		expect(layer.Enabled).toBe(true)
		bar.gui.Enabled = false
		task.wait()
		expect(layer.Enabled).toBe(false)
		CardBar.destroy(bar)
		expect(#holder:GetChildren()).toBe(0)
		holder:Destroy()
	end)
end)
