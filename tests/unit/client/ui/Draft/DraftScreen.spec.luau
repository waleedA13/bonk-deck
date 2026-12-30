--!strict
-- The draft screen itself: a pick closes it at once, a tap in the first half second does nothing, and only the last
-- 3 seconds are counted (owners' calls, 2026-12-24 and 25).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Draft = StarterPlayer.StarterPlayerScripts.Client.ui.Draft
local DraftModel = require(Draft.DraftModel)
local DraftScreen = require(Draft.DraftScreen)
local Hud = require(StarterPlayer.StarterPlayerScripts.Client.ui.Hud)
local Sfx = require(StarterPlayer.StarterPlayerScripts.Client.sfx.Sfx)
local sideBySide = require(ReplicatedStorage.Tests.support.sideBySide)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local NOW = 1000
local screens: { DraftScreen.Screen } = {}
local realPlay = Sfx.play

local function open(
	picks: number,
	reducedMotion: boolean,
	onPick: ((slot: number) -> ())?
): (DraftScreen.Screen, DraftModel.Draft)
	local s = DraftScreen.new(Instance.new("Folder"), onPick or function() end, reducedMotion)
	table.insert(screens, s)
	local draft = assert(DraftModel.new({
		offers = { "Zoomies", "VampireFangs", "BananaDrop", "MoonShoes" },
		picks = picks,
		endsAt = NOW + 12,
	}))
	DraftScreen.show(s, draft, {})
	return s, draft
end

local function take(s: DraftScreen.Screen, draft: DraftModel.Draft, slot: number)
	DraftModel.pick(draft, slot, NOW)
	DraftScreen.markPicked(s, slot)
end

-- Lay the screen out for a safe area of `size`; a screen outside the game has no size of its own.
local function layoutAt(s: DraftScreen.Screen, size: Vector2)
	local gui = s.gui
	s.gui = { AbsoluteSize = size } :: any
	DraftScreen.layout(s)
	s.gui = gui
end

afterEach(function()
	local opened = screens
	screens = {} -- first, so a screen that can't be destroyed fails one test (its group's first), not all that follow
	for _, s in opened do
		DraftScreen.destroy(s)
	end
	Sfx.play = realPlay
	Sfx.stop() -- a pick is heard for real, and another spec would find this mixer
end)

