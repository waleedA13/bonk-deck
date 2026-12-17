--!strict
-- The round loop on a loaded map (#98): at the start of each match's Intermission the next map goes in, and the
-- loop only uses that map's spawn pads and storm points, never a tagged part outside it. Stand-ins, the loop
-- stepped by hand, a spec map folder in place of ServerStorage.Maps.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local MapService = require(ServerScriptService.Server.Maps.MapService)
local RoundService = require(ServerScriptService.Server.Rounds.RoundService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterAll = JestGlobals.afterAll

local A, B = -971, -972
local models: { Model } = {}
local spawnedAt: { [number]: Vector3 } = {}

local function part(parent: Instance, tag: string, at: Vector3): BasePart
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = Vector3.new(6, 1, 6)
	p.Position = at
	CollectionService:AddTag(p, tag)
	p.Parent = parent
	return p
end

local folder = Instance.new("Folder")
folder.Name = "SpecRoundMaps"
local map = Instance.new("Model")
map.Name = "SpecRoundMap"
part(map, "Spawn", Vector3.new(400, 0, 0)):SetAttribute("SpawnIndex", 1)
part(map, "StormCenter", Vector3.new(400, 2, 30))
map.Parent = folder
local loosePad = part(workspace, "Spawn", Vector3.new(-400, 0, 0)) -- not part of any map
local looseCentre = part(workspace, "StormCenter", Vector3.new(-400, 2, 30))

local function join(id: number)
	RoundService.addParticipant(id, function(at: CFrame): Model?
		spawnedAt[id] = at.Position
		local model = Instance.new("Model")
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Anchored = true
		root.Parent = model
		Instance.new("Humanoid").Parent = model
		model.PrimaryPart = root
		model:PivotTo(at)
		model.Parent = workspace
		table.insert(models, model)
		return model
	end)
end

local function settle()
	task.wait(0.1) -- spawns run in their own threads
end

afterAll(function()
	RoundService.removeParticipant(A)
	RoundService.removeParticipant(B)
	for _, m in models do
		m:Destroy()
	end
	MapService.unload()
	MapService.useFolder(nil)
	folder:Destroy()
	loosePad:Destroy()
	looseCentre:Destroy()
end)

describe("the round loop on a loaded map", function()
	it("loads the next map when a new match's Intermission starts, and spawns everyone on its pads", function()
		MapService.useFolder(folder)
		-- play a match down to MatchEnd: two in, round 1, one leaves
		join(A)
		join(B)
		local t = workspace:GetServerTimeNow()
		RoundService.step(t)
		RoundService.step(RoundService.snapshot().endsAt) -- the countdown ends: round 1
		expect(RoundService.snapshot().phase).toBe("Round")
		RoundService.removeParticipant(B)
		RoundService.step(RoundService.snapshot().endsAt)
		expect(RoundService.snapshot().phase).toBe("MatchEnd")
		join(B)
		RoundService.step(RoundService.snapshot().endsAt) -- MatchEnd -> Intermission
		settle()
		expect(RoundService.snapshot().phase).toBe("Intermission")
		expect(MapService.current()).toBe("SpecRoundMap")
		expect(workspace:FindFirstChild("SpecRoundMap")).never.toBeNil()
		for _, id in { A, B } do
			expect(math.round((spawnedAt[id] :: Vector3).X)).toBe(400) -- the map's pad, never the loose one
		end
	end)

	it("centres the storm on the loaded map's storm point", function()
		for _ = 1, 2 do -- the countdown (and the wait for players, if any) ends: round 1
			if RoundService.snapshot().phase == "Intermission" then
				RoundService.step(RoundService.snapshot().endsAt)
			end
		end
		settle()
		expect(RoundService.snapshot().phase).toBe("Round")
		local centre = RoundService.storm()
		expect(centre).never.toBeNil()
		expect(math.round((centre :: Vector3).X)).toBe(400)
		for _, id in { A, B } do
			expect(math.round((spawnedAt[id] :: Vector3).X)).toBe(400)
		end
	end)
end)
