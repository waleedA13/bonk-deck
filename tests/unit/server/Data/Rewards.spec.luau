--!strict
-- Match reward maths (#21): the winner's full reward, 70% for everyone else (plan), nothing at all unless 2 or more
-- humans who took part finish (HANDOFF §7), and XP carrying over into levels. Amounts come from injected rules, so these specs
-- don't change when the placeholder numbers in RewardConfig are tuned.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local RewardConfig = require(ServerScriptService.Server.Data.RewardConfig)
local Rewards = require(ServerScriptService.Server.Data.Rewards)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local RULES: Rewards.Rules = {
	MinHumanFinishers = 2,
	LoserShare = 0.7,
	WinXp = 100,
	WinBrainCells = 50,
	XpLevelBase = 200,
	XpLevelStep = 100,
	MinActiveShots = 3,
	MinActiveDamage = 1,
	FirstMatchPacks = 1,
	StreakBrainCells = 2,
	MaxStreakBrainCells = 10,
}

-- A finisher who took part (enough accepted shots), unless shots and damage say otherwise, and was paid for a match
-- before.
local function f(id: number, shots: number?, damage: number?, streakKnockouts: number?): Rewards.Finisher
	return {
		id = id,
		shots = shots or 10,
		damage = damage or 0,
		neverPaid = false,
		streakKnockouts = streakKnockouts or 0,
	}
end

-- The same, for an account no match has paid yet (#330).
local function newcomer(id: number, shots: number?, damage: number?, streakKnockouts: number?): Rewards.Finisher
	local finisher = f(id, shots, damage, streakKnockouts)
	finisher.neverPaid = true
	return finisher
end

-- Finishers who all took part.
local function all(ids: { number }): { Rewards.Finisher }
	local out = {}
	for _, id in ids do
		table.insert(out, f(id))
	end
	return out
end

local function count(t: { [any]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

describe("Rewards.forMatch", function()
	it("gives the winner the full reward and every other finisher 70%", function()
		local rewards = Rewards.forMatch(all({ 1, 2, 3 }), 2, RULES)
		expect(rewards[2]).toEqual({ xp = 100, brainCells = 50, won = true, streakBonus = 0 })
		expect(rewards[1]).toEqual({ xp = 70, brainCells = 35, won = false, streakBonus = 0 })
		expect(rewards[3]).toEqual({ xp = 70, brainCells = 35, won = false, streakBonus = 0 })
		expect(count(rewards)).toBe(3)
	end)

	it("rounds a loser's share down to whole numbers", function()
		local rules = table.clone(RULES)
		rules.WinXp = 15
		rules.WinBrainCells = 9
		local rewards = Rewards.forMatch(all({ 1, 2 }), 1, rules)
		expect(rewards[2]).toEqual({ xp = 10, brainCells = 6, won = false, streakBonus = 0 }) -- 10.5 and 6.3
	end)

	it("pays nothing when fewer than 2 humans finish (a bot lobby or a solo private server)", function()
		expect(count(Rewards.forMatch(all({ 1 }), 1, RULES))).toBe(0)
		expect(count(Rewards.forMatch({}, nil, RULES))).toBe(0)
	end)

	it("counts a human once even if the match loop lists them twice", function()
		expect(count(Rewards.forMatch(all({ 7, 7 }), 7, RULES))).toBe(0)
		local rewards = Rewards.forMatch(all({ 7, 7, 8 }), 7, RULES)
		expect(count(rewards)).toBe(2)
		expect(rewards[7].won).toBe(true)
	end)

	it("pays every human the loser's share when a bot or nobody wins, or the winner isn't a finisher", function()
		local noHumanWinner = Rewards.forMatch(all({ 1, 2 }), nil, RULES)
		expect(noHumanWinner[1]).toEqual({ xp = 70, brainCells = 35, won = false, streakBonus = 0 })
		expect(noHumanWinner[2]).toEqual({ xp = 70, brainCells = 35, won = false, streakBonus = 0 })
		local winnerLeft = Rewards.forMatch(all({ 1, 2 }), 3, RULES)
		expect(winnerLeft[1].won).toBe(false)
		expect(winnerLeft[2].won).toBe(false)
	end)

	it("pays only finishers who took part: enough accepted shots, or enough damage", function()
		local rewards = Rewards.forMatch({ f(1, 3, 0), f(2, 0, 1), f(3, 2, 0), f(4, 0, 0) }, 1, RULES)
		expect(rewards[1]).toEqual({ xp = 100, brainCells = 50, won = true, streakBonus = 0 })
		expect(rewards[2]).toEqual({ xp = 70, brainCells = 35, won = false, streakBonus = 0 })
		expect(rewards[3]).toBe(nil) -- 2 shots, no damage
		expect(rewards[4]).toBe(nil) -- idle
		expect(count(rewards)).toBe(2)
	end)

	it("doesn't count an idle human toward the minimum, so an idle alt can't unlock rewards", function()
		expect(count(Rewards.forMatch({ f(1), f(2, 0, 0) }, 1, RULES))).toBe(0)
		expect(count(Rewards.forMatch({ f(1), f(2, 0, 0), f(3) }, 1, RULES))).toBe(2)
	end)

	it("doesn't pay an idle winner, and the others still get the loser's share", function()
		local rewards = Rewards.forMatch({ f(1, 0, 0), f(2), f(3) }, 1, RULES)
		expect(rewards[1]).toBe(nil)
		expect(rewards[2]).toEqual({ xp = 70, brainCells = 35, won = false, streakBonus = 0 })
	end)

	it("treats bad activity numbers as no activity", function()
		local rewards = Rewards.forMatch({ f(1), f(2, 0 / 0, 0 / 0), f(3, -5, -5), f(4, math.huge, 0) }, 1, RULES)
		expect(rewards[2]).toBe(nil)
		expect(rewards[3]).toBe(nil)
		expect(rewards[4]).toBe(nil)
		expect(count(rewards)).toBe(0)
	end)

	it("merges a repeated finisher, keeping their highest activity", function()
		local rewards = Rewards.forMatch({ f(1, 0, 0), f(1, 5, 0), f(2) }, 1, RULES)
		expect(rewards[1].won).toBe(true)
		expect(count(rewards)).toBe(2)
	end)

	it("uses the minimum from the rules", function()
		local rules = table.clone(RULES)
		rules.MinHumanFinishers = 3
		expect(count(Rewards.forMatch(all({ 1, 2 }), 1, rules))).toBe(0)
		expect(count(Rewards.forMatch(all({ 1, 2, 3 }), 1, rules))).toBe(3)
	end)
end)

describe("Rewards.forMatch, the first paid match of an account (#330)", function()
	it("pays a newcomer who took part even when only bots were in the match", function()
		expect(Rewards.forMatch({ newcomer(1) }, 1, RULES)).toEqual({
			{ xp = 100, brainCells = 50, won = true, streakBonus = 0 },
		})
		expect(Rewards.forMatch({ newcomer(1) }, nil, RULES)).toEqual({
			{ xp = 70, brainCells = 35, won = false, streakBonus = 0 },
		})
	end)

	it("pays a newcomer nothing for a match they didn't take part in", function()
		expect(count(Rewards.forMatch({ newcomer(1, 2, 0) }, 1, RULES))).toBe(0)
		expect(count(Rewards.forMatch({ newcomer(1, 0, 0), f(2) }, 2, RULES))).toBe(0)
	end)

	it("doesn't open the match for others: under the minimum only the newcomer is paid", function()
		local rules = table.clone(RULES)
		rules.MinHumanFinishers = 3
		local rewards = Rewards.forMatch({ newcomer(1), f(2) }, 2, rules)
		expect(rewards[1]).toEqual({ xp = 70, brainCells = 35, won = false, streakBonus = 0 })
		expect(rewards[2]).toBe(nil)
	end)

	it("counts a newcomer toward the minimum like anyone else, for the same amounts", function()
		local rewards = Rewards.forMatch({ newcomer(1), f(2) }, 2, RULES)
		expect(rewards[1]).toEqual({ xp = 70, brainCells = 35, won = false, streakBonus = 0 })
		expect(rewards[2]).toEqual({ xp = 100, brainCells = 50, won = true, streakBonus = 0 })
	end)

	it("keeps the newcomer's first match when the match loop lists them twice", function()
		expect(count(Rewards.forMatch({ newcomer(7), newcomer(7) }, 7, RULES))).toBe(1)
	end)
end)

describe("Rewards.xpToNext", function()
	it("grows by the step each level", function()
		expect(Rewards.xpToNext(1, RULES)).toBe(200)
		expect(Rewards.xpToNext(2, RULES)).toBe(300)
		expect(Rewards.xpToNext(5, RULES)).toBe(600)
	end)
end)

describe("Rewards.addXp", function()
	it("adds XP inside a level", function()
		expect({ Rewards.addXp(1, 50, 100, RULES) }).toEqual({ 1, 150, 0 })
	end)

	it("levels up and carries the rest over", function()
		expect({ Rewards.addXp(1, 150, 100, RULES) }).toEqual({ 2, 50, 1 })
	end)

	it("can level up more than once", function()
		-- 200 to reach level 2, 300 more to reach level 3, 20 left over
		expect({ Rewards.addXp(1, 0, 520, RULES) }).toEqual({ 3, 20, 2 })
	end)

	it("ignores gains that aren't positive whole numbers", function()
		expect({ Rewards.addXp(2, 10, 0, RULES) }).toEqual({ 2, 10, 0 })
		expect({ Rewards.addXp(2, 10, -5, RULES) }).toEqual({ 2, 10, 0 })
		expect({ Rewards.addXp(2, 10, 0 / 0, RULES) }).toEqual({ 2, 10, 0 })
		expect({ Rewards.addXp(2, 10, math.huge, RULES) }).toEqual({ 2, 10, 0 })
		expect({ Rewards.addXp(2, 10, 1.5, RULES) }).toEqual({ 2, 10, 0 })
	end)
end)

-- #314: +2 Brain Cells for every knockout from the 2nd in a row, at most +10 a match.
describe("Rewards.forMatch: the streak bonus (#314)", function()
	it("pays 2 for each knockout from the 2nd in a row, the same to the winner and the others", function()
		local rewards = Rewards.forMatch({ f(1, 10, 0, 3), f(2, 10, 0, 3), f(3) }, 1, RULES)
		expect(rewards[1]).toEqual({ xp = 100, brainCells = 50, won = true, streakBonus = 6 })
		expect(rewards[2]).toEqual({ xp = 70, brainCells = 35, won = false, streakBonus = 6 })
		expect(rewards[3].streakBonus).toBe(0)
	end)

	it("never pays more than 10 a match", function()
		for _, knockouts in { 5, 6, 40, 1e9 } do
			local rewards = Rewards.forMatch({ f(1, 10, 0, knockouts), f(2) }, 1, RULES)
			expect(`{knockouts}: {rewards[1].streakBonus}`).toBe(`{knockouts}: 10`)
		end
		expect(Rewards.forMatch({ f(1, 10, 0, 4), f(2) }, 1, RULES)[1].streakBonus).toBe(8)
	end)

	it("pays nothing when the match pays nobody", function()
		expect(Rewards.forMatch({ f(1, 10, 0, 5) }, 1, RULES)).toEqual({}) -- one human
		expect(Rewards.forMatch({ f(1, 10, 0, 5), f(2, 0, 0) }, 1, RULES)).toEqual({}) -- the other was idle
	end)

	it(
		"follows the match's own rule for an account's first paid match (#330): that one pays against bots too",
		function()
			expect(Rewards.forMatch({ newcomer(1, 10, 0, 3) }, 1, RULES)[1].streakBonus).toBe(6)
		end
	)

	it("treats a bad count as none, and counts a repeated finisher once", function()
		for _, bad in { 0 / 0, math.huge, -3 } do
			expect(Rewards.forMatch({ f(1, 10, 0, bad), f(2) }, 1, RULES)[1].streakBonus).toBe(0)
		end
		local rewards = Rewards.forMatch({ f(1, 10, 0, 2), f(1, 10, 0, 1), f(2) }, 1, RULES)
		expect(rewards[1].streakBonus).toBe(4)
	end)
end)

describe("RewardConfig", function()
	it("has the plan's rules: losers get 70%, 2 or more humans must finish", function()
		expect(RewardConfig.LoserShare).toBe(0.7)
		expect(RewardConfig.MinHumanFinishers).toBe(2)
	end)

	it("gives one pack with an account's first paid match (#330)", function()
		expect(RewardConfig.FirstMatchPacks).toBe(1)
	end)

	it("has the streak bonus waleedA13 approved (#314): +2 a knockout, at most +10 a match", function()
		expect(RewardConfig.StreakBrainCells).toBe(2)
		expect(RewardConfig.MaxStreakBrainCells).toBe(10)
	end)

	it("has positive whole-number placeholder amounts and activity thresholds", function()
		for _, key in
			{
				"WinXp",
				"WinBrainCells",
				"XpLevelBase",
				"XpLevelStep",
				"MinActiveShots",
				"MinActiveDamage",
				"StreakBrainCells",
				"MaxStreakBrainCells",
			}
		do
			local value = (RewardConfig :: any)[key]
			expect(typeof(value)).toBe("number")
			expect(value > 0 and value == math.floor(value)).toBe(true)
		end
	end)
end)