describe("DraftScreen", function()
	local test = sideBySide()

	it("counts only the last 3 seconds, on the sign, with and without Reduced Motion", function()
		for _, reducedMotion in { true, false } do
			local s, draft = open(1, reducedMotion)
			expect(s.count:IsDescendantOf(s.sign)).toBe(true)
			DraftScreen.setCount(s, NOW)
			expect(s.count.Visible).toBe(false)
			DraftScreen.setCount(s, draft.endsAt - 2.5)
			expect(s.count.Visible).toBe(true)
			expect(s.countText.Text).toBe("3")
			DraftScreen.setCount(s, draft.endsAt - 0.5)
			expect(s.countText.Text).toBe("1")
			DraftScreen.show(s, draft, {}) -- a new draft doesn't start with the old number
			expect(s.count.Visible).toBe(false)
			DraftScreen.destroy(s)
		end
	end)

	it("takes a card only for a press that began on it after the first half second", function()
		local taken: { number } = {}
		local s = open(1, true, function(slot: number)
			table.insert(taken, slot)
		end)
		local touch, shown = Enum.UserInputType.Touch, s.shownAt
		DraftScreen.release(s, 1, touch, shown + 2) -- a thumb that was down before the cards came
		DraftScreen.press(s, 1, shown + 0.4)
		DraftScreen.release(s, 1, touch, shown + 0.6) -- began too early, lifted later
		DraftScreen.release(s, 2, Enum.UserInputType.Gamepad1, shown + 0.4)
		expect(#taken).toBe(0)
		DraftScreen.press(s, 3, shown + 0.6)
		DraftScreen.release(s, 3, touch, shown + 0.7)
		DraftScreen.release(s, 2, Enum.UserInputType.Gamepad1, shown + 0.8) -- a gamepad's A has no press on the card
		expect(taken).toEqual({ 3, 2 })
	end)

	test("clears the sign and the dimming on the last pick, and closes once the card has flown", function()
		local s, draft = open(1, false)
		take(s, draft, 2)
		expect(s.sign.Visible).toBe(false)
		expect(s.dim.Visible).toBe(false)
		for _, slot in s.slots do -- the mouse and the gamepad go back to the fight
			expect(slot.button.Modal).toBe(false)
			expect(slot.button.Selectable).toBe(false)
		end
		task.wait(0.6)
		expect(s.gui.Enabled).toBe(false)
		expect(s.draft).toBeNil()
	end)

	it("is heard for each card taken, with and without Reduced Motion (#181)", function()
		local played = {}
		Sfx.play = function(name: string)
			table.insert(played, name)
			return true
		end
		for _, reducedMotion in { false, true } do
			local s, draft = open(2, reducedMotion)
			take(s, draft, 1)
			take(s, draft, 2)
		end
		expect(played).toEqual({ "CardPick", "CardPick", "CardPick", "CardPick" })
	end)

	it("closes in the same moment with Reduced Motion", function()
		local s, draft = open(1, true)
		take(s, draft, 1)
		expect(s.gui.Enabled).toBe(false)
	end)

	it("stays open until last place has taken both cards", function()
		local s, draft = open(2, true)
		take(s, draft, 1)
		expect(s.gui.Enabled).toBe(true)
		expect(s.signText.Text).toBe("PICK 1")
		expect(s.slots[1].button.Visible).toBe(false)
		expect(s.slots[2].button.Visible).toBe(true)
		take(s, draft, 3)
		expect(s.gui.Enabled).toBe(false)
	end)

	test("sends last place's first card to the hand and leaves the others where they are", function()
		local s, draft = open(2, false)
		task.wait(0.6) -- dealt
		local second = s.slots[2]
		expect(DraftScreen.openButton(s)).toBe(s.slots[1].button)
		second.shade.BackgroundTransparency = 0.4 -- darkened while the first was pointed at
		take(s, draft, 1)
		expect(s.slots[1].button.Selectable).toBe(false)
		expect(DraftScreen.openButton(s)).toBe(second.button) -- where a gamepad goes next
		task.wait(0.5)
		expect(s.gui.Enabled).toBe(true)
		expect(s.slots[1].button.Visible).toBe(false)
		expect(second.button.Visible and second.button.Selectable and second.button.Modal).toBe(true)
		expect(second.button.Position).toEqual(second.home)
		expect(second.shade.BackgroundTransparency).toBeCloseTo(1)
	end)

	it("shows the drop shadow on a phone's taller card only", function()
		local s = open(1, true)
		local card = s.slots[1].card
		DraftScreen.arrange(card, "Zoomies", Vector2.new(58, 175))
		expect((card:FindFirstChild("Shadow") :: Frame).Visible).toBe(true)
		DraftScreen.arrange(card, "Zoomies", Vector2.new(170, 170 / DraftModel.CARD_ASPECT))
		expect((card:FindFirstChild("Shadow") :: Frame).Visible).toBe(false)
	end)

	it("lays a phone's whole row out on one split, which a pick doesn't move", function()
		local s = open(2, true)
		local offers = { "Zoomies", "VampireFangs", "MoonShoes" }
		local draft = assert(DraftModel.new({ offers = offers, picks = 2, endsAt = NOW + 12 }))
		DraftScreen.show(s, draft, {})
		local size = Vector2.new(705, 280) -- the Galaxy A06
		local function banners(): { number }
			layoutAt(s, size)
			local ys = {}
			for _, slot in s.slots do
				table.insert(ys, (slot.card:FindFirstChild("Banner") :: ImageLabel).Position.Y.Scale)
			end
			return ys
		end
		local effects = {}
		for _, id in offers do
			table.insert(effects, DraftModel.cardText(DraftModel.cardInfo(id, {})))
		end
		local card = DraftModel.place(#effects, size)
		local middle = DraftModel.face("Zoomies", card, DraftModel.fitRow(effects, card)[1]).bannerMiddle
		expect(middle).toBeGreaterThan(DraftModel.face("Zoomies", card).bannerMiddle)
		local dealt = banners()
		for _, y in dealt do
			expect(y).toBeCloseTo(middle)
		end
		take(s, draft, 2) -- the longest effect
		expect(banners()).toEqual(dealt)
	end)

	it("hangs a phone's sign over the row, clear of the match clock's ROUND tag and of two cards you own", function()
		local s = open(1, true)
		local holder = Instance.new("Folder")
		local hud = Hud.new(holder, { memeMode = true, reducedMotion = true })
		local tag = hud.pill:FindFirstChild("RoundTag") :: Frame
		Hud.addCard(hud, DraftModel.cardInfo("Zoomies", {}))
		Hud.addCard(hud, DraftModel.cardInfo("MoonShoes", {}))
		local owned = hud.fanCards[2]
		for _, area in { Vector2.new(568, 262), Vector2.new(640, 302), Vector2.new(705, 280) } do
			layoutAt(s, area)
			Hud.applyScale(hud, area)
			local left = s.sign.Position.X.Offset
			local right = left + s.sign.Size.X.Offset
			-- the clock hangs at the top centre; 4 px for the tag's outline and tilt, 4 px of air
			local tagLeft = area.X / 2 + (tag.Position.X.Offset - tag.Size.X.Offset / 2) * hud.scale.Scale
			expect(right).toBeLessThanOrEqual(tagLeft - 8)
			local ownedEnd = hud.fan.Position.X.Offset + owned.Position.X.Offset + owned.Size.X.Offset
			expect(left).toBeGreaterThanOrEqual(math.floor(ownedEnd * hud.scale.Scale))
			expect(right - left).toBeGreaterThanOrEqual(119) -- 70 %: PICK 2 is then still 23 px high
		end
		Hud.destroy(hud)
		holder:Destroy()
		-- the last one, the Galaxy A06, has room: there the sign stays over the row's middle
		local rowMiddle = s.row.Position.X.Offset + s.row.Size.X.Offset / 2
		local signMiddle = s.sign.Position.X.Offset + s.sign.Size.X.Offset / 2
		expect(math.abs(rowMiddle - signMiddle)).toBeLessThanOrEqual(1)
		expect(s.sign.Size).toEqual(UDim2.fromOffset(170, 77)) -- at full size again
		-- narrower than any phone we support: it stops shrinking, so it can still be read
		expect(DraftModel.signWidth(Vector2.new(500, 262), 170)).toBeCloseTo(119)
	end)

	test("leaves a new draft alone when the last one's card is still flying", function()
		local s, draft = open(1, false)
		take(s, draft, 1)
		local nextDraft =
			assert(DraftModel.new({ offers = { "Zoomies", "MoonShoes", "FastHands" }, picks = 1, endsAt = NOW + 24 }))
		DraftScreen.show(s, nextDraft, {})
		task.wait(0.6)
		expect(s.gui.Enabled).toBe(true)
		expect(s.draft).toBe(nextDraft)
		expect(s.sign.Visible and s.dim.Visible).toBe(true)
	end)

	it("draws the name and the effect in the boxes the text-fit spec checks", function()
		local s = open(1, true)
		local card = s.slots[2].card
		for _, size in { Vector2.new(58, 175), Vector2.new(170, 170 / DraftModel.CARD_ASPECT) } do
			local fit = DraftModel.fitRow({ "20% of the damage you deal heals you" }, size)[1]
			DraftScreen.arrange(card, "Vampire Fangs (Plastic)", size, fit)
			local face = DraftModel.face("Vampire Fangs (Plastic)", size, fit)
			local banner = card:FindFirstChild("Banner") :: ImageLabel
			local name = banner:FindFirstChild("Name") :: TextLabel
			local effect = card:FindFirstChild("Effect") :: TextLabel
			expect(banner.Size.X.Scale * name.Size.X.Scale).toBeCloseTo(face.name.X)
			expect(banner.Size.Y.Scale * name.Size.Y.Scale).toBeCloseTo(face.name.Y)
			expect(effect.Size.X.Scale).toBeCloseTo(face.effect.X)
			expect(effect.Size.Y.Scale).toBeCloseTo(face.effect.Y)
			expect((effect:FindFirstChildOfClass("UITextSizeConstraint") :: any).MaxTextSize).toBe(face.effectMost)
			-- the cream reaches under the rim, whose thinner end, the top, is 0.068 of the card's width
			local cream = card:FindFirstChild("Face") :: Frame
			expect((1 - cream.Size.Y.Scale) / 2 * size.Y).toBeLessThan(0.06 * size.X)
		end
	end)
end)
