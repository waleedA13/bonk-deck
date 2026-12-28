--!strict
-- The kill feed's lines (#17): newest on top, a few at a time, each fading after a few seconds.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local HudModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.HudModel)
local KillFeedModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.KillFeed.KillFeedModel)
local TouchLayout = require(StarterPlayer.StarterPlayerScripts.Client.Input.TouchLayout)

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

	it("keeps the attacker's knockouts in a row, and nothing below 2 (#315)", function()
		local feed = KillFeedModel.new()
		for _, streak in { 3, 1, "3" :: any } do
			KillFeedModel.push(feed, { victim = 1, attacker = 2, weaponId = "ChickenBlaster", streak = streak }, ME, 0)
		end
		expect(feed.lines[3].streak).toBe(3)
		expect(feed.lines[2].streak).toBeNil()
		expect(feed.lines[1].streak).toBeNil()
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
		expect(KillFeedModel.icon("StarterPistol")).toBe("StarterPistol")
		expect(KillFeedModel.icon("ChickenBlaster")).toBe("ChickenBlaster")
		expect(KillFeedModel.icon("NoodleSniper")).toBe("NoodleSniper")
		expect(KillFeedModel.icon("FoodLauncher")).toBe("FoodLauncher")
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

describe("KillFeedModel.layout", function()
	-- Safe areas under Roblox's top bar: the smallest phone, the Galaxy A06, two common phones, a tablet and PC.
	local SAFE = {
		Vector2.new(568, 262),
		Vector2.new(705, 280),
		Vector2.new(667, 317),
		Vector2.new(748, 332),
		Vector2.new(1024, 710),
		Vector2.new(1280, 662),
		Vector2.new(1920, 1022),
	}

	it("shows two or three lines on short phones and all four on bigger screens", function()
		local lines = {}
		for i, safe in SAFE do
			lines[i] = KillFeedModel.layout(safe).lines
		end
		expect(lines).toEqual({ 2, 3, 4, 4, 4, 4, 4 })
	end)

	it("starts right under the top bar on phones only: on a computer Roblox's player list opens there", function()
		local tops = {}
		for i, safe in SAFE do
			tops[i] = KillFeedModel.layout(safe).top
		end
		expect(tops).toEqual({ 8, 8, 8, 8, 64, 64, 64 })
	end)

	it("keeps every line clear of the round timer and the touch buttons", function()
		for _, safe in SAFE do
			local l = KillFeedModel.layout(safe)
			local left = safe.X - KillFeedModel.RIGHT - KillFeedModel.lineWidth(l.nameWidth)
			local bottom = l.top + l.lines * (KillFeedModel.LINE_HEIGHT + KillFeedModel.LINE_GAP)
			local timerRight = safe.X / 2 + HudModel.Sizes.Pill.X / 2 * HudModel.scale(safe)
			expect(left).toBeGreaterThanOrEqual(timerRight)
			local buttons = TouchLayout.compute(safe, { left = 0, top = 0, right = 0, bottom = 0 })
			local highest = TouchLayout.highest(buttons)
			expect(bottom).toBeLessThan(highest.center.Y - highest.size / 2)
		end
	end)

	it("gives names their full width wherever there is room, and about six letters on the smallest phone", function()
		expect(KillFeedModel.layout(Vector2.new(1280, 662)).nameWidth).toBe(KillFeedModel.NAME_WIDTH)
		expect(KillFeedModel.layout(Vector2.new(568, 262)).nameWidth).toBeGreaterThan(48)
	end)

	it("keeps a line with a streak's tag as wide as the others, and the tag off the round timer (#315)", function()
		for _, safe in SAFE do
			local l = KillFeedModel.layout(safe)
			local names = KillFeedModel.nameWidth(l, true)
			local width = KillFeedModel.lineWidth(names) + KillFeedModel.TAG_ROOM
			expect(width).toBeLessThanOrEqual(KillFeedModel.lineWidth(l.nameWidth))
			local tagLeft = safe.X - KillFeedModel.RIGHT - width - KillFeedModel.TAG_OUT
			expect(tagLeft).toBeGreaterThanOrEqual((safe.X + HudModel.Sizes.Pill.X * HudModel.scale(safe)) / 2)
			expect(names).toBeGreaterThanOrEqual(43) -- about one letter less than the others
			expect(KillFeedModel.nameWidth(l, false)).toBe(l.nameWidth)
		end
	end)

	it("never goes below one line or a negative width before the screen has a size", function()
		local l = KillFeedModel.layout(Vector2.zero)
		expect(l.lines).toBe(1)
		expect(l.nameWidth).toBeGreaterThanOrEqual(0)
		expect(KillFeedModel.nameWidth(l, true)).toBeGreaterThanOrEqual(0)
	end)
end)
