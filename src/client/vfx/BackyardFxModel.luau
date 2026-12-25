--!strict
-- When and how big each Backyard warning is (#102), worked out from the server's times and shapes. BackyardFx draws
-- what this returns. Pure. Spec: tests/unit/client/vfx/BackyardFxModel.spec.luau

local BackyardFxModel = {}

BackyardFxModel.POP_SECONDS = 0.3 -- the flash when a piece acts
BackyardFxModel.DIP_STUDS = 0.5 -- how far a trampoline's mat sinks
BackyardFxModel.SPRING_SECONDS = 0.7 -- how long the mat swings after the throw
BackyardFxModel.SPLASH_SECONDS = 0.55 -- the sprinkler's water in the air
BackyardFxModel.FOAM_SECONDS = 0.5 -- the gnome's foam, nozzle to the end
BackyardFxModel.SLICES = 5 -- the gnome's wedge, so tall cover can shorten part of it

export type Slice = { from: number, to: number, length: number } -- degrees from the middle; studs
export type Plate = "Off" | "Cooling" | "Ready"
-- Puff and Spray are particles; Drops and FoamPerSlice are solid lumps.
export type Counts = { Puff: number, Drops: number, Spray: number, FoamPerSlice: number }

local PHONE: Counts = table.freeze({ Puff = 10, Drops = 12, Spray = 8, FoamPerSlice = 3 })
local FULL: Counts = table.freeze({ Puff = 16, Drops = 18, Spray = 14, FoamPerSlice = 5 })

-- 0 at `from`, 1 at `at`: full exactly when the server acts.
function BackyardFxModel.progress(from: number, at: number, now: number): number
	if at <= from then
		return 1
	end
	return math.clamp((now - from) / (at - from), 0, 1)
end

-- How much of the flash is left: 1 at `at`, 0 before it and POP_SECONDS after it.
function BackyardFxModel.pop(at: number, now: number): number
	if now < at then
		return 0
	end
	return math.max(0, 1 - (now - at) / BackyardFxModel.POP_SECONDS)
end

-- Studs the mat is off its rest height: down to the throw, then a spring that dies out.
function BackyardFxModel.matOffset(steppedAt: number, launchesAt: number, now: number): number
	if now <= launchesAt then
		local k = BackyardFxModel.progress(steppedAt, launchesAt, now)
		return -BackyardFxModel.DIP_STUDS * k * (2 - k)
	end
	local k = (now - launchesAt) / BackyardFxModel.SPRING_SECONDS
	if k >= 1 then
		return 0
	end
	return -BackyardFxModel.DIP_STUDS * math.cos(k * math.pi * 5) * (1 - k) ^ 2
end

-- The wedge in SLICES parts. `reach(degrees)` is how far the spray gets that way. A slice takes the longest of its two
-- edges and its middle: behind one cover a warning shows a little too much, never too little. Only a gap narrower than
-- the rays (about 1.3 studs at full range) between two covers can hide from it.
function BackyardFxModel.slices(range: number, degrees: number, reach: (number) -> number): { Slice }
	local slices = {}
	local width = degrees / BackyardFxModel.SLICES
	local before = reach(-degrees / 2)
	for i = 1, BackyardFxModel.SLICES do
		local from = -degrees / 2 + (i - 1) * width
		local after = reach(from + width)
		local length = math.max(before, reach(from + width / 2), after)
		slices[i] = { from = from, to = from + width, length = math.min(length, range) }
		before = after
	end
	return slices
end

-- A fixed, uneven number in 0..1 for lump `i`, so no two fly alike and every client draws the same splash.
local function vary(i: number, salt: number): number
	return (i * 0.618034 + salt * 0.37) % 1
end

-- Lump `i` of `n` of the sprinkler's water at `k` (0 the burst, 1 landed): its offset from the middle of the ring and
-- its size. The first third goes nearly straight up; the rest fly out, the biggest ones to the edge.
function BackyardFxModel.drop(i: number, n: number, radius: number, k: number): (Vector3, number)
	k = math.min(k, 1) -- the drawing looks a little ahead for the way a lump flies
	local up = i <= n / 3
	local reach = if up then 0.1 + 0.2 * vary(i, 1) else 0.5 + 0.35 * vary(i, 1)
	local angle = (i + 0.7 * vary(i, 2)) * 2.4 -- the golden angle: spread evenly, never in a ring
	local size = (if up then 1 + 0.6 * vary(i, 3) else 0.5 + 0.9 * reach) * (1 - k ^ 3)
	local out = radius * reach * (1 - (1 - k) ^ 1.5)
	local height = (if up then 20 + 8 * vary(i, 4) else 7 + 6 * vary(i, 4)) * k * (1 - k) + 1 - k
	return Vector3.new(math.cos(angle) * out, height, math.sin(angle) * out), size
end

-- Lump `i` of `n` in one slice of the gnome's foam at `k` (0 the spray, 1 over): studs along the slice, height over the
-- floor, size. They leave one after another, grow on the way and shrink away before the end of the slice.
function BackyardFxModel.foam(i: number, n: number, length: number, k: number): (number, number, number)
	local wait = (i - 1) / n * 0.4
	local own = math.clamp((k - wait) / (1 - 0.4), 0, 1)
	if own == 0 then
		return 0, 0, 0
	end
	local grown = (0.7 + 1.9 * own) * (0.75 + 0.5 * vary(i, 5))
	local size = math.min(grown, length / 2) * math.min(1, (1 - own) / 0.2)
	return (length - size / 2) * own, 2.2 - 0.9 * own, size
end

-- The foam bubble on the gnome's nozzle, by how far the warning is.
function BackyardFxModel.bubble(progress: number): number
	return 0.4 + 1.4 * progress
end

-- The gnome's plate from its `ReadyAt` attribute (server time; 0 or missing outside a round).
function BackyardFxModel.plate(readyAt: any, now: number): Plate
	if type(readyAt) ~= "number" or readyAt <= 0 then
		return "Off"
	end
	return if now >= readyAt then "Ready" else "Cooling"
end

-- Volume of a piece heard `distance` studs away (the sounds are 2D): full close by, silent across the garden.
function BackyardFxModel.loudness(distance: number): number
	return math.clamp(1 - (distance - 20) / 50, 0, 1)
end

function BackyardFxModel.counts(touch: boolean): Counts
	return if touch then PHONE else FULL
end

return table.freeze(BackyardFxModel)
