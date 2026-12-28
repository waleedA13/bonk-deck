--!strict
-- Where the shield and streak icons sit (#15): in a row by the HUD's health bar.
local StarterPlayer = game:GetService("StarterPlayer")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardBarModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardBar.CardBarModel)
local HudModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.HudModel)
local WeaponBarModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.WeaponBarModel)
local BuffRow = require(StarterPlayer.StarterPlayerScripts.Client.vfx.BuffRow)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local SCREEN = Vector2.new(1280, 720)

describe("BuffRow.spot", function()
	it("sits on top of a health bar that is low on the screen (PC)", function()
		local spot = BuffRow.spot(SCREEN, Vector2.new(12, 660), Vector2.new(190, 48))
		expect(spot.position).toEqual(Vector2.new(12, 660 - BuffRow.GAP))
		expect(spot.anchor).toEqual(Vector2.new(0, 1))
	end)

	it("hangs under a health bar that is high on the screen (phones, under the cards)", function()
		local spot = BuffRow.spot(SCREEN, Vector2.new(12, 120), Vector2.new(190, 48))
		expect(spot.position).toEqual(Vector2.new(12, 120 + 48 + BuffRow.GAP))
		expect(spot.anchor).toEqual(Vector2.zero)
	end)

	it("stays clear of the played cards, the hand and the thumbstick with hands on (#109)", function()
		for _, screen in { Vector2.new(568, 262), Vector2.new(705, 280), Vector2.new(748, 332) } do
			local spot = BuffRow.spot(screen, Vector2.new(6, 6), Vector2.new(225, 32), true)
			local _, _, hand = CardBarModel.layout(CardBarModel.MAX_SHOWN + 1, 1, screen)
			expect(spot.position.Y).toBeGreaterThanOrEqual(hand.position.Y + hand.size.Y)
			expect(spot.position.X).toBeGreaterThan(103) -- Roblox's stick ring ends there
			expect(spot.anchor).toEqual(Vector2.zero)
		end
		local tablet = Vector2.new(1024, 710)
		local spot = BuffRow.spot(tablet, Vector2.new(8, 8), Vector2.new(227, 41), true)
		expect(spot.position.Y).toBeGreaterThan(HudModel.playedBottom(tablet))
		local pc = BuffRow.spot(SCREEN, Vector2.new(12, 660), Vector2.new(190, 48), true)
		expect(pc.position).toEqual(Vector2.new(12, 660 - BuffRow.GAP)) -- on the bar, as without hands
	end)

	it(
		"keeps the shield off the weapon slots with hands on: under the streak where the row is too long (#109)",
		function()
			local streak, shield = Vector2.new(84, 30) * 0.85, Vector2.new(72, 30) * 0.85 -- as a phone draws them
			for _, screen in
				{ Vector2.new(568, 262), Vector2.new(705, 280), Vector2.new(667, 317), Vector2.new(750, 323) }
			do
				local spot = BuffRow.spot(screen, Vector2.new(6, 6), Vector2.new(225, 32), true)
				local at = BuffRow.nextTo(spot, { streak }, shield)
				expect(at.X + shield.X).toBeLessThanOrEqual(screen.X * WeaponBarModel.TOUCH_LEFT)
				expect(at.Y + shield.Y).toBeLessThanOrEqual(screen.Y)
				local under = at.Y - (spot.position.Y + streak.Y)
				expect(if screen.X == 568 then under else at.X - (spot.position.X + streak.X)).toBeGreaterThanOrEqual(
					BuffRow.GAP - 0.01
				)
				expect(BuffRow.nextTo(spot, {}, shield)).toEqual(spot.position) -- alone it stays first
			end
		end
	)

	it("goes bottom-left when there is no HUD", function()
		local spot = BuffRow.spot(SCREEN, nil, nil)
		expect(spot.position).toEqual(Vector2.new(BuffRow.MARGIN, SCREEN.Y - BuffRow.MARGIN))
		expect(spot.anchor).toEqual(Vector2.new(0, 1))
	end)
end)

local function chipIn(parent: Instance, name: string, width: number, scale: number): Frame
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	local holder = Instance.new("Frame")
	holder.Name = "Holder"
	holder.Size = UDim2.fromOffset(width, 30)
	local uiScale = Instance.new("UIScale")
	uiScale.Scale = scale
	uiScale.Parent = holder
	holder.Parent = gui
	gui.Parent = parent
	BuffRow.attach(gui, holder, parent, name)
	return holder
end

describe("BuffRow.attach", function()
	it("puts the shield after the streak's scaled width, on the same line", function()
		local parent = Instance.new("Folder")
		local hud = Instance.new("ScreenGui")
		hud.Name = "Hud"
		local vitals = Instance.new("Frame")
		vitals.Name = "Vitals"
		vitals.Position = UDim2.fromOffset(40, 500)
		vitals.Size = UDim2.fromOffset(190, 48)
		vitals.Parent = hud
		hud.Parent = parent

		local streak = chipIn(parent, "StreakChip", 84, 0.85)
		local shield = chipIn(parent, "ShieldChip", 72, 0.85)

		-- Not on screen in a test, so AbsolutePosition stays zero: compare the offsets that were set.
		local streakX = streak.Position.X.Offset
		-- UDim offsets are whole pixels, so 121.4 is stored as 121.
		expect(math.abs(shield.Position.X.Offset - (streakX + 84 * 0.85 + BuffRow.SPACING)) < 1).toBe(true)
		expect(streak.Position.Y.Offset).toBe(shield.Position.Y.Offset)

		parent:Destroy()
	end)

	it("moves the shield along when the streak arrives later, rescales or leaves", function()
		local parent = Instance.new("Folder")
		local shield = chipIn(parent, "ShieldChip", 72, 1)
		local alone = shield.Position.X.Offset
		local streak = chipIn(parent, "StreakChip", 84, 1)
		task.wait() -- ChildAdded is deferred
		expect(shield.Position.X.Offset).toBe(alone + 84 + BuffRow.SPACING)
		local scale = streak:FindFirstChildOfClass("UIScale") :: UIScale
		scale.Scale = 0.5
		task.wait()
		expect(shield.Position.X.Offset).toBe(alone + 42 + BuffRow.SPACING)
		local streakGui = streak.Parent :: Instance
		streakGui:Destroy()
		task.wait()
		expect(shield.Position.X.Offset).toBe(alone)
		parent:Destroy()
	end)
end)

return nil
