--!strict
-- The round state machine (#13), pure: which phase follows which, and how long each lasts.
--   Intermission (waits for Match.MinPlayers, then counts down) -> Round 1 -> Draft -> Round 2 -> ... -> MatchEnd ->
--   Intermission. A won match goes from its last Round straight to MatchEnd; so does a match with too few players
--   left to play it. Weapon picks are open only in the Intermission (GDD: "pick 1 per match", #12).
-- Spec: tests/unit/server/Rounds/RoundFlow.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)

local RoundFlow = {}

export type Context = {
	players: number, -- players in the match now (humans and bots)
	matchOver: boolean, -- MatchRules.matchOver after the round that just ended
}

function RoundFlow.duration(phase: Types.RoundPhase): number
	if phase == "Intermission" then
		return Config.Round.IntermissionSeconds
	elseif phase == "Round" then
		return Config.Round.RoundSeconds
	elseif phase == "Draft" then
		return Config.Draft.Seconds
	end
	return Config.Round.MatchEndSeconds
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

function RoundFlow.picksOpen(phase: Types.RoundPhase): boolean
	return phase == "Intermission"
end

return RoundFlow
