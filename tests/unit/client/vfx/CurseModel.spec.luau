--!strict
-- Curse visuals' rules (#23): reading CurseState, spacing the Sauce Trail splats, Butter Fingers pips.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CurseModel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CurseModel)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)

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

describe("CurseModel.buttered (#138)", function()
	it(
		"keeps a hand in butter until its slow reload is over: the server spends the use as the reload starts",
		function()
			local two, one = { endsAt = 100, usesLeft = 2 }, { endsAt = 100, usesLeft = 1 }
			expect(CurseModel.buttered(two, 10, false)).toBe(2)
			expect(CurseModel.buttered(one, 10, true)).toBe(2) -- the first slow reload runs
			expect(CurseModel.buttered(one, 10, false)).toBe(1) -- and is over
			expect(CurseModel.buttered(nil, 10, true)).toBe(1) -- the last one runs: the server dropped the Curse already
			expect(CurseModel.buttered(nil, 10, false)).toBe(0)
		end
	)

	it("follows the slow reload through a weapon swap: the attribute only tells the held weapon's", function()
		local slow = CurseModel.slowUntil(0, 0.02, 103) -- a use was spent 0.02 s ago, that reload ends at 103
		expect(slow).toBe(103)
		expect(CurseModel.slowUntil(slow, 0.3, 0)).toBe(103) -- swapped away
		expect(CurseModel.slowUntil(slow, 1.5, 104)).toBe(103) -- the other weapon's own reload is not slow
		expect(CurseModel.slowUntil(slow, 2.5, 103)).toBe(103) -- back in the hand
		expect(CurseModel.slowUntil(slow, 0, 109)).toBe(109) -- the next slow one
		expect(CurseModel.slowUntil(0, math.huge, 103)).toBe(0) -- no use spent: a reload like any other
	end)

	it("counts no more than two hands, and none once the Curse ran out", function()
		expect(CurseModel.buttered({ endsAt = 100, usesLeft = 2 }, 10, true)).toBe(2) -- a reload from before the Curse
		expect(CurseModel.buttered({ endsAt = 100, usesLeft = 2 }, 101, false)).toBe(0)
	end)
end)

describe("CurseModel.contrast (#145)", function()
	local hex = Color3.fromHex
	local ink = UiStyle.Colors.Ink
	-- Floors as drawn at eye 4.7, sampled from captures (vault: Grandma's Backyard I-99, Cafeteria Clash Final Art).
	local floors: { [string]: Color3 } = {
		backyardLawnSun = hex("#B5DBA2"),
		backyardLawnIssue = hex("#92C991"),
		backyardLawnShade = hex("#5E9B62"),
		backyardPavingSun = hex("#E3DBC6"),
		backyardPathShade = hex("#A7A79E"),
		cafeteriaCreamFloor = UiStyle.World.CreamFloor,
	}

	it("is the WCAG ratio: 1 for the same colour, 21 for black on white, either way round", function()
		expect(CurseModel.contrast(ink, ink)).toBeCloseTo(1, 5)
		expect(CurseModel.contrast(Color3.new(0, 0, 0), Color3.new(1, 1, 1))).toBeCloseTo(21, 3)
		expect(CurseModel.contrast(Color3.new(1, 1, 1), Color3.new(0, 0, 0))).toBeCloseTo(21, 3)
	end)

	it("shows why the edge is needed: curse green alone is under the bar on the sunlit lawn", function()
		expect(CurseModel.contrast(hex("#A5F01A"), floors.backyardLawnSun)).toBeLessThan(CurseModel.MIN_CONTRAST)
	end)

	it("the Ink edge clears the bar on every floor of both maps", function()
		for name, floor in floors do
			local ratio = CurseModel.contrast(ink, floor)
			if ratio < CurseModel.MIN_CONTRAST then
				error(`Ink on {name}: contrast {ratio}, the bar is {CurseModel.MIN_CONTRAST}`)
			end
		end
	end)

	it("the Ink edge clears the bar against the green it surrounds, sunlit and shaded", function()
		expect(CurseModel.contrast(ink, UiStyle.Colors.Curse)).toBeGreaterThanOrEqual(CurseModel.MIN_CONTRAST)
		expect(CurseModel.contrast(ink, hex("#A5F01A"))).toBeGreaterThanOrEqual(CurseModel.MIN_CONTRAST)
		expect(CurseModel.contrast(ink, hex("#59BC07"))).toBeGreaterThanOrEqual(CurseModel.MIN_CONTRAST)
	end)
end)

describe("CurseModel.beside", function()
	it("puts the curse card right next to the Leader's icons and name, not behind them (#266)", function()
		for _, marker in { 38, 116, 188 } do -- px: one icon, a middling name, the widest name
			local left = CurseModel.beside(marker, 44) * 44 - 22 -- its left edge from the head's middle
			expect(left).toBeGreaterThanOrEqual(marker / 2)
			expect(left).toBeLessThanOrEqual(marker / 2 + 8)
		end
	end)

	it("stays over the head when nothing else is there", function()
		expect(CurseModel.beside(0, 44)).toBe(0)
	end)
end)

describe("CurseModel.readAimed (#109)", function()
	it("reads one player's thrown Curse as the state the looks are drawn from", function()
		local butter = CurseModel.readAimed({ target = 7, cardId = "ButterFingers", endsAt = 50, usesLeft = 2 })
		expect(butter).toEqual({ target = 7, butter = { endsAt = 50, usesLeft = 2 } })
		expect(CurseModel.readAimed({ target = -4, cardId = "SauceTrail", endsAt = 50 })).toEqual({
			target = -4,
			sauce = { endsAt = 50 },
		})
	end)

	it("reads nothing on them when it is over or only immune, and Melon Head as a Curse with no look here", function()
		expect(CurseModel.readAimed({ target = 7, immune = true })).toEqual({ target = 7 })
		local melon = CurseModel.readAimed({ target = 7, cardId = "MelonHead", endsAt = 50 })
		expect(melon).toEqual({ target = 7, melon = { endsAt = 50 } })
		expect(CurseModel.added({}, melon)).toEqual({}) -- the server grows the head, no look of ours comes with it
		expect(CurseModel.readAimed("nonsense")).toEqual({})
	end)
end)
