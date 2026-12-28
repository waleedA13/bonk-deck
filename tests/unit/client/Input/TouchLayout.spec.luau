--!strict
-- The touch buttons' layout (#18, layout A "thumb arc"): fire under the right thumb, jump and dodge one roll away,
-- the swap button above fire (#178), the sniper's aim button beside dodge (#313), all inside the safe area on any phone.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local CalloutRules = require(Client.ui.Callouts.CalloutRules)
local CardBarModel = require(Client.ui.CardBar.CardBarModel)
local HudModel = require(Client.ui.HudModel)
local TouchLayout = require(Client.Input.TouchLayout)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local SCREENS = {
	{ size = Vector2.new(844, 390), insets = { left = 47, top = 0, right = 47, bottom = 21 } }, -- notch phone
	{ size = Vector2.new(667, 375), insets = { left = 0, top = 0, right = 0, bottom = 0 } }, -- small phone
	{ size = Vector2.new(720, 320), insets = { left = 0, top = 0, right = 0, bottom = 0 } }, -- the smallest buttons, as on a Galaxy A06
	{ size = Vector2.new(568, 320), insets = { left = 0, top = 0, right = 0, bottom = 0 } }, -- the smallest phone we check
	{ size = Vector2.new(1180, 820), insets = { left = 0, top = 24, right = 0, bottom = 20 } }, -- tablet
}

describe("TouchLayout.compute", function()
	for _, screen in SCREENS do
		local name = `{screen.size.X}x{screen.size.Y}`
		local layout = TouchLayout.compute(screen.size, screen.insets)

		it(`keeps every button inside the safe area at least 44 px across ({name})`, function()
			for _, id in TouchLayout.BUTTONS do
				local b = layout[id]
				local r = b.size / 2
				expect(b.size).toBeGreaterThanOrEqual(44)
				expect(b.center.X - r).toBeGreaterThanOrEqual(screen.insets.left)
				expect(b.center.Y - r).toBeGreaterThanOrEqual(screen.insets.top)
				expect(b.center.X + r).toBeLessThanOrEqual(screen.size.X - screen.insets.right)
				expect(b.center.Y + r).toBeLessThanOrEqual(screen.size.Y - screen.insets.bottom)
			end
		end)

		it(`never overlaps two buttons and leaves a finger gap ({name})`, function()
			for i, a in TouchLayout.BUTTONS do
				for j = i + 1, #TouchLayout.BUTTONS do
					local b = TouchLayout.BUTTONS[j]
					local gap = (layout[a].center - layout[b].center).Magnitude
						- layout[a].size / 2
						- layout[b].size / 2
					expect(gap).toBeGreaterThanOrEqual(6)
				end
			end
		end)

		it(`makes fire the biggest and puts it in the bottom right ({name})`, function()
			for _, id in TouchLayout.BUTTONS do
				expect(layout.Fire.size).toBeGreaterThanOrEqual(layout[id].size)
			end
			expect(layout.Fire.center.X).toBeGreaterThan(screen.size.X * 0.75)
			expect(layout.Fire.center.Y).toBeGreaterThan(screen.size.Y * 0.6)
			expect(layout.Jump.center.X).toBeLessThan(layout.Fire.center.X)
			expect(layout.Swap.center.Y).toBeLessThan(layout.Fire.center.Y)
		end)

		it(`puts swap straight above fire, 24 px clear of it so a shooting thumb never lands on it ({name})`, function()
			expect(layout.Swap.center.X).toBeCloseTo(layout.Fire.center.X, 3)
			local gap = layout.Fire.center.Y - layout.Swap.center.Y - layout.Fire.size / 2 - layout.Swap.size / 2
			expect(gap).toBeCloseTo(24, 3)
			expect(layout.Swap.size).toBe(layout.Dodge.size)
		end)

		it(`leaves at least 12 px between swap and dodge ({name})`, function()
			local apart = (layout.Swap.center - layout.Dodge.center).Magnitude
			expect(apart - layout.Swap.size).toBeGreaterThanOrEqual(12)
		end)

		it(`puts aim left of dodge, level with it and 10 px clear ({name})`, function()
			expect(layout.Aim.size).toBe(layout.Dodge.size)
			expect(layout.Aim.center.Y).toBeCloseTo(layout.Dodge.center.Y, 3)
			expect(layout.Dodge.center.X - layout.Aim.center.X - layout.Aim.size).toBeCloseTo(10, 3)
		end)
	end
end)

describe("the aim button's place", function()
	-- What the top bar and the notch leave free: A06, 568x320 (the smallest), tablet.
	for _, safe in { Vector2.new(705, 280), Vector2.new(568, 262), Vector2.new(1180, 776) } do
		it(`stays off the crosshair, the hand, the weapon strip and the card pop ({safe.X}x{safe.Y})`, function()
			local aim = TouchLayout.compute(safe, { left = 0, top = 0, right = 0, bottom = 0 }).Aim
			local left, top = aim.center.X - aim.size / 2, aim.center.Y - aim.size / 2
			expect(left).toBeGreaterThan(safe.X / 2 + CalloutRules.CROSSHAIR_CLEAR)
			for selected = 1, CardBarModel.MAX_SHOWN + 1 do
				local size, places, lifted = CardBarModel.layout(CardBarModel.MAX_SHOWN + 1, selected, safe)
				local right = lifted.position.X + lifted.size.X
				for _, place in places do
					right = math.max(right, place.position.X + size.X)
				end
				expect(right + CardBarModel.TOUCH_GAP).toBeLessThanOrEqual(left)
			end
			local strip = (HudModel.Sizes.Margin + 92) * HudModel.scale(safe) -- 92: the weapon slots, room above them
			expect(top + aim.size).toBeLessThan(safe.Y - strip)
			-- On the smallest phone the pop may touch its rim, as it touches DODGE's (HudModel.popBox).
			local pop = HudModel.popBox(safe)
			local rim = if safe.X == 568 then 6 else 0
			expect(pop.Max.X <= left or pop.Max.Y - top <= rim).toBe(true)
		end)
	end
end)

describe("TouchLayout.highest", function()
	it("is the thumb button nearest the top, whatever it is called, never the settings gear", function()
		local layout = {
			Fire = { center = Vector2.new(500, 200), size = 72 },
			Dodge = { center = Vector2.new(450, 150), size = 48 },
			Swap = { center = Vector2.new(500, 120), size = 48 },
			Settings = { center = Vector2.new(540, 30), size = 44 },
		}
		expect(TouchLayout.highest(layout)).toBe(layout.Swap)
	end)
end)
