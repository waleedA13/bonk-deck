--!strict
-- The draft screen's rules (#17, #256): which taps count as picks, the card row layout and the card text.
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
-- The room between a phone's top bar and its notch: 568 x 320 (the smallest), iPhone 7, Galaxy A06, iPhone 17 Pro.
local PHONES = { Vector2.new(568, 262), Vector2.new(667, 317), Vector2.new(705, 280), Vector2.new(750, 323) }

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

describe("DraftModel.tapCounts", function()
	it("ignores the first half second, so a thumb already on the screen takes no card", function()
		expect(DraftModel.tapCounts(100, 100)).toBe(false)
		expect(DraftModel.tapCounts(100, 100.49)).toBe(false)
		expect(DraftModel.tapCounts(100, 100.5)).toBe(true)
		expect(DraftModel.tapCounts(100, 99)).toBe(false) -- pressed before the cards were there, lifted whenever
		expect(DraftModel.tapCounts(100, nil)).toBe(false) -- the press never began on a card
	end)
end)

describe("DraftModel.countdown", function()
	it("counts 3, 2, 1 at the end and shows nothing before or after", function()
		local d = offers({ "a", "b", "c" }, 1)
		expect(DraftModel.countdown(d, d.endsAt - 12)).toBeNil()
		expect(DraftModel.countdown(d, d.endsAt - 3.01)).toBeNil()
		expect(DraftModel.countdown(d, d.endsAt - 3)).toBe(3)
		expect(DraftModel.countdown(d, d.endsAt - 2)).toBe(2)
		expect(DraftModel.countdown(d, d.endsAt - 0.01)).toBe(1)
		expect(DraftModel.countdown(d, d.endsAt)).toBeNil()
	end)

	it("stops once the last card is taken, not after last place's first", function()
		local d = offers({ "a", "b", "c", "d" }, 2)
		DraftModel.pick(d, 1, NOW)
		expect(DraftModel.countdown(d, d.endsAt - 2)).toBe(2)
		DraftModel.pick(d, 2, NOW)
		expect(DraftModel.countdown(d, d.endsAt - 2)).toBeNil()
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

describe("DraftModel.signText", function()
	it("counts the picks left", function()
		local draft = offers({ "Zoomies", "MoonShoes", "ThiccSkin" }, 2)
		expect(DraftModel.signText(draft)).toBe("PICK 2")
		DraftModel.pick(draft, 1, NOW)
		expect(DraftModel.signText(draft)).toBe("PICK 1")
	end)
end)

describe("DraftModel.handIds", function()
	it("lists one card per copy you hold, in a steady order", function()
		expect(DraftModel.handIds({ Zoomies = 2, BiggerMag = 1, ThiccSkin = 0 })).toEqual({
			"BiggerMag",
			"Zoomies",
			"Zoomies",
		})
		expect(DraftModel.handIds({})).toEqual({})
	end)
end)

describe("DraftModel.fan", function()
	it("fans the hand inside the bottom-left corner on a phone and on PC", function()
		for _, screen in { Vector2.new(667, 320), Vector2.new(844, 390), Vector2.new(1920, 1080) } do
			for count = 1, 12 do
				local size, places = DraftModel.fan(count, screen)
				expect(#places).toBe(count)
				local right = places[count].position.X + size.X
				expect(right <= screen.X * DraftModel.HAND_WIDTH + 0.5).toBe(true)
				expect(size.Y <= screen.Y * DraftModel.HAND_HEIGHT + 0.5).toBe(true)
				expect(size.X / size.Y).toBeCloseTo(DraftModel.CARD_ASPECT)
				for i = 2, count do
					expect(places[i].position.X > places[i - 1].position.X).toBe(true)
				end
			end
		end
	end)

	it("tilts the cards evenly from left to right with the middle one upright", function()
		local _, places = DraftModel.fan(5, Vector2.new(1280, 720))
		expect(places[1].rotation).toBe(-places[5].rotation)
		expect(places[1].rotation < 0).toBe(true)
		expect(places[3].rotation).toBe(0)
		local _, one = DraftModel.fan(1, Vector2.new(1280, 720))
		expect(one[1].rotation).toBe(0)
	end)

	it("draws nothing for an empty hand", function()
		local _, places = DraftModel.fan(0, Vector2.new(1280, 720))
		expect(#places).toBe(0)
	end)
end)

describe("DraftModel.place", function()
	it("puts the picks above the hand on PC, shrinking them on a short window", function()
		-- 1024 x 710: an iPad, whose cards keep the PC look
		for _, screen in
			{ Vector2.new(1280, 720), Vector2.new(1920, 1080), Vector2.new(1274, 542), Vector2.new(1024, 710) }
		do
			for _, count in { 3, 4 } do
				local size, gap, top, showHand, left = DraftModel.place(count, screen)
				expect(left).toBe(DraftModel.MARGIN)
				local handSize = DraftModel.fan(1, screen)
				expect(showHand).toBe(true)
				expect(top >= DraftModel.CHIP_ROOM).toBe(true)
				expect(top + size.Y + DraftModel.HAND_GAP <= screen.Y - handSize.Y + 0.5).toBe(true)
				expect(size.X >= UiStyle.MinTouch).toBe(true)
				expect(size.X / size.Y).toBeCloseTo(DraftModel.CARD_ASPECT)
				expect(size.X * count + gap * (count - 1) <= screen.X * DraftModel.ROW_WIDTH + 0.5).toBe(true)
			end
		end
	end)

	it("keeps the picks left of the centre on every screen, so the crosshair stays in view", function()
		for _, screen in
			{ Vector2.new(667, 320), Vector2.new(844, 390), Vector2.new(1280, 720), Vector2.new(1920, 1080) }
		do
			for _, count in { 3, 4 } do
				local size, gap, _, _, left = DraftModel.place(count, screen)
				local right = left + size.X * count + gap * (count - 1)
				local clear = if screen.Y < DraftModel.HAND_MIN_HEIGHT
					then DraftModel.PHONE_CENTRE_GAP
					else DraftModel.CENTRE_GAP
				expect(right <= screen.X / 2 - clear + 0.5).toBe(true)
				expect(size.X >= UiStyle.MinTouch).toBe(true)
			end
		end
	end)

	it("drops the hand on a phone and stands taller cards between the sign and the screen's edge", function()
		for _, phone in PHONES do
			for _, count in { 3, 4 } do
				local size, _, top, showHand = DraftModel.place(count, phone)
				expect(showHand).toBe(false)
				expect(size.Y).toBeGreaterThan(size.X / DraftModel.CARD_ASPECT)
				expect(size.Y <= size.X * DraftModel.PHONE_TALLEST + 0.01).toBe(true)
				expect(top >= DraftModel.PHONE_TOP).toBe(true)
				expect(top + size.Y <= phone.Y - DraftModel.PHONE_MARGIN + 0.01).toBe(true)
				-- a card held by a gamepad stays lifted, and must not lose its last line
				expect(top + size.Y * DraftModel.face("Zoomies", size).lift <= phone.Y).toBe(true)
			end
		end
	end)

	it("never gives a card no size, even before the screen has one", function()
		local size = DraftModel.place(3, Vector2.zero)
		expect(size.X >= UiStyle.MinTouch and size.Y >= UiStyle.MinTouch).toBe(true)
	end)
end)

describe("a picked card's way to your cards", function()
	it("flies to the top left on a phone, where the HUD keeps your cards, and to the hand below on PC", function()
		for _, screen in { Vector2.new(568, 262), Vector2.new(705, 280), Vector2.new(1280, 662) } do
			local size, _, _, showHand = DraftModel.place(4, screen)
			local spot = DraftModel.flyTo(screen, size.Y, showHand)
			expect(spot.X < screen.X / 4).toBe(true)
			expect(spot.Y > screen.Y / 2).toBe(showHand)
		end
	end)

	it("snaps up without leaving a phone's screen at the bottom", function()
		for _, screen in { Vector2.new(568, 262), Vector2.new(705, 280) } do
			local size, _, top = DraftModel.place(4, screen)
			local scale = 1.1
			local shift = DraftModel.snapShift(size, scale)
			expect(top + shift.Y + size.Y * scale <= screen.Y).toBe(true)
			expect(shift.X + size.X * scale / 2).toBeCloseTo(size.X / 2) -- stays over its place in the row
		end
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

-- Whether every word is drawn whole at `textSize`.
local function fits(text: string, textSize: number, box: Vector2): boolean
	local font = Enum.Font.FredokaOne
	for word in string.gmatch(text, "%S+") do
		if TextService:GetTextSize(word, textSize, font, Vector2.new(1e4, 1e4)).X > box.X then
			return false
		end
	end
	return TextService:GetTextSize(text, textSize, font, Vector2.new(box.X, 1e4)).Y <= box.Y
end

local function translated(text: string, room: number): string
	return (string.gsub(text, "%a+", function(word)
		return word .. string.rep("e", math.round(#word * room))
	end))
end

-- The largest lines a card can hold: its name in the banner, and its effect with the total under it. `room` makes
-- every word longer by that share. Returns what does not fit at `textSize`, by card id.
local function cutOff(size: Vector2, textSize: number, room: number): { string }
	local cut = {}
	local function check(id: string, what: string, text: string, box: Vector2)
		if not fits(if room > 0 then translated(text, room) else text, textSize, box) then
			table.insert(cut, `{id} {what}`)
		end
	end
	for _, card in Cards.all() do
		-- The first copy too (#177): a weapon card's long line only shows there.
		for copies = 0, 1 do
			local info = DraftModel.cardInfo(card.id, { [card.id] = copies })
			local text = DraftModel.cardText(info)
			local face = DraftModel.face(info.name, size, DraftModel.fitRow({ text }, size)[1])
			check(card.id, `name {copies}`, info.name, face.name * size)
			check(card.id, `effect {copies}`, text, face.effect * size)
		end
	end
	return cut
end

describe("draft card text on a phone (#256)", function()
	for _, phone in PHONES do
		for _, count in { 3, 4 } do
			it(`shows every card's whole name and effect at {phone.X} x {phone.Y} with {count} cards`, function()
				expect(cutOff(DraftModel.place(count, phone), DraftModel.SMALL_TEXT, 0)).toEqual({})
			end)

			-- Lucas plays in Portuguese: translated words run about 30% longer. Four cards on the smallest phone are
			-- 57 px wide: too narrow for "Character", and the effects of a first Chicken Blaster (#310) and Underdog
			-- Arc need one line too many. Their translations have to be shorter.
			it(`still does when translated, at {phone.X} x {phone.Y} with {count} cards`, function()
				local known = if count == 4 and phone.X == 568
					then {
						"ChickenBlaster effect 0",
						"MainCharacterEnergy name 0",
						"MainCharacterEnergy name 1",
						"UnderdogArc effect 0",
					}
					else {}
				expect(cutOff(DraftModel.place(count, phone), DraftModel.SMALL_TEXT, 0.3)).toEqual(known)
			end)
		end
	end

	it("sees the words the old card shape lost", function()
		expect(#cutOff(Vector2.new(53, 53 / DraftModel.CARD_ASPECT), DraftModel.SMALL_TEXT, 0)).toBeGreaterThan(20)
	end)
end)

-- A phone's row: the longest effect sets how much of every card its picture gets (art review, 2026-12-26).
describe("DraftModel.fitRow", function()
	local A06 = Vector2.new(705, 280)

	local function textOf(id: string, copies: number): string
		return DraftModel.cardText(DraftModel.cardInfo(id, { [id] = copies }))
	end

	-- The side room between the effect's box and the drawn rim's inner edge, px.
	local function air(face: DraftModel.Face, size: Vector2): number
		return (1 - face.effect.X) / 2 * size.X - 0.064 * size.X
	end

	it(
		"cuts no effect and draws none smaller than on the fixed split, also with the total of copies you hold",
		function()
			for _, phone in PHONES do
				for _, count in { 3, 4 } do
					local size = DraftModel.place(count, phone)
					local fixed = DraftModel.face("Zoomies", size)
					for _, card in Cards.all() do
						for copies = 0, 2 do
							local text = textOf(card.id, copies)
							local row = DraftModel.fitRow({ textOf("TripleJump", 0), text }, size)
							expect(row[1].split).toBe(row[2].split) -- the banners stay level
							local face = DraftModel.face("Zoomies", size, row[2])
							local was = fixed.effectMost
							while was > DraftModel.SMALL_TEXT and not fits(text, was, fixed.effect * size) do
								was -= 1
							end
							local name = `{card.id} {copies} at {phone.X} with {count}`
							expect(`{name}: {fits(text, face.effectMost, face.effect * size)}`).toBe(`{name}: true`)
							expect(`{name}: {face.effectMost >= was}`).toBe(`{name}: true`)
							expect(face.artHeight >= fixed.artHeight and face.artHeight <= 0.53).toBe(true)
						end
					end
				end
			end
		end
	)

	it("gives short effects' cards half their height to the picture, at 14 px or more", function()
		for _, phone in PHONES do
			local size = DraftModel.place(3, phone)
			for _, fit in DraftModel.fitRow({ "+1 air jump", "+15 max HP", "+50% ammo" }, size) do
				local face = DraftModel.face("Zoomies", size, fit)
				expect(face.artHeight >= 0.45).toBe(true)
				expect(face.effectMost >= UiStyle.MinText).toBe(true)
			end
		end
	end)

	it("draws the square picture itself bigger where the card is wide enough", function()
		local size = DraftModel.place(3, A06)
		local function picture(fit: DraftModel.Fit?): number
			local face = DraftModel.face("Zoomies", size, fit)
			return math.min(face.artWidth * size.X, face.artHeight * size.Y)
		end
		expect(picture(DraftModel.fitRow({ "+1 air jump" }, size)[1])).toBeGreaterThan(picture() + 10)
	end)

	it("leaves the longest effect its room, so a copy you hold takes height from the picture", function()
		local size = DraftModel.place(3, A06)
		local function split(copies: number): number
			return DraftModel.fitRow({ textOf("SpamClicker", copies), "+1 air jump" }, size)[1].split
		end
		expect(split(1)).toBeLessThan(split(0))
	end)

	it("gives small text the whole width when a longer word wouldn't fit beside the air", function()
		local size = DraftModel.place(4, PHONES[1])
		expect(DraftModel.fitRow({ textOf("ExtraCrispy", 0) }, size)[1].width).toBe(0.86)
	end)

	it("keeps 4 px between the effect and the rim where that costs no text size", function()
		local function check(ids: { string }, phone: Vector2)
			local size = DraftModel.place(#ids, phone)
			local texts = {}
			for _, id in ids do
				table.insert(texts, textOf(id, 0))
			end
			for i, fit in DraftModel.fitRow(texts, size) do
				expect(`{ids[i]} {air(DraftModel.face("Zoomies", size, fit), size) > 3.9}`).toBe(`{ids[i]} true`)
			end
		end
		check({ "BiggerMag", "FastHands", "SpamClicker" }, PHONES[1])
		check({ "Zoomies", "FastHands", "BiggerMag", "MoonShoes" }, PHONES[1])
		check({ "ThiccSkin", "VampireFangs", "BananaDrop" }, A06)
	end)

	it("leaves the PC card alone", function()
		local size = DraftModel.place(3, Vector2.new(1280, 720))
		expect(DraftModel.fitRow({ "+1 air jump", "+15 max HP", "+50% ammo" }, size)).toEqual({})
	end)
end)

describe("DraftModel.face", function()
	it("keeps the PC card and the match hand's card as they were", function()
		local size = Vector2.new(170, 170 / DraftModel.CARD_ASPECT)
		local short, long = DraftModel.face("Zoomies", size), DraftModel.face("Vampire Fangs (Plastic)", size)
		expect(short.tall).toBe(false)
		expect(short.lift).toBe(1.12)
		expect(short.artTop).toBe(0.07)
		expect(short.artHeight).toBe(0.4)
		expect(short.bannerMiddle).toBe(0.53)
		expect(short.bannerHeight).toBe(0.148)
		expect(long.bannerMiddle).toBe(0.51)
		expect(long.bannerHeight).toBe(0.2)
		expect(short.effectTop).toBe(0.61)
		expect(short.effect).toEqual(Vector2.new(0.79, 0.3))
		expect(short.effectMost).toBe(24)
		expect(short.artWidth).toBe(0.8)
		expect(short.bannerWidth).toBe(1.06)
	end)

	it("gives a phone's card a bigger picture and evener text, and keeps the banners apart", function()
		for _, phone in PHONES do
			for _, count in { 3, 4 } do
				local size, gap = DraftModel.place(count, phone)
				local face = DraftModel.face("Zoomies", size)
				local picture = math.min(face.artWidth * size.X, face.artHeight * size.Y)
				expect(picture >= math.min(0.89 * size.X, 0.335 * size.Y)).toBe(true)
				expect(face.effectMost >= DraftModel.SMALL_TEXT and face.effectMost <= 17).toBe(true)
				expect(size.X + gap - face.bannerWidth * size.X >= 0.055 * size.X).toBe(true)
			end
		end
	end)

	it("stacks picture, name and text without overlap on a phone's taller card", function()
		for _, phone in PHONES do
			for _, count in { 3, 4 } do
				local size = DraftModel.place(count, phone)
				for _, fit in { false, DraftModel.fitRow({ "+1 air jump" }, size)[1] } :: { any } do
					local face = DraftModel.face("Vampire Fangs (Plastic)", size, fit or nil)
					expect(face.tall).toBe(true)
					expect(face.effectTop).toBeGreaterThan(face.bannerMiddle + face.bannerHeight / 2)
					expect(face.effectTop + face.effect.Y).toBeLessThan(1)
					expect(face.bannerMiddle - face.bannerHeight / 2).toBeGreaterThan(
						face.artTop + face.artHeight - 0.025
					)
				end
			end
		end
	end)
end)

-- Lucas again, on PC: every card's effect and total lines together, 30% longer, at the smallest text size on a
-- 1280 x 720 window with the usual 3 offers.
describe("draft card text fits when translated", function()
	it("fits every card's lines at 14 px on a 1280 x 720 window", function()
		local size = DraftModel.place(3, Vector2.new(1280, 720))
		for _, card in Cards.all() do
			for copies = 0, 1 do
				local info = DraftModel.cardInfo(card.id, { [card.id] = copies })
				local box = DraftModel.face(info.name, size).effect * size
				local text = DraftModel.cardText(info)
				local longer = text .. string.rep("x", math.ceil(#text * 0.3))
				local drawn =
					TextService:GetTextSize(longer, UiStyle.MinText, Enum.Font.FredokaOne, Vector2.new(box.X, 1e4))
				expect(`{card.id} {copies} {drawn.Y}`).toBe(`{card.id} {copies} {math.min(drawn.Y, box.Y)}`)
			end
		end
	end)
end)
