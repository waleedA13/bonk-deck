--!strict
-- Spec for src/client/ui/CardBar/CurseMark.luau: the marks beside the crosshair for a Curse (#109).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local CurseArt = require(Client.ui.CurseArt)
local CurseAim = require(Client.ui.CardBar.CurseAim)
local CurseMark = require(Client.ui.CardBar.CurseMark)

local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect
local beforeEach, afterEach = JestGlobals.beforeEach, JestGlobals.afterEach

local MIDDLE = Vector2.new(400, 180)

describe("CurseMark", function()
	local holder: Folder
	local mark: CurseMark.Mark

	beforeEach(function()
		holder = Instance.new("Folder")
		mark = CurseMark.new(holder)
	end)

	afterEach(function()
		CurseMark.destroy(mark)
		expect(#holder:GetChildren()).toBe(0)
		holder:Destroy()
	end)

	it("covers the whole screen, as the crosshair does, and is off until a Curse is ready", function()
		expect(mark.gui.ScreenInsets).toBe(Enum.ScreenInsets.None)
		expect(mark.gui.Enabled).toBe(false)
		expect(mark.left.Active or mark.right.Active).toBe(false) -- never takes a tap meant for a button
	end)

	it("points out while nobody is aimed at, and in at somebody it can hit", function()
		CurseMark.draw(mark, "Ready", MIDDLE, 360, nil, nil, 0, false)
		expect(mark.left.ImageRectSize.X).toBeLessThan(0) -- the art points right: this one is turned round
		expect(mark.right.ImageRectSize.X).toBeGreaterThan(0)
		CurseMark.draw(mark, "CanHit", MIDDLE, 360, { x = 400, half = 20 }, nil, 0, false)
		expect(mark.left.ImageRectSize.X).toBeGreaterThan(0)
		expect(mark.right.ImageRectSize.X).toBeLessThan(0)
	end)

	it("shows a different picture for each look", function()
		local seen: { [number]: boolean } = {}
		for _, look: CurseAim.Look in { "Ready", "CanHit", "Cant" } :: { CurseAim.Look } do
			CurseMark.draw(mark, look, MIDDLE, 360, { x = 400, half = 20 }, nil, 0, false)
			seen[mark.right.ImageRectOffset.X - math.min(0, mark.right.ImageRectSize.X)] = true
		end
		local count = 0
		for _ in seen do
			count += 1
		end
		expect(count).toBe(3)
	end)

	it("turns green at once and then slides to the body; Reduced Motion puts it there", function()
		local body = { x = 400, half = 60 }
		CurseMark.draw(mark, "Ready", MIDDLE, 360, nil, nil, 0, false)
		local ready = mark.right.Position.X.Offset
		CurseMark.draw(mark, "CanHit", MIDDLE, 360, body, nil, 1, false)
		expect(mark.right.Position.X.Offset).toBe(ready)
		CurseMark.draw(mark, "CanHit", MIDDLE, 360, body, nil, 1.1, false)
		local there = mark.right.Position.X.Offset
		expect(there).toBeGreaterThan(ready)
		CurseMark.draw(mark, "Ready", MIDDLE, 360, nil, nil, 2, true)
		CurseMark.draw(mark, "CanHit", MIDDLE, 360, body, nil, 2, true)
		expect(mark.right.Position.X.Offset).toBe(there)
	end)

	it("hides a mark that would lie on the raised card", function()
		CurseMark.draw(mark, "Ready", MIDDLE, 360, nil, { min = Vector2.zero, max = Vector2.new(376, 360) }, 0, false)
		expect(mark.left.Visible).toBe(false)
		expect(mark.right.Visible).toBe(true)
	end)
end)

describe("CurseArt", function()
	it("has a cell of its own inside the sheet for every mark", function()
		local taken = {}
		for name, corner in CurseArt.PARTS do
			expect(`{name} {corner.X >= 0 and corner.X + CurseArt.CELL <= CurseArt.SHEET_SIZE.X}`).toBe(`{name} true`)
			expect(`{name} {corner.Y >= 0 and corner.Y + CurseArt.CELL <= CurseArt.SHEET_SIZE.Y}`).toBe(`{name} true`)
			expect(taken[`{corner}`]).toBeNil()
			taken[`{corner}`] = true
		end
	end)
end)
