--!strict
-- The pack screen (#111). On small screens what a thumb presses is at least 44 px, and nothing it can press overlaps.
-- A turned card stays in front of its own flash.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Packs = StarterPlayer.StarterPlayerScripts.Client.ui.Packs
local PacksModel = require(Packs.PacksModel)
local PacksScreen = require(Packs.PacksScreen)
local PacksTimeline = require(Packs.PacksTimeline)
local PacksTiming = require(Packs.PacksTiming)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- Safe areas in px: the smallest phone, Galaxy A06, iPhone SE, a narrow window, a laptop, a big monitor.
local PHONES = { Vector2.new(568, 262), Vector2.new(705, 280), Vector2.new(667, 317) }
local OTHERS = { Vector2.new(480, 640), Vector2.new(1366, 710), Vector2.new(1920, 1022) }
local STAGE = Vector2.new(1920, 1080)

local function build(): PacksScreen.Screen
	local function nothing() end
	return PacksScreen.new(
		Instance.new("Folder"),
		{},
		PacksModel.pity(),
		false,
		{ vend = nothing, idle = nothing, skipped = nothing }
	)
end

type Drawn = { left: number, top: number, right: number, bottom: number }

-- Where a piece of the stage is drawn, in px from the safe area's corner.
local function drawn(screen: PacksScreen.Screen, object: GuiObject, size: Vector2): Drawn
	local scale = screen.scale.Scale
	local own = object:FindFirstChildOfClass("UIScale")
	local wide = Vector2.new(object.Size.X.Offset, object.Size.Y.Offset) * (if own then own.Scale else 1)
	local at = Vector2.new(object.Position.X.Offset, object.Position.Y.Offset) - object.AnchorPoint * wide
	local from = (at - STAGE / 2) * scale + size / 2
	local to = from + wide * scale
	return { left = from.X, top = from.Y, right = to.X, bottom = to.Y }
end

-- The screen `t` seconds into opening a pack of Goated cards, into its last card's reveal or into the summary. The
-- cards are plain frames: PacksScreen.reveal needs a player, for Meme Mode.
local function at(t: number, part: "Vend" | "Reveal" | "Summary", reducedMotion: boolean?): PacksScreen.Screen
	local goated = ""
	for _, card in Cards.all() do
		goated = if card.rarity == "Goated" then card.id else goated
	end
	local screen, cards = build(), {}
	for i, slot in screen.slots do
		cards[i] = { cardId = goated, level = 1, new = true, brainCells = 0 }
		slot.shown, slot.face = PacksModel.reveal(cards[i]), Instance.new("Frame")
	end
	local clock = PacksModel.clock(cards)
	screen.clock, screen.phase = clock, "Open"
	screen.reducedMotion = reducedMotion == true
	local from = if part == "Reveal" then clock.flips[3] elseif part == "Summary" then clock.summary else 0
	screen.startedAt = os.clock() - t - from
	PacksScreen.step(screen)
	return screen
end

-- Where the summary's third card is drawn, `t` seconds in: the one nearest to X. Its place is read from the screen, its
-- size from the timing (a real card brings its own UIScale).
local function lastCard(screen: PacksScreen.Screen, t: number, size: Vector2): Drawn
	local clock = assert(screen.clock, "a pack is open")
	screen.startedAt = os.clock() - clock.summary - t
	PacksScreen.step(screen)
	local face = assert(screen.slots[3].face, "the third card has a face")
	local pose = PacksTimeline.sample(PacksTiming.Summary, t, 0).Face3
	local wide = Vector2.new(512 * pose.sx, 720 * pose.sy)
	local from = Vector2.new(face.Position.X.Offset, face.Position.Y.Offset) - wide / 2
	from = (from - STAGE / 2) * screen.scale.Scale + size / 2
	local to = from + wide * screen.scale.Scale
	return { left = from.X, top = from.Y, right = to.X, bottom = to.Y }
end

describe("PacksScreen.layout", function()
	it("keeps every button at least 44 px and on the screen", function()
		local screen = build()
		for _, sizes in { PHONES, OTHERS } do
			for _, size in sizes do
				PacksScreen.layout(screen, size)
				for _, button in { screen.done.button, screen.again.button, screen.closeButton } :: { GuiObject } do
					local box = drawn(screen, button, size)
					local thumb = UiStyle.MinTouch - 0.01
					expect(box.right - box.left >= thumb and box.bottom - box.top >= thumb).toBe(true)
					expect(box.left >= 0 and box.right <= size.X and box.top >= 0 and box.bottom <= size.Y).toBe(true)
				end
			end
		end
	end)

	it("keeps the summary's buttons, stickers and cards clear of each other on a phone", function()
		local screen = at(0, "Summary")
		for _, size in PHONES do
			PacksScreen.layout(screen, size)
			local done, again = drawn(screen, screen.done.button, size), drawn(screen, screen.again.button, size)
			local close = drawn(screen, screen.closeButton, size)
			expect(again.left - done.right >= 8).toBe(true)
			for _, slot in screen.slots do
				local tag = drawn(screen, slot.tag, size)
				expect(tag.bottom <= math.min(done.top, again.top)).toBe(true)
				expect((tag.bottom - tag.top) * slot.tagWord.Size.Y.Scale >= UiStyle.MinText).toBe(true)
			end
			for t = 0, 0.59, 0.01 do
				local card = lastCard(screen, t, size)
				expect(card.top >= 0).toBe(true)
				expect(close.left - card.right >= 8).toBe(true)
			end
		end
	end)

	it("keeps X in the screen's corner, off the summary's cards", function()
		local screen = at(0, "Summary")
		for _, size in
			{ Vector2.new(480, 640), Vector2.new(1024, 710), Vector2.new(1920, 1080), Vector2.new(1920, 1022) }
		do
			PacksScreen.layout(screen, size)
			local close = drawn(screen, screen.closeButton, size)
			expect(size.X - close.right <= 13 and close.top <= 13).toBe(true)
			for t = 0, 0.59, 0.01 do -- also while they swell
				local card = lastCard(screen, t, size)
				expect(close.left >= card.right or close.bottom <= card.top).toBe(true)
			end
		end
	end)

	it("has room for both lines of the pity rule on a phone", function()
		local screen = build()
		local pity = screen.odds:FindFirstChild("Pity") :: TextLabel
		for _, size in PHONES do
			PacksScreen.layout(screen, size)
			local tall = 874 * pity.Size.Y.Scale * screen.scale.Scale -- the panel is 874 of the stage's px tall
			expect(tall >= 2 * UiStyle.MinText + 0.5).toBe(true) -- emulators cut a px or two off the window
		end
	end)

	it("keeps the summary's buttons off the screen's edge where they are big enough already", function()
		local screen, size = build(), Vector2.new(1920, 1022)
		PacksScreen.layout(screen, size)
		local done, again = drawn(screen, screen.done.button, size), drawn(screen, screen.again.button, size)
		expect(size.Y - math.max(done.bottom, again.bottom) >= 48).toBe(true)
		for _, slot in screen.slots do
			expect(drawn(screen, slot.tag, size).bottom <= math.min(done.top, again.top)).toBe(true)
		end
		expect(screen.done.button.Size).toEqual(UDim2.fromOffset(400, 126))
	end)
end)

describe("PacksScreen.step", function()
	it("flashes behind a turned card, and in front of the pack as it tears", function()
		local hit = at(1.31, "Reveal")
		local face = assert(hit.slots[3].face, "the third card has a face")
		expect(hit.flash.Visible and face.Visible).toBe(true)
		expect(hit.flash.ZIndex < hit.slots[3].edge.ZIndex and hit.flash.ZIndex < face.ZIndex).toBe(true)
		local tear = at(3.15, "Vend")
		expect(tear.flash.Visible).toBe(true)
		expect(tear.flash.ZIndex > tear.machine.flight.ZIndex).toBe(true)
	end)

	it("keeps the pack's light still with Reduce Motion", function()
		local size = at(1.3, "Vend", true).layers.FocusGlow.Size
		for t = 0.5, 4.4, 0.05 do -- the glow comes once, from the seam's first light until the pack has torn
			for name, layer in at(t, "Vend", true).layers do
				expect(layer.Visible).toBe(name == "FocusGlow" and t > 1.28 and t < 3.52)
				if layer.Visible then
					expect(layer.Size).toEqual(size)
					expect(if t < 3.2 then layer.ImageTransparency == 0.5 else layer.ImageTransparency >= 0.5).toBe(
						true
					)
				end
			end
		end
	end)

	it("grows the summary's cards, or shows them grown with Reduce Motion", function()
		local function wide(t: number, reducedMotion: boolean): number
			local face = assert(at(t, "Summary", reducedMotion).slots[1].face, "the first card has a face")
			return face.Size.X.Offset
		end
		local grown = wide(0.5, false)
		expect(wide(0, false) < grown).toBe(true)
		expect(wide(0, true)).toBe(grown)
	end)

	it("puts the cards away at once with Reduce Motion", function()
		local moving, still = at(1, "Summary", false), at(1, "Summary", true)
		PacksScreen.finish(moving)
		expect(moving.phase).toBe("Closing")
		PacksScreen.finish(still)
		PacksScreen.step(still)
		expect(still.phase).toBe("Idle")
		for _, slot in still.slots do
			expect(assert(slot.face, "every card has a face").Visible).toBe(false)
		end
	end)

	it("ignores a double press: DONE's on VEND, and a skip's on X", function()
		local screen, vends = at(1, "Summary", true), 0
		screen.callbacks.vend = function()
			vends += 1
		end
		PacksScreen.finish(screen)
		PacksScreen.vend(screen)
		expect(vends).toBe(0)
		screen.startedAt -= 0.5
		PacksScreen.vend(screen)
		expect(vends).toBe(1)

		local skipped = at(0.1, "Summary")
		skipped.gui.Enabled = true
		PacksScreen.close(skipped)
		expect(skipped.gui.Enabled).toBe(true)
		skipped.startedAt -= 0.5
		PacksScreen.close(skipped)
		expect(skipped.gui.Enabled).toBe(false)
	end)

	it("shows the card's back in the floor, and nothing there under a face", function()
		local back = at(0.9, "Reveal").reflection
		expect(back.ImageTransparency < 0.5).toBe(true)
		local face = at(2.3, "Reveal").reflection
		expect(face.ImageTransparency).toBe(1)
		expect(face.BackgroundTransparency).toBe(1)
	end)
end)
