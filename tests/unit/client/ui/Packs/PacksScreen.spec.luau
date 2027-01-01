--!strict
-- The pack screen (#111). On small screens what a thumb presses is at least 44 px, and nothing it can press overlaps.
-- A turned card stays in front of its own flash.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Packs = StarterPlayer.StarterPlayerScripts.Client.ui.Packs
local LunchScene = require(Packs.Parent.MainMenu.LunchScene)
local PacksModel = require(Packs.PacksModel)
local PacksScreen = require(Packs.PacksScreen)
local PacksSounds = require(Packs.PacksSounds)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- Safe areas in px: the smallest phone, without and with a strip kept free at the bottom, Galaxy A06, iPhone SE, a
-- wide phone, then a narrow window, a laptop, a big monitor, a 16:10 laptop.
local PHONES = {
	Vector2.new(568, 262),
	Vector2.new(567, 241),
	Vector2.new(705, 280),
	Vector2.new(667, 317),
	Vector2.new(844, 332),
}
local OTHERS = { Vector2.new(480, 640), Vector2.new(1366, 710), Vector2.new(1920, 1022), Vector2.new(1440, 842) }
local STAGE = Vector2.new(1920, 1080)

local function build(): PacksScreen.Screen
	local function nothing() end
	return PacksScreen.new(
		Instance.new("Folder"),
		{},
		PacksModel.pity(),
		false,
		{ vend = nothing, idle = nothing, skipped = nothing, toVote = nothing }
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

-- The screen `t` seconds into opening a pack, into its last card's reveal or into the summary: two Mid cards and a
-- Goated one, or three cards of `only`. The cards are plain frames.
local function at(
	t: number,
	part: "Vend" | "Reveal" | "Summary",
	reducedMotion: boolean?,
	only: string?
): PacksScreen.Screen
	local ids: { [string]: string } = {}
	for _, card in Cards.all() do
		ids[card.rarity] = card.id
	end
	local screen, cards = build(), {}
	for i, slot in screen.slots do
		local rarity = only or (if i == #screen.slots then "Goated" else "Mid")
		cards[i] = { cardId = ids[rarity], level = 1, new = true, brainCells = 0 }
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

-- A summary that was just told to close, and the moment it closes from. Step it to fixed times after that: a test
-- machine's stall between two clock readings once counted as 23 ms of animation.
local function closing(): (PacksScreen.Screen, number)
	local screen = at(1, "Summary")
	local before = os.clock()
	PacksScreen.finish(screen)
	local from = screen.startedAt + assert(screen.clock, "a pack is open").summary + 0.6
	expect(from > before - 0.001 and from < os.clock() + 0.001).toBe(true) -- at its start, not in the middle
	return screen, from
end

-- A summary card's size in stage px: a real card brings its own UIScale of 2.4.
local function cardSize(screen: PacksScreen.Screen, i: number): Vector2
	local face = assert(screen.slots[i].face, "every card has a face")
	return Vector2.new(face.Size.X.Offset, face.Size.Y.Offset) * 2.4
end

-- Where a card's face is drawn, in px from the safe area's corner.
local function faceBox(screen: PacksScreen.Screen, i: number, size: Vector2): Drawn
	local face = assert(screen.slots[i].face, "every card has a face")
	local wide = cardSize(screen, i)
	local from = Vector2.new(face.Position.X.Offset, face.Position.Y.Offset) - wide / 2
	from = (from - STAGE / 2) * screen.scale.Scale + size / 2
	local to = from + wide * screen.scale.Scale
	return { left = from.X, top = from.Y, right = to.X, bottom = to.Y }
end

-- Where one of the summary's cards is drawn, `t` seconds in.
local function cardAt(screen: PacksScreen.Screen, i: number, t: number, size: Vector2): Drawn
	screen.startedAt = os.clock() - assert(screen.clock, "a pack is open").summary - t
	PacksScreen.step(screen)
	return faceBox(screen, i, size)
end

-- The third one: the best card, and the one nearest to X.
local function lastCard(screen: PacksScreen.Screen, t: number, size: Vector2): Drawn
	return cardAt(screen, 3, t, size)
end

describe("PacksScreen.layout", function()
	it("keeps every button at least 44 px and on the screen", function()
		local screen = build()
		for _, sizes in { PHONES, OTHERS } do
			for _, size in sizes do
				PacksScreen.layout(screen, size, 58)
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
		PacksScreen.setPacks(screen, 2)
		PacksScreen.step(screen)
		for _, size in PHONES do
			PacksScreen.layout(screen, size, 58)
			local done, again = drawn(screen, screen.done.button, size), drawn(screen, screen.again.button, size)
			local close = drawn(screen, screen.closeButton, size)
			expect(again.top - done.bottom >= 8 and done.top - close.bottom >= 8).toBe(true) -- a column under X
			expect(screen.again.word.Size.Y.Scale).toBeCloseTo(0.62)
			expect(screen.again.word.TextScaled).toBe(true) -- Roblox turns it off along with TextWrapped
			for t = 0, 0.59, 0.01 do
				local card = lastCard(screen, t, size)
				expect(card.top >= 0).toBe(true)
				expect(close.left - card.right >= 8).toBe(true)
			end
			expect(math.min(done.left, again.left) >= lastCard(screen, 0.59, size).right).toBe(true)
			for i, slot in screen.slots do
				local card, tag = faceBox(screen, i, size), drawn(screen, slot.tag, size)
				expect(card.left >= 0 and card.bottom <= size.Y).toBe(true)
				expect(card.top < tag.bottom and tag.top < card.top and tag.right < card.right).toBe(true)
				expect((tag.bottom - tag.top) * slot.tagWord.Size.Y.Scale >= UiStyle.MinText).toBe(true)
				if i > 1 then
					expect(math.min(tag.left, card.left) >= faceBox(screen, i - 1, size).right).toBe(true)
				end
			end
		end
	end)

	it("opens a pack with PacksPhoneCard's cards on a phone, and with the usual ones on every other screen", function()
		local screen, cards = build(), {}
		for i, card in Cards.all() do
			if i <= 3 then
				cards[i] = { cardId = card.id, level = 1, new = true, brainCells = 0 }
			end
		end
		local function opens(size: Vector2, phone: boolean)
			PacksScreen.layout(screen, size, 58)
			PacksScreen.reveal(screen, cards)
			for _, slot in screen.slots do
				local face = assert(slot.face, "every card has a face")
				expect(`{size}: {face:FindFirstChild("Band") ~= nil}`).toBe(`{size}: {phone}`)
			end
		end
		for _, size in PHONES do
			opens(size, true)
		end
		for _, size in OTHERS do
			opens(size, false)
		end
	end)

	it("never lets the cards that wait in a row on a phone lie on each other", function()
		for _, size in PHONES do
			local screen = at(0, "Reveal") -- of the third card: the first two wait, face up
			PacksScreen.layout(screen, size, 58)
			PacksScreen.step(screen)
			local first, second = faceBox(screen, 1, size), faceBox(screen, 2, size)
			expect(`{size}: {second.left - first.right >= 1}`).toBe(`{size}: true`)
		end
	end)

	it("lets a sign on a phone leave with its card after DONE", function()
		local screen, size = at(1, "Summary"), PHONES[1]
		PacksScreen.layout(screen, size, 58)
		PacksScreen.finish(screen)
		screen.startedAt = os.clock() - assert(screen.clock, "a pack is open").summary - 0.6 - 0.12
		PacksScreen.step(screen)
		local card, tag = faceBox(screen, 1, size), drawn(screen, screen.slots[1].tag, size)
		expect(screen.slots[1].tag.Visible).toBe(true)
		expect(math.abs(tag.left - card.left) <= 1 and card.top < tag.bottom).toBe(true)
	end)

	it("draws the summary's cards big enough to read on a phone, and leaves a big screen's as they are", function()
		local screen = at(0, "Summary")
		for _, size in PHONES do
			PacksScreen.layout(screen, size, 58)
			lastCard(screen, 0.59, size)
			for i = 1, 2 do
				local card = faceBox(screen, i, size) -- PacksPhoneCard.spec: its words fit from this size up
				expect(card.right - card.left >= 143 and card.bottom - card.top >= 211).toBe(true)
			end
		end
		for _, size in OTHERS do
			PacksScreen.layout(screen, size, 58)
			lastCard(screen, 0.59, size)
			expect(cardSize(screen, 1).X).toBeCloseTo(512 * 0.98, -1)
			expect(cardSize(screen, 1).Y).toBeCloseTo(720 * 0.98, -1)
		end
	end)

	it("keeps X in the screen's corner, off the summary's cards", function()
		local screen = at(0, "Summary")
		for _, size in
			{ Vector2.new(480, 640), Vector2.new(1024, 710), Vector2.new(1920, 1080), Vector2.new(1920, 1022) }
		do
			PacksScreen.layout(screen, size, 58)
			local close = drawn(screen, screen.closeButton, size)
			expect(size.X - close.right <= 13 and close.top <= 13).toBe(true)
			for t = 0, 0.59, 0.01 do -- also while they swell
				local card = lastCard(screen, t, size)
				expect(close.left >= card.right or close.bottom <= card.top).toBe(true)
			end
		end
	end)

	it("puts the vote's clock where a thumb can press it, off the cards, the odds and the other buttons", function()
		local screen = at(0, "Summary")
		PacksScreen.setVote(screen, 10)
		for _, sizes in { PHONES, OTHERS } do
			for _, size in sizes do
				PacksScreen.layout(screen, size, 58)
				local button = screen.vote.button
				local vote = drawn(screen, button, size)
				local thumb = UiStyle.MinTouch - 0.01
				expect(vote.right - vote.left >= thumb and vote.bottom - vote.top >= thumb).toBe(true)
				expect(vote.left >= 0 and vote.right <= size.X and vote.top >= 0 and vote.bottom <= size.Y).toBe(true)
				local function apart(other: Drawn, gap: number): boolean
					return other.left - vote.right >= gap
						or vote.left - other.right >= gap
						or other.top - vote.bottom >= gap
						or vote.top - other.bottom >= gap
				end
				expect(apart(drawn(screen, screen.closeButton, size), 8)).toBe(true)
				expect(apart(drawn(screen, screen.done.button, size), 8)).toBe(true)
				expect(apart(drawn(screen, screen.again.button, size), 8)).toBe(true)
				local left, wide = size.X / 2 + (1330 - 530 - 960) * screen.scale.Scale, 1060 * screen.scale.Scale
				local odds = { left = left, top = 0, right = left + wide, bottom = size.Y } -- the panel, as high as the screen
				expect(`{size}: {apart(odds, 0)}`).toBe(`{size}: true`)
				for _, line in { screen.vote.word, button:FindFirstChild("Under") :: TextLabel } do
					expect((vote.bottom - vote.top) * line.Size.Y.Scale >= UiStyle.MinText).toBe(true)
					expect((vote.right - vote.left) * line.Size.X.Scale >= 2.7 * UiStyle.MinText).toBe(true) -- "VOTE"
				end
				for t = 0, 0.59, 0.01 do -- also while the cards swell
					for i = 1, #screen.slots do
						expect(`{size}, {i}: {apart(cardAt(screen, i, t, size), 0)}`).toBe(`{size}, {i}: true`)
					end
				end
			end
		end
	end)

	it("has room for both lines of the pity rule on a phone, and in the emulator's smaller window", function()
		local screen = build()
		local pity = screen.odds:FindFirstChild("Pity") :: TextLabel
		expect(#PacksModel.pityLine("Goated"):split("\n")).toBe(2) -- a break of its own, so no word is left alone on the second line
		for _, size in PHONES do
			PacksScreen.layout(screen, size, 58)
			local tall = 874 * pity.Size.Y.Scale * screen.scale.Scale -- the panel is 874 of the stage's px tall
			expect(tall >= 2 * UiStyle.MinText + 0.5).toBe(true)
		end
	end)

	it("puts DONE in the middle of the buttons' place while there is no other pack to open", function()
		local screen = at(1, "Summary")
		for _, sizes in { PHONES, OTHERS } do
			for _, size in sizes do
				PacksScreen.layout(screen, size, 58)
				PacksScreen.setPacks(screen, 2)
				PacksScreen.step(screen)
				local beside = drawn(screen, screen.done.button, size)
				local again = drawn(screen, screen.again.button, size)
				PacksScreen.setPacks(screen, 0)
				PacksScreen.step(screen)
				expect(screen.again.button.Visible).toBe(false)
				local alone = drawn(screen, screen.done.button, size)
				local middle = (alone.left + alone.right) / 2
				if screen.phone then -- one over the other
					expect(math.abs((alone.top + alone.bottom) / 2 - (beside.top + again.bottom) / 2) < 1).toBe(true)
					expect(math.abs(middle - (beside.left + beside.right) / 2) < 1).toBe(true)
				else -- side by side, under the middle card
					expect(math.abs(middle - size.X / 2) < 1).toBe(true)
					expect(math.abs(alone.bottom - beside.bottom) < 1).toBe(true)
				end
				PacksScreen.layout(screen, size, 58) -- a turned phone lays it out again
				expect(drawn(screen, screen.done.button, size)).toEqual(alone)
			end
		end
	end)

	it("keeps the summary's buttons off the screen's edge where they are big enough already", function()
		local screen, size = build(), Vector2.new(1920, 1022)
		PacksScreen.layout(screen, size, 58)
		local done, again = drawn(screen, screen.done.button, size), drawn(screen, screen.again.button, size)
		expect(size.Y - math.max(done.bottom, again.bottom) >= 48).toBe(true)
		for _, slot in screen.slots do
			expect(drawn(screen, slot.tag, size).bottom <= math.min(done.top, again.top)).toBe(true)
		end
		expect(screen.done.button.Size).toEqual(UDim2.fromOffset(400, 126))
	end)
end)

describe("PacksScreen's room", function()
	it("is the lunch menu's kitchen, darkened without one more see-through layer over the whole screen", function()
		local room = build().backdrop
		for _, name in { "Sunburst", "Set1", "Set2", "Set3", "Set4", "Set5", "Set6" } do
			local image = room:FindFirstChild(name) :: ImageLabel
			expect(`{name}: {image.Image}, {image.Visible}`).toBe(`{name}: {LunchScene.SHEETS[name]}, true`)
			expect(image.ImageColor3).toEqual(Color3.fromRGB(153, 149, 157))
		end
		expect(#room:GetChildren()).toBe(7)
		for i = 0, 5 do -- three across, two down, each a hair over its share so no line shows between them
			local tile = room:FindFirstChild(`Set{i + 1}`) :: ImageLabel
			expect(tile.Position).toEqual(UDim2.fromScale((i % 3 + 0.5) / 3, (if i < 3 then 0.5 else 1.5) / 2))
			expect(tile.Size).toEqual(UDim2.new(1 / 3, 3, 1 / 2, 3))
		end
		expect((room:FindFirstChild("Sunburst") :: ImageLabel).Position).toEqual(UDim2.fromScale(0.5, 0.46)) -- the hatch
	end)

	it("covers the whole display, past a notch too, and keeps its shape", function()
		local screen = build()
		local sizes = { Vector2.new(844, 390), Vector2.new(1024, 768), Vector2.new(2560, 1080), Vector2.new(568, 262) }
		local top = 58 -- the top bar: the screen is centred under it, so the room has to reach that much further up
		for _, list in { PHONES, OTHERS, sizes } do
			for _, size in list do
				PacksScreen.layout(screen, size, top)
				local wide = screen.backdrop.Size.X.Offset * screen.scale.Scale
				local high = screen.backdrop.Size.Y.Offset * screen.scale.Scale
				local covers = wide >= 1.16 * size.X - 1 and high / 2 >= size.Y / 2 + top + 21 -- the emulator's display is that much higher than it says
				expect(`{size}: {covers}`).toBe(`{size}: true`)
				expect(wide / high).toBeCloseTo(3072 / 1490, 1)
			end
		end
	end)

	it("sets the green machine off from the green wall with soft ink, that comes and goes with the machine", function()
		local seen = {}
		for t = 0, 1.5, 0.1 do
			local screens: { PacksScreen.Screen } = { at(t, "Vend"), at(t, "Reveal"), at(t, "Summary") }
			for i, screen in screens do
				local view = screen.machine.view
				seen[view.Visible] = true
				for _, name in { "WallShadow", "FloorShadow" } do
					local shadow = screen.stage:FindFirstChild(name) :: ImageLabel
					expect(shadow.ImageColor3).toBe(UiStyle.Colors.Ink)
					expect(shadow.ZIndex > screen.backdrop.ZIndex and shadow.ZIndex <= view.ZIndex).toBe(true)
					local pieces = screen.stage:GetChildren() -- on one ZIndex the later one is in front
					expect(assert(table.find(pieces, shadow)) < assert(table.find(pieces, view))).toBe(true)
					expect(`{i} {t}: {shadow.Visible}`).toBe(`{i} {t}: {view.Visible}`)
					expect(shadow.ImageTransparency).toBe(view.ImageTransparency)
				end
			end
		end
		expect(seen[true] and seen[false]).toBe(true)
	end)

	it("goes dark once for the cards and comes back once: a bright kitchen would blink between them", function()
		for _, reducedMotion in { false, true } do
			local screen = at(0, "Vend", reducedMotion)
			local clock = assert(screen.clock, "a pack is open")
			local last = 1
			for t = 0, clock.summary + 0.1, 0.02 do
				PacksScreen.step(screen, screen.startedAt + t)
				local clear = if screen.flood.Visible then screen.flood.BackgroundTransparency else 1
				if t > 1.26 and t < clock.summary - 0.2 then -- from the machine's exit to the last card's end
					expect(`{t}: {clear <= 0.41}`).toBe(`{t}: true`)
				end
				expect(`{t}: {math.abs(clear - last) < 0.25}`).toBe(`{t}: true`) -- it fades, it never jumps
				last = clear
			end
			expect(last).toBe(1)
		end
	end)

	it("never lets a tap through to the menu, and takes none itself", function()
		local screen = build()
		expect((screen.stage:FindFirstChild("Behind") :: Frame).Active).toBe(true)
		expect(screen.backdrop.Active).toBe(false)
		for _, piece in screen.backdrop:GetChildren() do
			expect((piece :: GuiObject).Active).toBe(false)
		end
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

	it("lets the hit's light fade in the best card's colour", function()
		expect(at(1.3, "Reveal").flash.BackgroundColor3).toEqual(Color3.new(1, 1, 1))
		local fading = at(1.4, "Reveal")
		local best = assert(fading.slots[3].shown, "the third card is known")
		expect(fading.flash.Visible).toBe(true)
		expect(fading.flash.BackgroundColor3).toEqual(UiStyle.rarity(best.tier).color)
	end)

	it("keeps the backs leaning from where they fell until each one's turn, without a jump", function()
		local screen = at(0, "Vend")
		local clock = assert(screen.clock, "a pack is open")
		local function lean(t: number, i: number): number
			PacksScreen.step(screen, screen.startedAt + t)
			return screen.slots[i].back.Rotation
		end
		for i = 1, 3 do
			local fallen = lean(clock.flips[1] - 0.001, i)
			expect(math.abs(fallen - PacksModel.LEAN[i]) < 0.1).toBe(true)
			expect(math.abs(lean(clock.flips[i] + 0.001, i) - fallen) < 0.5).toBe(true)
		end
		expect(math.abs(lean(clock.flips[3] + 0.3, 3) - -5) < 0.2).toBe(true) -- then the reveal's own lean, nothing added
		screen.reducedMotion = true
		for _, t in { clock.flips[1] - 0.001, clock.flips[1] + 0.001, clock.flips[2] + 0.001 } do
			expect(lean(t, 2)).toBe(0)
		end
	end)

	it("forgets on closing which button opened it, so the next opening can't send a gamepad there", function()
		local screen = build()
		screen.from = Instance.new("TextButton")
		PacksScreen.hide(screen)
		expect(screen.from).toBeNil()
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

	it("makes the pack's one best card stand out in the summary, at once with Reduce Motion", function()
		for _, reducedMotion in { false, true } do
			local screen = at(if reducedMotion then 0 else 0.5, "Summary", reducedMotion)
			local best, other = cardSize(screen, 3), cardSize(screen, 2)
			expect(best.X / other.X).toBeCloseTo(1.05, 1.5)
			local face = assert(screen.slots[3].face, "the third card has a face")
			local beside = assert(screen.slots[2].face, "the second card has a face")
			expect(beside.Position.Y.Offset - face.Position.Y.Offset).toBe(18)
			local glow, plain = screen.slots[3].halo, screen.slots[2].halo
			expect(glow.Visible and glow.ZIndex < face.ZIndex).toBe(true)
			expect(glow.ImageTransparency <= 0.05 and plain.ImageTransparency >= 0.45).toBe(true)
			expect(glow.Size.X.Offset >= 2.5 * best.X).toBe(true) -- its picture is faint at the rim: it has to reach far
			expect(screen.slots[3].tag.Position.X.Offset).toBe(face.Position.X.Offset)
		end
		local start = at(0, "Summary")
		expect(start.slots[3].halo.ImageTransparency).toBeCloseTo(start.slots[2].halo.ImageTransparency, 3)
		expect(cardSize(start, 3)).toEqual(cardSize(start, 2))
	end)

	it("lets no card stand out where the two best are equal, nor before the summary", function()
		for _, only in { "Mid", "Goated" } do
			local screen = at(0.5, "Summary", false, only)
			expect(screen.slots[3].halo.ImageTransparency).toBe(screen.slots[2].halo.ImageTransparency)
			expect(cardSize(screen, 3)).toEqual(cardSize(screen, 2))
		end
	end)

	it("keeps the level bar on a phone clear of the sign over it, and both on their card as it slides away", function()
		local screen = at(0, "Reveal")
		screen.slots[1].shown =
			PacksModel.reveal({ cardId = Cards.all()[1].id, level = 3, new = false, brainCells = 0 })
		for _, size in PHONES do
			PacksScreen.layout(screen, size, 58)
			local seen = 0
			for t = 0, 2, 0.05 do
				screen.startedAt = os.clock() - assert(screen.clock, "a pack is open").flips[1] - t
				PacksScreen.step(screen)
				local face = screen.slots[1].face
				local card = if face and face.Visible then faceBox(screen, 1, size) else nil
				if card and screen.track.Visible and screen.sticker.Visible then
					seen += 1
					local sign, bar = drawn(screen, screen.sticker, size), drawn(screen, screen.track, size)
					expect(bar.top >= sign.bottom).toBe(true)
					expect(sign.bottom > card.top and bar.bottom < (card.top + card.bottom) / 2).toBe(true)
				end
			end
			expect(seen > 0).toBe(true)
		end
	end)

	it("lets the best card's glow go out with it, without a jump", function()
		local screen, from = closing()
		local last = 0
		for t = 0, 0.17, 0.01 do
			PacksScreen.step(screen, from + t)
			local clear = screen.slots[3].halo.ImageTransparency
			expect(`{t}: {clear >= last}`).toBe(`{t}: true`)
			last = clear
		end
		expect(last > 0.7).toBe(true)
	end)

	it("keeps soft light rays behind a Goated card for as long as it is held, and none with Reduce Motion", function()
		for t = 1.9, 2.6, 0.1 do
			local rays = at(t, "Reveal").layers.Rays
			expect(`{t}: {rays.Visible}`).toBe(`{t}: true`)
			expect(rays.ImageTransparency).toBeCloseTo(0.7, 2)
			expect(at(t, "Reveal", true).layers.Rays.Visible).toBe(false)
		end
	end)

	it("throws stars when a pack tears open, and no specks at all with Reduce Motion", function()
		local function thrown(reducedMotion: boolean): { [string]: boolean }
			local screen, seen = at(0, "Vend", reducedMotion), {}
			for t = 0, assert(screen.clock, "a pack is open").summary, 0.1 do
				screen.startedAt = os.clock() - t
				PacksScreen.step(screen)
				for name, specks in screen.pools do
					seen[name] = seen[name] or specks[1].Visible
				end
			end
			return seen
		end
		expect(thrown(false).Stars).toBe(true)
		for _, seen in thrown(true) do
			expect(seen).toBe(false)
		end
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

	it("fades the machine and its big shadow back in behind the leaving cards", function()
		local screen, from = closing()
		local last = 1
		for t = 0, 0.19, 0.01 do
			PacksScreen.step(screen, from + t)
			local shadow = screen.stage:FindFirstChild("WallShadow") :: ImageLabel
			local clear = if shadow.Visible then shadow.ImageTransparency else 1
			expect(`{t}: {last - clear < 0.25}`).toBe(`{t}: true`)
			last = clear
		end
		expect(last < 0.05).toBe(true)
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

	it("clicks once for a press X or DONE takes, and not for one they ignore", function()
		local clicks = 0
		local function click()
			clicks += 1
		end
		local summary = at(1, "Summary")
		summary.callbacks.click = click
		PacksScreen.finish(summary)
		PacksScreen.finish(summary) -- the cards are already leaving
		expect(clicks).toBe(1)

		local fresh = at(0.1, "Summary")
		fresh.callbacks.click, fresh.gui.Enabled = click, true
		PacksScreen.close(fresh)
		expect(clicks).toBe(1) -- a skip's double press
		fresh.startedAt -= 0.5
		PacksScreen.close(fresh)
		expect(clicks).toBe(2)

		local match = at(1, "Summary")
		match.callbacks.click, match.match = click, true
		PacksScreen.finish(match) -- DONE between two matches closes the screen
		expect(clicks).toBe(3)
	end)

	it("keeps VEND down from the tap to its release, with the server's answer in between", function()
		for _, best in { "Mid", "Based", "Goated" } do
			local screen = at(0, "Vend", false, best)
			local function plate(t: number): Vector2
				PacksScreen.step(screen, screen.startedAt + t)
				return screen.vend.button.ImageRectOffset
			end
			local up = plate(0.3)
			screen.phase = "Waiting"
			local down = plate(0)
			expect(down == up).toBe(false)
			PacksScreen.setPacks(screen, screen.packs) -- the answer brings the new count
			expect(screen.vend.button.ImageRectOffset == down).toBe(true)
			screen.phase = "Open"
			for _, t in { 0, 0.03, 0.05, 0.1, 0.2 } do
				expect(`{best}, {t} s: {plate(t) == down}`).toBe(`{best}, {t} s: true`)
			end
			expect(plate(0.3) == up).toBe(true)
		end
	end)

	it("moves on by one beat a tap: the pack tears, a card comes, a card turns, the summary", function()
		local screen, cuts = at(0, "Vend"), 0
		screen.callbacks.skipped = function()
			cuts += 1
		end
		local clock = screen.clock :: PacksModel.Clock
		local tear, flips = clock.beats[1], clock.flips
		local function tap(from: number, to: number)
			local before = os.clock()
			screen.startedAt = before - from
			PacksScreen.skip(screen)
			local shown = screen.startedAt + to -- the moment `to` shows: during this tap, however slow the machine is
			expect(`{from}: {shown > before - 0.01 and shown < os.clock() + 0.01}`).toBe(`{from}: true`)
		end
		tap(0.4, 0.4) -- the second tap of a double tap on VEND
		tap(0.6, tear)
		tap(tear + 0.4, tear + 0.4)
		tap(tear + 0.55, flips[1])
		tap(flips[1] + 0.55, flips[1] + 0.55) -- a Mid card, turned 0.4 s ago
		tap(flips[1] + 0.7, flips[2])
		tap(flips[2] + 0.7, flips[3])
		tap(flips[3] + 0.55, flips[3] + 1.2) -- the Goated card's long build
		tap(flips[3] + 1.6, flips[3] + 1.6)
		tap(flips[3] + 1.75, clock.summary)
		tap(clock.summary + 0.6, clock.summary + 0.6)
		expect(cuts).toBe(6)
	end)

	it("shows every card to a thumb that hammers", function()
		local screen, heard = at(0, "Vend"), {} :: { [string]: number }
		screen.callbacks.cue = function(rows: string, from: number, to: number)
			for _, name in PacksSounds.between(rows, from, to, false) do
				heard[name] = (heard[name] or 0) + 1
			end
		end
		local clock, taps = screen.clock :: PacksModel.Clock, 0
		while os.clock() - screen.startedAt < clock.summary and taps < 100 do
			taps += 1
			screen.startedAt -= 0.2
			PacksScreen.skip(screen)
			PacksScreen.step(screen)
		end
		PacksScreen.step(screen)
		expect(heard.PackOpen).toBe(1)
		expect(heard.RevealMid).toBe(2)
		expect(heard.RevealGoatedSlam).toBe(1)
		expect(heard.Summary).toBe(1)
		expect(taps < 25).toBe(true) -- under 5 s, untouched it takes 9
	end)

	it("starts only the new beat's sounds after a tap", function()
		local screen, heard = at(1, "Vend"), {} :: { string }
		screen.callbacks.cue = function(rows: string, from: number, to: number)
			table.insert(heard, table.concat(PacksSounds.between(rows, from, to, false), " "))
		end
		screen.last = { rows = "Idle", t = 1 } -- no frame drawn since the pack came
		PacksScreen.skip(screen)
		PacksScreen.step(screen)
		expect(heard).toEqual({ "PackOpen" }) -- without the shake, the drop and the hints it jumped over
	end)

	it("keeps the sticker and its level bar over the card while it slides back into the row", function()
		local first = (at(0, "Vend").clock :: PacksModel.Clock).flips[1]
		local screen = at(first + 0.8, "Vend")
		local slot = screen.slots[1]
		local shown = table.clone(slot.shown :: any) :: PacksModel.Shown
		shown.sticker, shown.level, shown.fromLevel = "LevelUp", 2, 1
		slot.shown = shown
		PacksScreen.step(screen)
		local card = slot.face :: Frame
		expect(screen.sticker.Visible and screen.track.Visible).toBe(true)
		expect(card.Position.X.Offset < 900).toBe(true)
		expect(screen.sticker.Position.X.Offset).toBe(card.Position.X.Offset)
		expect(screen.track.Position.X.Offset).toBe(card.Position.X.Offset)
	end)
end)

describe("PacksScreen in a match", function()
	it("lies under Settings and LEAVE THE MATCH? there, and over the menu outside one", function()
		local screen = build()
		expect(screen.gui.DisplayOrder).toBe(25)
		PacksScreen.setMatch(screen, true)
		expect(screen.gui.DisplayOrder).toBe(19) -- over the awards and the map vote (18), under Settings (20)
		PacksScreen.setMatch(screen, false)
		expect(screen.gui.DisplayOrder).toBe(25)
	end)

	it("closes on DONE", function()
		local screen = at(1, "Summary")
		PacksScreen.setMatch(screen, true)
		screen.gui.Enabled = true
		PacksScreen.finish(screen)
		expect(screen.gui.Enabled).toBe(false)
	end)

	it("offers no other pack when there is no time for a whole one", function()
		local screen = at(1, "Summary")
		PacksScreen.setPacks(screen, 2)
		PacksScreen.setMatch(screen, true)
		PacksScreen.step(screen)
		expect(screen.again.button.Visible).toBe(true)
		screen.late = true
		PacksScreen.step(screen)
		expect(screen.again.button.Visible).toBe(false)
		expect(screen.done.button.Visible).toBe(true)

		screen.phase = "Idle" -- the machine, after a refusal
		PacksScreen.step(screen)
		expect(screen.vend.button.Visible).toBe(false)
		expect(screen.closeButton.Visible).toBe(true)
		PacksScreen.setMatch(screen, false)
		PacksScreen.step(screen)
		expect(screen.vend.button.Visible).toBe(true)
	end)

	it("shows how long the vote still runs, and a press goes there", function()
		local screen = at(1, "Reveal")
		expect(screen.vote.button.Visible).toBe(false)
		PacksScreen.setVote(screen, 7)
		expect(screen.vote.button.Visible).toBe(true)
		expect(screen.vote.word.Text).toBe("7")
		expect(screen.vote.button.ZIndex > screen.skipButton.ZIndex).toBe(true) -- else a press there only skips
		PacksScreen.setVote(screen, nil)
		expect(screen.vote.button.Visible).toBe(false)
	end)

	it("keeps the vote's seconds off the word VOTE, also once a mouse or a finger was on them", function()
		local vote = build().vote
		local rest = vote.word.Position
		local under = vote.button:FindFirstChild("Under") :: TextLabel
		expect(under.Position.Y.Scale - rest.Y.Scale > 0.3).toBe(true) -- each line is about that high
		for _, down in { false, true, false } do -- the mouse comes, presses, lets go
			PacksScreen.sink(vote, down)
			expect(`{down}: {vote.word.Position}`).toBe(`{down}: {rest}`)
		end
	end)

	it("knows when LEAVE THE MATCH? stands over it", function()
		local screen = build()
		expect(PacksScreen.covered(screen)).toBe(false)
		local leave = Instance.new("ScreenGui")
		leave.Name = "LeaveBox"
		leave.Enabled = false
		leave.Parent = screen.gui.Parent
		expect(PacksScreen.covered(screen)).toBe(false)
		leave.Enabled = true
		expect(PacksScreen.covered(screen)).toBe(true)
	end)
end)
