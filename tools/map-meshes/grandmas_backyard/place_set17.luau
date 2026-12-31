--!strict
-- Places the four pieces of #101 (models: #368) on Grandma's Backyard from the set 17 meshes (README.md, "Set 17").
-- Run it in Studio (Edit) through the command bar or the Studio MCP. It finds the map at
-- ServerStorage.Maps.GrandmasBackyard, else at Workspace.GrandmasBackyard, and writes 03_Hooks/Interactives.
-- Running it again replaces that folder, once the new pieces are ready. Afterwards run BotLinkCheck with the map in
-- Workspace.
--
-- What the scripts need (HANDOFF section 6, the Interactive row; #101 and #102):
--   the world box of a piece without its Plate gives the mat's height, the sprinkler's ring and the gnome's spray, so
--   every collider is centred on its piece and no taller than it;
--   `Mat` doesn't collide, because it dips under a player who stands on the invisible collider;
--   `Body` turns about its middle, so it is one mesh and the gnome's collider is a separate cylinder;
--   everything of the plate is inside `Plate`, or it would pull the middle of the gnome over.

local ASSET_ID = 78934811042630 -- GrandmasBackyardMapMeshes17
local PREFIX = "GrandmasBackyard"

-- The garden's sun washes pale colours out: at a plain white part colour the cream pads and the footprints glow, and
-- the lilac pads turn pink, which means "this hurts" here. A greyer part colour darkens the mesh's own colours.
local WHITE = Color3.new(1, 1, 1)
local SHADE = Color3.fromRGB(196, 200, 214)
local PINK = Color3.fromRGB(240, 100, 158)

local function findMap(): Instance
	local maps = game:GetService("ServerStorage"):FindFirstChild("Maps")
	local parked = maps and maps:FindFirstChild("GrandmasBackyard")
	local loose = workspace:FindFirstChild("GrandmasBackyard")
	assert(not (parked and loose), "two GrandmasBackyard maps, in ServerStorage.Maps and in Workspace: keep one")
	local map = parked or loose
	assert(map, "GrandmasBackyard not found in ServerStorage.Maps or Workspace")
	return map
end

local meshes: { [string]: MeshPart } = {}
local source = game:GetService("InsertService"):LoadAsset(ASSET_ID)
for _, d in source:GetDescendants() do
	if d:IsA("MeshPart") then
		meshes[string.sub(d.Name, #PREFIX + 1)] = d
	end
end

-- A mesh with its underside `bottom` studs over the floor. Dressing only: the colliders do the rest.
local function mesh(name: string, partName: string, parent: Instance, at: CFrame, bottom: number, tint: Color3)
	local template = meshes[name]
	assert(template, `mesh {name} is not in asset {ASSET_ID}`)
	local part = template:Clone()
	part.Name = partName
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
	part.Color = tint
	part.Material = Enum.Material.SmoothPlastic
	part.PivotOffset = CFrame.identity
	part.CFrame = at * CFrame.new(0, bottom + part.Size.Y / 2, 0)
	part.Parent = parent
end

-- An upright cylinder standing on the floor.
local function drum(name: string, parent: Instance, at: CFrame, radius: number, height: number): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Cylinder
	part.Size = Vector3.new(height, radius * 2, radius * 2)
	part.CFrame = at * CFrame.new(0, height / 2, 0) * CFrame.Angles(0, 0, math.pi / 2)
	part.Anchored = true
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Parent = parent
	return part
end

local function collider(name: string, parent: Instance, at: CFrame, radius: number, height: number)
	drum(name, parent, at, radius, height).Transparency = 1
end

local function piece(name: string, kind: string): Model
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("Kind", kind)
	model:AddTag("Interactive")
	return model
end

local hooks = findMap():FindFirstChild("03_Hooks")
assert(hooks, "the map has no 03_Hooks")
local folder = Instance.new("Folder")
folder.Name = "Interactives"

local pads: { [string]: CFrame } = { Trampoline_A = CFrame.new(-24, 0, -5), Trampoline_B = CFrame.new(25, 0, 6) }
for name, at in pads do
	local model = piece(name, "Trampoline")
	-- 0.03 up: the dark disc in the mesh (0.04) then lies 0.035 over the mown stripes (0.035), the map's spacing rule
	mesh("TrampolineFrame", "Frame", model, at, 0.03, SHADE)
	mesh("TrampolineMat", "Mat", model, at, 0.96, WHITE)
	collider("StepCollider", model, at, 4, 0.6)
	collider("MatCollider", model, at, 3.4, 1.04)
	model.WorldPivot = at
	model.Parent = folder
end

do
	local at = CFrame.new(0, 0, 15) * CFrame.Angles(0, math.rad(105), 0)
	local model = piece("Sprinkler", "Sprinkler")
	mesh("SprinklerWhale", "Whale", model, at, 0, WHITE)
	collider("Collider", model, at, 1.6, 1.9)
	model.WorldPivot = at
	model.Parent = folder
end

do
	-- Gnome and plate share the 8-stud circle round (-36, -4). At rest the gnome looks over its plate, east.
	local at = CFrame.new(-38.35, 0, -4) * CFrame.Angles(0, -math.pi / 2, 0)
	local model = piece("GnomeTurret", "GnomeTurret")
	mesh("GnomeTurretBase", "Base", model, at, 0, WHITE)
	mesh("GnomeTurretBody", "Body", model, at, 0.36, WHITE)
	collider("Collider", model, at, 1.3, 3.45)
	local plateAt = CFrame.new(-34.5, 0, -4)
	local plate = drum("Plate", model, plateAt, 2.3, 0.11)
	plate.Color = PINK
	plate.CanCollide, plate.CanQuery = false, false
	mesh("GnomeTurretPlateTrim", "Trim", plate, plateAt, 0, SHADE)
	model.WorldPivot = at
	model.Parent = folder
end

-- Every piece is built: only now the old folder goes, so an error above leaves the map as it was.
local old = hooks:FindFirstChild("Interactives")
if old then
	old:Destroy()
end
folder.Parent = hooks
source:Destroy()
for _, d in folder:GetDescendants() do
	if d:IsA("MeshPart") then
		d.CollisionFidelity = Enum.CollisionFidelity.Box -- only sticks once the part is in the place
		assert(d.CollisionFidelity == Enum.CollisionFidelity.Box, `{d:GetFullName()} did not take Box collision`)
	end
end
return `placed {#folder:GetChildren()} pieces in {folder:GetFullName()}`
