--!strict
-- The first-person weapon's motion (#82), pure: no instances, no services, so every curve has a spec.
-- Viewmodel.luau samples these every frame and composes them on top of the rest pose:
--   camera * rest * sway * bob * idle * kick * reload * swap * dodge * scope
-- Each motion returns a Pose: an offset in studs and angles in degrees, in the camera's axes
-- (+X right, +Y up, -Z forward; pitch about X tips the barrel up, yaw about Y, roll about Z).
-- +Z is toward the player, so a kick is +z. Numbers: TUNING below, the motion design approved for #82 (vault note
-- Design/Bonk Deck Weapon Viewmodel (I-82)); the dodge rows are #296's. One-shot motions are keys; loops (idle, bob)
-- are waves.
-- Spec: tests/unit/client/vfx/Viewmodel/ViewmodelMath.spec.luau

local ViewmodelMath = {}

export type Pose = { x: number, y: number, z: number, pitch: number, yaw: number, roll: number }
export type Ease = "linear" | "outQuad" | "outCubic" | "inQuad" | "inOutQuad" | "outBack"
-- One key: the pose at time `t` (seconds, or 0..1 for normalised motions); `ease` shapes the way INTO this key.
export type Key = {
	t: number,
	x: number?,
	y: number?,
	z: number?,
	pitch: number?,
	yaw: number?,
	roll: number?,
	ease: Ease?,
}

ViewmodelMath.ZERO = table.freeze({ x = 0, y = 0, z = 0, pitch = 0, yaw = 0, roll = 0 }) :: Pose

local FIELDS = { "x", "y", "z", "pitch", "yaw", "roll" }

function ViewmodelMath.ease(kind: Ease?, a: number): number
	local x = math.clamp(a, 0, 1)
	if kind == "outQuad" then
		return 1 - (1 - x) * (1 - x)
	elseif kind == "outCubic" then
		return 1 - (1 - x) ^ 3
	elseif kind == "inQuad" then
		return x * x
	elseif kind == "inOutQuad" then
		return if x < 0.5 then 2 * x * x else 1 - (-2 * x + 2) ^ 2 / 2
	elseif kind == "outBack" then
		local c1 = 1.70158
		local c3 = c1 + 1
		return 1 + c3 * (x - 1) ^ 3 + c1 * (x - 1) ^ 2
	end
	return x
end

-- Samples keys at `t` into `out` (reused, so a frame allocates nothing). Before the first key and after the last
-- one the pose holds that key; a field a key leaves out is 0.
function ViewmodelMath.sample(keys: { Key }, t: number, out: Pose): Pose
	local n = #keys
	if n == 0 then
		for _, f in FIELDS do
			(out :: any)[f] = 0
		end
		return out
	end
	local a, b = keys[1], keys[1]
	if t >= keys[n].t then
		a, b = keys[n], keys[n]
	elseif t > keys[1].t then
		for i = 2, n do
			if t <= keys[i].t then
				a, b = keys[i - 1], keys[i]
				break
			end
		end
	end
	local span = b.t - a.t
	local w = if span > 0 then ViewmodelMath.ease(b.ease, (t - a.t) / span) else 1
	for _, f in FIELDS do
		local va: number = (a :: any)[f] or 0
		local vb: number = (b :: any)[f] or 0
		(out :: any)[f] = va + (vb - va) * w
	end
	return out
end

-- out = out + p * scale (composing additive layers before one CFrame is built).
function ViewmodelMath.add(out: Pose, p: Pose, scale: number?): Pose
	local s = scale or 1
	out.x += p.x * s
	out.y += p.y * s
	out.z += p.z * s
	out.pitch += p.pitch * s
	out.yaw += p.yaw * s
	out.roll += p.roll * s
	return out
end

function ViewmodelMath.clear(out: Pose): Pose
	out.x, out.y, out.z, out.pitch, out.yaw, out.roll = 0, 0, 0, 0, 0, 0
	return out
