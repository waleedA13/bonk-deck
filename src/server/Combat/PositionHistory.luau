--!strict
-- A ring buffer of one combatant's server positions (#4), so the server can rewind a target to where a shooter saw
-- it and check a shot's origin against where the shooter was. Each sample also keeps the combatant's head scale
-- (#114, Melon Head), so a rewound shot uses the head the target had then. Pure: the caller samples and passes the time.
-- Spec: tests/unit/server/Combat/PositionHistory.spec.luau

local PositionHistory = {}

export type Ring = {
	times: { number },
	positions: { Vector3 },
	headScales: { number },
	capacity: number,
	head: number, -- slot of the newest sample
	count: number,
}

function PositionHistory.new(capacity: number): Ring
	return {
		times = table.create(capacity, 0),
		positions = table.create(capacity, Vector3.zero),
		headScales = table.create(capacity, 1),
		capacity = capacity,
		head = 0,
		count = 0,
	}
end

-- Adds a sample, with the head scale at that time (1 when nil). A time that isn't newer than the last sample is
-- ignored, so the buffer stays in order.
function PositionHistory.push(ring: Ring, t: number, position: Vector3, headScale: number?)
	if ring.count > 0 and t <= ring.times[ring.head] then
		return
	end
	ring.head = ring.head % ring.capacity + 1
	ring.times[ring.head] = t
	ring.positions[ring.head] = position
	ring.headScales[ring.head] = headScale or 1
	ring.count = math.min(ring.count + 1, ring.capacity)
end

-- Slot of the k-th newest sample (k = 0 is the newest).
local function slot(ring: Ring, k: number): number
	return (ring.head - 1 - k) % ring.capacity + 1
end

-- The position at time `t`, interpolated between samples. The newest sample for a time after it; nil for a time
-- before the oldest kept sample or when there are none.
function PositionHistory.at(ring: Ring, t: number): Vector3?
	if ring.count == 0 then
		return nil
	end
	local newer = slot(ring, 0)
	if t >= ring.times[newer] then
		return ring.positions[newer]
	end
	for k = 1, ring.count - 1 do
		local older = slot(ring, k)
		local olderT = ring.times[older]
		if olderT <= t then
			local newerT = ring.times[newer]
			local alpha = (t - olderT) / (newerT - olderT)
			return ring.positions[older]:Lerp(ring.positions[newer], alpha)
		end
		newer = older
	end
	return nil
end

-- The oldest position still kept, or nil when there is none.
function PositionHistory.oldest(ring: Ring): Vector3?
	return if ring.count > 0 then ring.positions[slot(ring, ring.count - 1)] else nil
end

-- The head scale at time `t`: the newest sample's at or before `t`, never blended (a head is either grown or not).
-- 1 for an empty buffer or a time before the oldest kept sample.
function PositionHistory.headScaleAt(ring: Ring, t: number): number
	for k = 0, ring.count - 1 do
		local i = slot(ring, k)
		if ring.times[i] <= t then
			return ring.headScales[i]
		end
	end
	return 1
end

-- The closest the combatant came to `point` between t0 and t1: every sample in the window plus the interpolated
-- positions at both ends. math.huge when the buffer has nothing in that window.
function PositionHistory.minDistance(ring: Ring, point: Vector3, t0: number, t1: number): number
	local best = math.huge
	local p0 = PositionHistory.at(ring, t0)
	if p0 then
		best = (p0 - point).Magnitude
	end
	local p1 = PositionHistory.at(ring, t1)
	if p1 then
		best = math.min(best, (p1 - point).Magnitude)
	end
	for k = 0, ring.count - 1 do
		local i = slot(ring, k)
		local t = ring.times[i]
		if t >= t0 and t <= t1 then
			best = math.min(best, (ring.positions[i] - point).Magnitude)
		end
	end
	return best
end

-- For a Heartbeat sampler: adds `dt` to the time since the last sample and says whether a sample is due. Keeps
-- the remainder, so the rate holds at frame rates that don't divide it, and after a hitch takes one sample, not a
-- burst. Returns (due, new time since the last sample).
function PositionHistory.sampleDue(sinceSample: number, dt: number, interval: number): (boolean, number)
	local since = sinceSample + dt
	if since < interval then
		return false, since
	end
	local rest = since - interval
	return true, if rest < interval then rest else 0
end

return PositionHistory
