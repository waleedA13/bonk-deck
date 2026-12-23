--!strict
-- Who wins a round, who wins the match and who the Leader is (#13; rules in HANDOFF §7, 2026-12-12). Pure: the
-- round service (RoundService) feeds it who is still standing and each round's winner.
--   Round: the last player standing wins. Everyone knocked out at once, or the timer running out with 2 or more
--   standing, means nobody wins that round.
--   Match: the first to Config.Match.WinsNeeded round wins takes it; otherwise, after Config.Match.MaxRounds rounds,
--   most round wins. A tie goes to whichever of the tied players won a round most recently.
--   Leader: the player with the most round wins, ties going the same way. Nobody until someone wins a round.
-- Ids are CombatantIds (a player's UserId; bots get their own ids in #22).
-- Spec: tests/unit/server/Rounds/MatchRules.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local MatchRules = {}

export type Match = {
	round: number, -- rounds played so far
	wins: { [number]: number },
	lastWonRound: { [number]: number }, -- the latest round each player won (the tie-break)
}

function MatchRules.newMatch(): Match
	return { round = 0, wins = {}, lastWonRound = {} }
end

-- Whether a round is over, and its winner. `alive`: who is still standing. `timedOut`: the round's time is up.
function MatchRules.roundOver(alive: { number }, timedOut: boolean): (boolean, number?)
	if #alive == 1 then
		return true, alive[1]
	end
	return #alive == 0 or timedOut, nil
end

-- The round's winner when it ends this way, or nil.
function MatchRules.roundOutcome(alive: { number }, timedOut: boolean): number?
	local _, winner = MatchRules.roundOver(alive, timedOut)
	return winner
end

-- Counts a finished round: `winner` nil when nobody won it.
function MatchRules.recordRound(match: Match, winner: number?)
	match.round += 1
	if winner ~= nil then
		match.wins[winner] = (match.wins[winner] or 0) + 1
		match.lastWonRound[winner] = match.round
	end
end

function MatchRules.winsOf(match: Match, id: number): number
	return match.wins[id] or 0
end

-- Forgets a player who left the match (#22 hands their wins to a bot first with `handOver`).
function MatchRules.remove(match: Match, id: number)
	match.wins[id] = nil
	match.lastWonRound[id] = nil
end

-- A bot takes a leaver's slot (#22): it gets their round wins and their last win, so the Leader and the tie-break
-- stay with the slot.
function MatchRules.handOver(match: Match, fromId: number, toId: number)
	match.wins[toId], match.lastWonRound[toId] = match.wins[fromId], match.lastWonRound[fromId]
	MatchRules.remove(match, fromId)
end

-- The player with the most round wins, ties to the most recent round winner; nil before anyone has won.
function MatchRules.leader(match: Match): number?
	local best: number? = nil
	for id, wins in match.wins do
		if wins > 0 then
			local current = best
			if
				current == nil
				or wins > match.wins[current]
				or (wins == match.wins[current] and match.lastWonRound[id] > match.lastWonRound[current])
			then
				best = id
			end
		end
	end
	return best
end

-- How many round wins `id` is behind the Leader (Underdog Arc, #205): 0 for the Leader and anyone tied with them.
function MatchRules.winsBehind(match: Match, id: number): number
	local leader = MatchRules.leader(match)
	return if leader then MatchRules.winsOf(match, leader) - MatchRules.winsOf(match, id) else 0
end

-- Whether the match is over after the rounds played, and its winner (nil when nobody won a round).
function MatchRules.matchOver(match: Match): (boolean, number?)
	local leader = MatchRules.leader(match)
	if leader ~= nil and match.wins[leader] >= Config.Match.WinsNeeded then
		return true, leader
	end
	if match.round >= Config.Match.MaxRounds then
		return true, leader
	end
	return false, nil
end

return MatchRules
