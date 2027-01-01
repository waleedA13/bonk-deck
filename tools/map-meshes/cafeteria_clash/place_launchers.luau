--!strict
-- Puts the food launcher models (#156) on Cafeteria Clash: launcher.py's meshes, uploaded as one asset, inside the two
-- launcher parts in 03_Hooks/Interactives. Run it in Studio (Edit) through the command bar or the Studio MCP. It finds
-- the map at ServerStorage.Maps.CafeteriaClash, else at Workspace.CafeteriaClash. Running it again replaces what is
-- inside the two parts, once the new pieces are ready. Afterwards run check_map.luau, and BotLinkCheck with the map in
-- Workspace.
--
-- What the scripts need (HANDOFF section 6, the Interactive row; #84 and #157):
--   the launcher part stays the solid 2 x 3 x 2 box people bump into, now invisible: the jelly rests on its top;
--   `Plate` rises 0.3 when it is ready, so it is a thick disc sunk into the floor and no gap shows under it;
--   `Arm` turns round the x axis of its pivot, top backwards;
--   there is no `Jelly` child on purpose: without one the client puts the game's own jelly on top of the box.

local ASSET_ID = 84319131959703 -- the uploaded cafeteria_map_launcher.glb
local PREFIX = "CafeLauncher"
local HINGE_Y = 0.8 -- launcher.py
local PLATE_AHEAD = 5 -- studs from the launcher to the middle of its plate, toward its landing spot
local PLATE_TOP = 0.12
local RUG_TOP = 0.07 -- both landing spots are on the checkered rug; half of the mark lies in it (launcher.py, MARK_H)
local PINK = Color3.fromRGB(255, 126, 182) -- Berry milk

-- The jellies cross over the middle of the hall. Each landing spot is 48.8 studs away, 39 or more from every Spawn, with
-- no cover inside the 8-stud ring and nothing under the 18-stud arc.
local LANDINGS: { [string]: Vector3 } = {
	FoodLauncher_E = Vector3.new(-15, 0, -7),
	FoodLauncher_W = Vector3.new(15, 0, -7),
}

local function findMap(): Instance
	local maps = game:GetService("ServerStorage"):FindFirstChild("Maps")
	local parked = maps and maps:FindFirstChild("CafeteriaClash")
	local loose = workspace:FindFirstChild("CafeteriaClash")
	assert(not (parked and loose), "two CafeteriaClash maps, in ServerStorage.Maps and in Workspace: keep one")
	local map = parked or loose
	assert(map, "CafeteriaClash not found in ServerStorage.Maps or Workspace")
	return map
end

local hooks = findMap():FindFirstChild("03_Hooks")
local folder = hooks and hooks:FindFirstChild("Interactives")
assert(folder, "the map has no 03_Hooks/Interactives")

local meshes: { [string]: MeshPart } = {}
local source = game:GetService("InsertService"):LoadAsset(ASSET_ID)
for _, d in source:GetDescendants() do
	if d:IsA("MeshPart") then
		meshes[string.sub(d.Name, #PREFIX + 1)] = d
	end
end

local function dress(part: BasePart, name: string)
	part.Name = name
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
	part.Material = Enum.Material.SmoothPlastic
end

-- `centre` is the middle of the mesh in the frame `at`.
local function mesh(meshName: string, name: string, at: CFrame, centre: Vector3): MeshPart
	local template = meshes[meshName]
	assert(template, `mesh {PREFIX}{meshName} is not in asset {ASSET_ID}`)
	local part = template:Clone()
	dress(part, name)
	part.Color = Color3.new(1, 1, 1)
	part.PivotOffset = CFrame.identity
	part.CFrame = at * CFrame.new(centre)
	return part
end

local function standing(meshName: string, name: string, at: CFrame): MeshPart
	return mesh(meshName, name, at, Vector3.yAxis * meshes[meshName].Size.Y / 2)
end

type Built = { launcher: BasePart, at: CFrame, pieces: { BasePart } }
local built: { Built } = {}
for name, landing in LANDINGS do
	local launcher = folder:FindFirstChild(name)
	assert(launcher and launcher:IsA("BasePart"), `{name} is not a part in {folder:GetFullName()}`)
	assert(launcher:HasTag("Interactive") and launcher:GetAttribute("Kind") == "FoodLauncher", `{name} is no launcher`)
	-- On the floor under the launcher, facing (-Z) its landing spot.
	local floor = Vector3.new(launcher.Position.X, 0, launcher.Position.Z)
	local at = CFrame.lookAt(floor, landing)

	-- The levers rest leaning forward, so the middle of their mesh is in front of the hinge (launcher.py prints it).
	local arm = mesh("Arm", "Arm", at, Vector3.new(0, 2.82, -1.046))
	arm.PivotOffset = arm.CFrame:ToObjectSpace(at * CFrame.new(0, HINGE_Y, 0) * CFrame.Angles(0, math.pi, 0))

	-- The plate's mesh is white with a black rim: the game reads the pink from the part and darkens it while the launcher reloads.
	local plateAt = at * CFrame.new(0, 0, -PLATE_AHEAD)
	local plate = mesh("Plate", "Plate", plateAt, Vector3.yAxis * (PLATE_TOP - meshes.Plate.Size.Y / 2))
	plate.Color = PINK

	table.insert(built, {
		launcher = launcher,
		at = at,
		pieces = {
			standing("Base", "Base", at),
			arm,
			plate,
			standing("PlateTrim", "PlateTrim", plateAt),
			mesh("TargetMark", "Target", at.Rotation + landing, Vector3.yAxis * RUG_TOP),
		},
	})
end

-- Every piece is built: only now the old ones go, so an error above leaves the map as it was.
for _, b in built do
	b.launcher:ClearAllChildren()
	b.launcher.Size = Vector3.new(2, 3, 2)
	b.launcher.CFrame = b.at * CFrame.new(0, 1.5, 0)
	b.launcher.Transparency = 1
	for _, piece in b.pieces do
		piece.Parent = b.launcher
	end
end
source:Destroy()

-- Any other fidelity builds a collision shape that every client downloads. It only sticks on a part that has a parent:
-- set before that, it goes back to Default. The check afterwards makes sure it held.
local function eachMesh(visit: (MeshPart) -> ())
	for _, b in built do
		for _, piece in b.pieces do
			if piece:IsA("MeshPart") then
				visit(piece)
			end
		end
	end
end
eachMesh(function(part)
	part.CollisionFidelity = Enum.CollisionFidelity.Box
end)
task.wait(0.5)
eachMesh(function(part)
	assert(part.CollisionFidelity == Enum.CollisionFidelity.Box, `{part:GetFullName()} did not keep Box collision`)
end)
return `placed {#built} launchers in {folder:GetFullName()}`
