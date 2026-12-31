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

-- A test's window can have any size, so these say their own: a Galaxy A06's safe area.
describe("CardBar on a phone", function()
	local function card(bar: CardBar.Bar, place: number): TextButton
		return bar.stack:FindFirstChild(`Card{place}`) :: TextButton
	end
	local function new(still: boolean): (Folder, CardBar.Bar, CardBarModel.Hand)
		local holder = Instance.new("Folder")
		local bar = CardBar.new(holder, function() end, still)
		bar.gui = { AbsoluteSize = Vector2.new(705, 280), Enabled = false } :: any
		return holder, bar, CardBarModel.new({ "ButterFingers", "MoonShoes", "Zoomies" })
	end

	it("rests as a deck: your card small on top, how many beside it, nothing raised", function()
		local holder, bar, hand = new(true)
		CardBarModel.select(hand, 2)
		CardBar.render(bar, hand, true, "Folded")
		expect(bar.lifted.Visible).toBe(false)
		for place = 1, 3 do
			expect(card(bar, place).Visible).toBe(true)
		end
		-- the card that comes up after yours lies next
		expect(card(bar, 2).ZIndex).toBeGreaterThan(card(bar, 3).ZIndex)
		expect(card(bar, 3).ZIndex).toBeGreaterThan(card(bar, 1).ZIndex)
		expect(bar.count.Visible).toBe(true)
		expect(bar.count.Text).toBe("3")
		holder:Destroy()
	end)

	it("shows a card behind on the part that sticks out, and as usual once it lies open", function()
		local holder, bar, hand = new(true)
		local function value(place: number): TextLabel
			return card(bar, place):FindFirstChild("Value", true) :: TextLabel
		end
		CardBar.render(bar, hand, true, "Folded")
		expect(value(1).Position.X).toEqual(UDim.new(0, 2))
		expect(value(2).Position.X).toEqual(UDim.new(1, -CardBarModel.PEEK_WIDE))
		expect(value(2).Text).never.toBe("")
		-- two numbers side by side read as one: the second stands higher
		expect(value(3).Position.Y.Offset).toBeLessThan(value(2).Position.Y.Offset)
		local function picture(place: number): GuiObject
			return card(bar, place):FindFirstChild("Art", true) :: GuiObject
		end
		expect(picture(1).Position.X.Offset).toBe(0)
		expect(picture(2).Position.X.Offset).toBeGreaterThan(0) -- more of it on the part you see
		CardBar.render(bar, hand, true, "Open")
		expect(value(2).Position).toEqual(UDim2.new(0, 2, 0.95, 0))
		expect(picture(2).Position.X.Offset).toBe(0)
		CardBar.render(bar, hand, true, "Folded")
		expect(value(2).Position.X).toEqual(UDim.new(1, -CardBarModel.PEEK_WIDE))
		expect(picture(2).Position.X.Offset).toBeGreaterThan(0)
		holder:Destroy()
	end)

	it("pins the number to the deck as a dark badge and backs a Curse's skull; a computer keeps both plain", function()
		local holder, bar, hand = new(true)
		local function skull(place: number): GuiObject
			return card(bar, place):FindFirstChild("Badge", true) :: GuiObject
		end
		CardBar.render(bar, hand, true, "Folded")
		expect(bar.count.BackgroundTransparency).toBe(0)
		expect(bar.count.Size).toEqual(UDim2.fromOffset(CardBarModel.BADGE, CardBarModel.BADGE))
		expect(skull(1).BackgroundTransparency).toBe(0) -- Butter Fingers
		expect(skull(2).BackgroundTransparency).toBe(1)
		bar.gui = { AbsoluteSize = Vector2.new(1366, 768), Enabled = false } :: any -- the same window, made bigger
		CardBar.render(bar, hand)
		expect(bar.count.BackgroundTransparency).toBe(1)
		expect(skull(1).BackgroundTransparency).toBe(1)
		holder:Destroy()
	end)

	it("raises that card and lays the others out, with no number: you see them all", function()
		local holder, bar, hand = new(true)
		CardBar.render(bar, hand, true, "Folded")
		CardBar.render(bar, hand, true, "Open")
		expect(bar.lifted.Visible).toBe(true)
		expect(card(bar, 1).Visible).toBe(false)
		expect(card(bar, 2).Visible and card(bar, 3).Visible).toBe(true)
		expect(bar.count.Visible).toBe(false)
		holder:Destroy()
	end)

	it("writes Tap to play over the raised card, where the line that says why not covers it (#28)", function()
		for _, screen in { Vector2.new(568, 262), Vector2.new(705, 280), Vector2.new(1024, 710) } do
			local holder, bar, hand = new(true)
			bar.gui = { AbsoluteSize = screen, Enabled = false } :: any
			CardBar.render(bar, hand, true, "Open")
			local hint, name = bar.hint, `{screen.X}`
			expect(hint.Text).toBe("Tap to play")
			expect(hint.Active).toBe(false) -- a thumb goes through it
			expect(hint.Parent).toBe(bar.lifted) -- so it is gone while the deck rests
			local raised, wide = bar.lifted, hint.Size.X.Scale * bar.lifted.Size.X.Offset + hint.Size.X.Offset
			local left = raised.Position.X.Offset + raised.Size.X.Offset / 2 - wide / 2
			local bottom = raised.Position.Y.Offset + hint.Position.Y.Offset
			local top = bottom - hint.Size.Y.Offset
			expect(`{name} {left >= 0 and bottom < raised.Position.Y.Offset}`).toBe(`{name} true`)
			local reason = bar.reason
			local over, under = reason.Position.Y.Offset, reason.Position.Y.Offset + reason.Size.Y.Offset
			expect(`{name} {top >= over and bottom <= under}`).toBe(`{name} true`)
			local from, to = reason.Position.X.Offset, reason.Position.X.Offset + reason.Size.X.Offset
			expect(`{name} {left >= from and left + wide <= to}`).toBe(`{name} true`)
			holder:Destroy()
		end
	end)

	it("moves them there, or puts them there with Reduced Motion", function()
		local still, stillBar, stillHand = new(true)
		CardBar.render(stillBar, stillHand, true, "Folded")
		CardBar.render(stillBar, stillHand, true, "Aim")
		local goal, size = card(stillBar, 3).Position, card(stillBar, 3).Size
		local moving, movingBar, movingHand = new(false)
		CardBar.render(movingBar, movingHand, true, "Folded")
		local from = card(movingBar, 3).Position
		expect(from).never.toEqual(goal)
		CardBar.render(movingBar, movingHand, true, "Aim")
		expect(card(movingBar, 3).Position).never.toEqual(goal) -- on its way
		task.wait(0.3)
		expect(card(movingBar, 3).Position).toEqual(goal)
		expect(card(movingBar, 3).Size).toEqual(size)
		expect(size.X.Offset).toBeGreaterThan(0)
		still:Destroy()
		moving:Destroy()
	end)

	it("folds with a move too after a deal you only watched", function()
		local still, stillBar, stillHand = new(true)
		CardBar.render(stillBar, stillHand, true, "Folded")
		local moving, bar, hand = new(false)
		CardBar.render(bar, hand, true, "Open")
		CardBar.deal(bar, hand, { 1, 2, 3 })
		CardBar.render(bar, hand, true, "Open")
		bar.deal = { at = os.clock() - 4, places = { 1, 2, 3 }, hand = (bar.deal :: any).hand } -- four seconds later
		CardBar.render(bar, hand, true, "Folded")
		expect(card(bar, 3).Position).never.toEqual(card(stillBar, 3).Position) -- on its way
		still:Destroy()
		moving:Destroy()
	end)

	it("keeps a value readable on a low tile", function()
		local holder, bar, hand = new(true)
		CardBar.render(bar, hand, true, "Open")
		local value = card(bar, 2):FindFirstChild("Value", true) :: TextLabel
		expect(value.Size.Y.Scale).toBe(0)
		expect(value.Size.Y.Offset).toBeGreaterThanOrEqual(14) -- UiStyle.MinText
		holder:Destroy()
	end)
end)
