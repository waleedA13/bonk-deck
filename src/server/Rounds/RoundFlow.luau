--!strict
-- The round state machine (#13), pure: which phase follows which, and how long each lasts.
--   Intermission (waits for Match.MinPlayers, then counts down) -> Round 1 -> Draft -> Round 2 -> ... -> MatchEnd ->
--   Intermission. A won match goes from its last Round straight to MatchEnd; so does a match with too few players
--   left to play it.
-- Spec: tests/unit/server/Rounds/RoundFlow.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)

local RoundFlow = {}

export type Context = {
	players: number, -- players in the match now (humans and bots)
	matchOver: boolean, -- MatchRules.matchOver after the round that just ended
}

-- How long `phase` lasts. `vote`: the map vote follows the awards in this MatchEnd (#25).
function RoundFlow.duration(phase: Types.RoundPhase, vote: boolean?): number
	if phase == "Intermission" then
		return Config.Round.IntermissionSeconds
	elseif phase == "Round" then
		return Config.Round.RoundSeconds
	elseif phase == "Draft" then
		return Config.Draft.Seconds
	end
	return Config.Round.AwardsSeconds + (if vote then Config.MapVote.Seconds else 0)
end

-- The phase after `phase` ends.
function RoundFlow.after(phase: Types.RoundPhase, context: Context): Types.RoundPhase
	local enough = context.players >= Config.Match.MinPlayers
	if phase == "Intermission" then
		return if enough then "Round" else "Intermission"
	elseif phase == "Round" then
		return if context.matchOver or not enough then "MatchEnd" else "Draft"
	elseif phase == "Draft" then
		return if enough then "Round" else "MatchEnd"
	end
	return "Intermission"
end

return RoundFlow
