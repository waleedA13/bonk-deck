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

describe("CardBar's character card", function()
	it("keeps its portrait round, whatever the card's shape", function()
		local holder = Instance.new("Folder")
		local bar = CardBar.new(holder, function() end, true)
		CardBar.render(bar, CardBarModel.new({ "Zoomies" }, "ThiccSkin"))
		local image = bar.lifted:FindFirstChild("Portrait", true) :: ImageLabel
		local shape = image:FindFirstChildOfClass("UIAspectRatioConstraint") :: UIAspectRatioConstraint
		expect(shape.AspectRatio).toBe(1)
		CardBar.destroy(bar)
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
		expect(bar.lifted.Position.Y.Offset).toBeLessThan(down)
		CardBarModel.scroll(hand, 1)
		CardBar.render(bar, hand)
		expect(bar.rim.Visible).toBe(false)
		expect(bar.lifted.Position.Y.Offset).toBe(down)
		CardBar.destroy(bar)
		holder:Destroy()
	end)

	it("lands where the bar draws it next, also while it still goes up", function()
		local holder = Instance.new("Folder")
		local bar = CardBar.new(holder, function() end, false)
		local hand = CardBarModel.new({ "ButterFingers", "Zoomies" })
		CardBar.render(bar, hand)
		local down = bar.lifted.Position
		CardBarModel.arm(hand)
		CardBar.render(bar, hand)
		expect(#bar.tweens).toBe(1) -- on its way
		CardBarModel.scroll(hand, 1)
		CardBar.render(bar, hand)
		task.wait(0.2)
		expect(bar.lifted.Position).toEqual(down)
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

describe("CardBar.deal (#109)", function()
	-- Where the raised card and the first one behind it are now
	local function heights(bar: CardBar.Bar): (number, number)
		return bar.lifted.Position.Y.Offset, (bar.stack:FindFirstChild("Card2") :: TextButton).Position.Y.Offset
	end
	local function dealt(still: boolean): (Folder, CardBar.Bar, CardBarModel.Hand, number, number)
		local holder = Instance.new("Folder")
		local bar = CardBar.new(holder, function() end, still)
		local hand = CardBarModel.new({ "ButterFingers", "MoonShoes", "Zoomies" })
		CardBar.render(bar, hand)
		local raised, second = heights(bar)
		CardBar.deal(bar, hand, { 1, 2, 3 })
		CardBar.render(bar, hand)
		return holder, bar, hand, raised, second
	end

	it("brings the new cards up from under the edge, also when the bar is drawn again meanwhile", function()
		local holder, bar, hand, raised, second = dealt(false)
		local from, from2 = heights(bar)
		expect(from).toBeGreaterThan(raised)
		expect(from2).toBeGreaterThan(second)
		expect(bar.lifted.Rotation).toBeGreaterThan(6) -- tilted on the way in, upright when it is there
		bar.blocked = true -- the round goes on: every card is drawn anew
		CardBar.render(bar, hand)
		expect(select(2, heights(bar))).toBeGreaterThan(second)
		bar.deal = { at = os.clock() - 1, places = { 1, 2, 3 }, hand = (bar.deal :: any).hand } -- a second later
		CardBar.render(bar, hand)
		local to, to2 = heights(bar)
		expect(to).toBe(raised)
		expect(to2).toBe(second)
		expect(bar.lifted.Rotation).toBe(0)
		expect(bar.deal).toBeNil()
		CardBar.destroy(bar)
		holder:Destroy()
	end)

	it("ends as you play a card, whose place the others take", function()
		local holder, bar, hand = dealt(false)
		CardBarModel.use(hand)
		CardBar.render(bar, hand)
		expect(bar.deal).toBeNil()
		CardBar.destroy(bar)
		holder:Destroy()
	end)

	it("puts them straight in their places with Reduced Motion", function()
		local holder, bar, _, raised, second = dealt(true)
		expect(bar.lifted.Rotation).toBe(0)
		local to, to2 = heights(bar)
		expect(to).toBe(raised)
		expect(to2).toBe(second)
		CardBar.destroy(bar)
		holder:Destroy()
	end)
end)

describe("CardBar after you use a card", function()
	local function art(bar: CardBar.Bar): GuiObject
		return bar.lifted:FindFirstChild("Card") :: GuiObject
	end

	it("raises the next one a moment later, so the used one leaves first", function()
		local holder = Instance.new("Folder")
		local bar = CardBar.new(holder, function() end, false)
		local hand = CardBarModel.new({ "ThiccSkin", "Zoomies", "MoonShoes" })
		CardBar.render(bar, hand)
		CardBarModel.scroll(hand, 1)
		CardBar.render(bar, hand)
		expect(art(bar).Visible).toBe(true) -- switching never waits
		CardBarModel.use(hand)
		CardBar.render(bar, hand)
		expect(art(bar).Visible).toBe(false)
		CardBar.render(bar, hand) -- the server's answer draws it again
		task.wait(0.3)
		expect(art(bar).Visible).toBe(true)
		CardBar.destroy(bar)
		holder:Destroy()
	end)

	it("shows it at once with Reduced Motion", function()
		local holder = Instance.new("Folder")
		local bar = CardBar.new(holder, function() end, true)
		local hand = CardBarModel.new({ "ThiccSkin", "Zoomies" })
		CardBar.render(bar, hand)
		CardBarModel.use(hand)
		CardBar.render(bar, hand)
		expect(art(bar).Visible).toBe(true)
		CardBar.destroy(bar)
		holder:Destroy()
	end)
end)
