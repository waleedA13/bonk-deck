--!strict
-- What a player or bot does in a row (#314, rules from waleedA13): hits, headshots and knockouts. Counted by the server
-- for everyone in the round; no client message reaches it. CombatService keeps one line per player for a match and
-- reports only what counts: not a shot that a dodge or spawn protection cancels, nor a map piece's hit or knockout.
-- Pure, a few numbers per player. The bonus for knockouts in a row is in Data/Rewards.
-- Spec: tests/unit/server/Combat/Streaks.spec.luau

local CombatConfig = require(script.Parent.CombatConfig)

local Streaks = {}

export type Line = {
	hits: number,
	lastHitAt: number, -- server time of the last of them
	headshots: number,
	knockouts: number,
}

function Streaks.new(): Line
	return { hits = 0, lastHitAt = -math.huge, headshots = 0, knockouts = 0 }
end

-- A shot of theirs hit someone at server time `at`, a shield taking it included. Returns hits and headshots in a row.
function Streaks.hit(line: Line, at: number, headshot: boolean): (number, number)
	line.hits = if at - line.lastHitAt <= CombatConfig.HitStreakSeconds then line.hits + 1 else 1
	line.lastHitAt = at
	line.headshots = if headshot then line.headshots + 1 else 0
	return line.hits, line.headshots
end

-- A shot of theirs met nobody.
function Streaks.miss(line: Line)
	line.hits, line.headshots = 0, 0
end

-- They knocked someone out with a gun. Returns knockouts in a row.
function Streaks.knockout(line: Line): number
	line.knockouts += 1
	return line.knockouts
end

-- They were knocked out, by anything.
function Streaks.knockedOut(line: Line)
	line.hits, line.headshots, line.knockouts = 0, 0, 0
end

-- The count as clients are told it: 2 or more, nil below that.
function Streaks.shown(count: number): number?
	return if count >= 2 then count else nil
end

return table.freeze(Streaks)
