--!strict
-- Swaps the Cafeteria Clash art unions for MeshParts that use the uploaded meshes (#85), and back.
--
-- Run in Studio (Edit) through the Studio MCP or the command bar:
--   local Swap = <this file's source as a function>
--   Swap.swap(planJson, { modelId1, modelId2, ... })
--   Swap.undo()
--
-- planJson is a JSON array made from manifest.json by make_plan.py: { name, centre, paths }, with
-- paths under Workspace.CafeteriaClash. Several sibling models share a name (more than one "Bin"
-- under LowProps), so a path is followed through every same-named child and must end at exactly one
-- union. Each union moves into ServerStorage.I85UnionBackup inside a folder that also holds an
-- ObjectValue for its original parent and one for its MeshPart, so undo puts it back exactly.
-- Nothing is published or saved here.

local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local ServerStorage = game:GetService("ServerStorage")

local BACKUP_NAME = "I85UnionBackup"
local WHITE = Color3.new(1, 1, 1)

type PlanEntry = { name: string, centre: { number }, paths: { string } }

local Swap = {}

local function mapRoot(): Instance
	return workspace:WaitForChild("CafeteriaClash")
end

local function collect(node: Instance, names: { string }, i: number, out: { Instance })
	if i > #names then
		table.insert(out, node)
		return
	end
	for _, child in node:GetChildren() do
		if child.Name == names[i] then
			collect(child, names, i + 1, out)
		end
	end
end

-- Returns the single union at this path, or nil and the number of unions found.
local function findUnion(root: Instance, path: string): (UnionOperation?, number)
	local names = {}
	for name in string.gmatch(path, "[^%.]+") do
		table.insert(names, name)
	end
	local found = {}
	collect(root, names, 1, found)
	local unions = {}
	for _, inst in found do
		if inst:IsA("UnionOperation") then
			table.insert(unions, inst)
		end
	end
	if #unions == 1 then
		return unions[1] :: UnionOperation, 1
	end
	return nil, #unions
end

local function loadTemplates(modelIds: { number }): { [string]: MeshPart }
	local templates: { [string]: MeshPart } = {}
	for _, id in modelIds do
		local container = AssetService:LoadAssetAsync(id)
		for _, d in container:GetDescendants() do
			if d:IsA("MeshPart") then
				if templates[d.Name] ~= nil then
					error(`mesh name {d.Name} appears twice in the uploads`)
				end
				templates[d.Name] = d
			end
		end
	end
	return templates
end

local function copyLook(union: UnionOperation, part: MeshPart, centre: Vector3)
	part.Name = union.Name
	part.Size = union.Size
	part.CFrame = union.CFrame * CFrame.new(centre)
	part.PivotOffset = CFrame.new(-centre)
	part.Anchored = union.Anchored
	part.CanCollide = union.CanCollide
	part.CanQuery = union.CanQuery
	part.CanTouch = union.CanTouch
	part.CastShadow = union.CastShadow
	part.Transparency = union.Transparency
	part.Reflectance = union.Reflectance
	part.Material = union.Material
	part.MaterialVariant = union.MaterialVariant
	part.Color = WHITE -- the colours are in the mesh; part colour multiplies them
	part.CollisionGroup = union.CollisionGroup
	part.Locked = union.Locked
	part.Massless = union.Massless
	part.RenderFidelity = Enum.RenderFidelity.Precise -- same as the unions
	for key, value in union:GetAttributes() do
		part:SetAttribute(key, value)
	end
	for _, tag in CollectionService:GetTags(union) do
		part:AddTag(tag)
	end
end

local function backupFolder(): Folder
	local existing = ServerStorage:FindFirstChild(BACKUP_NAME)
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = BACKUP_NAME
	folder.Parent = ServerStorage
	return folder
end

local function objectValue(name: string, value: Instance, parent: Instance)
	local v = Instance.new("ObjectValue")
	v.Name = name
	v.Value = value
	v.Parent = parent
end

function Swap.swap(planJson: string, modelIds: { number }): { swapped: number, problems: { string } }
	local plan = HttpService:JSONDecode(planJson) :: { PlanEntry }
	local templates = loadTemplates(modelIds)
	local root = mapRoot()
	local backup = backupFolder()
	local problems = {}
	local swapped = 0
	for i, entry in plan do
		local template = templates[entry.name]
		if template == nil then
			table.insert(problems, `no uploaded mesh named {entry.name}`)
			continue
		end
		local centre = Vector3.new(entry.centre[1], entry.centre[2], entry.centre[3])
		for _, path in entry.paths do
			local union, count = findUnion(root, path)
			if union == nil then
				table.insert(problems, `{path}: {count} unions found`)
				continue
			end
			local originalParent = union.Parent :: Instance
			local part = template:Clone()
			part:ClearAllChildren()
			copyLook(union, part, centre)
			part.Parent = originalParent
			-- Set after parenting: on an unparented clone the engine resets it to Default, which
			-- builds and replicates a collision hull (about 0.3 MB more per join for this map).
			-- No collide, query or touch on these, so a box is enough.
			part.CollisionFidelity = Enum.CollisionFidelity.Box
			local slot = Instance.new("Folder")
			slot.Name = union.Name
			objectValue("OriginalParent", originalParent, slot)
			objectValue("Replacement", part, slot)
			union.Parent = slot
			slot.Parent = backup
			swapped += 1
		end
		if i % 20 == 0 then
			task.wait()
		end
	end
	return { swapped = swapped, problems = problems }
end

function Swap.undo(): number
	local backup = ServerStorage:FindFirstChild(BACKUP_NAME)
	if backup == nil then
		return 0
	end
	local restored = 0
	for _, slot in backup:GetChildren() do
		local parentValue = slot:FindFirstChild("OriginalParent")
		local replacementValue = slot:FindFirstChild("Replacement")
		local union = slot:FindFirstChildWhichIsA("UnionOperation")
		if union == nil or parentValue == nil or not parentValue:IsA("ObjectValue") or parentValue.Value == nil then
			continue
		end
		if replacementValue ~= nil and replacementValue:IsA("ObjectValue") and replacementValue.Value ~= nil then
			replacementValue.Value:Destroy()
		end
		union.Parent = parentValue.Value
		slot:Destroy()
		restored += 1
	end
	if #backup:GetChildren() == 0 then
		backup:Destroy()
	end
	return restored
end

return Swap