end

function ViewmodelMath.newPose(): Pose
	return { x = 0, y = 0, z = 0, pitch = 0, yaw = 0, roll = 0 }
end

-- One step of a damped spring toward `target` (semi-implicit Euler, stable for the frame times a phone sees).
-- Returns the new position and velocity. `hz` is the natural frequency, `zeta` the damping ratio.
function ViewmodelMath.spring(
	x: number,
	v: number,
	target: number,
	hz: number,
	zeta: number,
	dt: number
): (number, number)
	local w = 2 * math.pi * hz
	local left = math.min(dt, 1 / 20) -- a hitch never launches the gun
	-- Sub-steps of 1/120 s at most: one 1/20 s step at 6.5 Hz would overshoot about 4x.
	while left > 0 do
		local step = math.min(left, 1 / 120)
		v += (w * w * (target - x) - 2 * zeta * w * v) * step
		x += v * step
		left -= step
	end
	return x, v
end

-- The last-noodle cue (#12): the next shot is boosted when one shot is left on a weapon whose last shot does more. Not
-- while a reload runs (#351, `reloadEndsAt` above 0): it can start with one shot left, and the next shot comes after it.
function ViewmodelMath.boosted(ammo: any, lastShotMultiplier: number?, reloadEndsAt: any): boolean
	return ammo == 1 and (lastShotMultiplier or 1) > 1 and (reloadEndsAt or 0) == 0
end

export type Visibility = {
	alive: boolean, -- has a character with health above 0
	ragdolled: boolean, -- the character's `Ragdolled` attribute
	ownCamera: boolean, -- the camera follows this player's own humanoid (not spectating someone, #19)
	firstPerson: boolean, -- the camera is at the head (the Studio third-person testing flag turns this off)
	phase: string?, -- workspace `RoundPhase`
	inRound: boolean?, -- the player's `InRound` (nil before the round loop has said anything)
}

-- Whether the viewmodel shows at all. Scoping is not here: it lowers the gun out of view instead (`scope` motion).
function ViewmodelMath.visible(s: Visibility): boolean
	if not s.alive or s.ragdolled or not s.ownCamera or not s.firstPerson then
		return false
	end
	if s.phase == "Draft" or s.phase == "MatchEnd" then
		return false
	end
	-- Knocked out this round: watching the others (#19), even if a body is around.
	if s.phase == "Round" and s.inRound == false then
		return false
	end
	return true
end

-- Builds the CFrame for a pose: offset in studs, then pitch, yaw and roll in degrees (all in the camera's axes).
function ViewmodelMath.toCFrame(p: Pose): CFrame
	return CFrame.new(p.x, p.y, p.z) * CFrame.Angles(math.rad(p.pitch), math.rad(p.yaw), math.rad(p.roll))
end

--------------------------------------------------------------------------------------------------------------------
-- Tuning
--------------------------------------------------------------------------------------------------------------------

export type Wave = { period: number, x: number, y: number, z: number, pitch: number, yaw: number, roll: number }
export type Axes = { x: number, y: number, pitch: number, yaw: number, roll: number }
export type Dodge = { right: { Key }, left: { Key }, forward: { Key }, back: { Key } }
export type Tune = {
	idle: Wave,
	sway: { per: Axes, cap: Axes, hz: number, zeta: number },
	bob: { hz: number, amp: Pose, blendIn: number, blendOut: number },
	landing: { Key },
	kick: { Key },
	kickBoosted: { Key },
	reload: { Key }, -- normalised: t runs 0..1 over the real reload
	swapOut: { Key }, -- 0..SWAP_CHANGE, the old weapon
	swapIn: { Key }, -- SWAP_CHANGE..SwapSeconds, the new one
	dodge: Dodge, -- one motion for each way a dash can go; `dodge` mixes two of them on a diagonal
	limit: { x: number, up: number, back: number, pitch: number, yaw: number, roll: number },
}

ViewmodelMath.SWAP_CHANGE = 0.25 -- the model changes half way through WeaponConfig.SwapSeconds
ViewmodelMath.FULL_WALK_SPEED = 16 -- studs/s at which the walk bob is at full size
ViewmodelMath.LANDING_FULL_SPEED = 45 -- falling studs/s at which the landing dip is at full size
ViewmodelMath.SWAY_WINDOW = 0.05 -- seconds of camera turn the sway reacts to (same feel at any frame rate)
ViewmodelMath.GLOW_MIN = 0.65
ViewmodelMath.GLOW_MAX = 1.45
ViewmodelMath.SCOPE_IN = 0.12 -- seconds to tuck the gun away when the scope goes up
ViewmodelMath.SCOPE_OUT = 0.16
ViewmodelMath.BLEND_SECONDS = 0.06
ViewmodelMath.DODGE_SECONDS = 0.32 -- from the press; the dash itself takes 0.2 (DodgeRules DashSeconds)

-- How much of each always-on layer is kept while something else plays (phones: never stack every motion at once).
export type Layers = { idle: number, sway: number, bob: number, landing: number }
ViewmodelMath.LAYERS = table.freeze({
	normal = table.freeze({ idle = 1, sway = 1, bob = 1, landing = 1 }),
	firing = table.freeze({ idle = 0.35, sway = 0.6, bob = 0.4, landing = 0.5 }),
	reloading = table.freeze({ idle = 0.1, sway = 0.25, bob = 0.2, landing = 0.25 }),
	dodging = table.freeze({ idle = 0, sway = 0.2, bob = 0, landing = 0 }),
	swapping = table.freeze({ idle = 0, sway = 0, bob = 0, landing = 0 }),
	scoped = table.freeze({ idle = 0, sway = 0, bob = 0, landing = 0 }),
}) :: { [string]: Layers }

local function k(
	t: number,
	ease: Ease?,
	x: number?,
	y: number?,
	z: number?,
	pitch: number?,
	yaw: number?,
	roll: number?
): Key
	return table.freeze({ t = t, ease = ease, x = x, y = y, z = z, pitch = pitch, yaw = yaw, roll = roll })
end
local Q: Ease, C: Ease, L: Ease = "outQuad", "outCubic", "linear"

-- One way to dodge. Every gun and every way keeps this beat: the gun is left `behind` the dash, swings `through`, is
-- home at 0.27 and goes a little `over`, so it never holds still. Each pose is x, y, z, pitch, yaw, roll.
local function dodgeKeys(behind: { number }, through: { number }, over: { number }): { Key }
	return {
		k(0),
		k(0.05, C, table.unpack(behind)),
		k(0.18, "inOutQuad", table.unpack(through)),
		k(0.27, "inOutQuad"),
		k(0.295, Q, table.unpack(over)),
		k(ViewmodelMath.DODGE_SECONDS, "inOutQuad"),
	}
end

local BLASTER_KICK: { Key } = {
	k(0),
	k(0.035, C, 0.012, 0.026, 0.09, 4.0, -0.6, -1.5),
	k(0.075, Q, 0.008, 0.015, 0.055, 2.3, -0.3, -0.8),
	k(0.135, C, -0.003, -0.006, -0.012, -0.7, 0.1, 0.4),
	k(0.21, Q),
}

local TUNING: { [string]: Tune } = {
	ChickenBlaster = {
		idle = { period = 3.2, x = 0.004, y = 0.012, z = 0.005, pitch = 0.35, yaw = 0.12, roll = 0.25 },
		sway = {
			per = { x = -0.0025, y = -0.002, pitch = -0.1, yaw = 0.11, roll = -0.07 },
			cap = { x = 0.035, y = 0.024, pitch = 1.4, yaw = 1.6, roll = 1.0 },
			hz = 6.5,
			zeta = 0.82,
		},
		bob = {
			hz = 1.85,
			amp = { x = 0.02, y = 0.017, z = 0.008, pitch = 0.45, yaw = 0.3, roll = 0.85 },
			blendIn = 0.12,
			blendOut = 0.16,
		},
		landing = {
			k(0),
			k(0.055, Q, 0, -0.06, 0.022, -2.2, 0, 0.7),
			k(0.13, C, 0, 0.012, -0.005, 0.5, 0, -0.2),
			k(0.23, Q),
		},
		kick = BLASTER_KICK,
		-- No boosted shot (lastShotMultiplier 1); the normal kick stands in if a card ever gives it one.
		kickBoosted = BLASTER_KICK,
		reload = {
			k(0),
			k(0.12, Q, 0.025, -0.065, 0.035, -5, -3, -9),
			k(0.28, C, 0.055, -0.17, 0.08, -12, -7, -23),
			k(0.41, L, 0.055, -0.175, 0.085, -13, -7, -24),
			k(0.5, C, 0.04, -0.09, 0.15, -4, -4, -17),
			k(0.59, Q, 0.052, -0.155, 0.06, -11, -6, -21),
			k(0.74, Q, 0.035, -0.115, 0.045, -7, -4, -13),
			k(0.91, C, -0.004, 0.008, -0.008, 0.8, 0.2, 1.3),
			k(1, Q),
		},
		swapOut = {
			k(0),
			k(0.08, Q, 0.025, -0.1, 0.045, -9, -4, -10),
			k(0.22, L, 0.08, -0.85, 0.12, -35, -8, -24),
			k(0.25, L, 0.08, -1.1, 0.12, -42, -8, -26),
		},
		swapIn = {
			k(0.25, nil, 0.08, -1.1, 0.12, -42, -8, -26),
			k(0.39, C, 0.02, -0.07, 0.03, -5, -2, -5),
			k(0.46, Q, -0.003, 0.012, -0.008, 1, 0, 1),
			k(0.5, Q),
		},
		dodge = {
			right = dodgeKeys(
				{ -0.035, -0.08, 0.02, -2, 2, -9 },
				{ 0.03, -0.035, 0.01, 0, -1, -4 },
				{ -0.004, 0.009, 0, 0, 0, 1.2 }
			),
			left = dodgeKeys(
				{ 0.06, -0.06, 0.02, -2, -2, 9 },
				{ -0.02, -0.03, 0.01, 0, 1, 4 },
				{ 0.004, 0.009, 0, 0, 0, -1.2 }
			),
			forward = dodgeKeys(
				{ 0, -0.08, 0.1, 4, 0, 0 },
				{ 0, -0.02, -0.04, -1.6, 0, 0 },
				{ 0, 0.009, 0.01, 0.6, 0, 0 }
			),
			back = dodgeKeys(
				{ 0, -0.05, -0.06, -3, 0, 0 },
				{ 0, -0.025, 0.04, 1.2, 0, 0 },
				{ 0, 0.006, -0.008, -0.4, 0, 0 }
			),
		},
		limit = { x = 0.075, up = 0.045, back = 0.115, pitch = 5, yaw = 3, roll = 14 },
	},
	NoodleSniper = {
		idle = { period = 4.0, x = 0.003, y = 0.009, z = 0.004, pitch = 0.22, yaw = 0.08, roll = 0.16 },
		sway = {
			per = { x = -0.0032, y = -0.0026, pitch = -0.13, yaw = 0.14, roll = -0.09 },
			cap = { x = 0.045, y = 0.03, pitch = 1.8, yaw = 2.0, roll = 1.3 },
			hz = 5.0,
			zeta = 0.88,
		},
		bob = {
			hz = 1.85,
			amp = { x = 0.016, y = 0.013, z = 0.006, pitch = 0.32, yaw = 0.22, roll = 0.6 },
			blendIn = 0.15,
			blendOut = 0.2,
		},
		landing = {
			k(0),
			k(0.07, Q, 0, -0.075, 0.028, -2.8, 0, 0.6),
			k(0.17, C, 0, 0.009, -0.004, 0.4, 0, -0.1),
			k(0.29, Q),
		},
		kick = {
			k(0),
			k(0.065, C, 0.018, 0.034, 0.145, 5.8, -0.8, -2.0),
			k(0.145, Q, 0.012, 0.022, 0.105, 4.0, -0.5, -1.2),
			k(0.32, C, -0.004, -0.009, -0.018, -0.9, 0.2, 0.5),
			k(0.52, Q),
		},
		kickBoosted = {
			k(0),
			k(0.08, C, 0.024, 0.04, 0.195, 7.2, -1.0, -2.8),
			k(0.18, Q, 0.016, 0.027, 0.14, 5.0, -0.6, -1.7),
			k(0.39, C, -0.006, -0.012, -0.024, -1.2, 0.3, 0.7),
			k(0.64, Q),
		},
		reload = {
			k(0),
			k(0.14, Q, 0.03, -0.08, 0.045, -6, -4, -10),
			k(0.31, C, 0.07, -0.205, 0.095, -15, -8, -27),
			k(0.44, L, 0.07, -0.21, 0.1, -16, -8, -28),
			k(0.54, C, 0.05, -0.11, 0.175, -6, -5, -19),
			k(0.65, Q, 0.065, -0.19, 0.075, -14, -7, -24),
			k(0.79, Q, 0.04, -0.13, 0.055, -9, -4, -15),
			k(0.94, C, -0.004, 0.006, -0.006, 0.6, 0.2, 0.9),
			k(1, Q),
		},
		swapOut = {
			k(0),
			k(0.08, Q, 0.035, -0.12, 0.055, -11, -5, -12),
			k(0.22, L, 0.1, -0.95, 0.14, -38, -10, -26),
			k(0.25, L, 0.1, -1.2, 0.14, -45, -10, -28),
		},
		swapIn = {
			k(0.25, nil, 0.1, -1.2, 0.14, -45, -10, -28),
			k(0.41, C, 0.025, -0.085, 0.04, -6, -2, -6),
			k(0.47, Q, -0.002, 0.008, -0.006, 0.7, 0, 0.7),
			k(0.5, Q),
		},
		dodge = {
			right = dodgeKeys(
				{ -0.03, -0.09, 0.01, 0, 1.5, -8 },
				{ 0.02, -0.035, 0, 0, -1, -4 },
				{ -0.003, 0.008, 0, 0, 0, 1 }
			),
			left = dodgeKeys(
				{ 0.05, -0.07, 0.01, 0, -1.5, 8 },
				{ -0.015, -0.03, 0, 0, 1, 4 },
				{ 0.003, 0.008, 0, 0, 0, -1 }
			),
			forward = dodgeKeys(
				{ 0, -0.1, 0.1, 3, 0, -3 },
				{ 0, -0.03, -0.04, -1.2, 0, 1 },
				{ 0, 0.009, 0.01, 0.6, 0, 0 }
			),
			back = dodgeKeys(
				{ 0, -0.06, -0.08, -3, 0, 3 },
				{ 0, -0.025, 0.04, 1.2, 0, -1 },
				{ 0, 0.006, -0.008, -0.4, 0, 0 }
			),
		},
		limit = { x = 0.075, up = 0.05, back = 0.21, pitch = 7.5, yaw = 3, roll = 14 },
	},
}

-- #177: the starter pistol, every player's weapon at spawn: the Blaster's motion with its own snappy pop (more muzzle
-- flip, less push back, settled well inside its 1/3 s between shots) and a lighter breath for the smaller gun.
local PISTOL_KICK: { Key } = {
	k(0),
	k(0.028, C, 0.008, 0.03, 0.06, 5.0, -0.4, -1.2),
	k(0.06, Q, 0.005, 0.016, 0.035, 2.6, -0.2, -0.6),
	k(0.11, C, -0.002, -0.005, -0.008, -0.6, 0.1, 0.3),
	k(0.17, Q),
}
local pistol = table.clone(TUNING.ChickenBlaster)
pistol.idle = { period = 3.0, x = 0.004, y = 0.013, z = 0.005, pitch = 0.4, yaw = 0.14, roll = 0.3 }
pistol.kick = PISTOL_KICK
-- No boosted shot (lastShotMultiplier 1); the normal kick stands in if a card ever gives it one.
pistol.kickBoosted = PISTOL_KICK
TUNING.StarterPistol = pistol

local DEFAULT = "StarterPistol"

-- The motion for a weapon id; an unknown id gets the default weapon's, so a new weapon never errors mid-frame.
function ViewmodelMath.tuning(weaponId: string?): Tune
	return TUNING[weaponId or DEFAULT] or TUNING[DEFAULT]
end

--------------------------------------------------------------------------------------------------------------------
-- Motions (each writes into `out` and returns it)
--------------------------------------------------------------------------------------------------------------------

-- Breathing at rest, `time` in seconds since anything.
function ViewmodelMath.idle(tune: Tune, time: number, out: Pose): Pose
	local w = tune.idle
	local phase = 2 * math.pi * time / w.period
	local s, c = math.sin(phase), math.cos(phase)
	out.x, out.y, out.z = w.x * c, w.y * s, -w.z * s
	out.pitch, out.yaw, out.roll = w.pitch * s, w.yaw * c, w.roll * c
	return out
end

-- Where the gun wants to trail to after the camera turned `h` degrees right and `v` degrees up over SWAY_WINDOW.
-- Viewmodel springs each field toward this (tune.sway.hz, tune.sway.zeta).
function ViewmodelMath.swayTarget(tune: Tune, h: number, v: number, out: Pose): Pose
	local per, cap = tune.sway.per, tune.sway.cap
	out.x = math.clamp(per.x * h, -cap.x, cap.x)
	out.y = math.clamp(per.y * v, -cap.y, cap.y)
	out.z = 0
	out.pitch = math.clamp(per.pitch * v, -cap.pitch, cap.pitch)
	out.yaw = math.clamp(per.yaw * h, -cap.yaw, cap.yaw)
	out.roll = math.clamp(per.roll * h, -cap.roll, cap.roll)
	return out
end

-- How much of the walk bob shows, 0 to 1. `walking` is whether you are steering the body: sliding on after a dodge or
-- a push is no walk, and the gun has to settle there.
function ViewmodelMath.walk(grounded: boolean, walking: boolean, speed: number): number
	return if grounded and walking then math.clamp(speed / ViewmodelMath.FULL_WALK_SPEED, 0, 1) else 0
end

-- The walk bob at stride `phase` (radians, advancing 2*pi*tune.bob.hz per second), scaled by `weight` 0..1.
function ViewmodelMath.bob(tune: Tune, phase: number, weight: number, out: Pose): Pose
	local a = tune.bob.amp
	local s1, s2, c2 = math.sin(phase), math.sin(phase * 2), math.cos(phase * 2)
	out.x, out.y, out.z = a.x * s1 * weight, -a.y * c2 * weight, a.z * s2 * weight
	out.pitch, out.yaw, out.roll = -a.pitch * c2 * weight, a.yaw * s1 * weight, -a.roll * s1 * weight
	return out
end

-- How far a dash along `direction` goes to the right and ahead of the view, each -1 to 1. `right` is the camera's
-- RightVector: it stays level however far up or down you look, so that never changes which way a dash counts as.
function ViewmodelMath.dashParts(right: Vector3, direction: Vector3): (number, number)
	local up: Vector3 = Vector3.yAxis
	return right:Dot(direction), up:Cross(right):Dot(direction)
end

local otherWay = ViewmodelMath.newPose()

-- The dodge at `t` seconds, for a dash that goes `side` to the right and `ahead` (`dashParts`; left and back are
-- negative). A diagonal is the mix of its two ways, by how far the dash goes each way.
function ViewmodelMath.dodge(tune: Tune, t: number, side: number, ahead: number, out: Pose): Pose
	ViewmodelMath.sample(if side < 0 then tune.dodge.left else tune.dodge.right, t, out)
	ViewmodelMath.sample(if ahead < 0 then tune.dodge.back else tune.dodge.forward, t, otherWay)
	local total = math.abs(side) + math.abs(ahead)
	local w = if total > 0 then math.abs(side) / total else 0
	for _, f in FIELDS do
		(out :: any)[f] = (out :: any)[f] * w + (otherWay :: any)[f] * (1 - w)
	end
	return out
end

-- How much of the dodge shows: a shot since the press and a running reload have to stay readable through it.
function ViewmodelMath.dodgeKeep(shotSince: boolean, reloading: boolean): number
	return (if shotSince then 0.35 else 1) * (if reloading then 0.5 else 1)
end

-- How far through the reload we are (0..1), timed to the real reload so a slower one (Butter Fingers) stretches the
-- motion; nil when no reload is running.
function ViewmodelMath.reloadAlpha(now: number, startedAt: number, endsAt: number): number?
	if endsAt <= startedAt or now > endsAt then
		return nil
	end
	return math.clamp((now - startedAt) / (endsAt - startedAt), 0, 1)
end

-- When the reload ending at `endsAt` started. A reload keeps running while its weapon is put away, and drawing it
-- again sends the same `ReloadEndsAt`: keyed by that end time, the motion resumes instead of replaying from the top.
function ViewmodelMath.reloadStart(starts: { [number]: number }, endsAt: number, now: number): number
	for ends in starts do
		if ends <= now then
			starts[ends] = nil
		end
	end
	local start = starts[endsAt] or now
	starts[endsAt] = start
	return start
end

-- The gun a swap puts away, `t` seconds into its way down from the pose `from` (in a reload's dip, or still coming up
-- from another swap). When swapOut has done 40% of a field's way, this has done 40% of the way from `from`: the gun
-- never jumps, no field turns back, and from rest it is swapOut itself. It divides by swapOut's last key, so no field
-- may be 0 there (the spec checks). A gun that waits down there hangs 0.1 studs lower, or its top would stand still at
-- the screen's edge. No more than that: a wide field of view (the setting goes to 110) still shows it down there, and
-- it would hop when it comes up.
function ViewmodelMath.putAway(tune: Tune, t: number, from: Pose, out: Pose): Pose
	ViewmodelMath.sample(tune.swapOut, t, out)
	local last = tune.swapOut[#tune.swapOut]
	for _, f in FIELDS do
		local at: number = (out :: any)[f];
		(out :: any)[f] = at + (from :: any)[f] * (1 - at / (last :: any)[f])
	end
	out.y -= math.clamp((t - last.t) * 8, 0, 0.1)
	return out
end

-- A swap, as the gun on screen shows it: the server's answer changes the held weapon at once, but the gun on screen
-- first goes down from the pose it has, and then the held one comes up. Viewmodel keeps one of these.
export type Swap = {
	at: number, -- when the held weapon last changed
	awayAt: number?, -- when the gun on screen began its way down; swapGun clears it
	back: boolean, -- the gun that went down is the one that comes up: you picked it again
	pose: Pose, -- what reload and swap do to the gun on screen; stays as it was while that gun is put away
}

function ViewmodelMath.newSwap(): Swap
	return { at = -math.huge, awayAt = nil, back = false, pose = ViewmodelMath.newPose() }
end

-- The held weapon changed. A gun already on its way down goes on, even if it is the one picked now: it comes up again
-- once it is down.
function ViewmodelMath.swapStart(swap: Swap, now: number)
	swap.at = now
	swap.awayAt = swap.awayAt or now
end

-- The gun to draw: the one on screen (`shown`, nil for none) until SWAP_CHANGE after the last pick, then the held one.
-- Each frame asks this first, then swapPose.
function ViewmodelMath.swapGun(swap: Swap, now: number, held: string, shown: string?): string
	if swap.awayAt then
		swap.back = shown == held
	end
	if not shown or now - swap.at >= ViewmodelMath.SWAP_CHANGE then
		swap.awayAt = nil
	end
	return if shown and swap.awayAt then shown else held
end

-- What reload and swap do to that gun; `tune` is its own motion. Use the pose before `out` is written again, and never
-- write to it: it can be swap.pose itself, which the next swap starts from.
function ViewmodelMath.swapPose(swap: Swap, tune: Tune, now: number, reloadAlpha: number?, out: Pose): Pose
	if swap.awayAt then
		return ViewmodelMath.putAway(tune, now - swap.awayAt, swap.pose, out)
	end
	local pose = ViewmodelMath.clear(swap.pose)
	local dip = 1
	if now - swap.at < tune.swapIn[#tune.swapIn].t then
		ViewmodelMath.add(pose, ViewmodelMath.sample(tune.swapIn, now - swap.at, out))
		if swap.back then
			-- It was on screen all the time: it takes its reload's dip as it rises, not in one frame at the bottom
			dip = 1 - pose.y / (tune.swapIn[1].y :: number)
		end
	end
	if reloadAlpha then
		ViewmodelMath.add(pose, ViewmodelMath.sample(tune.reload, reloadAlpha, out), dip)
	end
	return pose
end

-- The 2x last-noodle glow's brightness multiplier at `time`: two smooth pulses a second.
function ViewmodelMath.glow(time: number): number
	local pulse = 0.5 - 0.5 * math.cos(time * 2 * math.pi * 2)
	return ViewmodelMath.GLOW_MIN + (ViewmodelMath.GLOW_MAX - ViewmodelMath.GLOW_MIN) * pulse
end

local SCOPE_KEYS: { Key } = {
	k(0),
	k(0.04 / 0.12, Q, 0.015, -0.075, 0.025, -5, 0, -3),
	k(0.09 / 0.12, L, 0.035, -0.3, 0.055, -16, 0, -6),
	k(1, Q, 0.045, -0.5, 0.07, -25, 0, -8),
}
local SCOPE_FADE: { Key } = { k(0), k(0.04 / 0.12, Q, 0.15), k(0.09 / 0.12, L, 0.85), k(1, Q, 1) }
local fadeScratch = ViewmodelMath.newPose()

-- The scope tuck at `amount` 0..1 (0 out, 1 fully tucked). Viewmodel moves `amount` toward 1 over SCOPE_IN and back
-- over SCOPE_OUT, so letting go early reverses from where it is. Returns the gun's transparency.
function ViewmodelMath.scope(amount: number, out: Pose): number
	ViewmodelMath.sample(SCOPE_KEYS, amount, out)
	return ViewmodelMath.sample(SCOPE_FADE, amount, fadeScratch).x
end

-- Keeps the ordinary motion (everything but reload, swap and scope, which lower the gun on purpose) inside the
-- phone-safe box, so the gun never rises into the crosshair.
function ViewmodelMath.limit(tune: Tune, p: Pose): Pose
	local m = tune.limit
	p.x = math.clamp(p.x, -m.x, m.x)
	p.y = math.min(p.y, m.up)
	p.z = math.min(p.z, m.back)
	p.pitch = math.min(p.pitch, m.pitch)
	p.yaw = math.clamp(p.yaw, -m.yaw, m.yaw)
	p.roll = math.clamp(p.roll, -m.roll, m.roll)
	return p
end

return ViewmodelMath
