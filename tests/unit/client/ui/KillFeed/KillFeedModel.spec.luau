--!strict
-- The kill feed's lines (#17): newest on top, a few at a time, each fading after a few seconds.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local KillFeedModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.KillFeed.KillFeedModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local ME = 7

describe("KillFeedModel.push", function()
	it("puts the newest knockout on top", function()
		local feed = KillFeedModel.new()
		KillFeedModel.push(feed, { victim = 1, attacker = 2, weaponId = "ChickenBlaster" }, ME, 0)
		KillFeedModel.push(feed, { victim = 3, attacker = 4, weaponId = "NoodleSniper" }, ME, 1)
		expect(feed.lines[1].victim).toBe(3)
		expect(feed.lines[2].victim).toBe(1)
	end)

	it("keeps at most MAX_LINES, dropping the oldest", function()
		local feed = KillFeedModel.new()
		for i = 1, KillFeedModel.MAX_LINES + 2 do
			KillFeedModel.push(feed, { victim = i, attacker = 99, weaponId = "ChickenBlaster" }, ME, i)
		end
		expect(#feed.lines).toBe(KillFeedModel.MAX_LINES)
		expect(feed.lines[1].victim).toBe(KillFeedModel.MAX_LINES + 2)
	end)

	it("marks lines where you knocked someone out or got knocked out", function()
		local feed = KillFeedModel.new()
		KillFeedModel.push(feed, { victim = 1, attacker = ME, weaponId = "ChickenBlaster" }, ME, 0)
		KillFeedModel.push(feed, { victim = ME, attacker = 1, weaponId = "ChickenBlaster" }, ME, 0)
		KillFeedModel.push(feed, { victim = 2, attacker = 3, weaponId = "ChickenBlaster" }, ME, 0)
		expect(feed.lines[3].mine).toBe(true)
		expect(feed.lines[2].mine).toBe(true)
		expect(feed.lines[1].mine).toBe(false)
	end)

	it("keeps a knockout with no attacker or weapon (storm, kill floor)", function()
		local feed = KillFeedModel.new()
		expect(KillFeedModel.push(feed, { victim = 1 }, ME, 0)).toBe(true)
		expect(feed.lines[1].attacker).toBeNil()
		expect(feed.lines[1].icon).toBe("Storm")
	end)

	it("drops a payload that isn't a knockout", function()
		local feed = KillFeedModel.new()
		expect(KillFeedModel.push(feed, nil, ME, 0)).toBe(false)
		expect(KillFeedModel.push(feed, { victim = "1" }, ME, 0)).toBe(false)
		expect(KillFeedModel.push(feed, { victim = 1, attacker = "2" }, ME, 0)).toBe(false)
		expect(#feed.lines).toBe(0)
	end)
end)

describe("KillFeedModel.icon", function()
	it("maps each weapon to its icon and anything else to a plain one", function()
		expect(KillFeedModel.icon("ChickenBlaster")).toBe("ChickenBlaster")
		expect(KillFeedModel.icon("NoodleSniper")).toBe("NoodleSniper")
		expect(KillFeedModel.icon("SomethingNew")).toBe("Generic")
		expect(KillFeedModel.icon(nil)).toBe("Storm")
	end)
end)

describe("KillFeedModel.names", function()
	it("keeps the names of a line whose players leave while it is still up", function()
		local feed = KillFeedModel.new()
		KillFeedModel.push(feed, { victim = 1, attacker = 2, weaponId = "ChickenBlaster" }, ME, 0)
		local here: { [number]: string } = { "Pickle", "Waffle" }
		local function look(id: number): string
			return here[id] or "Player"
		end
		expect({ KillFeedModel.names(feed.lines[1], look) }).toEqual({ "Pickle", "Waffle" })
		table.clear(here)
		expect({ KillFeedModel.names(feed.lines[1], look) }).toEqual({ "Pickle", "Waffle" })
	end)

	it("has no attacker for the storm", function()
		local feed = KillFeedModel.new()
		KillFeedModel.push(feed, { victim = 1 }, ME, 0)
		local victim, attacker = KillFeedModel.names(feed.lines[1], tostring :: any)
		expect(victim).toBe("1")
		expect(attacker).toBeNil()
	end)
end)

describe("KillFeedModel.prune", function()
	it("removes lines older than LINE_SECONDS and says whether anything changed", function()
		local feed = KillFeedModel.new()
		KillFeedModel.push(feed, { victim = 1 }, ME, 0)
		KillFeedModel.push(feed, { victim = 2 }, ME, 3)
		expect(KillFeedModel.prune(feed, KillFeedModel.LINE_SECONDS - 0.1)).toBe(false)
		expect(KillFeedModel.prune(feed, KillFeedModel.LINE_SECONDS + 0.1)).toBe(true)
		expect(#feed.lines).toBe(1)
		expect(feed.lines[1].victim).toBe(2)
	end)
end)

describe("KillFeedModel.name", function()
	it("shortens long names so a line fits on a phone", function()
		expect(KillFeedModel.name("Pickle")).toBe("Pickle")
		expect(#KillFeedModel.name(string.rep("a", 40))).toBe(KillFeedModel.NAME_MAX)
		expect(KillFeedModel.name("")).toBe("?")
	end)

	it("cuts by characters, never through one, so non-Latin names stay whole", function()
		local long = string.rep("ж", 20) -- 2 bytes each
		local cut = KillFeedModel.name(long)
		expect((utf8.len(cut))).toBe(KillFeedModel.NAME_MAX) -- parentheses keep only the first return value
		expect(KillFeedModel.name("João")).toBe("João")
	end)
end)
