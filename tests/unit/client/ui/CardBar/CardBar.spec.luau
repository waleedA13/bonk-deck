--!strict
-- The card bar's reason line (#109): on a phone it lies over the played cards, so it has to draw above the HUD. And how
-- a Curse you readied stands out.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardBar = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardBar.CardBar)
local CardBarModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardBar.CardBarModel)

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

describe("CardBar with a Curse ready to throw", function()
	it("raises it in a green rim until it is put down", function()
		local holder = Instance.new("Folder")
		local bar = CardBar.new(holder, function() end, true)
		local hand = CardBarModel.new({ "ButterFingers", "Zoomies" })
		CardBar.render(bar, hand)
		local down = bar.lifted.Position.Y.Offset
		expect(bar.rim.Visible).toBe(false)
		CardBarModel.arm(hand)
		CardBar.render(bar, hand)
		expect(bar.rim.Visible).toBe(true)
		expect(bar.lifted.Position.Y.Offset).toBeLessThanOrEqual(down)
		CardBarModel.scroll(hand, 1)
		CardBar.render(bar, hand)
		expect(bar.rim.Visible).toBe(false)
		expect(bar.lifted.Position.Y.Offset).toBe(down)
		CardBar.destroy(bar)
		holder:Destroy()
	end)

	it("shows the return arrow only for a card the server gave back", function()
		local holder = Instance.new("Folder")
		local bar = CardBar.new(holder, function() end, true)
		CardBar.say(bar, "Too far away")
		expect(bar.reasonBack.Visible).toBe(false)
		CardBar.say(bar, "Too far away", true)
		expect(bar.reasonBack.Visible).toBe(true)
		CardBar.destroy(bar)
		holder:Destroy()
	end)
end)
