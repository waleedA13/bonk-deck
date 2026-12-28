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

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- Safe areas in px: the smallest phone, Galaxy A06, iPhone SE, a narrow window, a laptop, a big monitor, a
-- 16:10 laptop.
local PHONES = { Vector2.new(568, 262), Vector2.new(705, 280), Vector2.new(667, 317) }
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
-- Goated one, or three cards of `only`. The cards are plain frames: PacksScreen.reveal needs a player, for Meme Mode.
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

-- A summary card's size in stage px: a real card brings its own UIScale of 2.4.
local function cardSize(screen: PacksScreen.Screen, i: number): Vector2
	local face = assert(screen.slots[i].face, "every card has a face")
	return Vector2.new(face.Size.X.Offset, face.Size.Y.Offset) * 2.4
end

-- Where one of the summary's cards is drawn, `t` seconds in.
local function cardAt(screen: PacksScreen.Screen, i: number, t: number, size: Vector2): Drawn
	local clock = assert(screen.clock, "a pack is open")
	screen.startedAt = os.clock() - clock.summary - t
	PacksScreen.step(screen)
	local face = assert(screen.slots[i].face, "every card has a face")
	local wide = cardSize(screen, i)
	local from = Vector2.new(face.Position.X.Offset, face.Position.Y.Offset) - wide / 2
	from = (from - STAGE / 2) * screen.scale.Scale + size / 2
	local to = from + wide * screen.scale.Scale
	return { left = from.X, top = from.Y, right = to.X, bottom = to.Y }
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
		for _, size in PHONES do
			PacksScreen.layout(screen, size, 58)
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
			PacksScreen.layout(screen, size, 58)
			local close = drawn(screen, screen.closeButton, size)
			expect(size.X - close.right <= 13 and close.top <= 13).toBe(true)
			for t = 0, 0.59, 0.01 do -- also while they swell
				local card = lastCard(screen, t, size)
				expect(close.left >= card.right or close.bottom <= card.top).toBe(true)
			end
		end
	end)

	it("puts the vote's clock where a thumb can press it, off the first card", function()
		local screen = at(0, "Summary")
		PacksScreen.setVote(screen, 10)
		for _, sizes in { PHONES, OTHERS } do
			for _, size in sizes do
				PacksScreen.layout(screen, size, 58)
				local button = screen.vote.button
				local vote = drawn(screen, button, size)
				local thumb = UiStyle.MinTouch - 0.01
				expect(vote.right - vote.left >= thumb and vote.bottom - vote.top >= thumb).toBe(true)
				expect(vote.left >= 0 and vote.top >= 0 and vote.bottom <= size.Y).toBe(true)
				expect(drawn(screen, screen.closeButton, size).left - vote.right >= 8).toBe(true)
				for _, line in { screen.vote.word, button:FindFirstChild("Under") :: TextLabel } do
					expect((vote.bottom - vote.top) * line.Size.Y.Scale >= UiStyle.MinText).toBe(true)
					expect((vote.right - vote.left) * line.Size.X.Scale >= 2.7 * UiStyle.MinText).toBe(true) -- "VOTE"
				end
				for t = 0, 0.59, 0.01 do -- also while the cards swell
					local card = cardAt(screen, 1, t, size)
					expect(card.left >= vote.right or card.top >= vote.bottom).toBe(true)
				end
			end
		end
	end)

	it("has room for both lines of the pity rule on a phone, and in the emulator's smaller window", function()
		local screen = build()
		local pity = screen.odds:FindFirstChild("Pity") :: TextLabel
		expect(#PacksModel.pityLine("Goated"):split("\n")).toBe(2) -- a break of its own, so no word is left alone on the second line
		for _, size in { PHONES[1], PHONES[2], PHONES[3], Vector2.new(567, 241) } do
			PacksScreen.layout(screen, size, 58)
			local tall = 874 * pity.Size.Y.Scale * screen.scale.Scale -- the panel is 874 of the stage's px tall
			expect(tall >= 2 * UiStyle.MinText + 0.5).toBe(true)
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
				screen.startedAt = os.clock() - t
				PacksScreen.step(screen)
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
			local sheet = screen.sheet
			expect(sheet.Visible and sheet.ZIndex < face.ZIndex).toBe(true)
			expect(sheet.Size.X.Offset > best.X and sheet.Size.Y.Offset > best.Y).toBe(true)
			expect(screen.slots[3].tag.Position.X.Offset).toBe(face.Position.X.Offset)
		end
		local start = at(0, "Summary")
		expect(start.sheet.Visible).toBe(false)
		expect(cardSize(start, 3)).toEqual(cardSize(start, 2))
	end)

	it("lets no card stand out where the two best are equal, nor before the summary", function()
		for _, only in { "Mid", "Goated" } do
			local screen = at(0.5, "Summary", false, only)
			expect(screen.sheet.Visible).toBe(false)
			expect(cardSize(screen, 3)).toEqual(cardSize(screen, 2))
		end
		expect(at(2, "Reveal").sheet.Visible).toBe(false)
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
		local screen = at(1, "Summary")
		PacksScreen.finish(screen)
		local from, last = os.clock() - screen.startedAt, 1
		for t = 0, 0.19, 0.01 do
			screen.startedAt = os.clock() - from - t -- set each time, so a slow machine adds nothing
			PacksScreen.step(screen)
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
