--!strict
-- Running in first person, pure: what the walk does to the gun. Viewmodel steps this every frame.
--   * A stride by distance, two steps long: a figure eight that is lowest just after each foot lands. Only the gun
--     bounces, never the view, and only a few pixels: big bobbing makes players feel sick.
--   * A lean into a strafe, a small shift while backing up, one push at the start and one at the stop.
--   * A relaxed carry: running ahead the gun drops, tucks in and tilts. A shot brings it up at once, and it stays up
--     for a while (`shot`, `up`), so it never costs a fight anything.
--   * A dash is no walk: until its slide is over the run goes on as it was before it.
--   * Reduced Motion: nothing of all this.
-- Offsets as in ViewmodelMath: studs before VIEW_SCALE and degrees, in the camera's axes.
-- Spec: tests/unit/client/vfx/Viewmodel/ViewmodelRun.spec.luau

local ViewmodelMath = require(script.Parent.ViewmodelMath)

type Pose = ViewmodelMath.Pose

local ViewmodelRun = {}

-- One way the body moves (to the right, or ahead). All but `walk` count a full run (16 studs/s) as 1.
export type Way = {
	walk: number, -- the walk itself, in studs/s; a dash leaves it as it was
	lag: number, -- follows the walk; the push is the difference
	lean: number,
	leanSpeed: number,
	push: number,
	pushSpeed: number,
}
-- All state, made once by `new` and changed in place.
export type Run = {
	side: Way,
	ahead: Way,
	weight: number, -- 0..1: how much of the stride shows by the walk alone
	phase: number, -- the stride, 0..2*pi over two steps; a foot lands at 0 and at pi
	soft: number, -- follows Now.soft
	back: number, -- 0..1: how much of the walk is backing up, eased
	carry: number, -- 0..1: how far the gun is down in the relaxed carry
	carrySpeed: number,
	upUntil: number, -- the gun stays up until then
	cutAt: number, -- the first frame after the last shot; math.huge until that frame comes
}
export type Now = {
	time: number, -- seconds, os.clock
	dt: number,
	side: number, -- studs/s you walk to the right of the view; 0 while you don't steer the body
	ahead: number, -- studs/s ahead of the view
	grounded: boolean,
	dashing: boolean, -- until a dash's slide is over (DASH_SETTLE): it keeps the walk from before it
	busy: boolean, -- a reload, a dodge, a swap or the scope has the gun: it comes up from the carry
	soft: number, -- how much of the run may show: 0 while scoped, dodging or swapping, 0.3 in a reload, else 1
	calm: boolean, -- Reduced Motion: no stride, lean, push or carry at all
}

ViewmodelRun.DASH_SETTLE = 0.35 -- seconds from a dash's press until its slide is over
ViewmodelRun.UP_AFTER_RELOAD = 0.3 -- seconds the gun stays up after a reload (`up`)

local FULL = ViewmodelMath.FULL_WALK_SPEED
local STRIDE_SECONDS = 0.5333 -- at a full run
ViewmodelRun.STRIDE = FULL * STRIDE_SECONDS -- studs
local TURN = 2 * math.pi / 0.533 -- radians of the stride a second, rounded as in the design: turns a delay into an angle
local START = 0.9 * 2 * math.pi -- the stride starts just before a foot lands
local SLOWEST = 7 -- studs/s: slower walks still step this fast
local FASTEST = FULL * 1.25 -- studs/s: anything faster (a push, a fall) counts as this

local BLEND_IN, BLEND_OUT = 0.12, 0.16 -- seconds
local SOFT_BLEND = 0.1 -- seconds
local LEAN_HZ, LEAN_ZETA = 4.2, 0.7
local PUSH_HZ, PUSH_ZETA = LEAN_HZ * 1.6, 0.8
local PUSH_LAG = 0.075 -- seconds the push looks back: only a change of speed pushes
local PUSH_SIZE = 2.2
local CARRY_HZ, CARRY_ZETA = 2.6, 0.72 -- down; up is twice as fast
local CARRY_STRAFE = 0.4 -- how much of the carry a strafe keeps
local CUT_TO, CUT_SECONDS = 0.4, 0.05 -- a shot: at once down to this much of the carry, then to 0
local CUT_HOLD = 0.2 -- seconds after a shot the carry is moved by the cut, not by its spring
local BACK_STRIDE = 0.7 -- the stride's size while backing up
local BACK_BLEND = 0.1 -- seconds
local BACK_BAND = 4 -- studs/s: from here on it is backing up. Less is part of a strafe, whose way ahead is never quite 0

