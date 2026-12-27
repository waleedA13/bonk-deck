--!strict
-- The round loop on a loaded map (#98): at the start of each match's Intermission the next map goes in, and the
-- loop only uses that map's spawn pads and storm points, never a tagged part outside it. Stand-ins, the loop
-- stepped by hand, a spec map folder in place of ServerStorage.Maps.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local MapService = require(ServerScriptService.Server.Maps.MapService)
local MapVoteService = require(ServerScriptService.Server.Maps.MapVoteService)
local RoundService = require(ServerScriptService.Server.Rounds.RoundService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterAll = JestGlobals.afterAll

local A, B = -971, -972
local models: { Model } = {}
local bodyOf: { [number]: Model } = {}
local slow = false -- respawns take a while, like LoadCharacterAsync
local failNext: { [number]: boolean } = {} -- this participant's next respawn fails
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
-- not part of any map: several, so a loop that took them would miss the map's pad and point almost every time
local loose: { BasePart } = {}
for i = 1, 5 do
	local pad = part(workspace, "Spawn", Vector3.new(-400, 0, i * 10))
	pad:SetAttribute("SpawnIndex", i + 1)
	table.insert(loose, pad)
	table.insert(loose, part(workspace, "StormCenter", Vector3.new(-400, 2, i * 10)))
end

local function join(id: number)
	RoundService.addParticipant(id, function(at: CFrame): Model?
		spawnedAt[id] = at.Position
		if slow then
			task.wait(0.3)
		end
		if failNext[id] then
			failNext[id] = nil
			return nil
		end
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
		bodyOf[id] = model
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
	MapVoteService.reset()
	MapService.unload()
	MapService.useFolder(nil)
	folder:Destroy()
	for _, p in loose do
		p:Destroy()
	end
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

	it("never counts a body out on the new map's kill floor while it waits to respawn", function()
		-- the next map's kill floor sits above the old map's floor
		local high = Instance.new("Model")
		high.Name = "SpecRoundMapHigh"
		part(high, "Spawn", Vector3.new(-800, 200, 0)):SetAttribute("SpawnIndex", 1)
		part(high, "KillFloor", Vector3.new(-800, 150, 0))
		high.Parent = folder
		slow = true
		RoundService.removeParticipant(B)
		RoundService.step(RoundService.snapshot().endsAt)
		expect(RoundService.snapshot().phase).toBe("MatchEnd")
		join(B)
		task.wait(0.4)
		local old = bodyOf[A]
		RoundService.step(RoundService.snapshot().endsAt) -- MatchEnd -> Intermission on the high map
		expect(MapService.current()).toBe("SpecRoundMapHigh")
		RoundService.step(workspace:GetServerTimeNow()) -- the old bodies are still below the new kill floor
		expect((old:FindFirstChildOfClass("Humanoid") :: Humanoid).Health).toBeGreaterThan(0)
		task.wait(0.5)
		expect(bodyOf[A]).never.toBe(old)
		expect(math.round((spawnedAt[A] :: Vector3).X)).toBe(-800)
		slow = false
	end)

	it("takes away a held body whose respawn on the new map failed, so it comes back later", function()
		for _ = 1, 2 do -- the countdown ends: round 1 on the high map
			if RoundService.snapshot().phase == "Intermission" then
				RoundService.step(RoundService.snapshot().endsAt)
			end
		end
		expect(RoundService.snapshot().phase).toBe("Round")
		RoundService.removeParticipant(B)
		RoundService.step(RoundService.snapshot().endsAt)
		expect(RoundService.snapshot().phase).toBe("MatchEnd")
		join(B)
		task.wait(0.1)
		local old = bodyOf[A]
		failNext[A] = true
		RoundService.step(RoundService.snapshot().endsAt) -- MatchEnd -> Intermission, back on the first map
		expect(MapService.current()).toBe("SpecRoundMap")
		task.wait(0.1)
		expect(old.Parent).toBeNil() -- not left hanging where the old map was
		RoundService.step(workspace:GetServerTimeNow())
		expect(bodyOf[A]).toBe(old) -- no new body yet: it comes back with the Intermission's respawn
	end)

	it("opens the map vote after the awards and loads the winner at the next Intermission (#128, #25)", function()
		for _ = 1, 2 do -- round 1 on the first map
			if RoundService.snapshot().phase == "Intermission" then
				RoundService.step(RoundService.snapshot().endsAt)
			end
		end
		settle()
		expect(RoundService.snapshot().phase).toBe("Round")
		expect(MapVoteService.openPayload()).toBeNil() -- no vote during a match
		RoundService.removeParticipant(B)
		RoundService.step(RoundService.snapshot().endsAt)
		expect(RoundService.snapshot().phase).toBe("MatchEnd")
		local summary = RoundService.matchSummary()
		local awardsEndAt = if summary then summary.awardsEndAt else nil
		assert(awardsEndAt, "expected the summary to say when the awards end")
		RoundService.step(awardsEndAt - 0.01)
		expect(MapVoteService.openPayload()).toBeNil() -- the awards are still up
		RoundService.step(awardsEndAt)
		local open = MapVoteService.openPayload()
		assert(open, "expected the vote to open when the awards end")
		expect(open.endsAt).toBe(RoundService.snapshot().endsAt)
		expect(math.abs(open.endsAt - awardsEndAt - Config.MapVote.Seconds)).toBeLessThan(0.001)
		local ids = { open.choices[1].id, open.choices[2].id }
		table.sort(ids)
		expect(ids).toEqual({ "SpecRoundMap", "SpecRoundMapHigh" })
		-- the rotation alone would go to the high map next: vote to stay
		expect((MapVoteService.vote(A, { mapId = "SpecRoundMap" }, workspace:GetServerTimeNow()))).toBe(true)
		join(B)
		settle()
		RoundService.step(RoundService.snapshot().endsAt) -- MatchEnd -> Intermission
		expect(MapVoteService.openPayload()).toBeNil()
		expect(MapService.current()).toBe("SpecRoundMap")
		expect((MapVoteService.lastResult() :: any).byVote).toBe(true)
	end)

	it("drops a vote the server was too slow to open: none opens in the next match", function()
		local function toRound()
			for _ = 1, 2 do
				if RoundService.snapshot().phase == "Intermission" then
					RoundService.step(RoundService.snapshot().endsAt)
				end
			end
			settle()
			expect(RoundService.snapshot().phase).toBe("Round")
		end
		toRound()
		RoundService.removeParticipant(B)
		RoundService.step(RoundService.snapshot().endsAt)
		expect(RoundService.snapshot().phase).toBe("MatchEnd")
		join(B)
		settle()
		RoundService.step(RoundService.snapshot().endsAt) -- one step over the awards' end and MatchEnd's
		expect(RoundService.snapshot().phase).toBe("Intermission")
		toRound()
		local humanoid = bodyOf[B]:FindFirstChildOfClass("Humanoid") :: Humanoid
		humanoid.Health = 0
		settle()
		RoundService.step(RoundService.snapshot().endsAt - 1)
		expect(RoundService.snapshot().phase).toBe("Draft")
		RoundService.step(RoundService.snapshot().endsAt - 1)
		expect(MapVoteService.openPayload()).toBeNil()
	end)
end)
