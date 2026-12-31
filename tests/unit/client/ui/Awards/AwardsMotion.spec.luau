--!strict
-- The awards screen's timeline (#25, "Winning Hand"): what stands where at each moment of its ten seconds. Pure.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Awards = StarterPlayer.StarterPlayerScripts.Client.ui.Awards
local AwardRules = require(Awards.AwardRules)
local AwardsMotion = require(Awards.AwardsMotion)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local EXIT = AwardRules.SHOW_SECONDS - AwardsMotion.EXIT_SECONDS

describe("AwardsMotion's beats", function()
	it("gives every beat a moment of its own, the crown the first big one", function()
		local before = 0
		for _, moment in
			{ "LAND", "RISE", "HIT", "TITLE", "NAME", "STATS", "DEAL", "BAR", "XP", "LEVEL", "BRAIN", "PACK" }
		do
			local at = (AwardsMotion :: any)[moment]
			expect(at - before).toBeGreaterThanOrEqual(0.05)
			before = at
		end
		expect(AwardsMotion.CROWN).toBeGreaterThan(AwardsMotion.LAND)
	end)

	it("shows the giant card at once: no empty screen", function()
		expect(AwardsMotion.LAND).toBeLessThanOrEqual(0.25)
	end)

	it("says who won right after the crown lands", function()
		expect(AwardsMotion.TITLE - AwardsMotion.HIT).toBeLessThanOrEqual(0.15)
		expect(AwardsMotion.NAME - AwardsMotion.HIT).toBeLessThanOrEqual(0.25)
	end)

	it(
		"has every name and number readable within 2.6 seconds, a late start time included before the way out",
		function()
			for count = 1, 6 do
				for own = 0, count do
					for _, start in AwardsMotion.deals(count, if own > 0 then own else nil) do
						expect(start + AwardsMotion.DEAL_SECONDS + AwardsMotion.COUNT_SECONDS).toBeLessThan(2.6)
					end
				end
			end
			expect(AwardsMotion.PACK + 0.3 + AwardRules.LATE_SECONDS).toBeLessThanOrEqual(EXIT)
		end
	)
end)

describe("AwardsMotion.deals", function()
	it("deals one card at a time from the outside in, the player's own last", function()
		local function order(count: number, own: number?): { number }
			local starts = AwardsMotion.deals(count, own)
			local slots = {}
			for slot in starts do
				table.insert(slots, slot)
			end
			table.sort(slots, function(a, b)
				return starts[a] < starts[b]
			end)
			return slots
		end
		expect(order(6, 3)).toEqual({ 1, 6, 2, 5, 4, 3 })
		expect(order(6, 4)).toEqual({ 1, 6, 2, 5, 3, 4 })
		expect(order(6, nil)).toEqual({ 1, 6, 2, 5, 3, 4 })
		expect(order(3, nil)).toEqual({ 1, 3, 2 })
		expect(order(1, 1)).toEqual({ 1 })
		expect(AwardsMotion.deals(0, nil)).toEqual({})
	end)

	it("leaves the same beat between two cards", function()
		local starts = AwardsMotion.deals(6, 3)
		table.sort(starts)
		expect(starts[1]).toBe(AwardsMotion.DEAL)
		for i = 2, 6 do
			expect(starts[i] - starts[i - 1]).toBeCloseTo(0.11, 5)
		end
		expect(starts[6] + AwardsMotion.DEAL_SECONDS).toBeLessThan(AwardsMotion.XP)
	end)
end)

describe("AwardsMotion.card", function()
	it("flies from the pile to its place and stays", function()
		expect(AwardsMotion.card(0.4, 0.5)).toBe(0)
		expect(AwardsMotion.card(0.6, 0.5)).toBeGreaterThan(0.3)
		expect(AwardsMotion.card(0.5 + AwardsMotion.DEAL_SECONDS, 0.5)).toBe(1)
		expect(AwardsMotion.card(math.huge, 0.5)).toBe(1)
	end)
end)