type Gun = {
	step: Pose, -- the stride's size each way
	late: number, -- seconds the gun trails the feet: the pistol is light, the noodle lags
	rollLate: number, -- seconds its roll trails the rest
	upAfterShot: number, -- seconds
	carry: Pose,
	right: Pose, -- the lean of a strafe to the right; to the left it is mirrored
	back: Pose,
	push: Pose, -- starting to run ahead; the stop is the other way round
}

local function pose(x: number, y: number, z: number, pitch: number, yaw: number, roll: number): Pose
	return table.freeze({ x = x, y = y, z = z, pitch = pitch, yaw = yaw, roll = roll })
end

local GUNS: { [string]: Gun } = table.freeze({
	StarterPistol = table.freeze({
		step = pose(0.02, 0.02, 0.008, 0.6, 0.4, 1.2),
		late = 0.02,
		rollLate = 0,
		upAfterShot = 0.6,
		carry = pose(0, -0.075, 0.03, -5, 2.5, -6),
		right = pose(0.02, -0.012, 0, 0, 0.8, -3),
		back = pose(0, -0.015, -0.02, 1, 0, 0),
		push = pose(0, -0.022, 0.036, -1.8, 0, 0),
	}),
	ChickenBlaster = table.freeze({
		step = pose(0.022, 0.024, 0.008, 0.7, 0.4, 1.4),
		late = 0.04,
		rollLate = 0.03,
		upAfterShot = 0.6,
		carry = pose(-0.01, -0.085, 0.03, -5, 3, -7),
		right = pose(0.02, -0.012, 0, 0, 0.8, -3),
		back = pose(0, -0.015, -0.02, 1, 0, 0),
		push = pose(0, -0.026, 0.036, -1.8, 0, 0),
	}),
	-- The noodle never nods and never slides in and out: sideways, up and down and roll only.
	NoodleSniper = table.freeze({
		step = pose(0.016, 0.016, 0, 0, 0.5, 1),
		late = 0.05,
		rollLate = 0.02,
		upAfterShot = 1.5,
		carry = pose(0, -0.09, 0, 0, 4, -7),
		right = pose(0.014, -0.012, 0, 0, 1, -2.6),
		back = pose(0, -0.02, 0, 0, 0, 0.6),
		push = pose(0, -0.036, 0, 0, 0, -1.6),
	}),
})
local PUSH_SIDE = pose(-0.012, 0, 0, 0, 0, 0.9) -- starting to strafe to the right, for every gun

local DEFAULT = "StarterPistol"

local function gunOf(weaponId: string?): Gun
	return GUNS[weaponId or DEFAULT] or GUNS[DEFAULT]
end

local function approach(current: number, target: number, rate: number): number
	return if current < target then math.min(current + rate, target) else math.max(current - rate, target)
end

local function newWay(): Way
	return { walk = 0, lag = 0, lean = 0, leanSpeed = 0, push = 0, pushSpeed = 0 }
end

local function restWay(way: Way)
	way.walk, way.lag = 0, 0
	way.lean, way.leanSpeed = 0, 0
	way.push, way.pushSpeed = 0, 0
end

-- Back to standing still, in place: knocked out, hidden.
function ViewmodelRun.rest(run: Run)
	restWay(run.side)
	restWay(run.ahead)
	run.weight, run.phase, run.soft, run.back = 0, START, 1, 0
	run.carry, run.carrySpeed = 0, 0
	run.upUntil, run.cutAt = -math.huge, -math.huge
end

function ViewmodelRun.new(): Run
	return {
		side = newWay(),
		ahead = newWay(),
		weight = 0,
		phase = START,
		soft = 1,
		back = 0,
		carry = 0,
		carrySpeed = 0,
		upUntil = -math.huge,
		cutAt = -math.huge,
	}
end

-- The gun stays up at least until `untilTime` (os.clock): a reload's end + UP_AFTER_RELOAD, a dodge's end.
function ViewmodelRun.up(run: Run, untilTime: number)
	run.upUntil = math.max(run.upUntil, untilTime)
end

-- A shot at `time` (os.clock): the gun comes up at once and stays up for a while. Call it before that frame's `step`.
function ViewmodelRun.shot(run: Run, weaponId: string?, time: number)
	ViewmodelRun.up(run, time + gunOf(weaponId).upAfterShot)
	run.carry, run.carrySpeed = math.min(run.carry, CUT_TO), 0
	run.cutAt = math.huge
end

-- 0..1: how much of the walk is backing up.
local function backing(ahead: Way): number
	return math.clamp(-ahead.walk / BACK_BAND, 0, 1)
end

