--!strict
-- MapService (#98): one map per match, cloned from a folder of map Models into Workspace; only the loaded map's
-- tagged parts count. Runs with a spec folder in place of ServerStorage.Maps.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local MapService = require(ServerScriptService.Server.Maps.MapService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterAll = JestGlobals.afterAll

local function tagged(parent: Instance, tag: string, name: string): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	CollectionService:AddTag(part, tag)
	part.Parent = parent
	return part
end

local function map(name: string, displayName: string?): Model
	local model = Instance.new("Model")
	model.Name = name
	if displayName then
		model:SetAttribute("DisplayName", displayName)
	end
	tagged(model, "Spawn", "Pad")
	tagged(model, "StormCenter", "Centre")
	tagged(model, "BotNode", "Node")
	return model
end

-- the loaded map's tagged parts that are in Workspace, by map name
local function liveTags(tag: string): { [string]: number }
	local counts: { [string]: number } = {}
	for _, part in CollectionService:GetTagged(tag) do
		if part:IsDescendantOf(workspace) and MapService.contains(part) then
			local model = part:FindFirstAncestorOfClass("Model")
			local name = if model then model.Name else "?"
			counts[name] = (counts[name] or 0) + 1
		end
	end
	return counts
end

local folder = Instance.new("Folder")
folder.Name = "SpecMaps"
local loaded: { string } = {}
local stopLoaded = MapService.onLoaded(function(id: string)
	table.insert(loaded, id)
end)

afterAll(function()
	stopLoaded()
	MapService.unload()
	MapService.useFolder(nil)
	folder:Destroy()
end)

describe("MapService", function()
	it("keeps the map already in Workspace when there is no map folder", function()
		MapService.useFolder(folder) -- empty
		expect(MapService.loadForMatch()).toBe(false)
		expect(MapService.current()).toBeNil()
		local loose = Instance.new("Part")
		loose.Parent = workspace
		expect(MapService.contains(loose)).toBe(true)
		loose:Destroy()
	end)

	it("loads one map into Workspace, and only its tags count", function()
		map("SpecMapA", "Spec Map A").Parent = folder
		map("SpecMapB").Parent = folder
		local stale = map("SpecMapB") -- a copy left in Workspace while editing
		stale.Parent = workspace
		local loose = tagged(workspace, "Spawn", "LoosePad")

		expect(MapService.loadForMatch()).toBe(true)
		local id = MapService.current() :: string
		expect(id == "SpecMapA" or id == "SpecMapB").toBe(true)
		expect(loaded[#loaded]).toBe(id)
		expect(workspace:FindFirstChild(id)).never.toBeNil()
		expect(stale.Parent).toBeNil() -- the stale copy is gone, so its tags can't double up
		expect(MapService.contains(loose)).toBe(false)
		expect(liveTags("Spawn")).toEqual({ [id] = 1 })
		expect(liveTags("StormCenter")).toEqual({ [id] = 1 })
		expect(liveTags("BotNode")).toEqual({ [id] = 1 })
		expect(workspace:GetAttribute("MapId")).toBe(id)
		expect(workspace:GetAttribute("MapName")).toBe(if id == "SpecMapA" then "Spec Map A" else "SpecMapB")
		-- the map template in the folder is never live
		expect(MapService.contains(folder:FindFirstChild(id) :: Instance)).toBe(false)
		loose:Destroy()
	end)

	it("swaps to the other map next match and leaves nothing of the old one", function()
		local before = MapService.current() :: string
		local oldModel = workspace:FindFirstChild(before) :: Instance
		expect(MapService.loadForMatch()).toBe(true)
		local after = MapService.current() :: string
		expect(after).never.toBe(before)
		expect(oldModel.Parent).toBeNil()
		expect(workspace:FindFirstChild(before)).toBeNil()
		expect(liveTags("Spawn")).toEqual({ [after] = 1 })
		expect(liveTags("BotNode")).toEqual({ [after] = 1 })
		expect(loaded[#loaded]).toBe(after)
	end)

	it("keeps the map in play when the next one can't be copied", function()
		local before = MapService.current() :: string
		local model = workspace:FindFirstChild(before)
		local broken = map("SpecMapBroken")
		broken.Archivable = false -- Clone() returns nil
		broken.Parent = folder
		local others: { Instance } = {}
		for _, child in folder:GetChildren() do
			if child ~= broken and child.Name ~= before then
				child.Parent = nil -- so the broken one is the only map to rotate to
				table.insert(others, child)
			end
		end
		expect(MapService.loadForMatch()).toBe(false)
		expect(MapService.current()).toBe(before)
		expect(workspace:FindFirstChild(before)).toBe(model)
		expect(liveTags("Spawn")).toEqual({ [before] = 1 })
		broken:Destroy()
		for _, child in others do
			child.Parent = folder
		end
	end)

	it("never removes a character that shares a map's name", function()
		local body = Instance.new("Model")
		body.Name = "SpecMapA" -- a player called SpecMapA
		Instance.new("Humanoid").Parent = body
		body.Parent = workspace
		MapService.loadForMatch()
		MapService.loadForMatch()
		expect(body.Parent).toBe(workspace)
		body:Destroy()
	end)

	it("keeps the same map loaded when it is the only one", function()
		for _, child in folder:GetChildren() do
			if child.Name ~= MapService.current() then
				child:Destroy()
			end
		end
		local model = workspace:FindFirstChild(MapService.current() :: string)
		local count = #loaded
		expect(MapService.loadForMatch()).toBe(false)
		expect(workspace:FindFirstChild(MapService.current() :: string)).toBe(model)
		expect(#loaded).toBe(count)
	end)
end)
