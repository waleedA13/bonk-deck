--!strict
-- MatchStats (#25): the per-match counts behind the awards screen. Ids 1 to 3 are humans, -1 and -2 are bots.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Types = require(ReplicatedStorage.Shared.Types)
local MatchStats = require(ServerScriptService.Server.Rounds.MatchStats)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterAll = JestGlobals.afterAll

local ANA = { id = 1, name = "Ana", isBot = false }
local BEN = { id = 2, name = "Ben", isBot = false }
local BOT = { id = -1, name = "Sir Yapsalot", isBot = true }

local function line(id: number, present: { number }?, wins: { [number]: number }?): Types.MatchStatLine
	for _, l in MatchStats.lines(present or { 1, 2, -1 }, wins or {}) do
		if l.id == id then
			return l
		end
	end
	error(`no line for {id}`)
end

-- A round starts and everyone's new body is in.
local function start(entrants: { MatchStats.Entrant })
	MatchStats.roundStarted(entrants)
	for _, entrant in entrants do
		MatchStats.spawned(entrant.id)
	end
end

beforeEach(function()
	MatchStats.matchStarted()
	start({ ANA, BEN, BOT })
end)

afterAll(function()
	MatchStats.matchStarted()
end)

describe("MatchStats", function()
	it("gives everyone who started a round a line of zeros, bots included, sorted by id", function()
		local lines = MatchStats.lines({ 1, 2, -1 }, {})
		expect(#lines).toBe(3)
		expect(lines[1]).toEqual({
			id = -1,
			name = "Sir Yapsalot",
			isBot = true,
			left = false,
			roundWins = 0,
			knockouts = 0,
			knockedOut = 0,
			selfOuts = 0,
			cards = 0,
			shots = 0,
			hits = 0,
			dodges = 0,
		})
		expect(lines[2].name).toBe("Ana")
		expect(lines[3].name).toBe("Ben")
	end)

	it("adds up shots, hits, dodges and cards over the rounds of a match", function()
		MatchStats.shot(1)
		MatchStats.shot(1)
		MatchStats.hit(1, 2)
		MatchStats.dodge(2)
		MatchStats.roundFinished()
		MatchStats.cardPicked(-1)
		start({ ANA, BEN, BOT })
		MatchStats.shot(1)

		expect(line(1).shots).toBe(3)
		expect(line(1).hits).toBe(1)
		expect(line(2).dodges).toBe(1)
		expect(line(-1).cards).toBe(1)
	end)

	it("credits a weapon knockout to the attacker and the victim", function()
		MatchStats.knockedOut(2, "weapon", 1)
		expect(line(1).knockouts).toBe(1)
		expect(line(1).knockedOut).toBe(0)
		expect(line(2).knockedOut).toBe(1)
		expect(line(2).selfOuts).toBe(0)
	end)

	it("counts the storm and the kill floor as self outs with nobody credited", function()
		MatchStats.knockedOut(1, "storm")
		MatchStats.knockedOut(2, "killFloor")
		expect(line(1).selfOuts).toBe(1)
		expect(line(2).selfOuts).toBe(1)
		expect(line(1).knockedOut).toBe(1)
		expect(line(-1).knockouts).toBe(0)
	end)

	it("counts one knockout per player per round, and again in the next round", function()
		MatchStats.knockedOut(2, "weapon", 1)
		MatchStats.knockedOut(2, "weapon", 1) -- the Died handler reports the same knockout again
		MatchStats.knockedOut(2, "storm")
		expect(line(2).knockedOut).toBe(1)
		expect(line(2).selfOuts).toBe(0)
		expect(line(1).knockouts).toBe(1)

		MatchStats.roundFinished()
		start({ ANA, BEN, BOT })
		MatchStats.knockedOut(2, "storm")
		expect(line(2).knockedOut).toBe(2)
	end)

	it("lets the real cause replace an unknown one reported first (Died before the cause)", function()
		MatchStats.knockedOut(2, "other")
		MatchStats.knockedOut(2, "weapon", 1)
		MatchStats.knockedOut(1, "other")
		MatchStats.knockedOut(1, "storm")
		expect(line(2).knockedOut).toBe(1)
		expect(line(1).knockouts).toBe(1)
		expect(line(1).knockedOut).toBe(1)
		expect(line(1).selfOuts).toBe(1)
	end)

	it("doesn't credit a player for knocking themselves out with a launcher", function()
		MatchStats.knockedOut(1, "launcher", 1)
		expect(line(1).knockouts).toBe(0)
		expect(line(1).knockedOut).toBe(1)
	end)

	it("doesn't count leaving or a character that failed to load as a knockout", function()
		MatchStats.knockedOut(1, "left")
		MatchStats.knockedOut(2, "noCharacter")
		expect(line(1).knockedOut).toBe(0)
		expect(line(2).knockedOut).toBe(0)
	end)

	it("counts nothing for last round's body while the new one loads, then the real knockout in full", function()
		MatchStats.roundStarted({ ANA, BEN, BOT })
		MatchStats.spawned(1)
		MatchStats.knockedOut(2, "weapon", 1) -- Ben's old body
		MatchStats.shot(2)
		MatchStats.hit(1, 2)
		expect(line(1).hits).toBe(0)
		expect(line(2).knockedOut).toBe(0)
		expect(line(2).shots).toBe(0)
		expect(line(1).knockouts).toBe(0)

		MatchStats.spawned(2)
		MatchStats.knockedOut(2, "storm")
		expect(line(2).knockedOut).toBe(1)
		expect(line(2).selfOuts).toBe(1)
	end)

	it("says whose body for the round is in, also right after the round (#314)", function()
		MatchStats.roundStarted({ ANA, BEN })
		MatchStats.spawned(1)
		expect(MatchStats.bodyIn(1)).toBe(true)
		expect(MatchStats.bodyIn(2)).toBe(false)
		MatchStats.roundFinished() -- a knockout that ends the round can be reported after it
		expect(MatchStats.bodyIn(1)).toBe(true)
		MatchStats.roundStarted({ ANA, BEN })
		expect(MatchStats.bodyIn(1)).toBe(false)
	end)

	it("says whether a shot counted, so a hit from one that didn't isn't counted either", function()
		MatchStats.roundStarted({ ANA, BEN, BOT })
		expect(MatchStats.shot(1)).toBe(false) -- from last round's body
		MatchStats.spawned(1)
		expect(MatchStats.shot(1)).toBe(true)
		MatchStats.roundFinished()
		expect(MatchStats.shot(1)).toBe(false)
	end)

	it("counts no combat outside a round", function()
		MatchStats.roundFinished()
		MatchStats.shot(1)
		MatchStats.hit(1, 2)
		MatchStats.dodge(1)
		MatchStats.knockedOut(2, "weapon", 1)
		local ana = line(1)
		expect(ana.shots + ana.hits + ana.dodges + ana.knockouts).toBe(0)
		expect(line(2).knockedOut).toBe(0)
	end)

	it("ignores ids that never played this match", function()
		MatchStats.shot(99)
		MatchStats.cardPicked(99)
		MatchStats.knockedOut(1, "weapon", 99)
		expect(#MatchStats.lines({ 1, 2, -1, 99 }, {})).toBe(3)
		expect(line(1).knockedOut).toBe(1)
	end)

	it("keeps a leaver's line, marked left, and takes round wins from the match", function()
		MatchStats.shot(2)
		local ben = line(2, { 1, -1 }, { [1] = 2 })
		expect(ben.left).toBe(true)
		expect(ben.shots).toBe(1)
		expect(ben.roundWins).toBe(0)
		expect(line(1, { 1, -1 }, { [1] = 2 }).roundWins).toBe(2)
		expect(line(1, { 1, -1 }, { [1] = 2 }).left).toBe(false)
	end)

	it("counts a bot that takes a slot mid-round from its own zero", function()
		MatchStats.shot(2)
		MatchStats.played({ id = -2, name = "Beanlord", isBot = true })
		MatchStats.spawned(-2)
		MatchStats.shot(-2)
		expect(line(-2, { 1, -1, -2 }).shots).toBe(1)
		expect(line(-2, { 1, -1, -2 }).name).toBe("Beanlord")
		expect(line(2, { 1, -1, -2 }).shots).toBe(1)
	end)

	it("keeps a player's counts when they start a later round again", function()
		MatchStats.shot(2)
		start({ ANA, BOT })
		start({ ANA, BEN, BOT })
		expect(line(2).shots).toBe(1)
	end)

	it("starts a new match with no lines", function()
		MatchStats.shot(1)
		MatchStats.matchStarted()
		expect(#MatchStats.lines({ 1, 2, -1 }, {})).toBe(0)
	end)

	it("hands out copies, so a caller can't change the counts", function()
		line(1).shots = 50
		expect(line(1).shots).toBe(0)
	end)

	it("adds one player's reward to a copy of the shared summary", function()
		local shared: Types.MatchSummaryPayload = { matchId = "m", winner = 1, rounds = 3, players = {} }
		local reward: Types.MatchReward = {
			xp = 100,
			brainCells = 10,
			won = true,
			levelsGained = 0,
			level = 2,
			levelXp = 5,
			xpToNext = 200,
			brainCellsTotal = 30,
			packsGained = 0,
		}
		expect(MatchStats.withReward(shared, reward).reward).toEqual(reward)
		expect(shared.reward).toBeNil()
		expect(MatchStats.withReward(shared, nil).reward).toBeNil()
	end)
end)
