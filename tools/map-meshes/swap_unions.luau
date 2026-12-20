--!strict
-- Swaps a map's art unions for MeshParts that use the uploaded meshes (#85), and back.
--
-- Set MAP_NAME to the map Model's name (found at ServerStorage.Maps.<MAP_NAME>, else
-- Workspace.<MAP_NAME>), then run in Studio (Edit) through the Studio MCP or the command bar:
--   local Swap = <this file's source as a function>
--   Swap.swap(planJson, { modelId1, modelId2, ... })
--   Swap.undo()
--
-- planJson is a JSON array made from manifest.json by make_plan.py: { name, centre, paths }, with
-- paths relative to the map. Several sibling models share a name (more than one "Bin"
-- under LowProps), so a path is followed through every same-named child and must end at exactly one
-- union. Each union moves into ServerStorage.I85UnionBackup inside a folder that also holds an
-- ObjectValue for its original parent and one for its MeshPart, so undo puts it back exactly.
-- Both calls are one Studio undo step each. Nothing is published or saved here.

local AssetService = game:GetService("AssetService")
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local HttpService = game:GetService("HttpService")
local ServerStorage = game:GetService("ServerStorage")

local MAP_NAME = "CafeteriaClash"
local BACKUP_NAME = "I85UnionBackup"
local WHITE = Color3.new(1, 1, 1)

type PlanEntry = { name: string, centre: { number }, paths: { string } }

local Swap = {}

local function mapRoot(): Instance
	local maps = ServerStorage:FindFirstChild("Maps")
	local root = if maps ~= nil then maps:FindFirstChild(MAP_NAME) else nil
	if root == nil then
		root = workspace:FindFirstChild(MAP_NAME)
	end
	assert(root ~= nil, `map {MAP_NAME} not found at ServerStorage.Maps.{MAP_NAME} or Workspace.{MAP_NAME}`)
	return root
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

-- Loads every uploaded Model and returns its MeshParts by name, plus the containers to destroy.
local function loadTemplates(modelIds: { number }): ({ [string]: MeshPart? }, { Instance })
	local templates: { [string]: MeshPart? } = {}
	local containers = {}
	for _, id in modelIds do
		local container = AssetService:LoadAssetAsync(id)
		table.insert(containers, container)
		for _, d in container:GetDescendants() do
			if d:IsA("MeshPart") then
				if templates[d.Name] ~= nil then
					error(`mesh name {d.Name} appears twice in the uploads`)
				end
				templates[d.Name] = d
			end
		end
	end
	return templates, containers
end

local function readCentre(entry: PlanEntry): Vector3?
	local c = entry.centre
	if type(c) ~= "table" or #c ~= 3 then
		return nil
	end
	for _, v in c do
		if type(v) ~= "number" then
			return nil
		end
	end
	return Vector3.new(c[1], c[2], c[3])
end

-- Why a union can't be swapped with this tool, or nil when it can.
local function refusal(union: UnionOperation): string?
	if union.UsePartColor then
		return "uses its part colour (the mesh carries vertex colours; keep it a union)"
	end
	if union.CanCollide or union.CanQuery or union.CanTouch then
		return "collides, queries or touches (the swap gives a box hull; keep it a union or rebuild its collision)"
	end
	return nil
end

-- centre is the mesh's bounding-box centre in its own units; a resized union scales it.
local function copyLook(union: UnionOperation, part: MeshPart, centre: Vector3)
	local scale = union.Size / part.MeshSize
	local offset = centre * scale
	part.Name = union.Name
	part.Size = union.Size
	part.CFrame = union.CFrame * CFrame.new(offset)
	part.PivotOffset = CFrame.new(-offset) * union.PivotOffset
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
	for _, tag in union:GetTags() do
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

local function swapAll(planJson: string, modelIds: { number }): { swapped: number, problems: { string } }
	local plan = HttpService:JSONDecode(planJson) :: { PlanEntry }
	local templates, containers = loadTemplates(modelIds)
	local root = mapRoot()
	local backup = backupFolder()
	local problems = {}
	local swapped = 0
	for i, entry in plan do
		local template = templates[entry.name]
		local centre = readCentre(entry)
		if template == nil or centre == nil then
			table.insert(problems, `{entry.name}: no uploaded mesh of that name, or a bad centre`)
			continue
		end
		for _, path in entry.paths do
			local union, count = findUnion(root, path)
			if union == nil then
				table.insert(problems, `{path}: {count} unions found`)
				continue
			end
			local why = refusal(union)
			if why ~= nil then
				table.insert(problems, `{path}: {why}`)
				continue
			end
			local originalParent = union.Parent :: Instance
			local part = template:Clone()
			part:ClearAllChildren()
			copyLook(union, part, centre)
			-- The backup slot exists before the MeshPart goes in, so undo can always find both.
			local slot = Instance.new("Folder")
			slot.Name = union.Name
			objectValue("OriginalParent", originalParent, slot)
			objectValue("Replacement", part, slot)
			union.Parent = slot
			slot.Parent = backup
			part.Parent = originalParent
			-- Set after parenting: on an unparented clone the engine resets it to Default, which
			-- builds and replicates a collision hull (about 0.3 MB more per join for this map).
			-- refusal() made sure the part doesn't collide, query or touch, so a box is enough.
			part.CollisionFidelity = Enum.CollisionFidelity.Box
			swapped += 1
		end
		if i % 20 == 0 then
			task.wait()
		end
	end
	for _, container in containers do
		container:Destroy()
	end
	return { swapped = swapped, problems = problems }
end

-- Returns how many unions were put back and the names of slots it had to skip.
local function undoAll(): (number, { string })
	local backup = ServerStorage:FindFirstChild(BACKUP_NAME)
	if backup == nil then
		return 0, {}
	end
	local restored = 0
	local skipped = {}
	for _, slot in backup:GetChildren() do
		local parentValue = slot:FindFirstChild("OriginalParent")
		local replacementValue = slot:FindFirstChild("Replacement")
		local union = slot:FindFirstChildWhichIsA("UnionOperation")
		if union == nil or parentValue == nil or not parentValue:IsA("ObjectValue") or parentValue.Value == nil then
			table.insert(skipped, slot.Name)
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
	return restored, skipped
end

-- Runs fn as one Studio undo step; cancels the step if fn errors.
local function recorded(name: string, fn: () -> any)
	local id = ChangeHistoryService:TryBeginRecording(name)
	local ok, err = pcall(fn)
	if id ~= nil then
		ChangeHistoryService:FinishRecording(
			id,
			if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel
		)
	end
	if not ok then
		error(err, 0)
	end
end

function Swap.swap(planJson: string, modelIds: { number }): { swapped: number, problems: { string } }
	local result = { swapped = 0, problems = {} }
	recorded("I85 swap unions for meshes", function()
		result = swapAll(planJson, modelIds)
		return nil
	end)
	return result
end

function Swap.undo(): (number, { string })
	local restored, skipped = 0, {}
	recorded("I85 put the unions back", function()
		restored, skipped = undoAll()
		return nil
	end)
	return restored, skipped
end

return Swap
