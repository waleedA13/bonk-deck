--!strict
-- Per-player combat stats for later anti-cheat checks (#4): hit rate, snap speed (how fast the aim turned between
-- consecutive shots) and reject counts by reason. LOG ONLY: good aim is a skill, so these numbers are compared
-- against the population and reviewed by a person; nothing here punishes anyone (vault: Detecting Combat
-- Exploits, "Aim"). The turns are between the directions the server fired in (#221: re-aimed from its own copy of the
-- shooter), so an honest player strafing near a target shows some extra snap.
-- Spec: tests/unit/server/Combat/CombatStats.spec.luau

local CombatStats = {}

-- Turns between shots further apart than this say nothing about aim, so they are skipped.
local SNAP_WINDOW_SECONDS = 1
-- Shots bunched by the network can arrive at the same moment; the time between them counts as at least this.
local SNAP_MIN_SECONDS = 0.05
-- How many recent shot timings the percentile is read from (bounded, however long the player stays).
local LATE_WINDOW = 256
-- A shot timing further than this from 0 (seconds, either way) is no honest lag: it is kept at this bound, so a
-- client's huge `firedAt` can't push the sums to inf and hide the real timing (#169), and counted in `outOfRange`.
CombatStats.MaxLateSeconds = 10

export type Stats = {
	shots: number,
	hits: number,
	rejects: { [string]: number },
	lastDirection: Vector3?,
	lastTime: number?,
	maxSnap: number,
	snapSum: number,
	snapCount: number,
	-- Shot timing (N3 of the #4 review): how much later than half the ping each accepted shot arrived.
	timingCount: number,
	lateSum: number,
	rewindSum: number,
	clamped: number,
	lateOutOfRange: number, -- timings past MaxLateSeconds, kept at the bound (#169)
	lateWindow: { number },
	lateNext: number,
	-- Dodges (#12 review N6): accepted ones, and those whose character barely moved during the i-frames. A client
	-- can claim a dodge without dashing; this is evidence for review, never a punishment on its own.
	dodges: number,
	stillDodges: number,
	-- #309: shots that hit cover the shooter had already left on their own screen (ShotRules.leftCover). The owner
	-- decides after a playtest whether this happens too often. It comes from the client's claimed muzzle.
	coverShots: number,
}

-- Evidence for tuning `FiredAtSlackSeconds` and `InterpDelaySeconds` in a real session: a remote waits for the
-- client's next frame and the server's next Heartbeat on top of the network, so on a 30 fps phone shots arrive
-- 33 to 50 ms after half the ping. `clamped` counts shots whose fire time was older than the window allows.
export type Timing = {
	count: number,
	meanLateSeconds: number,
	p95LateSeconds: number,
	clamped: number,
	outOfRange: number,
	meanRewindSeconds: number,
}

export type Summary = {
	shots: number,
	hits: number,
	hitRate: number,
	maxSnapDegPerSecond: number,
	meanSnapDegPerSecond: number,
	rejects: { [string]: number },
	timing: Timing,
	dodges: number,
	stillDodges: number,
	coverShots: number,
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
		timingCount = 0,
		lateSum = 0,
		rewindSum = 0,
		clamped = 0,
		lateOutOfRange = 0,
		lateWindow = {},
		lateNext = 1,
		dodges = 0,
		stillDodges = 0,
		coverShots = 0,
	}
end

-- One accepted shot's timing: `lateSeconds` = received - claimed fire time - ping / 2, `clamped` when the claimed
-- time was outside the window, `rewind` the target rewind used.
function CombatStats.recordTiming(stats: Stats, lateSeconds: number, clamped: boolean, rewind: number)
	if lateSeconds ~= lateSeconds or math.abs(lateSeconds) == math.huge then
		return
	end
	if math.abs(lateSeconds) > CombatStats.MaxLateSeconds then
		lateSeconds = math.clamp(lateSeconds, -CombatStats.MaxLateSeconds, CombatStats.MaxLateSeconds)
		stats.lateOutOfRange += 1
	end
	stats.timingCount += 1
	stats.lateSum += lateSeconds
	stats.rewindSum += rewind
	if clamped then
		stats.clamped += 1
	end
	stats.lateWindow[stats.lateNext] = lateSeconds
	stats.lateNext = stats.lateNext % LATE_WINDOW + 1
end

local function percentile(values: { number }, fraction: number): number
	if #values == 0 then
		return 0
	end
	local sorted = table.clone(values)
	table.sort(sorted)
	return sorted[math.clamp(math.ceil(#sorted * fraction), 1, #sorted)]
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

-- Under this many studs of movement during a dodge's i-frames counts as a dodge with no dash (an honest dash moves
-- about 16).
local STILL_DODGE_STUDS = 3

-- One accepted dodge and how far (studs, sideways) its character moved during the i-frames.
function CombatStats.recordDodge(stats: Stats, movedStuds: number)
	stats.dodges += 1
	if movedStuds < STILL_DODGE_STUDS then
		stats.stillDodges += 1
	end
end

function CombatStats.recordLeavingCover(stats: Stats)
	stats.coverShots += 1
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
		timing = {
			count = stats.timingCount,
			meanLateSeconds = if stats.timingCount > 0 then stats.lateSum / stats.timingCount else 0,
			p95LateSeconds = percentile(stats.lateWindow, 0.95),
			clamped = stats.clamped,
			outOfRange = stats.lateOutOfRange,
			meanRewindSeconds = if stats.timingCount > 0 then stats.rewindSum / stats.timingCount else 0,
		},
		dodges = stats.dodges,
		stillDodges = stats.stillDodges,
		coverShots = stats.coverShots,
	}
end

return CombatStats
