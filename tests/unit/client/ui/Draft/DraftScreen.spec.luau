--!strict
-- The draft screen itself: a pick closes it at once and no timer is drawn (owner's call, 2026-12-24).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Draft = StarterPlayer.StarterPlayerScripts.Client.ui.Draft
local DraftModel = require(Draft.DraftModel)
local DraftScreen = require(Draft.DraftScreen)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local NOW = 1000
local screen: DraftScreen.Screen? = nil

local function open(picks: number, reducedMotion: boolean): (DraftScreen.Screen, DraftModel.Draft)
	local s = DraftScreen.new(Instance.new("Folder"), function() end, reducedMotion)
	screen = s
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

afterEach(function()
	if screen then
		DraftScreen.destroy(screen)
		screen = nil
	end
end)

describe("DraftScreen", function()
	it("draws no timer", function()
		local s = open(1, true)
		expect(s.gui:FindFirstChild("Timer", true)).toBeNil()
		expect(s.gui:FindFirstChild("Seconds", true)).toBeNil()
	end)

	it("clears the sign and the dimming on the last pick, and closes once the card has flown", function()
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

	it("sends last place's first card to the hand and leaves the others where they are", function()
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

	it("leaves a new draft alone when the last one's card is still flying", function()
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
			DraftScreen.arrange(card, "Vampire Fangs (Plastic)", size)
			local face = DraftModel.face("Vampire Fangs (Plastic)", size)
			local banner = card:FindFirstChild("Banner") :: ImageLabel
			local name = banner:FindFirstChild("Name") :: TextLabel
			local effect = card:FindFirstChild("Effect") :: TextLabel
			expect(banner.Size.X.Scale * name.Size.X.Scale).toBeCloseTo(face.name.X)
			expect(banner.Size.Y.Scale * name.Size.Y.Scale).toBeCloseTo(face.name.Y)
			expect(effect.Size.X.Scale).toBeCloseTo(face.effect.X)
			expect(effect.Size.Y.Scale).toBeCloseTo(face.effect.Y)
			-- the cream reaches under the rim, whose thinner end, the top, is 0.068 of the card's width
			local cream = card:FindFirstChild("Face") :: Frame
			expect((1 - cream.Size.Y.Scale) / 2 * size.Y).toBeLessThan(0.06 * size.X)
		end
	end)
end)
