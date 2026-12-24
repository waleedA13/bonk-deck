--!strict
-- The HUD shell (#7): where each piece sits (phone safe areas first) and what each setter shows.
-- How it looks is checked by eye in Studio on PC and in the phone emulator (PR checklist).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local CalloutRules = require(StarterPlayer.StarterPlayerScripts.Client.ui.Callouts.CalloutRules)
local CardArt = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardIcons.CardArt)
local Hud = require(StarterPlayer.StarterPlayerScripts.Client.ui.Hud)
local HudModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.HudModel)
local StormMath = require(StarterPlayer.StarterPlayerScripts.Client.vfx.StormMath)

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
	end)

	it("draws the storm arrow in front of the HUD, the weapon strip and the touch buttons, under the rest", function()
		local layer = hud.warningArrow:FindFirstAncestorOfClass("ScreenGui") :: ScreenGui
		expect(layer).never.toBeNil()
		expect(layer.Name).toBe("StormArrow") -- MenuController hides it by this name
		expect(layer.Parent).toBe(holder)
		expect(layer.DisplayOrder).toBeGreaterThan(hud.gui.DisplayOrder) -- the strip and the buttons share the HUD's
		-- The pop-up lines share its spot on a short phone, and people with the sound off read them. The map vote, the
		-- draft and the menus are higher still.
		expect(layer.DisplayOrder).toBeLessThan(CalloutRules.layer("Knockout"))
		expect(layer.ScreenInsets).toBe(Enum.ScreenInsets.None)
		expect(layer.ResetOnSpawn).toBe(false)
		expect(hud.edgeGui.DisplayOrder).toBeLessThan(hud.gui.DisplayOrder) -- the red band stays behind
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

	it("keeps the middle of the screen clear: the card pop sits beside the crosshair, not on it", function()
		expect(hud.pop.Position.X.Scale).toBe(0.5)
		expect(hud.pop.Position.X.Offset > 0).toBe(true)
		expect(hud.pop.AnchorPoint.X).toBe(0)
		expect(hud.pop.Visible).toBe(false)
	end)

	it("has nothing that takes a tap, so the thumbstick and camera drag work everywhere", function()
		for _, gui in holder:GetChildren() do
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

	it("shows HP as a number and a green bar, turning danger red-orange when low", function()
		Hud.setHealth(hud, 100, 100)
		expect(hud.hp.Text).toBe("100")
		expect(hud.hp:IsDescendantOf(hud.hpFill.Parent :: Instance)).toBe(true) -- the number sits inside the bar
		expect(hud.hpFill.Size.X.Scale).toBe(1)
		expect(hud.hpFill.BackgroundColor3).toEqual(Hud.HEALTH_COLOR)
		Hud.setHealth(hud, 20, 100)
		expect(hud.hp.Text).toBe("20")
		expect(hud.hpFill.Size.X.Scale).toBeCloseTo(0.2, 4)
		expect(hud.hpFill.BackgroundColor3).toEqual(UiStyle.Colors.Danger)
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

	it("shows the off-screen storm warning at the given edge point, pointing the given way", function()
		Hud.setStormWarning(hud, true, Vector2.new(40, 300), 180)
		expect(hud.warning.Visible).toBe(true)
		expect(hud.warningArrow.Position).toEqual(UDim2.fromOffset(40, 300))
		expect(hud.warningArrow.Rotation).toBe(180)
		expect(hud.warningArrow:IsA("TextLabel")).toBe(false) -- drawn, never a typed ">"
		Hud.setStormWarning(hud, false, nil, nil)
		expect(hud.warning.Visible).toBe(false)
		expect(hud.warningArrow.Visible).toBe(false)
	end)

	it("takes the arrow away with the warning, even when told where it was", function()
		Hud.setStormWarning(hud, true, Vector2.new(40, 300), 180)
		Hud.setStormWarning(hud, false, Vector2.new(40, 300), 180)
		expect(hud.warningArrow.Visible).toBe(false)
	end)

	it("reads the arrow's room off the drawn HUD, in the arrow layer's own pixels", function()
		-- A Galaxy A06: the whole-screen layer starts 47 px left of and 58 px above the HUD's safe area.
		local function drawn(x: number, y: number, width: number, height: number): any
			return { AbsolutePosition = Vector2.new(x, y), AbsoluteSize = Vector2.new(width, height) }
		end
		local fake: any =
			{ arrowGui = drawn(-47, -58, 799, 359), root = drawn(0, 0, 705, 280), vitals = drawn(6, 69, 225, 31.5) }
		local room = Hud.arrowRoom(fake, 92)
		expect(room.bar).toEqual(Rect.new(53, 127, 278, 158.5))
		expect(room.floor).toBe(263 - StormMath.ARROW_REACH) -- the strip's top edge there is at 263
	end)

	it("knows how far the drawn arrow reaches from its middle, turned any way", function()
		local reach = 0
		for _, bar in hud.warningArrow:GetChildren() do
			if bar:IsA("Frame") then
				local half = Vector2.new(bar.Size.X.Scale, bar.Size.Y.Scale) / 2 -- a bar with round ends
				local along = math.rad(bar.Rotation)
				local tip = Vector2.new(math.cos(along), math.sin(along)) * (half.X - half.Y)
				local middle = Vector2.new(bar.Position.X.Scale - 0.5, bar.Position.Y.Scale - 0.5)
				reach = math.max(reach, (middle + tip).Magnitude + half.Y, (middle - tip).Magnitude + half.Y)
			end
		end
		reach *= hud.warningArrow.Size.X.Offset
		expect(reach).toBeGreaterThan(30)
		expect(reach).toBeLessThanOrEqual(StormMath.ARROW_REACH)
	end)

	it("keeps the band but drops the arrow when the safe zone is on screen (nothing to point at)", function()
		Hud.setStormWarning(hud, true, Vector2.new(40, 300), 180)
		expect(hud.warningArrow.Visible).toBe(true)
		Hud.setStormWarning(hud, true, nil, nil)
		expect(hud.warning.Visible).toBe(true)
		expect(hud.warningArrow.Visible).toBe(false)
	end)

	it("draws the storm warning band inside the screen edge, not half off it", function()
		local band = hud.warning:FindFirstChildOfClass("UIStroke")
		assert(band, "warning has no UIStroke")
		expect(band.BorderStrokePosition).toBe(Enum.BorderStrokePosition.Inner)
		expect(band.Color).toEqual(UiStyle.Colors.Danger)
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
		for _, d in card:GetDescendants() do
			if d:IsA("TextLabel") then
				-- The card fills the pop box, so a label's design height is its Y scale x the pop height.
				local drawn = d.Size.Y.Scale * HudModel.Sizes.Pop.Y * HudModel.MIN_SCALE
				if drawn < UiStyle.MinText then
					error(`{d.Name} is {drawn} px tall on the smallest phone`)
				end
				checked += 1
			end
		end
		expect(checked >= 3).toBe(true)
	end)
end)

describe("Hud motion (Reduced Motion off)", function()
	local moving: Hud.Hud
	local movingHolder: Folder

	beforeEach(function()
		movingHolder = Instance.new("Folder")
		moving = Hud.new(movingHolder, { memeMode = true, reducedMotion = false })
	end)

	afterEach(function()
		Hud.destroy(moving)
		movingHolder:Destroy()
	end)

	it("pops the card in from smaller, spins a Brainrot rainbow, then hides it after about a second", function()
		Hud.popCard(moving, { name = "Brainrot", tier = "Mythic" })
		expect(moving.pop.Visible).toBe(true)
		expect(moving.popScale.Scale < 1).toBe(true) -- starts small and tweens up
		expect(moving.popSpin).never.toBeNil()
		task.wait(HudModel.POP_SECONDS + Hud.POP_OUT_SECONDS + 0.3)
		expect(moving.pop.Visible).toBe(false)
		expect(moving.popSpin).toBeNil()
	end)

	it("keeps a newer pop when an older one times out", function()
		Hud.popCard(moving, { name = "First", tier = "Common" })
		task.wait(HudModel.POP_SECONDS * 0.6)
		Hud.popCard(moving, { name = "Second", tier = "Common" })
		task.wait(HudModel.POP_SECONDS * 0.6)
		expect(moving.pop.Visible).toBe(true) -- the first pop's timer must not hide the second
	end)

	it("leaves a white damage chunk behind a hit that catches up, and snaps it on a heal", function()
		Hud.setHealth(moving, 100, 100)
		Hud.setHealth(moving, 40, 100)
		expect(moving.hpFill.Size.X.Scale).toBeCloseTo(0.4, 4)
		expect(moving.hpChip.Size.X.Scale).toBeCloseTo(1, 4) -- still showing what was lost
		task.wait(Hud.CHIP_SECONDS + 0.2)
		expect(moving.hpChip.Size.X.Scale).toBeCloseTo(0.4, 2)
		Hud.setHealth(moving, 80, 100)
		expect(moving.hpChip.Size.X.Scale).toBeCloseTo(0.8, 4)
	end)

	it("keeps the damage chunk sliding under steady fire instead of holding on every hit", function()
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

	it("stops the rainbow and the pop scaling when Reduced Motion is switched on mid-match", function()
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
