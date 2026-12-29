--!strict
-- The HUD shell (#7): where each piece sits (phone safe areas first) and what each setter shows.
-- How it looks is checked by eye in Studio on PC and in the phone emulator (PR checklist).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local CardArt = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardIcons.CardArt)
local Crosshair = require(StarterPlayer.StarterPlayerScripts.Client.ui.Crosshair)
local DraftModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.Draft.DraftModel)
local Hud = require(StarterPlayer.StarterPlayerScripts.Client.ui.Hud)
local HudModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.HudModel)
local UiKit = require(StarterPlayer.StarterPlayerScripts.Client.ui.UiKit)
local sideBySide = require(ReplicatedStorage.Tests.support.sideBySide)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local holder: Folder
local hud: Hud.Hud

beforeEach(function()
	holder = Instance.new("Folder")
	hud = Hud.new(holder, { memeMode = true, reducedMotion = true })
end)

afterEach(function()
	Hud.destroy(hud)
	holder:Destroy()
end)

local function count(parent: Instance, className: string): number
	local n = 0
	for _, c in parent:GetChildren() do
		if c:IsA(className) then
			n += 1
		end
	end
	return n
end

describe("Hud with hands on (#109)", function()
	local HANDS = { memeMode = true, reducedMotion = true, hands = true }
	local PHONE = Vector2.new(705, 280) -- the Galaxy A06's safe area
	local hands: Hud.Hud

	beforeEach(function()
		hands = Hud.new(holder, HANDS)
	end)

	afterEach(function()
		Hud.destroy(hands)
	end)

	it("puts health on top on touch, with the played cards right under it", function()
		Hud.applyScale(hands, PHONE)
		Hud.setTouch(hands, true)
		expect(hands.vitals.AnchorPoint).toEqual(Vector2.zero)
		expect(hands.vitals.Position).toEqual(UDim2.fromOffset(HudModel.Sizes.Margin, HudModel.Sizes.Margin))
		local under = hands.vitals.Position.Y.Offset + hands.vitals.Size.Y.Offset
		expect(hands.fan.Position.Y.Offset).toBeGreaterThan(under)
		local bottom = (hands.fan.Position.Y.Offset + hands.fan.Size.Y.Offset) * hands.scale.Scale
		expect(bottom).toBeCloseTo(HudModel.playedBottom(PHONE), 3)
	end)

	it("keeps health in the corner on a computer, shorter, and the played cards top left", function()
		Hud.applyScale(hands, Vector2.new(1280, 662))
		Hud.setTouch(hands, false)
		expect(hands.vitals.AnchorPoint).toEqual(Vector2.new(0, 1))
		expect(hands.vitals.Size.X.Offset).toBe(HudModel.HANDS_VITALS)
		expect(hands.fan.Position).toEqual(UDim2.fromOffset(HudModel.Sizes.Margin, HudModel.Sizes.Margin))
	end)

	it("lays the played cards in one straight row, every one of a full hand, and refits it to the screen", function()
		Hud.applyScale(hands, PHONE)
		for i = 1, HudModel.PLAYED_MAX + 2 do
			Hud.addCard(hands, { name = `C{i}`, tier = "Common" })
		end
		expect(#hands.fanCards).toBe(HudModel.PLAYED_MAX)
		for _, screen in { PHONE, Vector2.new(1920, 1022) } do
			Hud.applyScale(hands, screen)
			local card, step = HudModel.playedRow(screen)
			for i, frame in hands.fanCards do
				expect(frame.Rotation).toBe(0)
				expect(frame.Size).toEqual(UDim2.fromOffset(card.X, card.Y))
				expect(frame.Position.X.Offset).toBe(math.round((i - 1) * step))
			end
		end
	end)
end)

describe("Hud layout", function()
	it("draws inside the safe area and survives respawns", function()
		local gui = hud.gui
		expect(gui.Parent).toBe(holder)
		expect(gui.ScreenInsets).toBe(Enum.ScreenInsets.CoreUISafeInsets)
		expect(gui.ResetOnSpawn).toBe(false)
		expect(gui.ZIndexBehavior).toBe(Enum.ZIndexBehavior.Sibling)
	end)

	it("draws the storm warning edge to edge in its own gui, over the whole screen", function()
		local edge = hud.edgeGui
		expect(edge.Parent).toBe(holder)
		expect(edge.ScreenInsets).toBe(Enum.ScreenInsets.None)
		expect(edge.ResetOnSpawn).toBe(false)
		-- Under every other in-match gui: the kill feed (4) and the streak and shield chips (5) stay clear of the red.
		expect(edge.DisplayOrder).toBeLessThan(3)
	end)

	it("puts the round pill top-centre, the owned cards top-left and HP bottom-left", function()
		expect(hud.pill.AnchorPoint).toEqual(Vector2.new(0.5, 0))
		expect(hud.pill.Position.X.Scale).toBe(0.5)
		expect(hud.pill.Position.Y.Scale).toBe(0)
		expect(hud.fan.AnchorPoint).toEqual(Vector2.new(0, 0))
		expect(hud.fan.Position.X.Scale).toBe(0)
		expect(hud.fan.Position.Y.Scale).toBe(0)
		expect(hud.vitals.AnchorPoint).toEqual(Vector2.new(0, 1))
		expect(hud.vitals.Position.X.Scale).toBe(0)
		expect(hud.vitals.Position.Y.Scale).toBe(1)
	end)

	it("on touch moves HP top-left under the owned cards, out of the thumbstick's way", function()
		Hud.setTouch(hud, true)
		expect(hud.vitals.AnchorPoint).toEqual(Vector2.new(0, 0))
		expect(hud.vitals.Position.Y.Scale).toBe(0)
		expect(hud.vitals.Position.Y.Offset >= HudModel.Sizes.Margin + HudModel.Sizes.Fan.Y).toBe(true)
		Hud.setTouch(hud, false)
		expect(hud.vitals.AnchorPoint).toEqual(Vector2.new(0, 1))
	end)

	it("draws HP with no panel behind it and no ammo count (that is #82's weapon strip)", function()
		expect(hud.vitals.BackgroundTransparency).toBe(1)
		expect(hud.root:FindFirstChild("Ammo", true)).toBeNil()
	end)

	it("keeps the card pop hidden until a card is played", function()
		expect(hud.pop.Visible).toBe(false)
	end)

	it("has nothing that takes a tap, so the thumbstick and camera drag work everywhere", function()
		for _, gui in { hud.gui, hud.edgeGui } do
			for _, d in gui:GetDescendants() do
				if d:IsA("GuiObject") then
					expect(d.Active).toBe(false)
					expect(d:IsA("GuiButton")).toBe(false)
				end
			end
		end
	end)

	it("scales the HUD's contents but keeps its root exactly the safe area on every screen", function()
		-- A UIScale also scales the object it sits on, from that object's anchor: the root is counter-sized so
		-- root size x scale stays the whole safe area (otherwise the HUD only lines up at a 720 px short side).
		for _, screen in { Vector2.new(667, 375), Vector2.new(1280, 720), Vector2.new(1920, 1080) } do
			Hud.applyScale(hud, screen)
			local s = hud.scale.Scale
			expect(hud.scale.Parent).toBe(hud.root)
			expect(hud.root.AnchorPoint).toEqual(Vector2.zero)
			expect(hud.root.Position).toEqual(UDim2.fromScale(0, 0))
			expect(hud.root.Size.X.Scale * s).toBeCloseTo(1, 4)
			expect(hud.root.Size.Y.Scale * s).toBeCloseTo(1, 4)
			expect(hud.root.Size.X.Offset).toBe(0)
			expect(hud.root.Size.Y.Offset).toBe(0)
		end
	end)

	it("scales the whole HUD for the screen through one UIScale", function()
		Hud.applyScale(hud, Vector2.new(667, 375))
		expect(hud.scale.Scale).toBeCloseTo(HudModel.MIN_SCALE, 4) -- UIScale stores 32-bit floats
		Hud.applyScale(hud, Vector2.new(1920, 1080))
		expect(hud.scale.Scale).toBeCloseTo(HudModel.MAX_SCALE, 4)
	end)

	it("draws the card pop where HudModel.popBox puts it on every screen", function()
		for _, safe in { Vector2.new(568, 262), Vector2.new(705, 280), Vector2.new(1280, 662) } do
			Hud.applyScale(hud, safe)
			local s, box = hud.scale.Scale, HudModel.popBox(safe)
			local size, position = hud.pop.Size, hud.pop.Position
			local function near(drawn: number, wanted: number)
				expect(math.abs(drawn - wanted)).toBeLessThan(1) -- offsets are whole design px
			end
			near(size.X.Offset * s, box.Width)
			near(size.Y.Offset * s, box.Height)
			near(position.X.Offset * s, box.Min.X)
			near((position.Y.Offset - size.Y.Offset / 2) * s, box.Min.Y)
		end
	end)
end)

describe("Hud round timer on a very short phone", function()
	local SHORT = Vector2.new(568, 262) -- 568 x 320 under Roblox's top bar (58 px): its middle is 102 px down
	local RING = 2 -- a face's ink ring, outside its size

	-- A piece's middle and size, in design px from the pill's top middle.
	local function at(piece: GuiObject): (Vector2, Vector2)
		local size = Vector2.new(piece.Size.X.Scale * HudModel.Sizes.Pill.X + piece.Size.X.Offset, piece.Size.Y.Offset)
		local x = (piece.Position.X.Scale - 0.5) * HudModel.Sizes.Pill.X + piece.Position.X.Offset
		local y = piece.Position.Y.Scale * HudModel.Sizes.Pill.Y + piece.Position.Y.Offset
		return Vector2.new(x, y) + (Vector2.new(0.5, 0.5) - piece.AnchorPoint) * size, size
	end

	local function part(name: string): GuiObject
		return hud.pill:FindFirstChild(name) :: GuiObject
	end

	-- How far down the faces reach, in px from the safe area's top, and where the crosshair's upper tick starts.
	local function facesAndCrosshair(safe: Vector2, middle: number): (number, number)
		Hud.applyScale(hud, safe, middle)
		local row = at(part("Players"))
		local bottom = HudModel.Sizes.Margin + row.Y + hud.faces[1].Size.Y.Offset / 2 + RING
		local gui = Crosshair.build()
		local mark = gui:FindFirstChild("Mark") :: Frame
		local ink = mark:FindFirstChildWhichIsA("UIStroke", true) :: UIStroke
		local top = middle - mark.Size.Y.Offset / 2 - ink.Thickness
		gui:Destroy()
		return bottom * hud.scale.Scale, top
	end

	it("keeps the faces 8 px above the crosshair, on every phone", function()
		for _, screen in
			{
				{ safe = SHORT, middle = 102 },
				{ safe = Vector2.new(705, 280), middle = 122 },
				{ safe = Vector2.new(667, 317), middle = 129.5 },
			}
		do
			local faces, crosshair = facesAndCrosshair(screen.safe, screen.middle)
			expect(crosshair - faces).toBeGreaterThanOrEqual(8)
		end
	end)

	it("puts the stars and every face of a full round on one line, side by side, inside the pill", function()
		Hud.applyScale(hud, SHORT, 102)
		local stars, starsSize = at(part("Wins"))
		local row = at(part("Players"))
		local list = part("Players"):FindFirstChildOfClass("UIListLayout") :: UIListLayout
		local face = hud.faces[1].Size.X.Offset
		local half = (#hud.faces * face + (#hud.faces - 1) * list.Padding.Offset) / 2 + RING
		local edge = HudModel.Sizes.Pill.X / 2 -- the health bar and the kill feed start past it
		expect(row.Y - stars.Y).toBe(3) -- the font draws a star 3 px low in its line
		expect(row.X - half).toBeGreaterThanOrEqual(-edge)
		expect(row.X + half).toBeLessThanOrEqual(stars.X - starsSize.X / 2)
		expect(stars.X + starsSize.X / 2).toBeLessThanOrEqual(edge)
	end)

	it("keeps the win stars out from under the draft's cards, which end left of the middle", function()
		Hud.applyScale(hud, SHORT, 102)
		local stars, starsSize = at(part("Wins"))
		local starsLeft = SHORT.X / 2 + (stars.X - starsSize.X / 2) * hud.scale.Scale
		for cards = 3, 4 do
			local card, gap, _, _, left = DraftModel.place(cards, SHORT)
			expect(starsLeft).toBeGreaterThanOrEqual(left + cards * card.X + (cards - 1) * gap)
		end
	end)

	it("leaves 3 px of air between the faces and the clock's shadow", function()
		Hud.applyScale(hud, SHORT, 102)
		local timer = part("Timer")
		local tilted = timer.Size.X.Offset / 2 * math.sin(math.rad(math.abs(timer.Rotation)))
		local bottom = timer.Position.Y.Offset + timer.Size.Y.Offset + UiKit.SHADOW.Y + tilted
		local top = at(part("Players")).Y - hud.faces[1].Size.Y.Offset / 2 - RING
		expect((top - bottom) * hud.scale.Scale).toBeGreaterThanOrEqual(3)
	end)

	it("keeps the clock's digits as far down as on a bigger screen, clear of the round ribbon", function()
		local function middle(): number
			local timer = part("Timer")
			return timer.Position.Y.Offset + timer.Size.Y.Offset / 2 + hud.clock.Position.Y.Offset
		end
		Hud.applyScale(hud, Vector2.new(705, 280), 122)
		local bigger = middle()
		Hud.applyScale(hud, SHORT, 102)
		expect(math.abs(middle() - bigger)).toBeLessThan(1)
	end)

	it("puts the storm tag beside the round ribbon, 3 px off its shadow, inside the pill", function()
		Hud.applyScale(hud, SHORT, 102)
		local storm, stormSize = at(part("Storm"))
		local ribbon, ribbonSize = at(part("RoundTag"))
		expect(storm.Y).toBe(ribbon.Y)
		local gap = storm.X - stormSize.X / 2 - (ribbon.X + ribbonSize.X / 2 + UiKit.SHADOW.X)
		expect(gap * hud.scale.Scale).toBeGreaterThanOrEqual(3)
		expect(storm.X + stormSize.X / 2).toBeLessThanOrEqual(HudModel.Sizes.Pill.X / 2)
	end)

	it("leaves a Galaxy A06, an iPad and a PC as they were, also after a short screen", function()
		for _, screen in
			{
				{ safe = Vector2.new(705, 280), middle = 122 },
				{ safe = Vector2.new(1024, 710), middle = 326 },
				{ safe = Vector2.new(1920, 1022), middle = 482 },
			}
		do
			Hud.applyScale(hud, SHORT, 102)
			Hud.applyScale(hud, screen.safe, screen.middle)
			expect(part("Timer").Size).toEqual(UDim2.fromOffset(150, 58))
			expect(part("Timer").Rotation).toBe(-3)
			expect(hud.clock.Position).toEqual(UDim2.new())
			expect((at(part("Players")))).toEqual(Vector2.new(0, 108))
			expect((at(part("Wins")))).toEqual(Vector2.new(-38, 76))
			expect((at(part("Storm")))).toEqual(Vector2.new(64, 76))
			expect(hud.faces[1].Size).toEqual(UDim2.fromOffset(28, 28))
		end
	end)
end)

describe("Hud setters", function()
	it("shows the round and the countdown", function()
		Hud.setRound(hud, 3)
		expect(hud.round.Text).toBe(HudModel.roundText(3))
		Hud.setClock(hud, 44.2)
		expect(hud.clock.Text).toBe("0:45")
	end)

	it("counts down to the storm, then warns in the danger colour once it shrinks", function()
		Hud.setStorm(hud, 12)
		expect(hud.storm.Visible).toBe(true)
		expect(hud.storm.Text).toBe("STORM 0:12")
		expect(hud.storm.TextColor3).toEqual(UiStyle.Colors.Text)
		Hud.setStorm(hud, 0)
		expect(hud.storm.Text).toBe("STORM!")
		expect(hud.storm.TextColor3).toEqual(UiStyle.Colors.Danger)
		Hud.setStorm(hud, nil)
		expect(hud.storm.Visible).toBe(false)
	end)

	it("shows a face per round player under the timer, greyed once they're knocked out", function()
		Hud.setRoster(hud, { { id = 11, out = false }, { id = 12, out = true } })
		local faces = {}
		for _, face in hud.faces do
			if face.Visible then
				table.insert(faces, face)
			end
		end
		expect(#faces).toBe(2)
		expect(faces[1].Image).toBe("rbxthumb://type=AvatarHeadShot&id=11&w=48&h=48")
		-- greyed by colour, not transparency: CardIcons fades the whole pill by transparency and restores it
		expect(faces[1].ImageColor3).toEqual(Color3.new(1, 1, 1))
		expect(faces[2].ImageColor3).never.toEqual(Color3.new(1, 1, 1))
		expect(faces[2]:IsDescendantOf(hud.pill)).toBe(true) -- inside the pill, so the card icons fade it too
		Hud.setRoster(hud, { { id = -4, out = false } })
		expect(string.sub(faces[1].Image, 1, 13)).toBe("rbxassetid://") -- a bot has no avatar: the robot
		Hud.setRoster(hud, {})
		for _, face in hud.faces do
			expect(face.Visible).toBe(false)
		end
	end)

	it("says WAITING with the player count instead of a frozen 0:00, then goes back to the round", function()
		Hud.setRound(hud, 3)
		Hud.setWaiting(hud, "1/2")
		expect(hud.round.Text).toBe("WAITING")
		expect(hud.clock.Text).toBe("1/2")
		Hud.setWaiting(hud, nil)
		expect(hud.round.Text).toBe(HudModel.roundText(3))
		Hud.setClock(hud, 75)
		expect(hud.clock.Text).toBe("1:15")
	end)

	it("fills one star per round win in HUD yellow", function()
		Hud.setWins(hud, 2)
		local filled = 0
		for _, pip in hud.winPips do
			if pip.TextColor3 == UiStyle.Colors.Action then
				filled += 1
			end
		end
		expect(filled).toBe(2)
	end)

	it(
		"shows HP as a number on a bar that slides from green to red, with the empty part in ink at any health",
		function()
			local track = hud.hpFill.Parent :: Frame
			Hud.setHealth(hud, 100, 100)
			expect(hud.hp.Text).toBe("100")
			expect(hud.hp:IsDescendantOf(track)).toBe(true)
			expect(hud.hpFill.Size.X.Scale).toBe(1)
			expect(track.BackgroundColor3).toEqual(UiStyle.Colors.Ink)
			local color = hud.hpFill:FindFirstChildWhichIsA("UIGradient", true) :: UIGradient
			local full = color.Color
			Hud.setHealth(hud, 20, 100)
			expect(hud.hp.Text).toBe("20")
			expect(hud.hpFill.Size.X.Scale).toBeCloseTo(0.2, 4)
			expect(track.BackgroundColor3).toEqual(UiStyle.Colors.Ink)
			expect(color.Color).never.toEqual(full)
		end
	)

	it("moves the heart and number with the end of the fill, and empties the bar at 0", function()
		local heart = hud.hpTag:FindFirstChild("Heart") :: ImageLabel
		Hud.setHealth(hud, 100, 100)
		expect(hud.hpTag.Position.X.Offset).toBe(HudModel.hpRight(1, hud.hpTrack))
		Hud.setHealth(hud, 60, 100)
		expect(hud.hpTag.Position.X.Offset).toBe(HudModel.hpRight(0.6, hud.hpTrack))
		Hud.setHealth(hud, 20, 100)
		expect(hud.hpTag.Position.X.Offset).toBe(HudModel.hpRight(0.2, hud.hpTrack))
		expect(hud.hpFill.Visible).toBe(true)
		expect(heart.Visible).toBe(true)
		Hud.setHealth(hud, 0, 100)
		expect(hud.hpFill.Visible).toBe(false)
		expect(heart.Visible).toBe(false)
		expect(hud.hp.Text).toBe("0")
	end)

	it("cuts one full-length pill for the fill and the damage chunk, so nothing pokes out at low health", function()
		for _, window in { hud.hpFill, hud.hpChip } do
			expect(window.ClipsDescendants).toBe(true)
			local face = window:FindFirstChild("Face") :: Frame
			for _, health in { 100, 5, 1 } do
				Hud.setHealth(hud, health, 100)
				expect(face.Size.X.Offset).toBe(hud.hpTrack)
			end
		end
	end)

	it("shortens the bar on a narrow phone and keeps the number on the end of the fill", function()
		Hud.setHealth(hud, 60, 100) -- not 90: that lands on half a pixel, and Scale is a 32-bit float
		Hud.applyScale(hud, Vector2.new(568, 320))
		expect(hud.vitals.Size.X.Offset).toBe(HudModel.vitalsWidth(Vector2.new(568, 320)))
		expect(hud.vitals.Size.X.Offset < HudModel.Sizes.Vitals.X).toBe(true)
		expect(hud.hpTag.Position.X.Offset).toBe(HudModel.hpRight(0.6, hud.hpTrack))
		Hud.applyScale(hud, Vector2.new(1280, 720))
		expect(hud.vitals.Size.X.Offset).toBe(HudModel.Sizes.Vitals.X)
	end)

	it("keeps the bar still under Reduced Motion: no burst, no jolt, no heartbeat", function()
		Hud.setHealth(hud, 100, 100)
		Hud.setHealth(hud, 10, 100)
		expect(hud.hpBurst.Visible).toBe(false)
		expect(hud.hpJolt.Scale).toBe(1)
		expect(hud.heartBeat).toBeNil()
	end)

	it("keeps the damage chunk in step with the bar under Reduced Motion", function()
		Hud.setHealth(hud, 100, 100)
		Hud.setHealth(hud, 40, 100)
		expect(hud.hpChip.Size.X.Scale).toBeCloseTo(0.4, 4)
		Hud.setHealth(hud, 90, 100)
		expect(hud.hpChip.Size.X.Scale).toBeCloseTo(0.9, 4)
	end)

	it("adds owned cards to the fan, laid out by HudModel.fan", function()
		Hud.addCard(hud, { name = "Zoomies", tier = "Common" })
		Hud.addCard(hud, { name = "Moon Shoes", tier = "Common" })
		Hud.addCard(hud, { name = "Fast Hands", tier = "Rare" })
		expect(count(hud.fan, "Frame")).toBe(3)
		local slots = HudModel.fan(3)
		local third = hud.fanCards[3]
		expect(third.Rotation).toBe(slots[3].rotation)
		expect(third.Position.X.Offset).toBe(slots[3].x)
	end)

	it("draws the card's picture in the hand and on the popped card", function()
		local function shown(card: Instance): ImageLabel
			return (card :: any).ArtWindow.Art
		end
		Hud.addCard(hud, { name = "Zoomies", tier = "Common" }, "Zoomies")
		Hud.popCard(hud, { name = "Moon Shoes", tier = "Common" }, "MoonShoes")
		local function check(label: ImageLabel, cardId: string)
			local picture = assert(CardArt.picture(cardId, Cards.get(cardId)), cardId)
			expect(label.Image).toBe(picture.image)
			expect(label.ImageRectOffset).toEqual(picture.offset)
		end
		check(shown(hud.fanCards[1]), "Zoomies")
		check(shown(hud.pop:FindFirstChildOfClass("Frame") :: Frame), "MoonShoes")
	end)

	it("clears the fan for a new match", function()
		Hud.addCard(hud, { name = "Zoomies", tier = "Common" })
		Hud.clearCards(hud)
		expect(count(hud.fan, "Frame")).toBe(0)
	end)

	it("pops one big card beside the crosshair, then hides it", function()
		Hud.popCard(hud, { name = "Sauce Trail", tier = "Rare" })
		expect(hud.pop.Visible).toBe(true)
		expect(count(hud.pop, "Frame")).toBe(1)
		Hud.hidePop(hud)
		expect(hud.pop.Visible).toBe(false)
		Hud.popCard(hud, { name = "Butter Fingers", tier = "Rare" })
		expect(count(hud.pop, "Frame")).toBe(1) -- a new pop replaces the old card
	end)

	-- The four sides of the glow. A side at BackgroundTransparency 1 is not drawn at all.
	local function glow(): { Frame }
		local sides = {}
		for _, side in hud.warning:GetChildren() do
			table.insert(sides, side :: Frame)
		end
		return sides
	end

	local function allAt(transparency: number): boolean
		for _, side in glow() do
			if side.BackgroundTransparency ~= transparency then
				return false
			end
		end
		return true
	end

	-- Waits for the fade by its result: frames in a test run can take longer than the whole fade.
	local function settlesAt(transparency: number): boolean
		local start = os.clock()
		while not allAt(transparency) and os.clock() - start < Hud.GLOW_SECONDS + 3 do
			task.wait()
		end
		return allAt(transparency)
	end

	it("fades a red glow in while you stand in the storm and out again after", function()
		expect(#glow()).toBe(4)
		expect(allAt(1)).toBe(true)
		Hud.setStormWarning(hud, true)
		expect(allAt(1)).toBe(true) -- starts clear: no sudden red
		expect(Hud.GLOW_SECONDS).toBeGreaterThan(0.2)
		expect(settlesAt(0)).toBe(true)
		Hud.setStormWarning(hud, false)
		expect(allAt(0)).toBe(true)
		expect(settlesAt(1)).toBe(true)
	end)

	it("starts no new fade when the storm warning is set again every frame", function()
		Hud.setStormWarning(hud, true)
		expect(settlesAt(0)).toBe(true)
		task.wait(0.1) -- past the fade's own last step
		for _, side in glow() do
			side.BackgroundTransparency = 0.5 -- a new fade would move it
		end
		Hud.setStormWarning(hud, true)
		task.wait(Hud.GLOW_SECONDS + 0.2)
		expect(allAt(0.5)).toBe(true)
	end)

	it("keeps the storm glow soft: strongest at the glass, never solid, gone well before the middle", function()
		local touched = {}
		for _, side in glow() do
			expect(side.BackgroundColor3).toEqual(Hud.STORM_RED)
			local fade = side:FindFirstChildOfClass("UIGradient")
			assert(fade, `{side.Name} has no UIGradient`)
			local last = 0.5 -- each side at least half see-through at the glass (two meet in a corner)
			for _, key in fade.Transparency.Keypoints do
				expect(key.Value).toBeGreaterThanOrEqual(last)
				last = key.Value
			end
			expect(last).toBe(1)
			-- Which edge of the screen it lies on, and that the gradient starts there.
			local at, size = side.Position, side.Size
			expect(math.min(size.X.Scale, size.Y.Scale)).toBeLessThan(0.3)
			expect(math.max(size.X.Scale, size.Y.Scale)).toBe(1)
			local edge = if size.X.Scale == 1
				then (if at.Y.Scale == 0 then 90 else -90)
				else (if at.X.Scale == 0 then 0 else 180)
			expect(fade.Rotation).toBe(edge)
			expect(at.X.Scale).toBeCloseTo(if edge == 180 then 1 - size.X.Scale else 0, 4)
			expect(at.Y.Scale).toBeCloseTo(if edge == -90 then 1 - size.Y.Scale else 0, 4)
			touched[edge] = true
		end
		for _, edge in { 0, 90, 180, -90 } do
			expect(touched[edge]).toBe(true)
		end
	end)

	it("never holds more cards in the fan than a match can deal", function()
		for i = 1, HudModel.FAN_MAX_CARDS + 5 do
			Hud.addCard(hud, { name = `C{i}`, tier = "Common" })
		end
		expect(#hud.fanCards).toBe(HudModel.FAN_MAX_CARDS)
		expect(count(hud.fan, "Frame")).toBe(HudModel.FAN_MAX_CARDS)
	end)

	it("keeps every word on the popped card at least the phone minimum after the smallest scale", function()
		Hud.popCard(hud, { name = "Moon Shoes", tier = "Epic", effect = "Jump higher" })
		local card = hud.pop:FindFirstChildOfClass("Frame")
		assert(card, "no popped card")
		local checked = 0
		local height = HudModel.popBox(Vector2.new(568, 262)).Height -- as drawn on the smallest phone
		for _, d in card:GetDescendants() do
			if d:IsA("TextLabel") then
				local drawn = d.Size.Y.Scale * height -- the card fills the pop box
				if drawn < UiStyle.MinText then
					error(`{d.Name} is {drawn} px tall on the smallest phone`)
				end
				checked += 1
			end
		end
		expect(checked >= 3).toBe(true)
	end)

	it("pops a Curse as the green card it was thrown as, with room for its words on the smallest phone", function()
		local height = HudModel.popBox(Vector2.new(568, 262)).Height
		for _, cardId in { "ButterFingers", "SauceTrail", "MelonHead" } do
			Hud.popCard(hud, HudModel.cardInfo(cardId, Cards.get(cardId), 1), cardId)
			local card = hud.pop:FindFirstChildOfClass("Frame") :: Frame
			expect((card:FindFirstChild("Rim") :: ImageLabel).ImageColor3).toBe(UiStyle.Colors.Curse)
			local banner = card:FindFirstChild("Banner") :: ImageLabel
			local name = banner:FindFirstChild("Name") :: TextLabel
			local effect = card:FindFirstChild("Effect") :: TextLabel
			expect(banner.Size.Y.Scale * name.Size.Y.Scale * height).toBeGreaterThanOrEqual(UiStyle.MinText)
			expect(effect.Size.Y.Scale * height).toBeGreaterThanOrEqual(2 * UiStyle.MinText)
		end
	end)
end)

describe("Hud motion (Reduced Motion off)", function()
	local test = sideBySide()
	local huds: { Hud.Hud } = {}

	local function movingHud(): Hud.Hud
		local moving = Hud.new(Instance.new("Folder"), { memeMode = true, reducedMotion = false })
		table.insert(huds, moving)
		return moving
	end

	afterEach(function()
		local built = huds
		huds = {} -- first, so a HUD that can't be destroyed fails one test (the group's first), not all that follow
		for _, moving in built do
			Hud.destroy(moving)
		end
	end)

	test("pops the card in from smaller, spins a Brainrot rainbow, then hides it after about a second", function()
		local moving = movingHud()
		Hud.popCard(moving, { name = "Brainrot", tier = "Mythic" })
		expect(moving.pop.Visible).toBe(true)
		expect(moving.popScale.Scale < 1).toBe(true) -- starts small and tweens up
		expect(moving.popSpin).never.toBeNil()
		task.wait(HudModel.POP_SECONDS + Hud.POP_OUT_SECONDS + 0.3)
		expect(moving.pop.Visible).toBe(false)
		expect(moving.popSpin).toBeNil()
	end)

	test("keeps a newer pop when an older one times out", function()
		local moving = movingHud()
		Hud.popCard(moving, { name = "First", tier = "Common" })
		task.wait(HudModel.POP_SECONDS * 0.6)
		Hud.popCard(moving, { name = "Second", tier = "Common" })
		task.wait(HudModel.POP_SECONDS * 0.6)
		expect(moving.pop.Visible).toBe(true) -- the first pop's timer must not hide the second
	end)

	test("leaves a white damage chunk behind a hit that catches up, and snaps it on a heal", function()
		local moving = movingHud()
		Hud.setHealth(moving, 100, 100)
		Hud.setHealth(moving, 40, 100)
		expect(moving.hpFill.Size.X.Scale).toBeCloseTo(0.4, 4)
		expect(moving.hpChip.Size.X.Scale).toBeCloseTo(1, 4) -- still showing what was lost
		task.wait(Hud.CHIP_SECONDS + 0.2)
		expect(moving.hpChip.Size.X.Scale).toBeCloseTo(0.4, 2)
		Hud.setHealth(moving, 80, 100)
		expect(moving.hpChip.Size.X.Scale).toBeCloseTo(0.8, 4)
	end)

	test("bursts and jolts on a hit, but only once while hits keep coming", function()
		local moving = movingHud()
		Hud.setHealth(moving, 100, 100)
		expect(moving.hpBurst.Visible).toBe(false)
		Hud.setHealth(moving, 80, 100)
		expect(moving.hpBurst.Visible).toBe(true)
		expect(moving.hpJolt.Scale > 1).toBe(true)
		task.wait(0.32)
		expect(moving.hpBurst.Visible).toBe(false)
		expect(moving.hpJolt.Scale).toBeCloseTo(1, 3)
		Hud.setHealth(moving, 60, 100) -- the chunk is still sliding: part of the same burst of fire
		expect(moving.hpBurst.Visible).toBe(false)
		task.wait(0.5)
		Hud.setHealth(moving, 100, 100) -- a heal is no hit
		expect(moving.hpBurst.Visible).toBe(false)
	end)

	test("doesn't burst when only the maximum went up, or when too little was lost to fit the star", function()
		local moving = movingHud()
		Hud.setHealth(moving, 80, 100)
		task.wait(0.8) -- the chunk has caught up
		moving.hpBurst.Visible = false
		Hud.setHealth(moving, 80, 130)
		expect(moving.hpBurst.Visible).toBe(false)
		expect(moving.hpJolt.Scale).toBeCloseTo(1, 3)
		task.wait(0.8)
		Hud.setHealth(moving, 76, 130)
		expect(moving.hpBurst.Visible).toBe(false)
		expect(moving.hpJolt.Scale > 1).toBe(true) -- the number still pops
	end)

	test("bursts past the end of the fill, and past the heart and number when they sit there", function()
		local moving = movingHud()
		Hud.setHealth(moving, 100, 100)
		Hud.setHealth(moving, 60, 100)
		expect(moving.hpBurst.Position.X.Offset > 0.6 * moving.hpTrack).toBe(true)
		Hud.setHealth(moving, 100, 100)
		Hud.setHealth(moving, 20, 100)
		expect(moving.hpBurst.Position.X.Offset > HudModel.hpRight(0.2, moving.hpTrack)).toBe(true)
	end)

	test("lets a new burst finish when it takes over from an old one", function()
		local moving = movingHud()
		Hud.setHealth(moving, 100, 100)
		Hud.setHealth(moving, 80, 100)
		Hud.setHealth(moving, 100, 100) -- healed at once: the chunk is back, the first star still shrinking
		Hud.setHealth(moving, 80, 100)
		task.wait()
		expect(moving.hpBurst.Visible).toBe(true)
	end)

	test("beats the heart while health is low, and stops on a heal, at 0 and with Reduced Motion", function()
		local moving = movingHud()
		Hud.setHealth(moving, 100, 100)
		expect(moving.heartBeat).toBeNil()
		Hud.setHealth(moving, 25, 100)
		expect(moving.heartBeat).never.toBeNil()
		Hud.setHealth(moving, 80, 100)
		expect(moving.heartBeat).toBeNil()
		Hud.setHealth(moving, 25, 100)
		Hud.setHealth(moving, 0, 100)
		expect(moving.heartBeat).toBeNil()
		Hud.setHealth(moving, 25, 100)
		Hud.setReducedMotion(moving, true)
		expect(moving.heartBeat).toBeNil()
	end)

	test("keeps the damage chunk sliding under steady fire instead of holding on every hit", function()
		local moving = movingHud()
		Hud.setHealth(moving, 100, 100)
		Hud.setHealth(moving, 60, 100)
		task.wait(0.2) -- still in the first hit's hold
		Hud.setHealth(moving, 30, 100) -- a second hit: the chunk follows at once, no new hold
		task.wait(0.45)
		expect(moving.hpChip.Size.X.Scale).toBeCloseTo(0.3, 2)
		task.wait(0.3) -- caught up and stopped: the next hit gets the hold again
		Hud.setHealth(moving, 10, 100)
		task.wait(0.15)
		expect(moving.hpChip.Size.X.Scale).toBeCloseTo(0.3, 2)
	end)

	test("stops the rainbow and the pop scaling when Reduced Motion is switched on mid-match", function()
		local moving = movingHud()
		Hud.popCard(moving, { name = "Brainrot", tier = "Mythic" })
		Hud.setHealth(moving, 100, 100)
		Hud.setHealth(moving, 50, 100) -- the damage chunk is mid-slide
		Hud.setReducedMotion(moving, true)
		expect(moving.hpChip.Size.X.Scale).toBeCloseTo(0.5, 4)
		expect(moving.chipTween).toBeNil()
		expect(moving.popSpin).toBeNil()
		expect(moving.popScale.Scale).toBe(1)
		expect(moving.options.reducedMotion).toBe(true)
	end)
end)
