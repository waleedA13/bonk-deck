--!strict
-- How many bots a server wants (#22), pure. A player alone in the lobby waits FillAfterSeconds, then bots fill
-- every empty slot; once 2 or more are in, bots fill at once so the countdown starts a full match. No bot joins a
-- match in progress: a leaver's slot is handed to a bot instead (`takesOver`). A joining player gets a bot's slot
-- in the lobby only: mid-match a bot may hold a leaver's round wins, and on the podium it may be the winner. With
-- no player left, every bot goes.
-- #135: `humans` are the players in the match (they pressed PLAY). Each player still in the main menu keeps a seat
-- free, so their PLAY mid-match doesn't push the match past MaxPlayers, but never below one opponent for a player
-- alone in the match (Match.MinPlayers): idle menu players can't stop a match from starting.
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

export type Leaving = {
	phase: string,
	participants: number, -- in the match, the leaver included
	othersLeft: boolean, -- another player is still in the server
}

-- Does a bot take a leaving player's slot? Only mid-match (Round or Draft), only while another player stays (the
-- last player's leave sends every bot home), and not past a full match: a rejoiner comes back as a new participant,
-- so without the cap each leave and rejoin would add one more bot.
function BotFill.takesOver(s: Leaving): boolean
	return (s.phase == "Round" or s.phase == "Draft") and s.othersLeft and s.participants <= BotConfig.MaxPlayers
end

return table.freeze(BotFill)
