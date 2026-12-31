--!strict
-- The Practice Range's rules (#24), pure: what counts as a hit, how the dummy strafes, the slow lob and the dodge,
-- the stats board and the timed test. All local practice: nothing here is sent to the server or trusted by it.
-- Spec: tests/unit/client/Range/RangeRules.spec.luau

local RangeRules = {}

RangeRules.HIT_RANGE = 120 -- studs; past the range's farthest lane
RangeRules.STRAFE_PERIOD = 4 -- seconds for one end to the other and back
RangeRules.POP_UP_SECONDS = 2 -- a knocked-down target stands back up after this
RangeRules.LOB_SECONDS = 1.6 -- slow on purpose: time to see it coming and dodge
RangeRules.LOB_APEX = 5 -- studs above the straight line at the top of the arc
RangeRules.LOB_EVERY = 2.6 -- seconds between lobs
RangeRules.LOB_REACH = 35 -- studs: the lobber only throws at a player this close
RangeRules.TEST_TARGETS = 10 -- knockdowns in one timed test

export type Kind = "Board" | "Mini" | "Dummy"
-- In studs. Measured on the plain stand-in models: check them again when the finished ones are in.
export type Shape = {
	height: number, -- of its middle above the model's pivot (the feet or base)
	radius: number, -- round that middle: a shot this close hits
	front: number, -- how far before the middle its hits are drawn: a buddy's body would hide them
	width: number, -- to auto-fire: a board's is its height, so it stays on the board; a buddy's is a player's
}
RangeRules.TARGETS = table.freeze({
	Board = { height = 3.4, radius = 2.2, front = 0, width = 3.6 },
	Mini = { height = 1.2, radius = 0.75, front = 0, width = 2 },
	Dummy = { height = 2.25, radius = 1.6, front = 1, width = 2 },
}) :: { [string]: Shape }

export type Stats = { shots: number, hits: number, downs: number, dodges: number }
export type Spot = { centre: Vector3, radius: number }
export type Test = { startedAt: number, downs: number, over: boolean }

-- How far along a shot from `origin` along `direction` passes within `radius` of `centre`, or nil for a miss
-- (beside it, behind the shooter, past HIT_RANGE, or no direction). The nearest distance wins between targets.
function RangeRules.rayDistance(origin: Vector3, direction: Vector3, centre: Vector3, radius: number): number?
	if direction.Magnitude < 1e-6 then
		return nil
	end
	local unit = direction.Unit
	local along = (centre - origin):Dot(unit)
	if along < 0 or along > RangeRules.HIT_RANGE then
		return nil
	end
	return if (origin + unit * along - centre).Magnitude <= radius then along else nil
end

-- Which of `spots` a shot hits the moment it is fired (#309), and how far along it: the nearest one on its line that isn't
-- behind the wall it meets after `wall` studs (nil: none). nil for a miss.
function RangeRules.nearest(origin: Vector3, direction: Vector3, spots: { Spot }, wall: number?): (number?, number?)
	local best: number? = nil
	local bestDistance = math.huge
	for index, spot in spots do
		local distance = RangeRules.rayDistance(origin, direction, spot.centre, spot.radius)
		if distance and distance < bestDistance and not (wall and wall < distance - spot.radius) then
			best, bestDistance = index, distance
		end
	end
	if best then
		return best, bestDistance
	end
	return nil, nil
end

-- Where to draw the hit of a shot that `nearest` found `distance` studs along it.
function RangeRules.hitPoint(origin: Vector3, direction: Vector3, distance: number, kind: Kind): Vector3
	return origin + direction.Unit * (distance - RangeRules.TARGETS[kind].front)
end

-- Where the strafing dummy is between its two track ends at `t` seconds: 0 at one end, 1 at the other, easing
-- at the turns like a player changing direction.
function RangeRules.strafeAlpha(t: number): number
	return (1 - math.cos(2 * math.pi * t / RangeRules.STRAFE_PERIOD)) / 2
end

-- Where the lob is at `alpha` (0 thrown, 1 landed): a straight line from `from` to `to` lifted by a parabola.
function RangeRules.lobPosition(from: Vector3, to: Vector3, alpha: number): Vector3
	return from:Lerp(to, alpha) + Vector3.yAxis * (4 * RangeRules.LOB_APEX * alpha * (1 - alpha))
end

-- A dodge counts when the server confirmed it while the ball was in the air.
function RangeRules.dodgeCounts(dodgedAt: number, launchedAt: number, landsAt: number): boolean
	return dodgedAt >= launchedAt and dodgedAt <= landsAt
end

function RangeRules.newStats(): Stats
	return { shots = 0, hits = 0, downs = 0, dodges = 0 }
end

function RangeRules.shot(stats: Stats, hit: boolean)
	stats.shots += 1
	if hit then
		stats.hits += 1
	end
end

-- Hits per shot as a whole percent, or nil before the first shot.
function RangeRules.accuracy(stats: Stats): number?
	return if stats.shots > 0 then math.round(100 * stats.hits / stats.shots) else nil
end

function RangeRules.newTest(now: number): Test
	return { startedAt = now, downs = 0, over = false }
end

-- Counts a knockdown; on the last one ends the test and returns its time in seconds, otherwise nil.
function RangeRules.testDown(test: Test, now: number): number?
	if test.over then
		return nil
	end
	test.downs += 1
	if test.downs < RangeRules.TEST_TARGETS then
		return nil
	end
	test.over = true
	return now - test.startedAt
end

function RangeRules.best(previous: number?, time: number): number
	return if previous and previous <= time then previous else time
end

function RangeRules.formatTime(seconds: number?): string
	return if seconds then string.format("%.2f", seconds) else "-"
end

return RangeRules
