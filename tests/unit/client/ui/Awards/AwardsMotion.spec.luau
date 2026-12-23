--!strict
-- The awards screen's timeline (#25, "Order Up"): what stands where at each moment of its six seconds. Pure.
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

describe("AwardsMotion.line", function()
	it("puts the player's own award in the middle of the group that comes last", function()
		for mine = 1, 6 do
			local order, last = AwardsMotion.line(6, mine)
			expect(last).toBe(3)
			expect(order[2]).toBe(mine)
		end
		local order, last = AwardsMotion.line(4, 4)
		expect(last).toBe(2)
		expect(order[1]).toBe(4) -- a pair has no middle
	end)

	it("keeps every award once and the others in their order", function()
		for count = 0, 6 do
			for mine = 1, count do
				local order = AwardsMotion.line(count, mine)
				expect(#order).toBe(count)
				local before = 0
				for _, award in order do
					if award ~= mine then
						expect(award).toBeGreaterThan(before)
						before = award
					end
				end
			end
			expect(#AwardsMotion.line(count, nil)).toBe(count)
		end
	end)

	it("brings up to three awards as one group", function()
		for count = 1, 3 do
			local _, last = AwardsMotion.line(count, nil)
			expect(last).toBe(count)
		end
	end)
end)

describe("AwardsMotion.belt", function()
	it("brings the first group in, then swaps it for the last without the two ever meeting", function()
		expect(AwardsMotion.belt(0.9, 2, false)).toBe(0)
		expect(AwardsMotion.belt(1.5, 2, false)).toBe(1) -- group n is home at n
		expect(AwardsMotion.belt(3, 2, false)).toBe(2)
	end)

	it("never runs backwards, and stops for good before the row is read", function()
		for groups = 1, 2 do
			for _, roomy in { true, false } do
				local before = 0
				for step = 0, 120 do
					local now = AwardsMotion.belt(step / 20, groups, roomy)
					expect(now).toBeGreaterThanOrEqual(before)
					before = now
				end
				expect(AwardsMotion.belt(AwardsMotion.ROW, groups, roomy)).toBe(groups)
			end
		end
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
			expect(AwardsMotion.count(1.31, 1, value)).toBe(value)
			expect(AwardsMotion.count(math.huge, 1, value)).toBe(value)
		end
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
	it("gives every trophy one whole turn before the way out, never more than two at once", function()
		for count = 1, 6 do
			for _, roomy in { true, false } do
				local _, last = AwardsMotion.line(count, nil)
				local starts = AwardsMotion.plays(count, last, roomy)
				expect(#starts).toBe(count)
				for step = 0, 300 do
					local moving = 0
					for _, start in starts do
						if AwardsMotion.frame(step / 50, start) > 0 then
							moving += 1
						end
					end
					expect(moving).toBeLessThanOrEqual(2)
				end
				for _, start in starts do
					expect(start + AwardsMotion.PLAY).toBeLessThan(EXIT)
				end
			end
		end
	end)

	it("moves the player's own trophy while it stands there big", function()
		for count = 1, 6 do
			local order, last = AwardsMotion.line(count, count)
			local start = AwardsMotion.plays(count, last, false)[table.find(order, count) :: number]
			expect(start).toBeCloseTo(AwardsMotion.SECOND - (if count > 3 then 0 else AwardsMotion.PLAY), 5)
			expect(start + AwardsMotion.PLAY).toBeGreaterThan(AwardsMotion.SWAP)
		end
	end)
end)

describe("AwardsMotion.xp", function()
	it("fills from the old share to the new one", function()
		expect(AwardsMotion.xp(3.9, 0.2, 0.6, false)).toBeCloseTo(0.2, 5)
		expect(AwardsMotion.xp(math.huge, 0.2, 0.6, false)).toBeCloseTo(0.6, 5)
	end)

	it("runs full, empties at the new level, then fills to its share", function()
		expect(AwardsMotion.xp(3.9, 0.8, 0.1, true)).toBeCloseTo(0.8, 5)
		expect(AwardsMotion.xp(AwardsMotion.LEVEL - 0.001, 0.8, 0.1, true)).toBeCloseTo(1, 2)
		expect(AwardsMotion.xp(AwardsMotion.LEVEL, 0.8, 0.1, true)).toBeCloseTo(0, 5)
		expect(AwardsMotion.xp(math.huge, 0.8, 0.1, true)).toBeCloseTo(0.1, 5)
	end)
end)

describe("AwardsMotion", function()
	it("hides the winner under the counter, then lands them on it", function()
		local drop = AwardsMotion.winner(0)
		expect(drop).toBeGreaterThanOrEqual(1) -- of their own height
		local landed, size, tilt = AwardsMotion.winner(AwardsMotion.HIT)
		expect(landed).toBeCloseTo(0, 5)
		expect(size).toBeCloseTo(1, 5)
		expect(tilt).toBeCloseTo(0, 5)
	end)

	it("drops the crown on their head at the one big hit, where the burst starts", function()
		expect((AwardsMotion.crown(0))).toBeLessThan(-0.4) -- out of the picture above
		local drop = AwardsMotion.crown(AwardsMotion.HIT)
		expect(drop).toBeCloseTo(0, 5)
		local _, before = AwardsMotion.burst(AwardsMotion.HIT - 0.01)
		local _, after = AwardsMotion.burst(AwardsMotion.HIT + 0.1)
		expect(before).toBe(0)
		expect(after).toBeGreaterThan(0.5)
		local _, over = AwardsMotion.burst(AwardsMotion.FIRST)
		expect(over).toBe(0)
	end)

	it("leaves a late start time to finish before the way out", function()
		expect(AwardsMotion.DONE + AwardRules.LATE_SECONDS).toBeLessThanOrEqual(EXIT)
	end)

	it("covers the fight at once, holds, and drops out just before the end", function()
		expect(AwardsMotion.shell(0, 6)).toBe(1) -- screens below its place
		expect(AwardsMotion.shell(0.2, 5.8)).toBe(0)
		expect(AwardsMotion.shell(5, 1)).toBe(0)
		expect(AwardsMotion.shell(5.99, 0.01)).toBe(1)
		expect(AwardsMotion.shell(math.huge, math.huge)).toBe(0) -- no countdown: it waits for CONTINUE
	end)

	it("shows only resting moments under Reduced Motion, each group long enough to read", function()
		for step = 0, 120 do
			local t = AwardsMotion.still(step / 20)
			for groups = 1, 2 do
				local place = AwardsMotion.belt(t, groups, false)
				expect(place).toBe(math.floor(place))
			end
			expect(AwardsMotion.count(t, AwardsMotion.FIRST, 9)).toBe(9)
			expect((AwardsMotion.crown(t))).toBeCloseTo(0, 5)
			local row = AwardsMotion.row(t)
			expect(row == 0 or row == 1).toBe(true)
		end
		expect(AwardsMotion.belt(AwardsMotion.still(0), 2, false)).toBe(1)
		expect(AwardsMotion.belt(AwardsMotion.still(2.2), 2, false)).toBe(2)
		expect(AwardsMotion.still(4)).toBe(math.huge)
	end)
end)
