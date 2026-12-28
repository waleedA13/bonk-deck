--!strict
-- The map vote (#128): MapVoteService opens a vote between two maps after the awards and takes votes through
-- its handler; at the next Intermission `loadNext` (what the round loop calls) closes it, has MapService load the
-- winner and announces the map that loaded. Runs with a spec folder in place of ServerStorage.Maps and calls the
-- service directly (no round loop, no clients).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local MapService = require(ServerScriptService.Server.Maps.MapService)
local MapVoteService = require(ServerScriptService.Server.Maps.MapVoteService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterAll = JestGlobals.afterAll

local folder = Instance.new("Folder")
folder.Name = "SpecVoteMaps"
for _, name in { "VoteMapA", "VoteMapB" } do
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("DisplayName", `Spec {name}`)
	model:SetAttribute("Icon", "rbxassetid://1")
	model.Parent = folder
end

local NOW = 1000
local ENDS = NOW + Config.MapVote.Seconds

beforeEach(function()
	MapVoteService.reset()
	MapService.unload()
	MapService.useFolder(folder)
	MapService.loadForMatch() -- the first match on a fresh server: the rotation picks
end)

afterAll(function()
	MapVoteService.reset()
	MapService.unload()
	MapService.useFolder(nil)
	folder:Destroy()
end)

local function other(id: string): string
	return if id == "VoteMapA" then "VoteMapB" else "VoteMapA"
end

describe("MapVoteService", function()
	it("knows before the vote opens whether there is one", function()
		expect(MapVoteService.canOpen()).toBe(true)
		expect(MapVoteService.openPayload()).toBeNil() -- asking opens nothing
		MapService.useFolder(nil)
		expect(MapVoteService.canOpen()).toBe(false)
	end)

	it("opens a vote between both maps, with names and icons for the screen", function()
		expect(MapVoteService.open(ENDS)).toBe(true)
		local open = MapVoteService.openPayload()
		assert(open, "expected an open vote")
		expect(open.endsAt).toBe(ENDS)
		expect(#open.choices).toBe(2)
		expect(open.choices[1].id).toBe("VoteMapA")
		expect(open.choices[1].name).toBe("Spec VoteMapA")
		expect(open.choices[1].icon).toBe("rbxassetid://1")
		expect(open.counts).toEqual({ 0, 0 })
	end)

	it("loads the map with the most votes at the next Intermission", function()
		local playing = MapService.current() :: string
		MapVoteService.open(ENDS)
		-- vote for the map that just played, so a win can't be the rotation's own pick
		expect((MapVoteService.vote(1, { mapId = playing }, NOW + 1))).toBe(true)
		expect((MapVoteService.vote(2, { mapId = playing }, NOW + 1))).toBe(true)
		expect((MapVoteService.vote(3, { mapId = other(playing) }, NOW + 1))).toBe(true)
		local open = MapVoteService.openPayload()
		assert(open, "expected an open vote")
		expect(open.counts[table.find({ "VoteMapA", "VoteMapB" }, playing) :: number]).toBe(2)
		MapVoteService.loadNext()
		expect(MapService.current()).toBe(playing)
		expect(workspace:GetAttribute("MapId")).toBe(playing) -- MapChosen and the attributes carry the result
		local result = MapVoteService.lastResult()
		assert(result, "expected a result")
		expect(result.id).toBe(playing)
		expect(result.byVote).toBe(true)
		expect(MapVoteService.openPayload()).toBeNil() -- closed
	end)

	it("keeps the rotation's pick on a tie and with no votes", function()
		local playing = MapService.current() :: string
		MapVoteService.open(ENDS)
		MapVoteService.vote(1, { mapId = "VoteMapA" }, NOW + 1)
		MapVoteService.vote(2, { mapId = "VoteMapB" }, NOW + 1)
		MapVoteService.loadNext()
		expect(MapService.current()).toBe(other(playing)) -- two maps: the rotation alternates
		expect((MapVoteService.lastResult() :: any).byVote).toBe(false)

		local now = MapService.current() :: string
		MapVoteService.canOpen() -- asked at the match's end, before the vote opens: the pick stays the same
		MapVoteService.open(ENDS)
		MapVoteService.loadNext()
		expect(MapService.current()).toBe(other(now))
	end)

	it("refuses votes after the end time, for maps not on offer, malformed ones, and too many a second", function()
		MapVoteService.open(ENDS)
		expect(select(2, MapVoteService.vote(1, { mapId = "VoteMapA" }, ENDS))).toBe("Closed")
		expect(select(2, MapVoteService.vote(2, { mapId = "Moon" }, NOW + 1))).toBe("NotOffered")
		expect(select(2, MapVoteService.vote(3, { mapId = 7 }, NOW + 1))).toBe("BadPayload")
		for _ = 1, Config.MapVote.RequestsPerSecond do
			MapVoteService.vote(4, { mapId = "VoteMapA" }, NOW + 2)
		end
		expect(select(2, MapVoteService.vote(4, { mapId = "VoteMapB" }, NOW + 2))).toBe("RateLimited")
		local open = MapVoteService.openPayload()
		assert(open, "expected an open vote")
		expect(open.counts).toEqual({ 1, 0 })
	end)

	it("plays the rotation's pick when the winner handed in isn't on offer", function()
		local playing = MapService.current() :: string
		MapService.offer()
		MapService.loadForMatch("Moon")
		expect(MapService.current()).toBe(other(playing))
	end)

	it("announces the map that loaded, not a winner that went away before the load", function()
		local extra = Instance.new("Model")
		extra.Name = "VoteMapC"
		extra.Parent = folder
		local ok, err = pcall(function()
			MapVoteService.open(ENDS)
			local open = MapVoteService.openPayload()
			assert(open, "expected an open vote")
			local fallback = select(2, MapService.offer()) :: string
			local winner = if open.choices[1].id == fallback then open.choices[2].id else open.choices[1].id
			MapVoteService.vote(1, { mapId = winner }, NOW + 1)
			local winnerModel = folder:FindFirstChild(winner) :: Instance
			winnerModel.Parent = nil -- taken out of storage before the load
			MapVoteService.loadNext()
			winnerModel.Parent = folder
			expect(MapService.current()).toBe(fallback)
			local result = MapVoteService.lastResult()
			assert(result, "expected a result")
			expect(result.id).toBe(fallback)
			expect(result.byVote).toBe(false)
		end)
		extra:Destroy()
		assert(ok, err)
	end)

	it("offers the same rotation pick again when a map on offer goes away before the load", function()
		local extra = Instance.new("Model")
		extra.Name = "VoteMapC"
		extra.Parent = folder
		local ok, err = pcall(function()
			local first, fallback = MapService.offer()
			assert(first and fallback, "expected an offer")
			local otherId = if first[1].id == fallback then first[2].id else first[1].id
			local otherModel = folder:FindFirstChild(otherId) :: Instance
			otherModel.Parent = nil
			local _, again = MapService.offer()
			otherModel.Parent = folder
			expect(again).toBe(fallback)
		end)
		extra:Destroy()
		assert(ok, err)
	end)

	it("refuses every vote while no vote is open", function()
		expect(select(2, MapVoteService.vote(1, { mapId = "VoteMapA" }, NOW + 1))).toBe("Closed")
	end)

	it("drops the vote of a player who leaves", function()
		MapVoteService.open(ENDS)
		MapVoteService.vote(1, { mapId = "VoteMapA" }, NOW + 1)
		MapVoteService.leave(1)
		expect((MapVoteService.openPayload() :: any).counts).toEqual({ 0, 0 })
	end)

	it("doesn't open a vote with only one map, and the round loop plays it as before", function()
		local b = folder:FindFirstChild("VoteMapB") :: Instance
		b.Parent = nil
		local ok, err = pcall(function()
			MapService.unload()
			MapService.loadForMatch()
			expect(MapVoteService.open(ENDS)).toBe(false)
			expect(MapVoteService.openPayload()).toBeNil()
			MapVoteService.loadNext()
			expect(MapService.current()).toBe("VoteMapA")
			expect(MapVoteService.lastResult()).toBeNil()
		end)
		b.Parent = folder
		assert(ok, err)
	end)
end)

return nil
