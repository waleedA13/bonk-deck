--!strict
-- How many bots a server wants (#22), pure. A player alone in the lobby waits FillAfterSeconds, then bots fill
-- every empty slot; once 2 or more are in, bots fill at once so the countdown starts a full match. No bot joins a
-- match in progress: a leaver's slot is handed to a bot instead (`takesOver`). A joining player gets a bot's slot
-- in the lobby only: mid-match a bot may hold a leaver's round wins, and on the podium it may be the winner. With
-- no player left, every bot goes.
-- Spec: tests/unit/server/Bots/BotFill.spec.luau
local BotConfig = require(script.Parent.BotConfig)

export type Situation = {
	phase: string, -- the round loop's phase
	waiting: boolean, -- the Intermission is waiting for players
	waitedSeconds: number, -- how long it has waited
	humans: number,
	bots: number,
}

local BotFill = {}

-- Bots to add (positive) or remove (negative) now.
function BotFill.decide(s: Situation): number
	if s.humans == 0 then
		return if s.bots > 0 then -s.bots else 0
	end
	local free = BotConfig.MaxPlayers - s.humans - s.bots
	if free < 0 then
		return if s.phase == "Intermission" then math.max(free, -s.bots) else 0
	end
	if s.phase ~= "Intermission" then
		return 0
	end
	if s.waiting and s.waitedSeconds < BotConfig.FillAfterSeconds then
		return 0
	end
	return free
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
