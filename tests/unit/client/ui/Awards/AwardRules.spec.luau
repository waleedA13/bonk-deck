--!strict
-- The match-end awards (#25): who gets MVP and each funny award, from one match summary. Pure.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local AwardRules = require(StarterPlayer.StarterPlayerScripts.Client.ui.Awards.AwardRules)
local RewardConfig = require(ServerScriptService.Server.Data.RewardConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

type Line = AwardRules.StatLine

local function line(id: number, fields: { [string]: any }?): Line
	local l: Line = {
		id = id,
		name = `P{id}`,
		isBot = false,
		left = false,
		roundWins = 0,
		knockouts = 0,
		knockedOut = 0,
		selfOuts = 0,
		cards = 0,
		shots = 0,
		hits = 0,
		dodges = 0,
	}
	local extra: { [string]: any } = fields or {}
	for k, v in extra do
		(l :: any)[k] = v
	end
	return l
end

local function summary(players: { Line }, winner: number?): AwardRules.Summary
	return { matchId = "m1", winner = winner, rounds = 5, players = players, reward = nil }
end

local function awardOf(result: AwardRules.Result, awardId: string): AwardRules.Award?
	for _, award in result.awards do
		if award.id == awardId then
			return award
		end
	end
	return nil
end

describe("AwardRules MVP", function()
	it("is the match winner", function()
		local r = AwardRules.compute(summary({ line(1, { roundWins = 1 }), line(2, { roundWins = 3 }) }, 2))
		expect(r.mvp and r.mvp.id).toBe(2)
	end)

	it("with no winner, goes to the most round wins, then most knockouts, then lowest id", function()
		local r = AwardRules.compute(summary({
			line(5, { roundWins = 2, knockouts = 1 }),
			line(3, { roundWins = 2, knockouts = 4 }),
			line(4, { roundWins = 1, knockouts = 9 }),
		}, nil))
		expect(r.mvp and r.mvp.id).toBe(3)
		local tie = AwardRules.compute(summary({ line(9, { roundWins = 1 }), line(7, { roundWins = 1 }) }, nil))
		expect(tie.mvp and tie.mvp.id).toBe(7)
	end)

	it("is nobody when no winner and nobody won a round", function()
		local r = AwardRules.compute(summary({ line(1, { knockouts = 3 }), line(2) }, nil))
		expect(r.mvp).toBeNil()
	end)

	it("never goes to a player who left, and can go to a bot", function()
		local r = AwardRules.compute(summary({
			line(1, { roundWins = 3, left = true }),
			line(-2, { roundWins = 1, isBot = true }),
		}, nil))
		expect(r.mvp and r.mvp.id).toBe(-2)
	end)

	it("is the bot when a bot won the match, even if a player ties its round wins with more knockouts", function()
		local r = AwardRules.compute(summary({
			line(1, { roundWins = 2, knockouts = 9 }),
			line(-2, { roundWins = 2, isBot = true }),
		}, -2))
		expect(r.mvp and r.mvp.id).toBe(-2)
	end)

	it("falls back when the match winner left, and is nobody when everyone left", function()
		local left = line(1, { roundWins = 3, left = true })
		local r = AwardRules.compute(summary({ left, line(2, { roundWins = 1 }) }, 1))
		expect(r.mvp and r.mvp.id).toBe(2)
		local empty = AwardRules.compute(summary({ left }, 1))
		expect(empty.mvp).toBeNil()
		expect(#empty.awards).toBe(0)
	end)

	it("falls back to round wins when the winner id is not in the list", function()
		local r = AwardRules.compute(summary({ line(1, { roundWins = 2 }) }, 99))
		expect(r.mvp and r.mvp.id).toBe(1)
	end)
end)

describe("AwardRules awards", function()
	it("gives each award to the top stat, with the stat behind it", function()
		local r = AwardRules.compute(summary({
			line(1, { knockedOut = 5, roundWins = 1 }),
			line(2, { cards = 7 }),
			line(3, { knockouts = 6, roundWins = 3 }),
			line(4, { selfOuts = 3 }),
			line(5, { shots = 50, hits = 9 }),
			line(6, { dodges = 12 }),
		}, 3))
		local expected: { [string]: { number } } = {
			MostBonked = { 1, 5 },
			CardGoblin = { 2, 7 },
			BonkMachine = { 3, 6 },
			StormSnack = { 4, 3 },
			SprayAndPray = { 5, 41 },
			Slippery = { 6, 12 },
		}
		expect(#r.awards).toBe(6)
		for awardId, want in expected do
			local award = awardOf(r, awardId)
			expect(award and award.player.id).toBe(want[1])
			expect(award and award.value).toBe(want[2])
		end
	end)

	it("lists awards in a fixed order", function()
		local r = AwardRules.compute(summary({ line(1, { dodges = 1, knockedOut = 1 }), line(2, { cards = 1 }) }, nil))
		local ids = {}
		for _, award in r.awards do
			table.insert(ids, award.id)
		end
		expect(ids).toEqual({ "MostBonked", "CardGoblin", "Slippery" })
	end)

	it("skips an award nobody earned (0, or under 10 misses for Spray and Pray)", function()
		local r = AwardRules.compute(summary({ line(1, { shots = 12, hits = 3 }), line(2) }, nil))
		expect(#r.awards).toBe(0)
	end)

	it("breaks a tie by more round wins, then the lowest id", function()
		local r = AwardRules.compute(summary({
			line(8, { cards = 4, roundWins = 1 }),
			line(6, { cards = 4, roundWins = 2 }),
			line(5, { dodges = 3 }),
			line(4, { dodges = 3 }),
		}, nil))
		local goblin = awardOf(r, "CardGoblin")
		expect(goblin and goblin.player.id).toBe(6)
		local slippery = awardOf(r, "Slippery")
		expect(slippery and slippery.player.id).toBe(4)
	end)

	it("breaks a full tie for a human over a bot, whatever the ids", function()
		local r = AwardRules.compute(summary({
			line(-2, { isBot = true, dodges = 3, roundWins = 1 }),
			line(7, { dodges = 3, roundWins = 1 }),
		}, nil))
		local slippery = awardOf(r, "Slippery")
		expect(slippery and slippery.player.id).toBe(7)
		expect(r.mvp and r.mvp.id).toBe(7)
	end)

	it("never gives an award to a player who left", function()
		local r =
			AwardRules.compute(summary({ line(1, { knockedOut = 9, left = true }), line(2, { knockedOut = 1 }) }, nil))
		local bonked = awardOf(r, "MostBonked")
		expect(bonked and bonked.player.id).toBe(2)
		local onlyLeaver = AwardRules.compute(summary({ line(1, { knockedOut = 9, left = true }) }, nil))
		expect(#onlyLeaver.awards).toBe(0)
	end)

	it("spreads awards: a player with one already is skipped while someone else qualifies", function()
		local r = AwardRules.compute(summary({
			line(1, { knockedOut = 5, dodges = 12 }),
			line(2, { knockedOut = 1, dodges = 2 }),
		}, nil))
		local bonked = awardOf(r, "MostBonked")
		local slippery = awardOf(r, "Slippery")
		expect(bonked and bonked.player.id).toBe(1)
		expect(slippery and slippery.player.id).toBe(2)
		expect(slippery and slippery.value).toBe(2)
	end)

	it("gives a second award to the same player when nobody else qualifies", function()
		local r = AwardRules.compute(summary({ line(1, { knockedOut = 5, dodges = 12 }), line(2) }, nil))
		expect(#r.awards).toBe(2)
	end)

	it("treats broken numbers as 0", function()
		local r = AwardRules.compute(summary({ line(1, { cards = 0 / 0, dodges = -4, knockouts = math.huge }) }, nil))
		expect(#r.awards).toBe(0)
	end)
end)

describe("AwardRules.word", function()
	it("is short enough to stand under the number", function()
		expect(AwardRules.word("MostBonked", 5)).toBe("knocked out")
		expect(AwardRules.word("CardGoblin", 7)).toBe("cards")
		expect(AwardRules.word("BonkMachine", 6)).toBe("knockouts")
		expect(AwardRules.word("StormSnack", 3)).toBe("storm outs")
		expect(AwardRules.word("SprayAndPray", 41)).toBe("missed")
		expect(AwardRules.word("Slippery", 12)).toBe("dodges")
	end)

	it("drops the s for one", function()
		expect(AwardRules.word("CardGoblin", 1)).toBe("card")
		expect(AwardRules.word("BonkMachine", 1)).toBe("knockout")
		expect(AwardRules.word("StormSnack", 1)).toBe("storm out")
		expect(AwardRules.word("Slippery", 1)).toBe("dodge")
		expect(AwardRules.word("MostBonked", 1)).toBe("knocked out")
	end)
end)

describe("AwardRules.xpFraction", function()
	it("is the XP bar fill, kept between 0 and 1", function()
		expect(AwardRules.xpFraction(50, 200)).toBe(0.25)
		expect(AwardRules.xpFraction(300, 200)).toBe(1)
		expect(AwardRules.xpFraction(5, 0)).toBe(0)
		expect(AwardRules.xpFraction(0 / 0, 100)).toBe(0)
	end)

	it("starts where the bar stood before the match", function()
		local reward: AwardRules.Reward = {
			xp = 70,
			brainCells = 35,
			won = false,
			levelsGained = 0,
			level = 4,
			levelXp = 170,
			xpToNext = 200,
			brainCellsTotal = 410,
			packsGained = 0,
		}
		expect(AwardRules.xpFractionBefore(reward)).toBe(0.5)
		reward.levelsGained, reward.levelXp = 1, 20 -- 50 of the 70 filled the old level
		expect(AwardRules.xpFractionBefore(reward)).toBe(0.75)
		reward.xp = 900 -- more than a whole level
		expect(AwardRules.xpFractionBefore(reward)).toBe(0)
	end)
end)

-- What the bar along the bottom says: how far the next level's pack is, why a match paid nothing, and the packs that
-- wait. PLAY AGAIN's own two looks are the screen's.
describe("AwardRules.bar", function()
	local ME = 1

	local function paid(levelXp: number, xpToNext: number): AwardRules.Summary
		local s = summary({ line(ME, { shots = 9 }), line(2, { shots = 9 }) }, 2)
		s.reward = {
			xp = 70,
			brainCells = 35,
			won = false,
			levelsGained = 0,
			level = 1,
			levelXp = levelXp,
			xpToNext = xpToNext,
			brainCellsTotal = 35,
			packsGained = 0,
		}
		return s
	end

	it("says how much XP is left to the next level", function()
		expect(AwardRules.bar(paid(70, 200), ME, 0).toGo).toBe(130)
		expect(AwardRules.bar(paid(0, 200), ME, 0).toGo).toBe(200)
		expect(AwardRules.bar(paid(199, 200), ME, 0).toGo).toBe(1)
		expect(AwardRules.bar(paid(70, 200), ME, 0).why).toBeNil()
	end)

	it("never goes under 0, and treats broken numbers as 0", function()
		expect(AwardRules.bar(paid(250, 200), ME, 0).toGo).toBe(0)
		expect(AwardRules.bar(paid(0 / 0, 200), ME, 0).toGo).toBe(200)
		expect(AwardRules.bar(paid(70, 0 / 0), ME, 0).toGo).toBe(0)
	end)

	it("counts the packs that wait, whether this match paid or not", function()
		local unpaid = summary({ line(ME, { shots = 9 }) }, nil)
		for _, s in { paid(70, 200), unpaid } do
			expect(AwardRules.bar(s, ME, 0).badge).toBeNil()
			expect(AwardRules.bar(s, ME, nil).badge).toBeNil() -- the count isn't here yet
			expect(AwardRules.bar(s, ME, 1).badge).toBe("1")
			expect(AwardRules.bar(s, ME, 99).badge).toBe("99")
			expect(AwardRules.bar(s, ME, 120).badge).toBe("99") -- as on the menu's PACKS
		end
	end)

	it("asks for one more real player when only bots were left at the end", function()
		local bots = { line(ME, { shots = 9 }), line(-1001, { isBot = true, shots = 9 }) }
		expect(AwardRules.bar(summary(bots, ME), ME, 0)).toEqual({ why = "Alone" })
		table.insert(bots, line(2, { left = true, shots = 9 })) -- a player who left counts for nothing
		expect(AwardRules.bar(summary(bots, ME), ME, 0).why).toBe("Alone")
	end)

	-- Rewards.forMatch: someone who took no part gets nothing, however many players there were.
	it("asks a player who never fired to join in, before anything else", function()
		expect(AwardRules.bar(summary({ line(ME), line(2, { shots = 9 }) }, 2), ME, 0).why).toBe("Idle")
		expect(AwardRules.bar(summary({ line(ME) }, nil), ME, 0).why).toBe("Idle")
	end)

	it("doesn't blame the bots for a player who fired too little to be paid", function()
		local function why(shots: number): string?
			local bots = { line(ME, { shots = shots }), line(-1001, { isBot = true, shots = 9 }) }
			return AwardRules.bar(summary(bots, ME), ME, 0).why
		end
		expect(why(1)).toBeNil()
		expect(why(RewardConfig.MinActiveShots - 1)).toBeNil()
		expect(why(RewardConfig.MinActiveShots)).toBe("Alone")
	end)

	it("gives no reason it can't be sure of", function()
		-- they left and came back for the end: that is why, not the players who were there
		local gone = { line(ME, { left = true, shots = 9 }), line(2, { shots = 9 }) }
		expect(AwardRules.bar(summary(gone, 2), ME, 0).why).toBeNil()
		-- a launcher's hit fires no shot, but its knockout took part: only the bots are left as the reason
		local launcher = { line(ME, { knockouts = 1 }), line(-1001, { isBot = true, shots = 9 }) }
		expect(AwardRules.bar(summary(launcher, ME), ME, 0).why).toBe("Alone")
		-- they both fought as far as this client can tell: the other may have fired too little to count
		expect(AwardRules.bar(summary({ line(ME, { shots = 9 }), line(2, { shots = 1 }) }, 2), ME, 0).why).toBeNil()
		-- joined after the match: no line of their own
		expect(AwardRules.bar(summary({ line(2, { shots = 9 }) }, 2), ME, 0).why).toBeNil()
	end)
end)

describe("AwardRules.brainCells", function()
	it("counts the streak bonus into the match's Brain Cells, as the server paid it", function()
		local reward: AwardRules.Reward = {
			xp = 100,
			brainCells = 50,
			won = true,
			levelsGained = 0,
			level = 4,
			levelXp = 170,
			xpToNext = 200,
			brainCellsTotal = 410,
			packsGained = 0,
		}
		expect(AwardRules.brainCells(reward)).toBe(50) -- a reward written without the field
		reward.streakBonus = 0
		expect(AwardRules.brainCells(reward)).toBe(50)
		reward.streakBonus = 10
		expect(AwardRules.brainCells(reward)).toBe(60)
	end)
end)

describe("AwardRules.nameOf", function()
	it("is YOU for the local player only", function()
		expect(AwardRules.nameOf(line(7), 7)).toBe("YOU")
		expect(AwardRules.nameOf(line(8), 7)).toBe("P8")
	end)

	it("keeps the longest Roblox name whole, in any alphabet: the layout has to fit it", function()
		for _, name in { "NoodleKingTheGreat20", string.rep("핑", 20) } do
			expect(AwardRules.nameOf(line(1, { name = name }), 7)).toBe(name)
		end
	end)
end)

describe("AwardRules.isLate", function()
	local START = 1000
	local ENDS = START + AwardRules.SHOW_SECONDS

	it("counts back from the end by the time the server gives the awards", function()
		expect(AwardRules.SHOW_SECONDS).toBe(Config.Round.AwardsSeconds)
	end)

	it("gives the reveal to everyone who is there when the awards start, slow connections too", function()
		expect(AwardRules.isLate(START, ENDS)).toBe(false)
		expect(AwardRules.isLate(START + 0.4, ENDS)).toBe(false)
	end)

	it("sends a late player straight to the finished screen", function()
		expect(AwardRules.isLate(START + AwardRules.LATE_SECONDS + 0.1, ENDS)).toBe(true)
	end)

	it("is never late without an end time", function()
		expect(AwardRules.isLate(START, 0)).toBe(false)
	end)
end)
