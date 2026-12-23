--!strict
-- How many bots a server wants (#22), pure. A player alone in the lobby waits FillAfterSeconds, then bots fill
-- every empty slot; once 2 or more are in, bots fill at once so the countdown starts a full match. No bot joins a
-- match in progress: a leaver's slot is handed to a bot instead (`takesOver`). A joining player gets a bot's slot
-- in the lobby only: mid-match a bot may hold a leaver's round wins, and on the podium it may be the winner. With
-- no player left, every bot goes.
-- #135: `humans` are the players in the match (they pressed PLAY). The lobby fills round the players in the main
-- menu, leaving their seats free, but never below one opponent for a player alone in the match (Match.MinPlayers):
-- idle menu players can't stop a match from starting. That floor can still fill the match before a menu player
-- presses PLAY; the match never grows past MaxPlayers for it: they wait for a seat, and `seatFor` names the bot that
-- gives one up at the next safe point (RoundService queues them, BotService removes the bot).
-- Spec: tests/unit/server/Bots/BotFill.spec.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local BotConfig = require(script.Parent.BotConfig)

export type Situation = {
	phase: string, -- the round loop's phase
	waiting: boolean, -- the Intermission is waiting for players
	waitedSeconds: number, -- how long it has waited
	humans: number, -- players in the match
	bots: number,
	inMenu: number, -- players in the server who haven't pressed PLAY (#135)
}

local BotFill = {}

-- Bots to add (positive) or remove (negative) now.
function BotFill.decide(s: Situation): number
	if s.humans == 0 then
		return if s.bots > 0 then -s.bots else 0
	end
	if s.phase ~= "Intermission" then
		return 0
	end
	-- the bots wanted: every seat not held by a player in the match or kept for one in the menu, but at least
	-- enough to start a match
	local want = math.max(BotConfig.MaxPlayers - s.humans - s.inMenu, Config.Match.MinPlayers - s.humans, 0)
	if s.bots > want then
		return want - s.bots
	end
	if s.waiting and s.waitedSeconds < BotConfig.FillAfterSeconds then
		return 0
	end
	return want - s.bots
end

export type SeatBot = {
	id: number,
	wins: number, -- round wins this match
	takeover: boolean, -- took a leaver's slot (#22)
	leads: boolean, -- the Leader, or the last round's winner
}

-- #135: a player pressed PLAY while the match is full. The bot to remove at the next safe point (a phase start,
-- before anyone spawns) to give them its seat. Mid-match only a fill bot that is out of the race: no round wins,
-- not the Leader or the last round's winner (removing one would change the Leader and waste Curses picked against
-- it), and not holding a leaver's slot; the newest first. In the lobby any bot, the fewest wins first. None on the
-- podium (it may be the match winner). nil: no seat to free, the player waits for one or the next Intermission.
function BotFill.seatFor(bots: { SeatBot }, phase: string): number?
	if phase == "MatchEnd" then
		return nil
	end
	local lobby = phase == "Intermission"
	local pick: SeatBot? = nil
	for _, bot in bots do
		if not lobby and (bot.takeover or bot.leads or bot.wins > 0) then
			continue
		end
		if pick == nil or bot.wins < pick.wins or (bot.wins == pick.wins and bot.id < pick.id) then
			pick = bot
		end
	end
	return if pick then pick.id else nil
end

export type Ranked = { id: number, wins: number } -- wins: round wins this match

-- The bot to remove when the lobby has one too many (a player joined): the fewest round wins, then the lowest id
-- (the newest, ids count down), so a bot holding a leaver's wins stays. nil with no bot.
function BotFill.toRemove(bots: { Ranked }): number?
	local pick: Ranked? = nil
	for _, bot in bots do
		if pick == nil or bot.wins < pick.wins or (bot.wins == pick.wins and bot.id < pick.id) then
			pick = bot
		end
	end
	return if pick then pick.id else nil
end

export type Leaving = {
	phase: string,
	participants: number, -- in the match, the leaver included
	othersLeft: boolean, -- another player is still in the match
	replacedBefore: boolean, -- a bot already took this player's slot this match (#135)
	hasStake: boolean, -- the slot has round wins, cards or the Leader to keep
}

-- Does a bot take a leaving player's slot? Only mid-match (Round or Draft), only while another player stays (the
-- last player's leave sends every bot home), and not past a full match: a rejoiner comes back as a new participant,
-- so without the cap each leave and rejoin would add one more bot. #135: a slot with nothing to keep (no wins, no
-- cards, not the Leader) is taken over once per player per match: MENU, PLAY and MENU again is a plain removal the
-- second time, so toggling adds one bot at most. A slot with something to keep is always taken over, so a player
-- who came back, won rounds and then disconnects still leaves their wins and the Leader to a bot.
function BotFill.takesOver(s: Leaving): boolean
	return (s.phase == "Round" or s.phase == "Draft")
		and s.othersLeft
		and (s.hasStake or not s.replacedBefore)
		and s.participants <= BotConfig.MaxPlayers
end

return table.freeze(BotFill)
