--!strict
-- How many bots a server wants (#22), pure. A player alone in the lobby waits FillAfterSeconds, then bots fill
-- every empty slot; once 2 or more are in, bots fill at once so the countdown starts a full match. No bot joins a
-- match in progress: a leaver's slot is handed to a bot instead (BotService). A joining player gets a bot's slot
-- between matches (Intermission or MatchEnd): mid-match a bot may hold a leaver's round wins. With no player left,
-- every bot goes.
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
		local between = s.phase == "Intermission" or s.phase == "MatchEnd"
		return if between then math.max(free, -s.bots) else 0
	end
	if s.phase ~= "Intermission" then
		return 0
	end
	if s.waiting and s.waitedSeconds < BotConfig.FillAfterSeconds then
		return 0
	end
	return free
end

return table.freeze(BotFill)
