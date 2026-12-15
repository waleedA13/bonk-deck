--!strict
-- The storm wall (#7): a fixed ring of see-through panels in the danger colour, made once and moved on every
-- StormUpdate. It never blocks a player, a shot or a touch.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local StormWall = require(StarterPlayer.StarterPlayerScripts.Client.vfx.StormWall)
local Workspace = game:GetService("Workspace")

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local holder: Folder
local wall: StormWall.Wall

beforeEach(function()
	holder = Instance.new("Folder")
	holder.Name = "StormWallSpec"
	holder.Parent = Workspace -- the wall moves its panels with Workspace:BulkMoveTo
	wall = StormWall.new(holder)
end)

afterEach(function()
	StormWall.destroy(wall)
	holder:Destroy()
end)

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

describe("StormWall", function()
	it(
		"builds its panels once: anchored, see-through, danger colour, out of collisions, queries and touches",
		function()
			expect(#wall.panels).toBe(StormWall.SEGMENTS)
			for _, panel in wall.panels do
				expect(panel.Anchored).toBe(true)
				expect(panel.CanCollide).toBe(false)
				expect(panel.CanQuery).toBe(false)
				expect(panel.CanTouch).toBe(false)
				expect(panel.CastShadow).toBe(false)
				expect(panel.Color).toEqual(UiStyle.Colors.Danger)
				expect(panel.Transparency > 0.3 and panel.Transparency < 1).toBe(true)
			end
		end
	)

	it("stays hidden until the first storm update", function()
		expect(wall.model.Parent).toBeNil()
	end)

	it("snaps to the first update, then eases toward later ones", function()
		local centre = Vector3.new(0, 0, 0)
		StormWall.set(wall, centre, 80)
		expect(wall.model.Parent).toBe(holder)
		expect(math.abs(flatDistance(wall.panels[1].Position, centre) - 80) < 0.01).toBe(true)
		StormWall.set(wall, centre, 40)
		StormWall.step(wall, 0.05)
		local r = flatDistance(wall.panels[1].Position, centre)
		expect(r < 80 and r > 40).toBe(true)
		StormWall.step(wall, 10)
		expect(math.abs(flatDistance(wall.panels[1].Position, centre) - 40) < 0.01).toBe(true)
		expect(StormWall.settled(wall)).toBe(true)
	end)

	it("still eases when the centre only jitters by a float error", function()
		StormWall.set(wall, Vector3.new(10, 0, 10), 80)
		StormWall.set(wall, Vector3.new(10.05, 0, 9.96), 40)
		StormWall.step(wall, 0.05)
		local r = flatDistance(wall.panels[1].Position, Vector3.new(10.05, 0, 9.96))
		expect(r < 80 and r > 40).toBe(true)
	end)

	it(
		"is see-through enough to stand inside on a phone (vault VFX budget: 0.75 or more on the camera line)",
		function()
			StormWall.set(wall, Vector3.zero, 50)
			for _, panel in wall.panels do
				expect(panel.Transparency >= 0.75).toBe(true)
			end
		end
	)

	it("ignores a broken update and hides on demand without destroying the panels", function()
		StormWall.set(wall, Vector3.zero, 50)
		StormWall.set(wall, Vector3.zero, 0 / 0)
		expect(wall.target).toBe(50)
		StormWall.hide(wall)
		expect(wall.model.Parent).toBeNil()
		expect(#wall.model:GetChildren()).toBe(StormWall.SEGMENTS)
		StormWall.set(wall, Vector3.zero, 30) -- after hiding, the next update snaps again
		expect(math.abs(flatDistance(wall.panels[1].Position, Vector3.zero) - 30) < 0.01).toBe(true)
	end)

	it("keeps each Neon edge strip at the foot of its panel as the wall eases", function()
		StormWall.set(wall, Vector3.new(10, 2, -5), 70)
		StormWall.set(wall, Vector3.new(10, 2, -5), 35)
		StormWall.step(wall, 0.05)
		for i, panel in wall.panels do
			local edge = wall.edges[i]
			expect(edge.Size.X).toBeCloseTo(panel.Size.X, 3)
			expect(edge.Position.Y).toBeCloseTo(2 + StormWall.EDGE_HEIGHT / 2, 3)
			expect(flatDistance(edge.Position, panel.Position) < 0.01).toBe(true)
		end
	end)
end)