local function stepWay(way: Way, dt: number)
	local to = way.walk / FULL
	way.lag += (to - way.lag) * (1 - math.exp(-dt / PUSH_LAG))
	way.lean, way.leanSpeed = ViewmodelMath.spring(way.lean, way.leanSpeed, to, LEAN_HZ, LEAN_ZETA, dt)
	way.push, way.pushSpeed =
		ViewmodelMath.spring(way.push, way.pushSpeed, (to - way.lag) * PUSH_SIZE, PUSH_HZ, PUSH_ZETA, dt)
end

-- One frame. Every gun walks the same; what the walk does to it is in `motion` and `carry`.
function ViewmodelRun.step(run: Run, now: Now)
	local side, ahead, dt = run.side, run.ahead, now.dt
	if not now.dashing then
		local raw = math.sqrt(now.side * now.side + now.ahead * now.ahead)
		local cap = if raw > FASTEST then FASTEST / raw else 1
		side.walk, ahead.walk = now.side * cap, now.ahead * cap
	end
	local speed = math.sqrt(side.walk * side.walk + ahead.walk * ahead.walk)
	local want = if now.grounded then math.min(1, speed / FULL) else 0

	run.weight = approach(run.weight, want, dt / (if want > run.weight then BLEND_IN else BLEND_OUT))
	if run.weight > 0 then
		run.phase = (run.phase + 2 * math.pi * math.max(speed, SLOWEST) * dt / ViewmodelRun.STRIDE) % (2 * math.pi)
	else
		run.phase = START
	end
	if speed > 1 then -- the last steps of a walk that ends stay as big as they were
		run.back = approach(run.back, backing(ahead), dt / BACK_BLEND)
	end
	stepWay(side, dt)
	stepWay(ahead, dt)

	run.cutAt = math.min(run.cutAt, now.time) -- the cut starts with the shot's first frame, however late that comes
	if now.calm then
		run.soft, run.carry, run.carrySpeed = 0, 0, 0
		return
	end
	run.soft = approach(run.soft, now.soft, dt / SOFT_BLEND)
	if now.time - run.cutAt < CUT_HOLD then
		run.carry, run.carrySpeed = approach(run.carry, 0, dt * CUT_TO / CUT_SECONDS), 0
		return
	end
	local up = now.time < run.upUntil or now.busy or not now.grounded
	local goal = 0
	if not up and speed > 1 then
		local kept = (CARRY_STRAFE * math.abs(side.walk) + math.max(ahead.walk, 0)) / speed
		goal = want * math.min(1, kept) * (1 - backing(ahead))
	end
	run.carry, run.carrySpeed =
		ViewmodelMath.spring(run.carry, run.carrySpeed, goal, if up then CARRY_HZ * 2 else CARRY_HZ, CARRY_ZETA, dt)
end

-- The stride at `phase`, `size` times as big as `step`: down after each foot, side to side once in two.
local function stride(step: Pose, phase: number, size: number, rollLate: number, out: Pose): Pose
	local s, dip = math.sin(phase), math.sin(2 * phase) + 0.2 * math.sin(4 * phase)
	out.x, out.y, out.z = step.x * s * size, -step.y * dip * size, step.z * math.cos(2 * phase) * size
	out.pitch, out.yaw = -step.pitch * dip * size, step.yaw * s * size
	out.roll = -step.roll * math.sin(phase - rollLate * TURN) * size
	return out
end

-- Stride (times `strideShare`: less while firing), strafe lean, backing up, start and stop push. Goes inside
-- ViewmodelMath.limit's box.
function ViewmodelRun.motion(run: Run, weaponId: string?, strideShare: number, out: Pose): Pose
	local gun, soft = gunOf(weaponId), run.soft
	local side, ahead = run.side, run.ahead
	local size = run.weight * math.lerp(1, BACK_STRIDE, run.back) * soft * strideShare
	stride(gun.step, run.phase - gun.late * TURN, size, gun.rollLate, out)
	ViewmodelMath.add(out, gun.right, side.lean * soft)
	if side.lean < 0 then
		out.y -= 2 * gun.right.y * side.lean * soft -- mirrored, but down both ways
	end
	if ahead.lean < 0 then
		ViewmodelMath.add(out, gun.back, -ahead.lean * soft)
	end
	ViewmodelMath.add(out, gun.push, ahead.push * soft)
	return ViewmodelMath.add(out, PUSH_SIDE, side.push * soft)
end

-- The relaxed carry: lowers the gun on purpose, so it goes outside that box.
function ViewmodelRun.carry(run: Run, weaponId: string?, out: Pose): Pose
	return ViewmodelMath.add(ViewmodelMath.clear(out), gunOf(weaponId).carry, run.carry)
end

-- 0..1: how much of the run shows. A wide view lowers the gun a little by it.
function ViewmodelRun.weight(run: Run): number
	return run.weight * run.soft
end

return ViewmodelRun
