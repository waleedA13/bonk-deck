--!strict
-- Match reward maths (#21): the winner's full reward, 70% for everyone else (plan), nothing at all unless 2 or more
-- humans finish (HANDOFF §7), and XP carrying over into levels. Amounts come from injected rules, so these specs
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
}

local function count(t: { [any]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

describe("Rewards.forMatch", function()
	it("gives the winner the full reward and every other finisher 70%", function()
		local rewards = Rewards.forMatch({ 1, 2, 3 }, 2, RULES)
		expect(rewards[2]).toEqual({ xp = 100, brainCells = 50, won = true })
		expect(rewards[1]).toEqual({ xp = 70, brainCells = 35, won = false })
		expect(rewards[3]).toEqual({ xp = 70, brainCells = 35, won = false })
		expect(count(rewards)).toBe(3)
	end)

	it("rounds a loser's share down to whole numbers", function()
		local rules = table.clone(RULES)
		rules.WinXp = 15
		rules.WinBrainCells = 9
		local rewards = Rewards.forMatch({ 1, 2 }, 1, rules)
		expect(rewards[2]).toEqual({ xp = 10, brainCells = 6, won = false }) -- 10.5 and 6.3
	end)

	it("pays nothing when fewer than 2 humans finish (a bot lobby or a solo private server)", function()
		expect(count(Rewards.forMatch({ 1 }, 1, RULES))).toBe(0)
		expect(count(Rewards.forMatch({}, nil, RULES))).toBe(0)
	end)

	it("counts a human once even if the match loop lists them twice", function()
		expect(count(Rewards.forMatch({ 7, 7 }, 7, RULES))).toBe(0)
		local rewards = Rewards.forMatch({ 7, 7, 8 }, 7, RULES)
		expect(count(rewards)).toBe(2)
		expect(rewards[7].won).toBe(true)
	end)

	it("pays every human the loser's share when a bot or nobody wins", function()
		local botWon = Rewards.forMatch({ 1, 2 }, -5, RULES)
		expect(botWon[1]).toEqual({ xp = 70, brainCells = 35, won = false })
		expect(botWon[2]).toEqual({ xp = 70, brainCells = 35, won = false })
		local noWinner = Rewards.forMatch({ 1, 2 }, nil, RULES)
		expect(noWinner[1].won).toBe(false)
	end)

	it("uses the minimum from the rules", function()
		local rules = table.clone(RULES)
		rules.MinHumanFinishers = 3
		expect(count(Rewards.forMatch({ 1, 2 }, 1, rules))).toBe(0)
		expect(count(Rewards.forMatch({ 1, 2, 3 }, 1, rules))).toBe(3)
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

describe("RewardConfig", function()
	it("has the plan's rules: losers get 70%, 2 or more humans must finish", function()
		expect(RewardConfig.LoserShare).toBe(0.7)
		expect(RewardConfig.MinHumanFinishers).toBe(2)
	end)

	it("has positive whole-number placeholder amounts", function()
		for _, key in { "WinXp", "WinBrainCells", "XpLevelBase", "XpLevelStep" } do
			local value = (RewardConfig :: any)[key]
			expect(typeof(value)).toBe("number")
			expect(value > 0 and value == math.floor(value)).toBe(true)
		end
	end)
end)
