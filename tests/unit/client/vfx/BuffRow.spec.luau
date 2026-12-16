--!strict
-- Where the shield and streak icons sit (#15): in a row by the HUD's health bar.
local StarterPlayer = game:GetService("StarterPlayer")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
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

	it("goes bottom-left when there is no HUD", function()
		local spot = BuffRow.spot(SCREEN, nil, nil)
		expect(spot.position).toEqual(Vector2.new(BuffRow.MARGIN, SCREEN.Y - BuffRow.MARGIN))
		expect(spot.anchor).toEqual(Vector2.new(0, 1))
	end)
end)

describe("BuffRow.attach", function()
	it("puts the shield after the streak, on the same line", function()
		local parent = Instance.new("Folder")
		local hud = Instance.new("ScreenGui")
		hud.Name = "Hud"
		local vitals = Instance.new("Frame")
		vitals.Name = "Vitals"
		vitals.Position = UDim2.fromOffset(40, 500)
		vitals.Size = UDim2.fromOffset(190, 48)
		vitals.Parent = hud
		hud.Parent = parent

		local function chip(name: string, width: number): (ScreenGui, Frame)
			local gui = Instance.new("ScreenGui")
			gui.Name = name
			local holder = Instance.new("Frame")
			holder.Name = "Holder"
			holder.Size = UDim2.fromOffset(width, 30)
			holder.Parent = gui
			gui.Parent = parent
			BuffRow.attach(gui, holder, parent, name)
			return gui, holder
		end
		local _, streak = chip("StreakChip", 84)
		local _, shield = chip("ShieldChip", 72)

		-- Not on screen in a test, so AbsolutePosition stays zero: compare the offsets that were set.
		local streakX = streak.Position.X.Offset
		expect(shield.Position.X.Offset).toBe(streakX + streak.AbsoluteSize.X + BuffRow.SPACING)
		expect(streak.Position.Y.Offset).toBe(shield.Position.Y.Offset)

		parent:Destroy()
	end)
end)

return nil
