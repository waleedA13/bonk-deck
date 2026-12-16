--!strict
-- Curse visuals' rules (#23): reading CurseState, spacing the Sauce Trail splats, Butter Fingers pips.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CurseModel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CurseModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("CurseModel.read", function()
	it("reads the target and both curses", function()
		local s = CurseModel.read({
			target = 7,
			curses = {
				{ cardId = "SauceTrail", endsAt = 110 },
				{ cardId = "ButterFingers", endsAt = 160, usesLeft = 2 },
			},
		})
		expect(s.target).toBe(7)
		expect(s.sauce and s.sauce.endsAt).toBe(110)
		expect(s.butter and s.butter.usesLeft).toBe(2)
	end)

	it("treats a bad or empty payload as no curse", function()
		for _, bad in { nil :: any, 5, {}, { target = "x", curses = {} }, { target = 7, curses = "no" } } do
			local s = CurseModel.read(bad)
			expect(s.target).toBe(nil)
			expect(s.sauce).toBe(nil)
			expect(s.butter).toBe(nil)
		end
	end)

	it("drops entries with a bad end time or an unknown card", function()
		local s = CurseModel.read({
			target = 7,
			curses = {
				{ cardId = "SauceTrail", endsAt = 0 / 0 },
				{ cardId = "Mystery", endsAt = 100 },
				{ cardId = "ButterFingers", endsAt = 100, usesLeft = 0 },
			},
		})
		expect(s.sauce).toBe(nil)
		expect(s.butter).toBe(nil) -- no uses left: nothing to show
	end)
end)

describe("CurseModel.active", function()
	it("is on until its end time", function()
		expect(CurseModel.active({ endsAt = 10 }, 9.9)).toBe(true)
		expect(CurseModel.active({ endsAt = 10 }, 10)).toBe(false)
		expect(CurseModel.active(nil, 0)).toBe(false)
	end)
end)

describe("CurseModel.added", function()
	it("lists curses that are new since the last state", function()
		local before = CurseModel.read({ target = 7, curses = { { cardId = "SauceTrail", endsAt = 10 } } })
		local after = CurseModel.read({
			target = 7,
			curses = { { cardId = "SauceTrail", endsAt = 10 }, { cardId = "ButterFingers", endsAt = 20, usesLeft = 2 } },
		})
		expect(CurseModel.added(before, after)).toEqual({ "ButterFingers" })
		expect(CurseModel.added(after, after)).toEqual({})
	end)

	it("counts every curse as new when the target changes", function()
		local a = CurseModel.read({ target = 7, curses = { { cardId = "SauceTrail", endsAt = 10 } } })
		local b = CurseModel.read({ target = 8, curses = { { cardId = "SauceTrail", endsAt = 10 } } })
		expect(CurseModel.added(a, b)).toEqual({ "SauceTrail" })
	end)

	it("does not call a spent Butter Fingers use a new curse", function()
		local a = CurseModel.read({ target = 7, curses = { { cardId = "ButterFingers", endsAt = 20, usesLeft = 2 } } })
		local b = CurseModel.read({ target = 7, curses = { { cardId = "ButterFingers", endsAt = 20, usesLeft = 1 } } })
		expect(CurseModel.added(a, b)).toEqual({})
	end)
end)

describe("CurseModel.shouldDrop", function()
	it("drops the first splat at once", function()
		expect(CurseModel.shouldDrop(nil, Vector3.zero, 0)).toBe(true)
	end)

	it("waits for the Leader to move a splat's spacing", function()
		local last = { position = Vector3.zero, at = 0 }
		expect(CurseModel.shouldDrop(last, Vector3.new(CurseModel.SPLAT_SPACING - 0.1, 0, 0), 1)).toBe(false)
		expect(CurseModel.shouldDrop(last, Vector3.new(CurseModel.SPLAT_SPACING, 0, 0), 1)).toBe(true)
	end)

	it("never drops faster than the minimum interval, even at dash speed", function()
		local last = { position = Vector3.zero, at = 0 }
		expect(CurseModel.shouldDrop(last, Vector3.new(50, 0, 0), CurseModel.SPLAT_INTERVAL / 2)).toBe(false)
	end)

	it("keeps the live splats under the pool at the fastest drop rate", function()
		expect(math.ceil(CurseModel.SPLAT_LIFE / CurseModel.SPLAT_INTERVAL) <= CurseModel.SPLAT_POOL).toBe(true)
	end)
end)

describe("CurseModel.pips", function()
	it("shows one pip per slowed reload left, at most two", function()
		expect(CurseModel.pips(2)).toBe(2)
		expect(CurseModel.pips(1)).toBe(1)
		expect(CurseModel.pips(nil)).toBe(0)
		expect(CurseModel.pips(9)).toBe(CurseModel.MAX_PIPS)
	end)
end)
