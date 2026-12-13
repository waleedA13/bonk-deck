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

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local StormMath = require(script.Parent.StormMath)

local StormWall = {}

StormWall.SEGMENTS = 32
StormWall.TRANSPARENCY = 0.6
StormWall.EDGE_HEIGHT = 0.6 -- studs, the Neon strip along the wall's foot

export type Wall = {
	model: Model,
	parent: Instance,
	panels: { Part },
	edges: { Part },
	centre: Vector3,
	radius: number?, -- drawn radius; nil while hidden
	target: number?,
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
	return { model = model, parent = parent, panels = panels, edges = edges, centre = Vector3.zero }
end

local function draw(wall: Wall, radius: number)
	wall.radius = radius
	local layout = StormMath.segments(wall.centre, radius, StormWall.SEGMENTS, StormMath.WALL_HEIGHT)
	for i, panel in wall.panels do
		local slot = layout[i]
		panel.Size = slot.size
		panel.CFrame = slot.cframe
		local edge = wall.edges[i]
		edge.Size = Vector3.new(slot.size.X, StormWall.EDGE_HEIGHT, slot.size.Z + 0.05)
		edge.CFrame = slot.cframe * CFrame.new(0, (StormWall.EDGE_HEIGHT - slot.size.Y) / 2, 0)
	end
end

-- A StormUpdate arrived. Broken values are ignored; the first update after hiding snaps.
function StormWall.set(wall: Wall, centre: Vector3, radius: number)
	if not StormMath.valid(centre, radius) then
		return
	end
	local moved = (centre - wall.centre).Magnitude > 1e-3
	wall.centre = centre
	wall.target = radius
	if wall.radius == nil or moved then
		draw(wall, radius)
	end
	wall.model.Parent = wall.parent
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
