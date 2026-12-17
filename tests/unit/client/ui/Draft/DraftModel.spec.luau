--!strict
-- The draft screen's rules (#17): the timer, which taps count as picks, the card row layout and the card text.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local TextService = game:GetService("TextService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local DraftModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.Draft.DraftModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local NOW = 1000

local function offers(ids: { string }, picks: number): DraftModel.Draft
	return assert(DraftModel.new({ offers = ids, picks = picks, endsAt = NOW + Config.Draft.Seconds }))
end

describe("DraftModel.new", function()
	it("takes 3 or 4 offers with 1 or 2 picks", function()
		expect(DraftModel.new({ offers = { "Zoomies", "MoonShoes", "ThiccSkin" }, picks = 1, endsAt = NOW })).never.toBeNil()
		local four =
			DraftModel.new({ offers = { "Zoomies", "MoonShoes", "ThiccSkin", "FastHands" }, picks = 2, endsAt = NOW })
		expect(four and #four.offers).toBe(4)
		expect(four and DraftModel.picksLeft(four)).toBe(2)
	end)

	it("drops a payload that is not a draft", function()
		expect(DraftModel.new(nil)).toBeNil()
		expect(DraftModel.new({ offers = {}, picks = 1, endsAt = NOW })).toBeNil()
		expect(DraftModel.new({ offers = { 1, 2, 3 }, picks = 1, endsAt = NOW })).toBeNil()
		expect(DraftModel.new({ offers = { "Zoomies" }, picks = 1, endsAt = 0 / 0 })).toBeNil()
		expect(DraftModel.new({ offers = { "Zoomies" }, picks = "2", endsAt = NOW })).toBeNil()
	end)

	it("never shows more offers than the screen holds", function()
		local many = DraftModel.new({ offers = { "a", "b", "c", "d", "e", "f" }, picks = 1, endsAt = NOW })
		expect(many and #many.offers).toBe(DraftModel.MAX_OFFERS)
	end)

	it("clamps picks to at least 1 and at most the offers", function()
		local d = DraftModel.new({ offers = { "a", "b", "c" }, picks = 9, endsAt = NOW })
		expect(d and DraftModel.picksLeft(d)).toBe(3)
		local z = DraftModel.new({ offers = { "a", "b", "c" }, picks = 0, endsAt = NOW })
		expect(z and DraftModel.picksLeft(z)).toBe(1)
	end)
end)

describe("DraftModel timer", function()
	it("counts the seconds left down to zero, never below", function()
		local d = offers({ "a", "b", "c" }, 1)
		expect(DraftModel.secondsLeft(d, NOW)).toBe(Config.Draft.Seconds)
		expect(DraftModel.secondsLeft(d, NOW + 4.5)).toBe(Config.Draft.Seconds - 4.5)
		expect(DraftModel.secondsLeft(d, NOW + 99)).toBe(0)
	end)

	it("fills the bar from full to empty over the draft's 12 s", function()
		local d = offers({ "a", "b", "c" }, 1)
		expect(DraftModel.fraction(d, NOW)).toBe(1)
		expect(DraftModel.fraction(d, NOW + Config.Draft.Seconds / 2)).toBeCloseTo(0.5)
		expect(DraftModel.fraction(d, NOW + 99)).toBe(0)
	end)

	it("keeps the bar full when the server's clock is ahead (a late join or a long draft)", function()
		local d = offers({ "a", "b", "c" }, 1)
		expect(DraftModel.fraction(d, NOW - 5)).toBe(1)
	end)
end)

describe("DraftModel.pick", function()
	it("takes one card and returns its id", function()
		local d = offers({ "a", "b", "c" }, 1)
		expect(DraftModel.pick(d, 2, NOW)).toBe("b")
		expect(DraftModel.picksLeft(d)).toBe(0)
		expect(DraftModel.isPicked(d, 2)).toBe(true)
		expect(DraftModel.done(d)).toBe(true)
	end)

	it("stops after the player's picks are used", function()
		local d = offers({ "a", "b", "c" }, 1)
		DraftModel.pick(d, 1, NOW)
		expect(DraftModel.pick(d, 2, NOW)).toBeNil()
	end)

	it("lets last place take 2 different cards, never the same card twice", function()
		local d = offers({ "a", "b", "c", "d" }, 2)
		expect(DraftModel.pick(d, 4, NOW)).toBe("d")
		expect(DraftModel.pick(d, 4, NOW)).toBeNil()
		expect(DraftModel.pick(d, 1, NOW)).toBe("a")
		expect(DraftModel.done(d)).toBe(true)
	end)

	it("ignores a tap outside the offers", function()
		local d = offers({ "a", "b", "c" }, 1)
		expect(DraftModel.pick(d, 0, NOW)).toBeNil()
		expect(DraftModel.pick(d, 4, NOW)).toBeNil()
		expect(DraftModel.pick(d, 1.5, NOW)).toBeNil()
	end)

	it("ignores a tap after the timer ran out (the server auto-picks)", function()
		local d = offers({ "a", "b", "c" }, 1)
		expect(DraftModel.pick(d, 1, NOW + Config.Draft.Seconds)).toBeNil()
		expect(DraftModel.picksLeft(d)).toBe(1)
	end)
end)

describe("DraftModel.layout", function()
	it("keeps cards card-sized on a big screen instead of filling it", function()
		local size = DraftModel.layout(3, Vector2.new(1920, 1080))
		expect(size.X).toBe(DraftModel.MAX_CARD_WIDTH)
	end)

	it("fits 3 and 4 cards side by side on a landscape phone and on PC", function()
		for _, screen in { Vector2.new(844, 390), Vector2.new(667, 320), Vector2.new(1920, 1080) } do
			for _, count in { 3, 4 } do
				local size, gap = DraftModel.layout(count, screen)
				local rowWidth = size.X * count + gap * (count - 1)
				expect(rowWidth <= screen.X * DraftModel.ROW_WIDTH + 0.5).toBe(true)
				expect(size.Y <= screen.Y * DraftModel.CARD_HEIGHT + 0.5).toBe(true)
				expect(size.X >= UiStyle.MinTouch).toBe(true)
			end
		end
	end)

	it("keeps the card's shape", function()
		local size = DraftModel.layout(3, Vector2.new(1280, 720))
		expect(size.X / size.Y).toBeCloseTo(DraftModel.CARD_ASPECT)
	end)
end)

describe("DraftModel.cardText", function()
	it("puts the total on its own line under the effect", function()
		expect(DraftModel.cardText({ name = "Z", tier = "Common", effect = "+20% move speed" })).toBe("+20% move speed")
		expect(DraftModel.cardText({ name = "Z", tier = "Common", effect = "+20% move speed", total = "total +44%" })).toBe(
			"+20% move speed\ntotal +44%"
		)
	end)
end)

describe("DraftModel.cardInfo", function()
	it("shows the card's name, tier and the effect of the copy you would get", function()
		local info = DraftModel.cardInfo("Zoomies", {})
		expect(info.name).toBe("Zoomies")
		expect(info.tier).toBe("Common")
		expect(info.effect).toBe("+20% move speed")
		expect(info.total).toBeNil()
	end)

	it("shows the real total when you already hold copies (percent cards compound)", function()
		local info = DraftModel.cardInfo("Zoomies", { Zoomies = 1 })
		expect(info.total).toBe("total +44%")
		local third = DraftModel.cardInfo("Zoomies", { Zoomies = 2 })
		expect(third.effect).toBe("+10% move speed")
		expect(third.total).toBe("total +58.4%")
	end)

	it("lists a two-stat card's totals in the effect line's order", function()
		expect(DraftModel.cardInfo("SpamClicker", { SpamClicker = 1 }).total).toBe("total +56.3%, +32.2%")
	end)

	it("adds flat numbers", function()
		expect(DraftModel.cardInfo("ThiccSkin", { ThiccSkin = 1 }).total).toBe("total +30")
	end)

	it("shows an unknown card by its id instead of breaking", function()
		local info = DraftModel.cardInfo("NotACard", {})
		expect(info.name).toBe("NotACard")
		expect(info.tier).toBe("Common")
	end)
end)

-- Lucas plays in Portuguese: translated lines run about 30% longer. Every card's effect and total lines together,
-- 30% longer, must still fit their box at the smallest text size on the smallest card the layout draws (a small
-- phone's safe area under the top bar, 4 offers).
describe("draft card text fits when translated", function()
	it("fits every card's lines at 14 px on a small phone", function()
		local size = DraftModel.layout(DraftModel.MAX_OFFERS, Vector2.new(667, 320))
		local box = Vector2.new(size.X * DraftModel.TEXT_WIDTH, size.Y * DraftModel.EFFECT_HEIGHT)
		for _, card in Cards.all() do
			local info = DraftModel.cardInfo(card.id, { [card.id] = 1 })
			local text = DraftModel.cardText(info)
			local longer = text .. string.rep("x", math.ceil(#text * 0.3))
			local drawn =
				TextService:GetTextSize(longer, UiStyle.MinText, Enum.Font.FredokaOne, Vector2.new(box.X, 1e4))
			expect(`{card.id} {drawn.Y}`).toBe(`{card.id} {math.min(drawn.Y, box.Y)}`)
		end
	end)
end)
