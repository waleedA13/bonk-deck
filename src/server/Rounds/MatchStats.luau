--!strict
-- What everyone did in the current match (#25), for the awards screen's MatchSummary. One match runs per server.
-- Counted only from server state: combat reports accepted shots and dodges, landed hits and its knockouts, the round
-- loop the storm, the kill floor and any other death, and the draft each card at the draft's close (with hands on,
-- #105, HandService each card played).
-- Only players and bots who started a round, or a bot that took such a slot mid-round, have a line; calls for anyone
-- else do nothing, so the lobby, the menu and specs need no checks. Combat counts only while a round runs, and only
-- once someone's new body for it is in (`spawned`): the round loop ignores the death of last round's body too (#136).
-- A leaver keeps their line. The bot that takes their slot counts from zero under its own id; the round wins move to
-- it with the slot (MatchRules.handOver), so `lines` reads those from the match.
-- Requires no other service, so combat, the draft and the round loop can all call it.
-- Spec: tests/unit/server/Rounds/MatchStats.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local RoundReport = require(script.Parent.RoundReport)

export type Entrant = { id: number, name: string, isBot: boolean }

local MatchStats = {}

local stats: { [number]: Types.MatchStatLine } = {}
local down: { [number]: RoundReport.Cause } = {} -- who is out this round, and why
local inPlay: { [number]: boolean } = {} -- whose body for this round is in
local counting = false

function MatchStats.matchStarted()
	table.clear(stats)
	table.clear(down)
	table.clear(inPlay)
	counting = false
end

-- Gives `entrant` a line of zeros, unless they have one from earlier in the match.
function MatchStats.played(entrant: Entrant)
	if stats[entrant.id] then
		return
	end
	stats[entrant.id] = {
		id = entrant.id,
		name = entrant.name,
		isBot = entrant.isBot,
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
end

function MatchStats.roundStarted(entrants: { Entrant })
	table.clear(down)
	table.clear(inPlay)
	counting = true
	for _, entrant in entrants do
		MatchStats.played(entrant)
	end
end

-- `id`'s new body is in: from now on this round counts for them.
function MatchStats.spawned(id: number)
	inPlay[id] = true
end

-- Whether `id`'s body for this round is in, until the next round starts: combat's streaks (#314) ignore last round's too.
function MatchStats.bodyIn(id: number): boolean
	return inPlay[id] == true
end

function MatchStats.roundFinished()
	counting = false
end

local function fighting(id: number): Types.MatchStatLine?
	return if counting and inPlay[id] then stats[id] else nil
end

-- Returns whether the shot counted; combat reports a hit only for a shot that did, so hits never pass shots.
function MatchStats.shot(id: number): boolean
	local line = fighting(id)
	if line then
		line.shots += 1
	end
	return line ~= nil
end

-- `attacker`'s counted shot hit `victim`.
function MatchStats.hit(attacker: number, victim: number)
	local line = fighting(attacker)
	if line and inPlay[victim] then
		line.hits += 1
	end
end

function MatchStats.dodge(id: number)
	local line = fighting(id)
	if line then
		line.dodges += 1
	end
end

function MatchStats.cardPicked(id: number)
	local line = stats[id]
	if line then
		line.cards += 1
	end
end

-- Someone is out of the round. Combat or the storm reports it with its cause, and the round loop's Died handler
-- reports the same death again, in either order: it counts once per round, and a real cause replaces "other".
-- Leaving and a character that failed to load aren't knockouts.
function MatchStats.knockedOut(victim: number, cause: RoundReport.Cause, attacker: number?)
	local line = fighting(victim)
	if not line or cause == "left" or cause == "noCharacter" then
		return
	end
	local before = down[victim]
	if before and (before ~= "other" or cause == "other") then
		return
	end
	down[victim] = cause
	if not before then
		line.knockedOut += 1
	end
	if cause == "storm" or cause == "killFloor" then
		line.selfOuts += 1
	end
	local by = if attacker and attacker ~= victim then stats[attacker] else nil
	if by then
		by.knockouts += 1
	end
end

-- Everyone's line, sorted by id. `present`: who is still in the match (the rest left). `wins`: the match's round wins.
function MatchStats.lines(present: { number }, wins: { [number]: number }): { Types.MatchStatLine }
	local list: { Types.MatchStatLine } = {}
	for id, line in stats do
		local copy = table.clone(line)
		copy.left = table.find(present, id) == nil
		copy.roundWins = wins[id] or 0
		table.insert(list, copy)
	end
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	return list
end

-- One player's copy of the match's shared summary, with their own reward.
function MatchStats.withReward(
	summary: Types.MatchSummaryPayload,
	reward: Types.MatchReward?
): Types.MatchSummaryPayload
	local mine = table.clone(summary)
	mine.reward = reward
	return mine
end

return MatchStats
