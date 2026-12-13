--!strict
-- Per-player combat stats for later anti-cheat checks (#4): hit rate, snap speed (how fast the aim turned between
-- consecutive shots) and reject counts by reason. LOG ONLY: good aim is a skill, so these numbers are compared
-- against the population and reviewed by a person; nothing here punishes anyone (vault: Detecting Combat
-- Exploits, "Aim").
-- Spec: tests/unit/server/Combat/CombatStats.spec.luau

local CombatStats = {}

-- Turns between shots further apart than this say nothing about aim, so they are skipped.
local SNAP_WINDOW_SECONDS = 1
-- Shots bunched by the network can arrive at the same moment; the time between them counts as at least this.
local SNAP_MIN_SECONDS = 0.05

export type Stats = {
	shots: number,
	hits: number,
	rejects: { [string]: number },
	lastDirection: Vector3?,
	lastTime: number?,
	maxSnap: number,
	snapSum: number,
	snapCount: number,
}

export type Summary = {
	shots: number,
	hits: number,
	hitRate: number,
	maxSnapDegPerSecond: number,
	meanSnapDegPerSecond: number,
	rejects: { [string]: number },
}

function CombatStats.new(): Stats
	return {
		shots = 0,
		hits = 0,
		rejects = {},
		lastDirection = nil,
		lastTime = nil,
		maxSnap = 0,
		snapSum = 0,
		snapCount = 0,
	}
end

-- An accepted shot: `direction` is a unit vector, `time` the server time it was fired.
function CombatStats.recordShot(stats: Stats, direction: Vector3, time: number)
	stats.shots += 1
	local lastDirection, lastTime = stats.lastDirection, stats.lastTime
	if lastDirection and lastTime and time - lastTime <= SNAP_WINDOW_SECONDS then
		local degrees = math.deg(math.acos(math.clamp(lastDirection:Dot(direction), -1, 1)))
		local snap = degrees / math.max(time - lastTime, SNAP_MIN_SECONDS)
		stats.maxSnap = math.max(stats.maxSnap, snap)
		stats.snapSum += snap
		stats.snapCount += 1
	end
	stats.lastDirection = direction
	stats.lastTime = time
end

function CombatStats.recordHit(stats: Stats)
	stats.hits += 1
end

-- `reason` is always one of the server's own reject names (ShotRules.Reject), never a client string.
function CombatStats.recordReject(stats: Stats, reason: string)
	stats.rejects[reason] = (stats.rejects[reason] or 0) + 1
end

function CombatStats.summary(stats: Stats): Summary
	return {
		shots = stats.shots,
		hits = stats.hits,
		hitRate = if stats.shots > 0 then stats.hits / stats.shots else 0,
		maxSnapDegPerSecond = stats.maxSnap,
		meanSnapDegPerSecond = if stats.snapCount > 0 then stats.snapSum / stats.snapCount else 0,
		rejects = table.clone(stats.rejects),
	}
end

return CombatStats
