--!strict
-- The HUD shell (#7): where each piece sits (phone safe areas first) and what each setter shows.
-- How it looks is checked by eye in Studio on PC and in the phone emulator (PR checklist).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Hud = require(StarterPlayer.StarterPlayerScripts.Client.ui.Hud)
local HudModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.HudModel)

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

	it("draws the storm warning edge to edge in its own gui, in the camera's viewport coordinates", function()
		local edge = hud.edgeGui
		expect(edge.Parent).toBe(holder)
		expect(edge.ScreenInsets).toBe(Enum.ScreenInsets.None)
		expect(edge.ResetOnSpawn).toBe(false)
	end)

	it("puts the round pill top-centre, the owned cards top-left and the vitals bottom-centre", function()
		expect(hud.pill.AnchorPoint).toEqual(Vector2.new(0.5, 0))
		expect(hud.pill.Position.X.Scale).toBe(0.5)
		expect(hud.pill.Position.Y.Scale).toBe(0)
		expect(hud.fan.AnchorPoint).toEqual(Vector2.new(0, 0))
		expect(hud.fan.Position.X.Scale).toBe(0)
		expect(hud.fan.Position.Y.Scale).toBe(0)
		expect(hud.vitals.AnchorPoint).toEqual(Vector2.new(0.5, 1))
		expect(hud.vitals.Position.X.Scale).toBe(0.5)
		expect(hud.vitals.Position.Y.Scale).toBe(1)
	end)

	it("keeps the middle of the screen clear: the card pop sits beside the crosshair, not on it", function()
		expect(hud.pop.Position.X.Scale).toBe(0.5)
		expect(hud.pop.Position.X.Offset > 0).toBe(true)
		expect(hud.pop.AnchorPoint.X).toBe(0)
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

	it("fills one pip per round win in HUD yellow", function()
		Hud.setWins(hud, 2)
		local filled = 0
		for _, pip in hud.winPips do
			if pip.BackgroundColor3 == UiStyle.Colors.Action then
				filled += 1
			end
		end
		expect(filled).toBe(2)
	end)

	it("shows HP as a number and a bar, turning danger red-orange when low", function()
		Hud.setHealth(hud, 100, 100)
		expect(hud.hp.Text).toBe("100")
		expect(hud.hpFill.Size.X.Scale).toBe(1)
		expect(hud.hpFill.BackgroundColor3).toEqual(UiStyle.Colors.Text)
		Hud.setHealth(hud, 20, 100)
		expect(hud.hp.Text).toBe("20")
		expect(hud.hpFill.Size.X.Scale).toBeCloseTo(0.2, 4)
		expect(hud.hpFill.BackgroundColor3).toEqual(UiStyle.Colors.Danger)
	end)

	it("shows ammo, or a placeholder until a weapon reports it", function()
		expect(hud.ammo.Text).toBe("--")
		Hud.setAmmo(hud, 5, 12)
		expect(hud.ammo.Text).toBe("5/12")
		Hud.setAmmo(hud, 0, 12)
		expect(hud.ammo.TextColor3).toEqual(UiStyle.Colors.Danger)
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
		Hud.setStormWarning(hud, false, nil, nil)
		expect(hud.warning.Visible).toBe(false)
	end)
end)
