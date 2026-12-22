--!strict
-- The match-end awards (#25): who gets MVP and each funny award, from one match summary. Pure.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local AwardRules = require(StarterPlayer.StarterPlayerScripts.Client.ui.Awards.AwardRules)
local Config = require(ReplicatedStorage.Shared.Config)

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

describe("AwardRules.statText", function()
	it("says the stat behind each award, and that the Card Goblin still lost", function()
		expect(AwardRules.statText("MostBonked", 1, false)).toBe("Knocked out 1x")
		expect(AwardRules.statText("MostBonked", 5, false)).toBe("Knocked out 5x")
		expect(AwardRules.statText("CardGoblin", 7, false)).toBe("7 cards, still lost")
		expect(AwardRules.statText("CardGoblin", 7, true)).toBe("7 cards")
		expect(AwardRules.statText("BonkMachine", 6, false)).toBe("6 knockouts")
		expect(AwardRules.statText("BonkMachine", 1, false)).toBe("1 knockout")
		expect(AwardRules.statText("Slippery", 1, false)).toBe("1 dodge")
		expect(AwardRules.statText("StormSnack", 3, false)).toBe("Storm or floor 3x")
		expect(AwardRules.statText("SprayAndPray", 41, false)).toBe("Missed 41 shots")
		expect(AwardRules.statText("Slippery", 12, false)).toBe("12 dodges")
	end)
end)

describe("AwardRules.xpFraction", function()
	it("is the XP bar fill, kept between 0 and 1", function()
		expect(AwardRules.xpFraction(50, 200)).toBe(0.25)
		expect(AwardRules.xpFraction(300, 200)).toBe(1)
		expect(AwardRules.xpFraction(5, 0)).toBe(0)
		expect(AwardRules.xpFraction(0 / 0, 100)).toBe(0)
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

describe("AwardRules.window", function()
	local START = 1000
	local ENDS = START + Config.Round.MatchEndSeconds
	local CLOSES = START + math.min(AwardRules.SHOW_SECONDS, Config.Round.MatchEndSeconds)

	it("closes SHOW_SECONDS after the match end starts", function()
		local closesAt, late = AwardRules.window(START, ENDS)
		expect(closesAt).toBe(CLOSES)
		expect(late).toBe(false)
	end)

	it("never closes after the match end does", function()
		local real = AwardRules.SHOW_SECONDS
		AwardRules.SHOW_SECONDS = Config.Round.MatchEndSeconds + 5
		local closesAt = AwardRules.window(START, ENDS)
		AwardRules.SHOW_SECONDS = real
		expect(closesAt).toBe(ENDS)
	end)

	it("keeps the same closing time for everyone, however late the summary comes", function()
		local onTime, slow = AwardRules.window(START + 0.4, ENDS)
		expect(onTime).toBe(CLOSES)
		expect(slow).toBe(false) -- a slow connection still gets the reveal
		local closesAt, late = AwardRules.window(START + AwardRules.LATE_SECONDS + 0.1, ENDS)
		expect(closesAt).toBe(CLOSES)
		expect(late).toBe(true) -- straight to the finished screen
	end)

	it("has no closing time without a match end time", function()
		local closesAt, late = AwardRules.window(START, 0)
		expect(closesAt).toBe(0)
		expect(late).toBe(false)
	end)
end)