describe("AwardsMotion.count", function()
	it("counts from 0 to exactly the number, and stays there", function()
		for _, value in { 0, 1, 7, 200 } do
			expect(AwardsMotion.count(0.5, 1, value)).toBe(0)
			local before = 0
			for step = 0, 40 do
				local now = AwardsMotion.count(1 + step / 100, 1, value)
				expect(now).toBeGreaterThanOrEqual(before)
				before = now
			end
			expect(AwardsMotion.count(1.01 + AwardsMotion.COUNT_SECONDS, 1, value)).toBe(value)
			expect(AwardsMotion.count(math.huge, 1, value)).toBe(value)
		end
	end)
end)

describe("AwardsMotion.sway", function()
	it("starts and ends in the calm place, never further out than its size", function()
		expect(AwardsMotion.sway(1, 1, 2, 0.3)).toBe(0)
		expect(AwardsMotion.sway(0.2, 1, 2, 0.3)).toBe(0)
		expect(AwardsMotion.sway(math.huge, 1, 2, 0.3)).toBe(0) -- Reduced Motion, and the finished picture
		local low, high, before = 0, 0, 0
		for step = 0, 600 do
			local now = AwardsMotion.sway(1 + step / 100, 1, 2, 0.3)
			expect(math.abs(now - before)).toBeLessThan(0.08) -- no jump
			low, high, before = math.min(low, now), math.max(high, now), now
		end
		expect(low).toBeLessThan(-0.99)
		expect(high).toBeGreaterThan(0.99)
		expect(math.max(-low, high)).toBeLessThanOrEqual(1)
	end)
end)

describe("AwardsMotion.pose", function()
	it("hides the winner, pops them up, lands them and strikes the pose", function()
		expect((AwardsMotion.pose(0))).toBe("Hidden")
		local _, to = AwardsMotion.pose(AwardsMotion.RISE + 0.05)
		expect(to).toBe("Pop")
		local from, rest, share = AwardsMotion.pose(1.5)
		expect(from).toBe("Victory")
		expect(rest).toBe("Victory")
		expect(share).toBe(0)
	end)

	it("cheers from the moment every card lies there, first the fist, then both arms, again and again", function()
		local seen: { string }, last = {}, ""
		for step = 0, 559 do
			local _, to = AwardsMotion.pose(AwardsMotion.CHEER + 0.001 + step / 100)
			if to ~= last then
				table.insert(seen, to)
				last = to
			end
		end
		expect(seen).toEqual({
			"Wind",
			"Punch",
			"Victory",
			"Coil",
			"Flex",
			"Victory",
			"Wind",
			"Punch",
			"Victory",
			"Coil",
			"Flex",
			"Victory",
		})
	end)

	it("never jumps from one pose to another", function()
		local before, was = "Hidden", 1
		for step = 0, 1200 do
			local from, to, share = AwardsMotion.pose(step / 200)
			if to ~= before then -- a new move starts where the last one ended
				expect(from == before or from == "Victory").toBe(true)
				expect(share).toBeLessThan(0.35)
				expect(was).toBeGreaterThan(0.85)
			end
			before, was = to, if from == to then 1 else share
		end
	end)

	it("rests in the victory pose under Reduced Motion", function()
		local from, to, share = AwardsMotion.pose(math.huge)
		expect({ from, to }).toEqual({ "Victory", "Victory" })
		expect(share).toBe(0)
		expect(AwardsMotion.hop(math.huge)).toBe(0)
	end)

	it("hops with each cheer and lands again", function()
		expect(AwardsMotion.hop(1.5)).toBe(0)
		local highest = 0
		for step = 0, 280 do
			local up = AwardsMotion.hop(AwardsMotion.CHEER + step / 100)
			expect(up).toBeGreaterThanOrEqual(0)
			highest = math.max(highest, up)
		end
		expect(highest).toBeCloseTo(1, 1)
	end)
end)

