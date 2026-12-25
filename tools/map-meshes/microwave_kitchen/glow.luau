--!strict
-- Microwave Kitchen (#100): what the lamps and the windows light, as see-through Neon parts. No `Light` objects.
-- Paste into the Studio command bar in Edit mode with the art Model in ServerStorage._WIP_MicrowaveKitchen (or, once it is the real map, in
-- ServerStorage.Maps). It rebuilds `04_Dressing/Glow` and touches nothing else, so it can run again after a change here. It never saves.
-- Neon stored colours are far darker than what they show: see NEON in kit.py, which has the lamps themselves.

local storage = game:GetService("ServerStorage")
local wip, maps = storage:FindFirstChild("_WIP_MicrowaveKitchen"), storage:FindFirstChild("Maps")
local draft, real = wip and wip:FindFirstChild("MicrowaveKitchen"), maps and maps:FindFirstChild("MicrowaveKitchen")
assert(
	not (draft and real),
	"Microwave Kitchen glow: the map is in _WIP_MicrowaveKitchen and in Maps, nothing was changed"
)
local map = draft or real
local dressing = map and map:FindFirstChild("04_Dressing")
assert(dressing, "Microwave Kitchen glow: no 04_Dressing to put it in, nothing was changed")

local glow = Instance.new("Folder")
glow.Name = "Glow"

local function light(
	name: string,
	size: Vector3,
	at: CFrame,
	color: string,
	transparency: number,
	shape: Enum.PartType?
)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.CFrame = at
	p.Color = Color3.fromHex(color)
	p.Material = Enum.Material.Neon
	p.Transparency = transparency
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Locked = true
	p.Parent = glow
end

-- The oven's ceiling (y 22, x -6.5 to 24.5) round the lamp: six sheets, each a bit wider, so the light fades out in steps.
-- This is the part of the glow a phone without bloom still shows.
for i, size in { { 22, 9 }, { 23.6, 11.5 }, { 25.2, 14.2 }, { 26.8, 17.2 }, { 28.4, 20.6 }, { 30, 24.4 } } do
	light("OvenCeiling", Vector3.new(size[1], 0.03, size[2]), CFrame.new(9, 21.94 - 0.04 * i, 6.5), "8C786C", 0.88)
end

-- A soft ball round each pendant's bulb (kit.py, `lamps`).
local pendants = { { -150, 190 }, { 30, 190 }, { 190, 230 }, { -240, 130 } }
for _, at in pendants do
	light("PendantHalo", Vector3.one * 30, CFrame.new(at[1], 101, at[2]), "8C7864", 0.86, Enum.PartType.Ball)
end

-- The room's ceiling (y 180) over each pendant: three discs, each wider and a bit lower, so the light fades out in steps.
for _, at in pendants do
	for i, radius in { 46, 76, 112 } do
		light(
			"CeilingPool",
			Vector3.new(0.05, 2 * radius, 2 * radius),
			CFrame.new(at[1], 179.8 - 0.3 * i, at[2]) * CFrame.Angles(0, 0, math.pi / 2),
			"8C745C",
			0.83,
			Enum.PartType.Cylinder
		)
	end
end

-- Sun through the three windows (kit.py, `wx`), along the map's own sun: Look has ClockTime 14 and GeographicLatitude 50. One shaft per window,
-- its sides feathered by four faint sheets (three stronger ones cut the cupboards into hard diagonals), and the patch it reaches on the
-- room's floor. All of it is more than 80 studs outside the arena.
local ray = -Vector3.new(-0.44746, 0.77503, 0.44622).Unit
local across = (Vector3.xAxis - ray * ray.X).Unit
for _, x in { -235, -95, 45 } do
	local length = (80 + 88) / -ray.Y
	local shaft = CFrame.fromMatrix(Vector3.new(x, 80, 318) + ray * length / 2, across, ray:Cross(across))
	for i, width in { 88, 74, 58, 40 } do
		light("SunBeam", Vector3.new(width, 0.05, length), shaft * CFrame.new(0, 0.3 * i, 0), "8C8070", 0.93)
	end
	local floor = Vector3.new(x, 73, 320) + ray * (73 + 89.4) / -ray.Y
	light("SunPatch", Vector3.new(90, 0.1, 62), CFrame.new(floor), "908470", 0.5)
end

for _, old in dressing:GetChildren() do
	if old.Name == "Glow" then
		old:Destroy()
	end
end
glow.Parent = dressing
print(`Microwave Kitchen glow: {#glow:GetChildren()} parts in {glow:GetFullName()}. Not saved.`)
