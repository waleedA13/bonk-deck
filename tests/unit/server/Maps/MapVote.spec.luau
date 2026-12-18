--!strict
-- MapVote (#128): the vote between two maps at the end of a match, pure. One live vote per voter, only an offered
-- map, nothing after the close; most votes wins, a tie or no votes keeps the rotation's pick.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local MapVote = require(ServerScriptService.Server.Maps.MapVote)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local ENDS = 100

local function vote(): MapVote.State
	return MapVote.new({ "Backyard", "Cafeteria" }, "Cafeteria", ENDS)
end

describe("MapVote.parse", function()
	it("takes exactly { mapId = <short string> }", function()
		expect(MapVote.parse({ mapId = "Backyard" })).toBe("Backyard")
	end)

	it("refuses anything else", function()
		for _, payload in
			{
				"Backyard",
				42,
				{},
				{ mapId = 3 },
				{ mapId = "Backyard", extra = true },
				{ map = "Backyard" },
				{ mapId = string.rep("x", 65) },
				{ mapId = "\255\254" },
			} :: { any }
		do
			expect(MapVote.parse(payload)).toBeNil()
		end
		expect(MapVote.parse(setmetatable({ mapId = "Backyard" }, {}))).toBeNil()
	end)
end)

describe("MapVote.cast", function()
	it("counts one vote per voter, and a changed vote replaces the old one", function()
		local state = vote()
		expect((MapVote.cast(state, 1, "Backyard", 50))).toBe(true)
		expect((MapVote.cast(state, 2, "Backyard", 50))).toBe(true)
		expect(MapVote.counts(state)).toEqual({ 2, 0 })
		expect((MapVote.cast(state, 1, "Cafeteria", 51))).toBe(true)
		expect(MapVote.counts(state)).toEqual({ 1, 1 })
	end)

	it("says whether the tally changed: the same vote again changes nothing", function()
		local state = vote()
		local _, _, changed = MapVote.cast(state, 1, "Backyard", 50)
		expect(changed).toBe(true)
		local ok, reason, again = MapVote.cast(state, 1, "Backyard", 50)
		expect(ok).toBe(true)
		expect(reason).toBeNil()
		expect(again).toBe(false)
	end)

	it("refuses a map that isn't on offer", function()
		local state = vote()
		local ok, reason = MapVote.cast(state, 1, "Moon", 50)
		expect(ok).toBe(false)
		expect(reason).toBe("NotOffered")
		expect(MapVote.counts(state)).toEqual({ 0, 0 })
	end)

	it("refuses a vote at or after the end time, and after the close", function()
		local state = vote()
		local ok, reason = MapVote.cast(state, 1, "Backyard", ENDS)
		expect(ok).toBe(false)
		expect(reason).toBe("Closed")
		local early = vote()
		MapVote.close(early)
		local okAfter, reasonAfter = MapVote.cast(early, 1, "Backyard", 50)
		expect(okAfter).toBe(false)
		expect(reasonAfter).toBe("Closed")
	end)

	it("drops a voter who leaves", function()
		local state = vote()
		MapVote.cast(state, 1, "Backyard", 50)
		expect(MapVote.withdraw(state, 1)).toBe(true)
		expect(MapVote.withdraw(state, 1)).toBe(false)
		expect(MapVote.counts(state)).toEqual({ 0, 0 })
	end)
end)

describe("MapVote.close", function()
	it("plays the map with the most votes", function()
		local state = vote()
		MapVote.cast(state, 1, "Backyard", 50)
		MapVote.cast(state, 2, "Backyard", 50)
		MapVote.cast(state, 3, "Cafeteria", 50)
		local winner, byVote = MapVote.close(state)
		expect(winner).toBe("Backyard")
		expect(byVote).toBe(true)
	end)

	it("keeps the rotation's pick on a tie", function()
		local state = vote()
		MapVote.cast(state, 1, "Backyard", 50)
		MapVote.cast(state, 2, "Cafeteria", 50)
		local winner, byVote = MapVote.close(state)
		expect(winner).toBe("Cafeteria")
		expect(byVote).toBe(false)
	end)

	it("keeps the rotation's pick with no votes", function()
		local winner, byVote = MapVote.close(vote())
		expect(winner).toBe("Cafeteria")
		expect(byVote).toBe(false)
	end)

	it("counts the rotation's pick winning on votes as a vote", function()
		local state = vote()
		MapVote.cast(state, 1, "Cafeteria", 50)
		local winner, byVote = MapVote.close(state)
		expect(winner).toBe("Cafeteria")
		expect(byVote).toBe(true)
	end)
end)

return nil
