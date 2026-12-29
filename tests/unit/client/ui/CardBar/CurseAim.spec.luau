--!strict
-- Spec for src/client/ui/CardBar/CurseAim.luau: throwing a Curse from the hand (#109).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local CardBarModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardBar.CardBarModel)
local CurseAim = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardBar.CurseAim)
local Refusals = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardBar.Refusals)
local TouchLayout = require(StarterPlayer.StarterPlayerScripts.Client.Input.TouchLayout)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local RANGE = Config.Hands.CurseRange

local function at(distance: number, immune: boolean?): CurseAim.Aimed
	return { id = -4, distance = distance, immune = immune == true }
end

local function nobody(): CurseAim.Aimed?
	return nil
end

describe("CurseAim.aims", function()
	it("is true for every Curse and nothing else", function()
		for _, card in Cards.all() do
			expect(`{card.id} {CurseAim.aims(card.id)}`).toBe(`{card.id} {card.type == "Curse"}`)
		end
		expect(CurseAim.aims("NoSuchCard")).toBe(false)
	end)
end)

describe("CurseAim.look", function()
	it("shows ready on nobody, a hit in range, and can't when they are too far or immune", function()
		expect(CurseAim.look(nil)).toBe("Ready")
		expect(CurseAim.look(at(RANGE))).toBe("CanHit")
		expect(CurseAim.look(at(RANGE + 0.1))).toBe("Cant")
		expect(CurseAim.look(at(10, true))).toBe("Cant")
	end)

	it("has a line of its own for each reason", function()
		local other = Refusals.text(nil)
		for _, aimed in { at(RANGE + 1), at(10, true) } do
			expect(Refusals.text(CurseAim.refusal(aimed))).never.toBe(other)
		end
		expect(Refusals.text(CurseAim.refusal(nil))).never.toBe(other)
		expect(CurseAim.refusal(at(10))).toBeNil()
	end)
end)

describe("CurseAim.press", function()
	it("plays an Upgrade at once, with no target", function()
		local hand = CardBarModel.new({ "Zoomies", "ThiccSkin" })
		expect(CurseAim.press(hand, nobody, 0)).toEqual({ id = "Zoomies" })
		expect(hand.ids).toEqual({ "ThiccSkin" })
	end)

	it("readies a Curse first and throws it at whoever is aimed at second", function()
		local hand = CardBarModel.new({ "ButterFingers" })
		expect(CurseAim.press(hand, function()
			return at(10)
		end, 0)).toEqual({})
		expect(hand.armed).toBe(true)
		expect(hand.ids).toEqual({ "ButterFingers" })
		expect(CurseAim.press(hand, function()
			return at(10)
		end, 0)).toEqual({ id = "ButterFingers", target = -4 })
		expect(hand.ids).toEqual({})
		expect(hand.armed).toBe(false)
	end)

	it("keeps the card ready and says why when the throw can't land", function()
		local hand = CardBarModel.new({ "ButterFingers" })
		CurseAim.press(hand, nobody, 0)
		local wrong: { [string]: CurseAim.Aimed } = { Immune = at(10, true), TooFar = at(RANGE + 1) }
		for reason, aimed in wrong do
			expect(CurseAim.press(hand, function()
				return aimed
			end, 0)).toEqual({ refused = reason })
		end
		expect(CurseAim.press(hand, nobody, 0)).toEqual({ refused = "NeedsTarget" })
		expect(hand.ids).toEqual({ "ButterFingers" })
		expect(hand.armed).toBe(true)
	end)

	it("takes a double press as one, so the next card isn't used by accident", function()
		local hand = CardBarModel.new({ "Zoomies", "ThiccSkin", "ButterFingers" })
		expect(CurseAim.press(hand, nobody, 10)).toEqual({ id = "Zoomies" })
		expect(CurseAim.press(hand, nobody, 10 + CurseAim.AGAIN - 0.01)).toEqual({})
		expect(hand.ids).toEqual({ "ThiccSkin", "ButterFingers" })
		local later = 10 + CurseAim.AGAIN + 0.01
		expect(CurseAim.press(hand, nobody, later)).toEqual({ id = "ThiccSkin" })
		CurseAim.press(hand, nobody, later + 0.1)
		expect(hand.armed).toBe(false)
		CurseAim.press(hand, nobody, later + 1)
		expect(hand.armed).toBe(true)
	end)

	it("takes a press at once after you switch, or after a card comes back: that one is on purpose", function()
		local hand = CardBarModel.new({ "Zoomies", "ThiccSkin", "MoonShoes" })
		CurseAim.press(hand, nobody, 10)
		CardBarModel.scroll(hand, 1)
		expect(CurseAim.press(hand, nobody, 10.1)).toEqual({ id = "MoonShoes" })
		CardBarModel.setHand(hand, { "ThiccSkin", "MoonShoes" })
		expect(CardBarModel.giveBack(hand, "MoonShoes")).toBe(true)
		expect(CurseAim.press(hand, nobody, 10.2)).toEqual({ id = "MoonShoes" })
	end)

	it("does nothing with an empty hand", function()
		expect(CurseAim.press(CardBarModel.new({}), nobody, 0)).toEqual({})
	end)
end)

local SCREENS = {
	{ name = "568x320", size = Vector2.new(568, 320), insets = { left = 0, top = 58, right = 0, bottom = 0 } },
	{ name = "A06", size = Vector2.new(800, 360), insets = { left = 47, top = 58, right = 48, bottom = 22 } },
}

