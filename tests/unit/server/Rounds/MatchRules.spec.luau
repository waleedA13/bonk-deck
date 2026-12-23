--!strict
-- Round and match rules (#13, HANDOFF §7 2026-12-12): last player standing wins a round; everyone out at once or
-- the timer running out with 2 or more standing means no winner; first to WinsNeeded takes the match, otherwise
-- most wins after MaxRounds; ties (and the Leader) go to the most recent round winner.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local MatchRules = require(ServerScriptService.Server.Rounds.MatchRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local A, B, C, D = 101, 102, 103, 104

-- A match where the rounds went to these winners in order (nil: a round nobody won).
local function played(winners: { number | false }): MatchRules.Match
	local match = MatchRules.newMatch()
	for _, w in winners do
		MatchRules.recordRound(match, if typeof(w) == "number" then w else nil)
	end
	return match
end

describe("MatchRules.roundOutcome", function()
	it("gives the round to the last player standing", function()
		expect(MatchRules.roundOutcome({ B }, false)).toBe(B)
		expect(MatchRules.roundOutcome({ B }, true)).toBe(B) -- the last knockout and the timer in the same step
	end)

	it("keeps the round going while 2 or more stand and time is left", function()
		local over, winner = MatchRules.roundOver({ A, B }, false)
		expect(over).toBe(false)
		expect(winner).toBeNil()
	end)

	it("has no winner when everyone is knocked out at once", function()
		local over, winner = MatchRules.roundOver({}, false)
		expect(over).toBe(true)
		expect(winner).toBeNil()
	end)

	it("has no winner when the timer runs out with 2 or more standing", function()
		local over, winner = MatchRules.roundOver({ A, B, C }, true)
		expect(over).toBe(true)
		expect(winner).toBeNil()
	end)

	it("ends with a winner as soon as one stands", function()
		local over, winner = MatchRules.roundOver({ C }, false)
		expect(over).toBe(true)
		expect(winner).toBe(C)
	end)
end)

describe("MatchRules match winner", function()
	it("is not over before anyone reaches the wins needed or the last round", function()
		local over = MatchRules.matchOver(played({ A, B, A }))
		expect(over).toBe(false)
	end)

	it("goes to the first player to reach WinsNeeded", function()
		expect(Config.Match.WinsNeeded).toBe(3)
		local over, winner = MatchRules.matchOver(played({ A, B, A, C, A }))
		expect(over).toBe(true)
		expect(winner).toBe(A)
	end)

	it("goes to most round wins after MaxRounds", function()
		expect(Config.Match.MaxRounds).toBe(7)
		local over, winner = MatchRules.matchOver(played({ A, B, C, A, B, false, A }))
		expect(over).toBe(true)
		expect(winner).toBe(A)
	end)

	it("breaks a tie after MaxRounds for the most recent round winner among the tied", function()
		-- A 2, B 2, C 2, D 1: of A, B and C, B won most recently
		local over, winner = MatchRules.matchOver(played({ A, C, D, A, C, B, B }))
		expect(over).toBe(true)
		expect(winner).toBe(B)
	end)

	it("skips a later winner who is not in the tie", function()
		-- A 2, B 2, D 1 won last: the tie is A and B, and A won more recently than B
		local _, winner = MatchRules.matchOver(played({ B, B, false, A, false, A, D }))
		expect(winner).toBe(A)
	end)

	it("has no winner when nobody won a round in MaxRounds", function()
		local over, winner = MatchRules.matchOver(played({ false, false, false, false, false, false, false }))
		expect(over).toBe(true)
		expect(winner).toBeNil()
	end)

	it("counts wins per player and the rounds played", function()
		local match = played({ A, false, A, B })
		expect(match.round).toBe(4)
		expect(MatchRules.winsOf(match, A)).toBe(2)
		expect(MatchRules.winsOf(match, B)).toBe(1)
		expect(MatchRules.winsOf(match, C)).toBe(0)
	end)
end)

describe("MatchRules.leader", function()
	it("is nobody before anyone has won a round", function()
		expect(MatchRules.leader(MatchRules.newMatch())).toBeNil()
		expect(MatchRules.leader(played({ false, false }))).toBeNil()
	end)

	it("is the player with the most round wins", function()
		expect(MatchRules.leader(played({ A, B, A }))).toBe(A)
	end)

	it("goes to the most recent round winner on a tie", function()
		expect(MatchRules.leader(played({ A, B }))).toBe(B)
		expect(MatchRules.leader(played({ B, A }))).toBe(A)
		-- a round with no winner changes nothing
		expect(MatchRules.leader(played({ A, B, false }))).toBe(B)
	end)

	it("forgets a player who left", function()
		local match = played({ A, A, B })
		MatchRules.remove(match, A)
		expect(MatchRules.leader(match)).toBe(B)
		expect(MatchRules.winsOf(match, A)).toBe(0)
	end)
end)

describe("MatchRules.winsBehind (#205, Underdog Arc)", function()
	it("is 0 for everyone before a round is won", function()
		expect(MatchRules.winsBehind(MatchRules.newMatch(), A)).toBe(0)
	end)

	it("is the Leader's round wins minus the player's, 0 for a tie on wins", function()
		local match = played({ A, B, A })
		expect(MatchRules.winsBehind(match, A)).toBe(0)
		expect(MatchRules.winsBehind(match, B)).toBe(1)
		expect(MatchRules.winsBehind(match, C)).toBe(2)
		expect(MatchRules.winsBehind(played({ A, B }), A)).toBe(0)
	end)
end)

describe("MatchRules.handOver", function()
	it("moves a leaver's round wins and their last win to the one taking the slot", function()
		local match = played({ A, B, A })
		MatchRules.handOver(match, A, D)
		expect(MatchRules.winsOf(match, A)).toBe(0)
		expect(MatchRules.winsOf(match, D)).toBe(2)
		expect(MatchRules.leader(match)).toBe(D)
		expect(match.lastWonRound[D]).toBe(3)
		expect(match.lastWonRound[A]).toBeNil()
	end)

	it("keeps the tie-break: the slot still holds the most recent win", function()
		local match = played({ B, A }) -- 1 each, A won last
		MatchRules.handOver(match, A, D)
		expect(MatchRules.leader(match)).toBe(D)
	end)

	it("hands over nothing for a leaver with no wins", function()
		local match = played({ B })
		MatchRules.handOver(match, A, D)
		expect(match.wins[D]).toBeNil()
		expect(MatchRules.leader(match)).toBe(B)
	end)
end)
