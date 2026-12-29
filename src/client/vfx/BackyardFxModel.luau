--!strict
-- When and how big each Backyard warning is (#102), worked out from the server's times and shapes. BackyardFx draws
-- what this returns. Pure. Spec: tests/unit/client/vfx/BackyardFxModel.spec.luau

local HazardFxModel = require(script.Parent.HazardFxModel)

local ease, vary = HazardFxModel.ease, HazardFxModel.vary

local BackyardFxModel = {}

BackyardFxModel.SWEEP_SECONDS = 0.22 -- the sprinkler's burst wipes its warning off the floor
BackyardFxModel.WAVE_STUDS = 1.7 -- the wall of water on the front of the sprinkler's sweep
BackyardFxModel.DIP_STUDS = 0.5 -- how far a trampoline's mat sinks
BackyardFxModel.SPRING_SECONDS = 0.7 -- how long the mat swings after the throw
BackyardFxModel.SPLASH_SECONDS = 0.55 -- the sprinkler's water in the air
BackyardFxModel.FOAM_SECONDS = 0.5 -- the gnome's foam, from the spray until it has shrunk away
BackyardFxModel.SLICES = 5 -- the gnome's wedge, so tall cover can shorten part of it

export type Slice = { from: number, to: number, length: number } -- degrees from the middle; studs
export type Plate = "Off" | "Cooling" | "Ready"
-- Solid lumps, each with a second part for its ink edge: at most 30 parts for an effect on a phone. The gnome's foam gets
-- 42 with its bubble (#409): a map has one gnome, and it sprays for half a second, 12 seconds apart.
export type Counts = { Puff: number, Drops: number, Foam: number }

local FOAM_LIES = 0.28 -- seconds from the spray until the foam starts to shrink
local LONG = 0.61 -- half a lump's length at its longest, as a share of its size
-- How white the foam's lumps are, in turn. In this order, two lumps that touch always differ: where one goes into the
-- other no ink can show. The spec checks it for both counts.
local WHITES = table.freeze({ 0, 0.8, 0.8, 0.4, 0 })

local PHONE: Counts = table.freeze({ Puff = 10, Drops = 14, Foam = 20 })
local FULL: Counts = table.freeze({ Puff = 16, Drops = 16, Foam = 28 })

-- How far the burst has wiped the floor clean, `since` seconds after the act: 0 the piece, 1 the edge.
function BackyardFxModel.sweep(since: number): number
	return ease(since / BackyardFxModel.SWEEP_SECONDS)
end

-- How high the wall of water on that sweep stands: up at once, flat soon after it reaches the edge.
function BackyardFxModel.wave(since: number): number
	if since < 0 then
		return 0
	end
	local fallen = math.clamp((since - BackyardFxModel.SWEEP_SECONDS) / 0.12, 0, 1)
	return BackyardFxModel.WAVE_STUDS * math.min(1, 0.4 + 8 * since) * (1 - fallen ^ 2)
end

-- Studs the mat is off its rest height: down to the throw, then a spring that dies out.
function BackyardFxModel.matOffset(steppedAt: number, launchesAt: number, now: number): number
	if now <= launchesAt then
		local k = HazardFxModel.progress(steppedAt, launchesAt, now)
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

-- The slice that `degrees` from the middle falls in.
function BackyardFxModel.sliceAt(slices: { Slice }, degrees: number): Slice
	for _, slice in slices do
		if degrees <= slice.to then
			return slice
		end
	end
	return slices[#slices]
end

-- How far out lump `i` of `n` of the foam lies in `length` studs, and how big it is with room beside it. More of them lie
-- far out, where the wedge is wide. The more there are, the smaller: together they cover as much.
local function mound(i: number, n: number, length: number): (number, number)
	local out = ((i - 0.5) / n) ^ 0.6
	return length * (0.06 + 0.89 * out), (1.6 + 1.7 * out) * math.sqrt(20 / n) * (0.8 + 0.4 * vary(i, 3))
end

function BackyardFxModel.foamWhite(i: number): number
	return WHITES[(i - 1) % #WHITES + 1]
end

-- The lane of lump `i` of `n`: degrees from the middle of the wedge, how far it can fly, and the degrees free on both
-- sides of it. It moves in from the wedge's sides until it fits. Beside a slice that cover ends before the lump does, it
-- moves over and gets narrower. A slice less than a stud shorter doesn't count: that much of the lump is inside the cover.
function BackyardFxModel.lane(i: number, n: number, slices: { Slice }): (number, number, number)
	local left, right = slices[1].from, slices[#slices].to
	local side = (right - left) * 0.84 * (vary(i, 2) - 0.5)
	local own = BackyardFxModel.sliceAt(slices, side)
	local far, big = mound(i, n, own.length)
	local reach = math.min(own.length - 1, far + LONG * big)
	for _, slice in slices do
		if slice.length < reach then
			if slice.to <= own.from then
				left = math.max(left, slice.to)
			elseif slice.from >= own.to then
				right = math.min(right, slice.from)
			end
		end
	end
	local half = math.deg(math.asin(math.min(1, big / 2 / far)))
	local least = math.min(math.max(half, (slices[1].to - slices[1].from) / 2), (right - left) / 2)
	side = math.clamp(side, left + least, right - least)
	return side, own.length, math.min(side - left, right - side)
end

-- Lump `i` of `n` of the foam, `since` seconds after the spray, where it can fly `length` studs with `free` degrees on
-- both sides: studs from the gnome, its middle's height over the floor, its size. They leave together and cover the whole
-- wedge in about 0.1 s, because the server hits everyone in it at the spray. The near ones land first, squash and lie in
-- the floor's pale sheet as mounds, a little bigger where the wedge is wider; then they shrink away in the same order.
function BackyardFxModel.foam(
	i: number,
	n: number,
	length: number,
	free: number,
	since: number
): (number, number, Vector3)
	local share = (i - 0.5) / n
	local lands = 0.08 + 0.06 * share + 0.02 * vary(i, 1)
	local out = ease(since / lands)
	local gone =
		math.clamp((since - FOAM_LIES - 0.08 * share) / (BackyardFxModel.FOAM_SECONDS - FOAM_LIES - 0.08), 0, 1)
	local settled = math.clamp((since - lands) / 0.12, 0, 1)
	local flat = 1 + 3.2 * (settled - 1) ^ 3 + 2.2 * (settled - 1) ^ 2 -- goes past 1 and comes back: the squash
	local far, big = mound(i, n, length)
	local room = 2 * far * math.sin(math.rad(free))
	-- 0.97: at its flattest a lump is a little wider than at rest.
	local wide = math.min(big, math.max(0.97 * room, 1.1), length / 2)
	local size = Vector3.new(0.8 + 0.2 * flat, 0.62 - 0.12 * flat, 1.1 + 0.1 * flat)
		* wide
		* math.min(1, 0.3 + 0.7 * since / lands)
		* (1 - gone ^ 2)
	local distance = math.min(far, length - LONG * wide) * out
	local height = 2.2 * (1 - out) + 0.2 * size.Y * out + out * (1 - out) * (1 + vary(i, 4))
	return distance, height, size
end

-- How far the wedge's floor has been wiped, `since` seconds after the spray: 0 the gnome, 1 the edge. Until the foam
-- shrinks it stays as a pale sheet, so the lumps on it are one mass of foam. Slow, then fast: it follows the lumps.
function BackyardFxModel.foamWiped(since: number): number
	return math.clamp((since - FOAM_LIES) / (BackyardFxModel.FOAM_SECONDS - FOAM_LIES), 0, 1) ^ 3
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

function BackyardFxModel.counts(touch: boolean): Counts
	return if touch then PHONE else FULL
end

return table.freeze(BackyardFxModel)