describe("CurseAim.places", function()
	local MIDDLE = Vector2.new(400, 180)

	it("puts the two marks the same way off the crosshair while nobody is aimed at", function()
		local marks = CurseAim.places("Ready", MIDDLE, 360, nil, nil)
		expect(marks.left).toEqual(MIDDLE - Vector2.new(50, 0))
		expect(marks.right).toEqual(MIDDLE + Vector2.new(50, 0))
		expect(marks.size).toBe(34)
		expect(CurseAim.places("Ready", MIDDLE, 600, nil, nil).size).toBe(44)
		expect(CurseAim.places("Ready", MIDDLE, 1080, nil, nil).size).toBeGreaterThan(60) -- the same share of a big window
	end)

	it("keeps both marks clear of the body, wherever on it the crosshair is", function()
		for _, x in { 380, 400, 420 } do
			local body = { x = x, half = 25 }
			for _, look: CurseAim.Look in { "CanHit", "Cant" } :: { CurseAim.Look } do
				local marks = CurseAim.places(look, MIDDLE, 360, body, nil)
				local left, right = marks.left :: Vector2, marks.right :: Vector2
				expect(left.X + marks.size / 2).toBeLessThanOrEqual(x - 25 - 8)
				expect(right.X - marks.size / 2).toBeGreaterThanOrEqual(x + 25 + 8)
			end
		end
	end)

	it("never covers the crosshair for someone far off, and stays near it for someone right in front", function()
		local far = CurseAim.places("CanHit", MIDDLE, 360, { x = 400, half = 2 }, nil)
		expect((far.right :: Vector2).X - far.size / 2 - 400).toBeGreaterThanOrEqual(13) -- the phone crosshair's half
		local near = CurseAim.places("CanHit", MIDDLE, 360, { x = 400, half = 900 }, nil)
		expect((near.right :: Vector2).X - 400).toBeLessThanOrEqual(110)
	end)

	it("moves a mark in beside the raised card while there is room before the crosshair", function()
		local hand = { min = Vector2.new(280, 120), max = Vector2.new(348, 240) }
		local marks = CurseAim.places("CanHit", MIDDLE, 360, { x = 400, half = 40 }, hand)
		expect(marks.left).toEqual(Vector2.new(348 + 17, 180))
		expect((marks.right :: Vector2).X).toBe(400 + 40 + 8 + 17) -- the other one stays where it was
	end)

	it("shows both marks on small phones beside a readied card, whatever you hold", function()
		for _, screen in SCREENS do
			local safe = screen.size
				- Vector2.new(screen.insets.left + screen.insets.right, screen.insets.top + screen.insets.bottom)
			for count = 1, CardBarModel.MAX_SHOWN + 1 do
				local _, _, lifted = CardBarModel.layout(count, 1, safe)
				local corner = Vector2.new(
					screen.insets.left + CardBarModel.MARGIN + lifted.position.X - lifted.aside,
					screen.insets.top + lifted.position.Y - lifted.rise
				)
				local card = { min = corner, max = corner + lifted.size }
				for _, half in { 0, 20, 60, 900 } do
					local body = { x = screen.size.X / 2, half = half }
					local marks = CurseAim.places("CanHit", screen.size / 2, screen.size.Y, body, card)
					local name = `{screen.name} {count} {half}`
					expect(`{name} {marks.left ~= nil} {marks.right ~= nil}`).toBe(`{name} true true`)
				end
				expect(corner.X).toBeGreaterThanOrEqual(0)
			end
		end
	end)

	it("leaves out a mark that would touch the raised card", function()
		local hand = { min = Vector2.new(290, 120), max = Vector2.new(376, 240) }
		local marks = CurseAim.places("Ready", MIDDLE, 360, nil, hand)
		expect(marks.left).toBeNil()
		expect(marks.right).never.toBeNil()
		local lower = { min = Vector2.new(290, 220), max = Vector2.new(376, 340) }
		expect(CurseAim.places("Ready", MIDDLE, 360, nil, lower).left).never.toBeNil()
	end)

	it("stays off the thumb buttons on small phones, also at its widest", function()
		for _, screen in SCREENS do
			local marks =
				CurseAim.places("CanHit", screen.size / 2, screen.size.Y, { x = screen.size.X / 2, half = 900 }, nil)
			local mark = marks.right :: Vector2
			for name, button in TouchLayout.compute(screen.size, screen.insets) do
				local gap = (button.center - mark):Abs() - Vector2.one * (button.size + marks.size) / 2
				expect(`{screen.name} {name} {math.max(gap.X, gap.Y) > 0}`).toBe(`{screen.name} {name} true`)
			end
		end
	end)
end)

describe("CurseAim.body", function()
	it("is where someone in front of the camera is on screen, smaller further off", function()
		local near = CurseAim.body(Vector3.new(0, 0, -10), 400, 360, 70)
		local far = CurseAim.body(Vector3.new(2, 0, -20), 400, 360, 70)
		expect(near.x).toBe(400)
		expect(far.x).toBeGreaterThan(400)
		expect(far.half).toBeCloseTo(near.half / 2, 4)
	end)
end)

describe("CurseAim.slide", function()
	it("starts at 0, ends at 1 in time, and is there at once with Reduced Motion", function()
		expect(CurseAim.slide(0, false)).toBe(0)
		expect(CurseAim.slide(CurseAim.SLIDE, false)).toBe(1)
		expect(CurseAim.slide(CurseAim.SLIDE / 2, false)).toBeGreaterThan(0.5) -- it slows down into place
		expect(CurseAim.slide(0, true)).toBe(1)
	end)
end)
