--!strict
-- The awards screen's timeline (#25, "Winning Hand"): what stands where at each moment of its six seconds. Pure.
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

describe("AwardsMotion.deals", function()
	it("deals both sides at once from the winner outwards, the player's own award last", function()
		local deals = AwardsMotion.deals(6, 3)
		expect(deals[2]).toBe(deals[4])
		expect(deals[1]).toBe(deals[5])
		expect(deals[2]).toBeLessThan(deals[1])
		expect(deals[1]).toBeLessThan(deals[6])
		for slot, start in deals do
			if slot ~= 3 then
				expect(start + AwardsMotion.DEAL_SECONDS).toBeLessThan(deals[3] + AwardsMotion.DEAL_SECONDS)
			end
		end
	end)

	it("has every award on the table within about a second, however many there are", function()
		for count = 0, 6 do
			for own = 0, count do
				local deals = AwardsMotion.deals(count, if own > 0 then own else nil)
				expect(#deals).toBe(count)
				for _, start in deals do
					expect(start).toBeGreaterThanOrEqual(AwardsMotion.DEAL)
					expect(start + AwardsMotion.DEAL_SECONDS).toBeLessThanOrEqual(AwardsMotion.TROPHIES)
				end
			end
		end
	end)
end)

describe("AwardsMotion.card", function()
	it("flies from the pile to its place and stays", function()
		expect(AwardsMotion.card(0.4, 0.5, 0)).toBe(0)
		expect(AwardsMotion.card(0.6, 0.5, 0)).toBeGreaterThan(0.3)
		expect(AwardsMotion.card(0.5 + AwardsMotion.DEAL_SECONDS, 0.5, 0)).toBe(1)
		expect(AwardsMotion.card(math.huge, 0.5, 0)).toBe(1)
	end)

	it("goes back to the pile before the screen drops out", function()
		expect(AwardsMotion.fold(math.huge)).toBe(0) -- no countdown: it waits for CONTINUE
		expect(AwardsMotion.fold(AwardsMotion.EXIT_SECONDS)).toBe(0)
		expect(AwardsMotion.fold(0.2)).toBe(1)
		expect(AwardsMotion.card(math.huge, 0.5, 1)).toBe(0)
		expect(AwardsMotion.shell(5.8, 0.2)).toBe(0) -- still up when the last card is gone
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
			expect(AwardsMotion.count(1.21, 1, value)).toBe(value)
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
	it("gives every trophy one whole turn before the rest, never more than two at once", function()
		for count = 1, 6 do
			local starts = AwardsMotion.plays(count, nil)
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
				expect(start).toBeGreaterThanOrEqual(AwardsMotion.TROPHIES)
				expect(start + AwardsMotion.PLAY).toBeLessThanOrEqual(AwardsMotion.DONE + 1e-6)
			end
		end
	end)

	it("moves the player's own trophy first", function()
		for count = 1, 6 do
			for own = 1, count do
				expect(AwardsMotion.plays(count, own)[own]).toBe(AwardsMotion.TROPHIES)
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
end)

describe("AwardsMotion", function()
	it("drops the winner in on their card, from out of sight", function()
		expect((AwardsMotion.hero(0))).toBeGreaterThanOrEqual(1) -- of the stage's height, above it
		local drop, tilt = AwardsMotion.hero(AwardsMotion.LAND)
		expect(drop).toBeCloseTo(0, 5)
		expect(tilt).toBeCloseTo(0, 5)
		expect((AwardsMotion.hero(math.huge))).toBeCloseTo(0, 5)
	end)

	it("drops the crown on their head at the one big hit, where the burst starts", function()
		expect((AwardsMotion.crown(0))).toBeLessThan(-0.4) -- out of the picture above
		local drop = AwardsMotion.crown(AwardsMotion.HIT)
		expect(drop).toBeCloseTo(0, 5)
		expect(AwardsMotion.CROWN).toBeGreaterThan(AwardsMotion.LAND) -- a head has to be there
		local _, before = AwardsMotion.burst(AwardsMotion.HIT - 0.01, AwardsMotion.HIT)
		local _, after = AwardsMotion.burst(AwardsMotion.HIT + 0.1, AwardsMotion.HIT)
		expect(before).toBe(0)
		expect(after).toBeGreaterThan(0.5)
		local _, over = AwardsMotion.burst(AwardsMotion.TROPHIES, AwardsMotion.HIT)
		expect(over).toBe(0)
	end)

	it("tells who won and what everyone got inside the first second and a half", function()
		for _, moment in { "TITLE", "NAME", "STATS", "HIT", "MINE" } do
			expect((AwardsMotion :: any)[moment]).toBeLessThan(1)
		end
		expect(AwardsMotion.XP).toBeLessThan(1.5)
	end)

	it("leaves a late start time to finish before the way out", function()
		expect(AwardsMotion.DONE + AwardRules.LATE_SECONDS).toBeLessThanOrEqual(EXIT)
		expect(AwardsMotion.PACK + 0.3).toBeLessThanOrEqual(AwardsMotion.DONE)
	end)

	it("covers the fight at once, holds, and drops out just before the end", function()
		expect(AwardsMotion.shell(0, 6)).toBe(1) -- screens below its place
		expect(AwardsMotion.shell(0.2, 5.8)).toBe(0)
		expect(AwardsMotion.shell(5, 1)).toBe(0)
		expect(AwardsMotion.shell(5.99, 0.01)).toBe(1)
		expect(AwardsMotion.shell(math.huge, math.huge)).toBe(0) -- no countdown: it waits for CONTINUE
	end)
end)
