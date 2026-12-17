--!strict
-- The map vote (#128) in the round loop: the match end screen opens a vote between two maps, votes count until it
-- closes, and the winner loads at the next Intermission; no votes or a tie keep the rotation's pick. Stand-ins, the
-- loop stepped by hand, a spec map folder in place of ServerStorage.Maps.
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

local A, B = -981, -982
local models: { Model } = {}

local folder = Instance.new("Folder")
folder.Name = "SpecVoteMaps"
for i, name in { "SpecVoteMapA", "SpecVoteMapB" } do
	local map = Instance.new("Model")
	map.Name = name
	map:SetAttribute("DisplayName", `Vote Map {i}`)
	local pad = Instance.new("Part")
	pad.Anchored = true
	pad.Size = Vector3.new(6, 1, 6)
	pad.Position = Vector3.new(600 * i, 0, 0)
	pad:SetAttribute("SpawnIndex", 1)
	CollectionService:AddTag(pad, "Spawn")
	pad.Parent = map
	map.Parent = folder
end

local function join(id: number)
	RoundService.addParticipant(id, function(at: CFrame): Model?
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

-- From an Intermission to the match end screen: round 1 starts, B leaves (so A wins and the match ends), B rejoins.
local function playToMatchEnd()
	for _ = 1, 2 do
		if RoundService.snapshot().phase == "Intermission" then
			RoundService.step(math.max(RoundService.snapshot().endsAt, workspace:GetServerTimeNow()))
		end
	end
	settle()
	expect(RoundService.snapshot().phase).toBe("Round")
	RoundService.removeParticipant(B)
	RoundService.step(RoundService.snapshot().endsAt)
	expect(RoundService.snapshot().phase).toBe("MatchEnd")
	join(B)
	settle()
end

afterAll(function()
	RoundService.removeParticipant(A)
	RoundService.removeParticipant(B)
	MapVoteService.close()
	for _, m in models do
		m:Destroy()
	end
	MapService.unload()
	MapService.useFolder(nil)
	folder:Destroy()
end)

describe("the map vote in the round loop", function()
	it("holds no vote before the first match: the rotation picks it", function()
		MapService.useFolder(folder)
		join(A)
		join(B)
		RoundService.step(workspace:GetServerTimeNow())
		expect(MapVoteService.snapshot()).toBeNil()
	end)

	it(
		"opens on the match end screen with two maps, the rotation's pick first, closing before the screen ends",
		function()
			playToMatchEnd()
			local vote = MapVoteService.snapshot()
			expect(vote).never.toBeNil()
			local v = vote :: MapVoteService.Snapshot
			expect(v.open).toBe(true)
			expect(#v.choices).toBe(2)
			expect(v.choices[1]).never.toBe(v.choices[2])
			for _, id in v.choices do
				expect(id == "SpecVoteMapA" or id == "SpecVoteMapB").toBe(true)
			end
			expect(v.counts).toEqual({ 0, 0 })
			expect(v.closesAt).toBe(RoundService.snapshot().endsAt - Config.MapVote.ResultSeconds)
		end
	)

	it("counts one live vote per player, only for an offered map, and loads the winner next match", function()
		local v = MapVoteService.snapshot() :: MapVoteService.Snapshot
		local pick, other = v.choices[1], v.choices[2]
		expect(MapVoteService.cast(A, pick)).toBe(true)
		expect(MapVoteService.cast(A, other)).toBe(true) -- changed: replaces the first
		expect(MapVoteService.cast(B, other)).toBe(true)
		expect(MapVoteService.cast(B, "NotAMap")).toBe(false)
		expect(MapVoteService.cast(B, 7)).toBe(false)
		expect((MapVoteService.snapshot() :: MapVoteService.Snapshot).counts).toEqual({ 0, 2 })

		RoundService.step(v.closesAt) -- the vote closes, the screen still shows
		local closed = MapVoteService.snapshot() :: MapVoteService.Snapshot
		expect(RoundService.snapshot().phase).toBe("MatchEnd")
		expect(closed.open).toBe(false)
		expect(closed.winner).toBe(other)
		expect(MapVoteService.cast(A, pick)).toBe(false) -- after the close
		expect((MapVoteService.snapshot() :: MapVoteService.Snapshot).counts).toEqual({ 0, 2 })

		RoundService.step(RoundService.snapshot().endsAt) -- MatchEnd -> Intermission
		settle()
		expect(RoundService.snapshot().phase).toBe("Intermission")
		expect(MapService.current()).toBe(other)
		expect(MapVoteService.snapshot()).toBeNil()
	end)

	it("keeps the rotation's pick when nobody votes", function()
		playToMatchEnd()
		local v = MapVoteService.snapshot() :: MapVoteService.Snapshot
		RoundService.step(RoundService.snapshot().endsAt) -- closes the vote and starts the Intermission in one step
		settle()
		expect(MapService.current()).toBe(v.choices[1])
	end)

	it("keeps the rotation's pick on a tie, and a leaver's vote stops counting", function()
		playToMatchEnd()
		local v = MapVoteService.snapshot() :: MapVoteService.Snapshot
		MapVoteService.cast(A, v.choices[2])
		MapVoteService.cast(B, v.choices[1])
		MapVoteService.cast(-983, v.choices[2]) -- a third voter who then leaves
		MapVoteService.forget(-983)
		expect((MapVoteService.snapshot() :: MapVoteService.Snapshot).counts).toEqual({ 1, 1 })
		RoundService.step(v.closesAt)
		expect((MapVoteService.snapshot() :: MapVoteService.Snapshot).winner).toBe(v.choices[1])
		RoundService.step(RoundService.snapshot().endsAt)
		settle()
		expect(MapService.current()).toBe(v.choices[1])
	end)

	it("rate limits a player's votes", function()
		playToMatchEnd()
		local v = MapVoteService.snapshot() :: MapVoteService.Snapshot
		local player = { UserId = A } :: any
		local counted, last = 0, 0
		for i = 1, Config.MapVote.RequestsPerSecond + 3 do
			local choice = i % 2 + 1 -- every vote a change
			if MapVoteService.handle(player, v.choices[choice], 100) then
				counted += 1
				last = choice
			end
		end
		expect(counted).toBe(Config.MapVote.RequestsPerSecond)
		expect(MapVoteService.handle(player, v.choices[3 - last], 100.5)).toBe(false) -- same second, still limited
		expect(MapVoteService.handle(player, v.choices[3 - last], 101.5)).toBe(true) -- a new second
		MapVoteService.forget(A)
		expect(MapVoteService.trackedCount()).toBe(0)
		MapVoteService.close()
	end)
end)