describe("AwardsMotion.frame", function()
	it("plays all sixteen pictures in order once, then rests in the calm pose", function()
		local seen = {}
		for step = 0, 300 do
			local frame = AwardsMotion.frame(step / 50, 1)
			if frame ~= seen[#seen] then
				table.insert(seen, frame)
			end
		end
		expect(#seen).toBe(17)
		for i = 1, 16 do
			expect(seen[i]).toBe(i - 1)
		end
		expect(seen[17]).toBe(0)
		expect(AwardsMotion.frame(math.huge, 1)).toBe(0)
	end)
end)

describe("AwardsMotion.plays", function()
	it("gives every trophy one whole turn after the winner's crown had its own, never more than two at once", function()
		for count = 1, 6 do
			local starts = AwardsMotion.plays(count, nil)
			expect(#starts).toBe(count)
			for step = 0, 500 do
				local moving = 0
				for _, start in starts do
					if AwardsMotion.frame(step / 50, start) > 0 then
						moving += 1
					end
				end
				expect(moving).toBeLessThanOrEqual(2)
			end
			for _, start in starts do
				expect(start).toBeGreaterThanOrEqual(AwardsMotion.CHEER + AwardsMotion.PLAY)
				expect(start + AwardsMotion.PLAY).toBeLessThanOrEqual(EXIT)
			end
		end
	end)

	it("moves one after the other: the player's own trophy first, then the rest from left to right", function()
		for count = 1, 6 do
			for own = 0, count do
				local starts = AwardsMotion.plays(count, if own > 0 then own else nil)
				local before = AwardsMotion.TROPHIES
				if own > 0 then
					expect(starts[own]).toBe(before)
				else
					expect(starts[1]).toBe(before)
				end
				for slot, start in starts do
					if slot ~= own and start ~= AwardsMotion.TROPHIES then
						expect(start - before).toBeCloseTo(AwardsMotion.PLAY / 2, 5)
						before = start
					end
				end
			end
		end
	end)
end)

describe("AwardsMotion.xp", function()
	it("fills from the old share to the new one", function()
		expect(AwardsMotion.xp(AwardsMotion.XP, 0.2, 0.6, false)).toBeCloseTo(0.2, 5)
		expect(AwardsMotion.xp(math.huge, 0.2, 0.6, false)).toBeCloseTo(0.6, 5)
	end)

	it("runs full, empties at the new level, then fills to its share", function()
		expect(AwardsMotion.xp(AwardsMotion.XP, 0.8, 0.1, true)).toBeCloseTo(0.8, 5)
		expect(AwardsMotion.xp(AwardsMotion.LEVEL - 0.001, 0.8, 0.1, true)).toBeCloseTo(1, 2)
		expect(AwardsMotion.xp(AwardsMotion.LEVEL, 0.8, 0.1, true)).toBeCloseTo(0, 5)
		expect(AwardsMotion.xp(math.huge, 0.8, 0.1, true)).toBeCloseTo(0.1, 5)
	end)

	it("flashes once as something lands", function()
		expect(AwardsMotion.flash(1.99, 2)).toBe(0)
		expect(AwardsMotion.flash(2, 2)).toBe(1)
		expect(AwardsMotion.flash(2.1, 2)).toBeLessThan(0.7)
		expect(AwardsMotion.flash(math.huge, 2)).toBe(0)
	end)
end)

describe("AwardsMotion.shine", function()
	it("runs across every few seconds and is gone in between", function()
		local passes, before = 0, false
		for step = 0, 600 do
			local at = AwardsMotion.shine(step / 100, 2.9)
			if at then
				expect(math.abs(at)).toBeLessThanOrEqual(1)
			end
			if at and not before then
				passes += 1
			end
			before = at ~= nil
		end
		expect(passes).toBe(2)
		expect(AwardsMotion.shine(math.huge, 2.9)).toBeNil()
	end)
end)

describe("AwardsMotion's way out", function()
	it("has no end while there is no countdown", function()
		expect(AwardsMotion.out(math.huge)).toBe(0)
		expect(AwardsMotion.out(AwardsMotion.EXIT_SECONDS + 1)).toBe(0)
		expect(AwardsMotion.out(0)).toBe(AwardsMotion.EXIT_SECONDS)
		expect(AwardsMotion.out(-1)).toBe(AwardsMotion.EXIT_SECONDS)
	end)

	it("folds the hand, sweeps it off, and has the screen leave last", function()
		for _, piece in { "Fold", "Sweep", "Signs", "Winner", "Big" } do
			expect(AwardsMotion.leave(0, piece)).toBe(0)
			expect(AwardsMotion.leave(AwardsMotion.EXIT_SECONDS - 0.16, piece)).toBe(1) -- all gone while the wall drops
		end
		expect(AwardsMotion.leave(0.17, "Fold")).toBeGreaterThan(0.6)
		expect(AwardsMotion.leave(0.17, "Sweep")).toBeLessThan(0.1)
		expect(AwardsMotion.shell(5.7, 0.3)).toBe(0)
	end)
end)

describe("AwardsMotion", function()
	it("slams the giant card in from out of sight, flat for a moment as it lands", function()
		local above, _, size = AwardsMotion.slam(0)
		expect(above).toBeGreaterThanOrEqual(1) -- of the stage's height
		expect(size).toBeGreaterThan(1)
		local there, tilt = AwardsMotion.slam(AwardsMotion.LAND)
		expect(there).toBeCloseTo(0, 5)
		expect(tilt).toBeCloseTo(0, 5)
		local _, _, _, flat = AwardsMotion.slam(AwardsMotion.LAND + 0.05)
		expect(flat).toBeGreaterThan(0.05)
		local a, b, c, d = AwardsMotion.slam(math.huge)
		expect({ a, b, c, d }).toEqual({ 0, 0, 1, 0 })
	end)

	it("brings the winner up from behind the bar, a little too far for a moment", function()
		expect(AwardsMotion.rise(AwardsMotion.RISE)).toBe(1)
		local least = 1
		for step = 0, 40 do
			least = math.min(least, AwardsMotion.rise(AwardsMotion.RISE + step / 100))
		end
		expect(least).toBeLessThan(-0.01)
		expect(AwardsMotion.rise(AwardsMotion.HIT)).toBeCloseTo(0, 5) -- the head is there for the crown
		expect(AwardsMotion.rise(math.huge)).toBeCloseTo(0, 5)
	end)

	it("drops the crown on their head at the one big hit, bounces it once, and lets the burst fly", function()
		expect((AwardsMotion.crown(0))).toBeLessThan(-0.4) -- out of the picture above
		expect((AwardsMotion.crown(AwardsMotion.HIT))).toBeCloseTo(0, 5)
		expect((AwardsMotion.crown(AwardsMotion.HIT + 0.12))).toBeLessThan(-0.02)
		expect((AwardsMotion.crown(AwardsMotion.HIT + 0.3))).toBeCloseTo(0, 5)
		local _, before = AwardsMotion.burst(AwardsMotion.HIT - 0.01, AwardsMotion.HIT)
		local _, after = AwardsMotion.burst(AwardsMotion.HIT + 0.1, AwardsMotion.HIT)
		expect(before).toBe(0)
		expect(after).toBeGreaterThan(0.5)
		local _, over = AwardsMotion.burst(AwardsMotion.TROPHIES, AwardsMotion.HIT)
		expect(over).toBe(0)
	end)

	it("stamps the title: big first, then a little too small, then right", function()
		expect(AwardsMotion.stamp(AwardsMotion.TITLE, AwardsMotion.TITLE)).toBeGreaterThan(1.5)
		expect(AwardsMotion.stamp(AwardsMotion.TITLE + 0.12, AwardsMotion.TITLE)).toBeLessThan(0.95)
		expect(AwardsMotion.stamp(math.huge, AwardsMotion.TITLE)).toBe(1)
	end)

	it("shakes on the two hits only, and softly", function()
		expect(AwardsMotion.shake(AwardsMotion.LAND - 0.01)).toBe(0)
		local most = 0
		for step = 0, 600 do
			most = math.max(most, math.abs(AwardsMotion.shake(step / 100)))
		end
		expect(most).toBeGreaterThan(0.002)
		expect(most).toBeLessThan(0.012) -- of the stage's height
		expect(AwardsMotion.shake(1.2)).toBe(0)
		expect(AwardsMotion.shake(math.huge)).toBe(0)
	end)

	it("covers the fight at once, holds, and drops out just before the end", function()
		expect(AwardsMotion.shell(0, 6)).toBe(1) -- screens below its place
		expect(AwardsMotion.shell(0.2, 5.8)).toBe(0)
		expect(AwardsMotion.shell(5, 1)).toBe(0)
		expect(AwardsMotion.shell(5.99, 0.01)).toBe(1)
		expect(AwardsMotion.shell(math.huge, math.huge)).toBe(0) -- no countdown: it stays
	end)
end)
