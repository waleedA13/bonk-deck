--!strict
-- The Brainrot Storm's wall (#7), client only: a ring of see-through panels in the danger colour (style sheet:
-- the storm wall is red-orange, at least 1.5x player height; Neon only on its edge). #13 fires
-- StormUpdate {centre, radius}; the first update snaps the ring there, later ones ease toward the new radius
-- (StormMath.approach), so a stepped shrink still reads as a moving wall.
-- Cheap by construction: SEGMENTS panels plus one Neon edge strip each, made once, moved only while easing;
-- anchored with collisions, queries and touches off, so the wall never blocks a player or a shot.
-- The server owns the storm and its damage; this only draws it.
-- Spec: tests/unit/client/vfx/StormWall.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local StormMath = require(script.Parent.StormMath)

local StormWall = {}

StormWall.SEGMENTS = 32
StormWall.TRANSPARENCY = 0.75 -- vault VFX budget: 0.75 or more for pieces on the camera line (you stand inside it)
StormWall.CENTRE_SNAP = 0.1 -- studs: a centre that moves further than this snaps the ring there
StormWall.EDGE_HEIGHT = 0.6 -- studs, the Neon strip along the wall's foot

export type Wall = {
	model: Model,
	parent: Instance,
	panels: { Part },
	edges: { Part },
	centre: Vector3,
	radius: number?, -- drawn radius; nil while hidden
	target: number?,
	-- Made once, reused every draw so easing allocates nothing per frame: each panel's facing and its unit
	-- offset from the centre, and the part and CFrame lists handed to Workspace:BulkMoveTo.
	rotations: { CFrame },
	offsets: { Vector3 },
	parts: { BasePart },
	cframes: { CFrame },
	edgeShift: CFrame,
}

local function newPart(name: string, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = UiStyle.Colors.Danger
	part.Parent = parent
	return part
end

function StormWall.new(parent: Instance): Wall
	local model = Instance.new("Model")
	model.Name = "StormWall"
	local panels, edges = {}, {}
	for i = 1, StormWall.SEGMENTS do
		local panel = newPart(`Panel{i}`, model)
		panel.Transparency = StormWall.TRANSPARENCY
		table.insert(panels, panel)
		local edge = newPart(`Edge{i}`, panel)
		edge.Material = Enum.Material.Neon
		table.insert(edges, edge)
	end
	-- The tested ring layout at radius 1 gives each panel's facing and direction; draws scale it.
	local rotations, offsets = {}, {}
	for _, slot in StormMath.segments(Vector3.zero, 1, StormWall.SEGMENTS, StormMath.WALL_HEIGHT) do
		table.insert(rotations, slot.cframe.Rotation)
		table.insert(offsets, Vector3.new(slot.cframe.Position.X, 0, slot.cframe.Position.Z))
	end
	local parts: { BasePart } = table.create(2 * StormWall.SEGMENTS)
	for i = 1, StormWall.SEGMENTS do
		parts[i] = panels[i]
		parts[StormWall.SEGMENTS + i] = edges[i]
	end
	return {
		model = model,
		parent = parent,
		panels = panels,
		edges = edges,
		centre = Vector3.zero,
		rotations = rotations,
		offsets = offsets,
		parts = parts,
		cframes = table.create(2 * StormWall.SEGMENTS, CFrame.identity),
		edgeShift = CFrame.new(0, (StormWall.EDGE_HEIGHT - StormMath.WALL_HEIGHT) / 2, 0),
	}
end

-- Moves the ring to `radius`: one size per panel kind, CFrames written in place, one BulkMoveTo for all parts.
local function draw(wall: Wall, radius: number)
	wall.radius = radius
	local n = StormWall.SEGMENTS
	local height = StormMath.WALL_HEIGHT
	local width = 2 * radius * math.tan(math.pi / n) + StormMath.PANEL_THICKNESS
	local panelSize = Vector3.new(width, height, StormMath.PANEL_THICKNESS)
	local edgeSize = Vector3.new(width, StormWall.EDGE_HEIGHT, StormMath.PANEL_THICKNESS + 0.05)
	local base = wall.centre + Vector3.new(0, height / 2, 0)
	local cframes = wall.cframes
	for i = 1, n do
		local panel = wall.panels[i]
		if panel.Size ~= panelSize then
			panel.Size = panelSize
			wall.edges[i].Size = edgeSize
		end
		local cf = CFrame.new(base + wall.offsets[i] * radius) * wall.rotations[i]
		cframes[i] = cf
		cframes[n + i] = cf * wall.edgeShift
	end
	Workspace:BulkMoveTo(wall.parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

-- A StormUpdate arrived. Broken values are ignored; the first update after hiding snaps.
function StormWall.set(wall: Wall, centre: Vector3, radius: number)
	if not StormMath.valid(centre, radius) then
		return
	end
	-- A real move snaps; float jitter from the server's maths (under 0.1 studs) still eases.
	local moved = (centre - wall.centre).Magnitude > StormWall.CENTRE_SNAP
	wall.centre = centre
	wall.target = radius
	wall.model.Parent = wall.parent -- in the world before BulkMoveTo moves its parts
	if wall.radius == nil or moved then
		draw(wall, radius)
	end
end

-- Eases the drawn radius toward the target; call every frame while `settled` is false.
function StormWall.step(wall: Wall, dt: number)
	local radius, target = wall.radius, wall.target
	if radius == nil or target == nil or radius == target then
		return
	end
	draw(wall, StormMath.approach(radius, target, dt))
end

function StormWall.settled(wall: Wall): boolean
	return wall.radius == nil or wall.radius == wall.target
end

-- Hidden between rounds; the panels stay for the next storm.
function StormWall.hide(wall: Wall)
	wall.model.Parent = nil
	wall.radius = nil
end

function StormWall.destroy(wall: Wall)
	wall.model:Destroy()
end

return StormWall
