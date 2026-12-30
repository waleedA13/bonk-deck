--!strict
-- The reloads in first person, pure: no instances, no services, no clock. Each gun has one joke you can name in a word:
-- the popper is tossed and rolls over once (flip), the chicken snaps a piece of candy corn out of the air (chomp), the
-- sniper's old noodle pops out of the top and a fresh one is shoved into its side (pop).
-- Viewmodel samples this every frame of a reload and draws the gun, the off hand (ViewmodelArms.chain) and the ammo.
--   * `t` is key time, 0..1 over the reload (`keyTime`). `seconds` is how long the server's reload takes.
--   * A gun moves only once something has touched it, then gives in 40 to 50 ms.
--   * `holds` are the pauses: a card that changes the length shrinks or stretches those first. Nothing moves in them but
--     what has already left the gun (`since`).
--   * The gun is home at 0.985, so "back at rest" means "ready".
--   * Every hand key becomes a place in the camera's axes each frame, so the hand can leave a moving gun and land on it
--     again. `weight` below 1 lets go (LET_GO): the hand goes back to its hold and the ammo goes away with it.
--   * Reduced Motion (`calm`) keeps the hand, the ammo and one dip: no toss, no spin, smaller gun moves.
-- Gun poses are offsets from the rest pose, as in ViewmodelMath: +X right, +Y up, +Z toward you, before
-- Viewmodel.VIEW_SCALE. "Gun units" are the weapon model's own studs from its grip.
-- Spec: tests/unit/client/vfx/Viewmodel/ViewmodelReload.spec.luau

local ViewmodelCard = require(script.Parent.ViewmodelCard)
local ViewmodelMath = require(script.Parent.ViewmodelMath)

local ViewmodelReload = {}

type Pose = ViewmodelMath.Pose
type Key = ViewmodelMath.Key
type Ease = ViewmodelMath.Ease

-- One key of the off hand. `space` says what `at` is measured in: "hold" (on the gun, where it always holds it: the rest
-- of the key is not read), "gun" (gun units), "view" (like Viewmodel.REST) or "screen" (x and y from -1 to 1, z the depth
-- like "view", so it is at the same spot at every field of view).
export type HandKey = {
	t: number,
	ease: Ease?,
	space: "hold" | "gun" | "view" | "screen",
	at: Vector3,
	palm: Vector3, -- where the palm faces: the gun's axes for "gun", else the camera's
	elbow: Vector3, -- where the elbow is, always like "view": the forearm points there
	bend: number, -- degrees the wrist curls toward the palm
	show: boolean?, -- you look at the ammo here: phones move these keys (TOUCH)
	arc: Vector3?, -- how far the way to this key bows out, like "view", so the hand can go round something
}

-- What the hand brings. In the hand from `from`, thrown at `toss` (nil: put on by the hand), on the gun from `on` to `to`.
-- With `on` at `to` the hand pushes it all the way in and it is gone in the palm.
export type Ammo = {
	model: string, -- "ProjectileDart", "Corn" or "ProjectileNoodle" (ReloadProps.ammo)
	from: number,
	toss: number?,
	on: number,
	to: number,
	scale: number, -- the size of the ammo model, on top of the gun's
	palm: number, -- how far it sits off the middle of the hand toward the palm
	seat: Vector3, -- its place on the gun, in gun units
	turn: CFrame?, -- how it is turned against the gun
	spin: Vector3?, -- degrees it turns while it flies
	arc: Vector3?, -- how far its flight bows out, in studs as drawn
	shrink: { from: number, to: number, size: number }?, -- shrinks to `size` as it goes in
	meet: Pose?, -- the gun's pose when it catches a throw: the ammo flies there, not to where the gun is now
}

-- What flies out of the gun first: at `t`, from `at` on the gun (gun units), for `life` seconds. `speed` and `fall` in
-- studs as drawn, `spin` in degrees, all a second.
export type Old = {
	model: string, -- as in Ammo
	t: number,
	life: number,
	at: Vector3,
	speed: Vector3,
	fall: number,
	spin: Vector3,
	scale: number,
}

export type BitColor = "corn" | "cream" | "noodle"
-- A few crumbs or drops that fly off a hit at `t`, from `at` on the gun (gun units). `size` in studs as drawn.
export type Bit = { t: number, at: Vector3, count: number, color: BitColor, size: number }

export type Reload = {
	base: number, -- seconds the keys are timed for
	holds: { { number } }, -- { from, to }
	gun: { Key },
	calmGun: { Key }?, -- Reduced Motion's own keys (nil: the same ones, smaller)
	hand: { HandKey }?, -- nil: the hand stays on the gun
	calmHand: { HandKey }?, -- Reduced Motion's, the whole list
	-- The gun out of the hands; height in gun units. Until `apart` the version without it (`of`) is the same.
	toss: { from: number, to: number, height: number, turns: number, apart: number }?,
	ammo: Ammo?,
	old: Old?,
	cover: number?, -- until then the gun's side window shows empty
	bits: { Bit },
	ready: { Key }, -- seconds since the reload ended: a small hop, added on top, that never delays a shot
}

-- What a frame needs to know about the view. CFrames are in the camera's axes, in studs as drawn.
export type Look = {
	pivot: CFrame, -- the gun's pivot this frame
	scale: number, -- gun units to studs as drawn (MODEL_SCALE * VIEW_SCALE)
	viewScale: number, -- VIEW_SCALE
	hold: CFrame, -- the off hand part's place on the gun, relative to the pivot
	wrist: CFrame, -- the wrist's bend in that hold (ViewmodelArms.POSES)
	grip: CFrame, -- the hand part's grip attachment
	halfHand: number, -- half the hand part's width in gun units: a thicker hand holds the ammo further out
	fieldOfView: number, -- the camera's own, this frame
	aspect: number,
	touch: boolean,
}

-- A longer reload stretches its pauses up to this many times, then everything slows down evenly: nothing looks frozen.
ViewmodelReload.MOST = 3
-- How far the motion plays lower (like "view") when the view is twice as wide as at 70.
ViewmodelReload.WIDE = table.freeze({
	reload = table.freeze({ StarterPistol = 0.31, ChickenBlaster = 0.2, NoodleSniper = 0.03 }) :: { [string]: number },
	run = 0.04,
})
-- On phones the weapon bar sits under the hand that shows the ammo, so there it shows further to the left (like "view").
ViewmodelReload.TOUCH = Vector3.new(-0.16, 0.04, 0)
-- A swap or a card play owns the hand: the reload lets go in this many seconds (`weight` from 1 to 0).
ViewmodelReload.LET_GO = 0.08
-- The middle of the popper's side window, in gun units: where the dark plate sits while `cover` says so.
ViewmodelReload.COVER_AT = Vector3.new(-0.365, 0.83, -0.94)

-- Reduced Motion: moves and pitch at half size, turning at about a third.
local CALM_MOVE, CALM_TURN = 0.5, 0.35
local HALF_GLOVE = 0.45 -- half the hand the ammo's `palm` was set with, in gun units
local PALM_SCALE = 1.5 -- `palm` is in the hand's own studs, and the arms are drawn this much bigger than the gun
local BIT_SECONDS = 0.42 -- how long a crumb flies

--------------------------------------------------------------------------------------------------------------------
-- Tables
--------------------------------------------------------------------------------------------------------------------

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
local Q: Ease, C: Ease, L: Ease, I: Ease, S: Ease = "outQuad", "outCubic", "linear", "inQuad", "inOutQuad"

local RIGHT, ME, UP = Vector3.new(1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0.15, 1, 0.25)
local LOW = Vector3.new(-0.7, -1.7, -0.35) -- the elbow, down on the left

local function hold(t: number, ease: Ease?): HandKey
	local zero = Vector3.zero
	return table.freeze({ t = t, ease = ease, space = "hold" :: "hold", at = zero, palm = zero, elbow = zero, bend = 0 })
end
local function onGun(t: number, ease: Ease, at: Vector3, bend: number): HandKey
	return table.freeze({ t = t, ease = ease, space = "gun" :: "gun", at = at, palm = RIGHT, elbow = LOW, bend = bend })
end
local function inView(t: number, ease: Ease, at: Vector3, palm: Vector3): HandKey
	return table.freeze({ t = t, ease = ease, space = "view" :: "view", at = at, palm = palm, elbow = LOW, bend = 0 })
end
local function showing(t: number, ease: Ease, at: Vector3, palm: Vector3, bend: number): HandKey
	return table.freeze({
		t = t,
		ease = ease,
		space = "view" :: "view",
		at = at,
		palm = palm,
		elbow = LOW,
		bend = bend,
		show = true,
	})
end
-- Below the screen's edge at any field of view.
local function away(t: number, ease: Ease): HandKey
	return table.freeze({
		t = t,
		ease = ease,
		space = "screen" :: "screen",
		at = Vector3.new(-0.42, -1.55, -1.35),
		palm = ME,
		elbow = Vector3.new(-1, -2.6, -0.5),
		bend = 0,
	})
end

local FLIP_HAND: { HandKey } = {
	hold(0),
	hold(0.03),
	away(0.1, I),
	away(0.13, L),
	showing(0.21, C, Vector3.new(-0.34, -0.7, -1.62), Vector3.new(0.8, 0, 0.6), -10),
	showing(0.28, L, Vector3.new(-0.345, -0.7, -1.62), Vector3.new(0.84, 0, 0.55), -11),
	onGun(0.325, I, Vector3.new(-0.62, 0.78, -0.72), 12),
	onGun(0.365, L, Vector3.new(-0.62, 0.78, -0.72), 12),
	inView(0.45, Q, Vector3.new(-0.34, -1.02, -1.45), RIGHT),
	inView(0.61, S, Vector3.new(-0.2, -0.95, -1.5), Vector3.new(0.6, 0.8, 0)),
	hold(0.695, I),
	hold(1),
}
-- Without the toss there is nothing to catch: from the pat on (key 8) the hand comes straight back.
local CALM_FLIP_HAND: { HandKey } = table.move(FLIP_HAND, 1, 8, 1, {})
table.insert(CALM_FLIP_HAND, hold(0.5, S))
table.insert(CALM_FLIP_HAND, hold(1))

local RELOADS: { [string]: Reload } = {
	-- FLIP. Pat a dart into the side window, toss the popper, it rolls over once, catch it. The muzzle points away all along.
	StarterPistol = {
		base = 1.3,
		holds = { { 0.21, 0.28 }, { 0.345, 0.365 }, { 0.735, 0.765 } },
		gun = {
			k(0),
			k(0.1, Q, -0.02, -0.06, 0.015, 3, 5, -5),
			k(0.2, C, -0.14, -0.055, -0.02, 5, 26, -24),
			k(0.325, L, -0.145, -0.06, -0.02, 5, 27, -25),
			k(0.345, C, -0.06, -0.08, -0.02, 2, 15, -37), -- patted
			k(0.365, L, -0.06, -0.08, -0.02, 2, 15, -37),
			k(0.405, Q, -0.11, -0.04, -0.02, 6, 14, -12),
			k(0.44, S, -0.07, -0.15, 0.02, -4, 5, -5), -- winds up
			k(0.475, C, -0.05, -0.02, 0, 3, 2, -2), -- and throws
			k(0.56, Q, -0.05, -0.08, 0.01, 0, 2, -2),
			k(0.695, S, -0.04, -0.065, 0, 1, 1, -1),
			k(0.735, C, -0.02, -0.19, 0.05, -7, 0, -3), -- caught
			k(0.765, L, -0.02, -0.19, 0.05, -7, 0, -3),
			k(0.985, S),
			k(1, L),
		},
		calmGun = {
			k(0),
			k(0.1, Q, -0.02, -0.06, 0.015, 3, 5, -5),
			k(0.2, C, -0.14, -0.055, -0.02, 5, 26, -24),
			k(0.325, L, -0.145, -0.06, -0.02, 5, 27, -25),
			k(0.345, C, -0.06, -0.08, -0.02, 2, 15, -37),
			k(0.365, L, -0.06, -0.08, -0.02, 2, 15, -37),
			k(0.5, S, -0.04, -0.08, 0, 2, 5, -8),
			k(0.8, L, -0.04, -0.08, 0, 2, 5, -8),
			k(0.985, S),
			k(1, L),
		},
		hand = FLIP_HAND,
		calmHand = CALM_FLIP_HAND,
		toss = { from = 0.465, to = 0.695, height = 1.5, turns = 1, apart = 0.365 },
		ammo = {
			model = "ProjectileDart",
			from = 0.12,
			on = 0.325,
			to = 0.365,
			scale = 1.5,
			palm = 0.12,
			seat = Vector3.new(-0.3, 0.8, -0.95),
			shrink = { from = 0.325, to = 0.36, size = 0.45 },
		},
		cover = 0.325,
		bits = {},
		ready = { k(0), k(0.035, Q, 0, 0.045, 0, 1.2), k(0.13, S) },
	},
	-- CHOMP. The chicken turns to look at you, you toss it a piece of candy corn, it snaps it out of the air and swallows.
	ChickenBlaster = {
		base = 1.6,
		holds = { { 0.25, 0.36 }, { 0.555, 0.6 } },
		gun = {
			k(0),
			k(0.1, Q, 0.02, -0.08, 0.03, -3, 12, -4),
			k(0.24, C, 0.1, -0.17, 0.05, 2, 54, 4), -- looks at you
			k(0.36, L, 0.102, -0.172, 0.055, 3.5, 53.5, 4.5),
			k(0.43, S, 0.12, -0.19, 0.08, 10, 50, 6),
			k(0.505, Q, 0.14, -0.2, 0.1, 14, 48, 8),
			k(0.55, I, -0.08, -0.27, -0.02, -6, 58, -2), -- chomp (`meet` below)
			k(0.6, L, -0.08, -0.27, -0.02, -6, 58, -2),
			k(0.665, C, 0.1, -0.19, 0.07, 15, 50, 8), -- head back, swallows
			k(0.725, S, 0.09, -0.21, 0.065, 8, 48, 13),
			k(0.785, S, 0.09, -0.2, 0.07, 10, 46, 0),
			k(0.845, S, 0.06, -0.19, 0.05, 4, 34, 3),
			k(0.985, S),
			k(1, L),
		},
		hand = {
			hold(0),
			hold(0.035),
			away(0.12, I),
			away(0.145, L),
			showing(0.235, C, Vector3.new(-0.34, -0.82, -1.55), UP, 0),
			showing(0.36, L, Vector3.new(-0.335, -0.815, -1.55), UP, 0),
			showing(0.4, S, Vector3.new(-0.32, -0.92, -1.55), UP, 0),
			showing(0.43, I, Vector3.new(-0.28, -0.74, -1.55), UP, 0),
			inView(0.5, Q, Vector3.new(-0.46, -1.02, -1.45), Vector3.new(0.4, 0.6, 0.6)),
			away(0.6, S),
			away(0.8, L),
			hold(0.935, S),
			hold(1),
		},
		ammo = {
			model = "Corn",
			from = 0.15,
			toss = 0.43,
			on = 0.55,
			to = 0.58,
			scale = 0.75,
			palm = 0.42,
			seat = Vector3.new(0, 1.15, -2.05),
			spin = Vector3.new(0, 360, 0),
			arc = Vector3.new(0, 0.05, 0),
			shrink = { from = 0.54, to = 0.58, size = 0.25 },
			meet = { x = -0.08, y = -0.27, z = -0.02, pitch = -6, yaw = 58, roll = -2 },
		},
		bits = {
			{ t = 0.555, at = Vector3.new(0, 0.95, -2.55), count = 4, color = "corn", size = 0.04 },
			{ t = 0.565, at = Vector3.new(0, 0.95, -2.5), count = 3, color = "cream", size = 0.034 },
		},
		ready = { k(0), k(0.035, Q, 0, 0.04, 0, 1.2), k(0.13, S) },
	},
	-- POP. The old noodle pops out of the top, the hand shoves a fresh one into the side, and the long gun wobbles. Pop and
	-- shove fall on this reload's own sounds, at 0.31 and 0.65 (WeaponSounds plays each at its key's `realTime`).
	NoodleSniper = {
		base = 2.2,
		holds = { { 0.235, 0.275 }, { 0.485, 0.565 } },
		gun = {
			k(0),
			k(0.1, Q, -0.01, -0.07, 0.02, -1, 3, -7),
			k(0.235, C, -0.03, -0.13, 0.04, -3, 8, -24), -- winds up
			k(0.275, L, -0.03, -0.133, 0.042, -3, 8, -25),
			k(0.31, I, 0.03, -0.06, 0.01, 0, 2, 6), -- pop
			k(0.335, Q, 0.06, -0.035, 0, 2, 0, 15),
			k(0.4, S, 0.01, -0.13, 0.03, -2, 4, -4),
			k(0.485, S, -0.04, -0.17, 0.04, -3, 9, -19), -- turns its side to you
			k(0.65, L, -0.04, -0.175, 0.04, -3, 9, -20),
			k(0.675, C, 0.09, -0.165, 0.02, -1, 3, -4), -- shoved
			k(0.7, L, 0.09, -0.165, 0.02, -1, 3, -4),
			k(0.75, Q, -0.04, -0.09, 0.03, 0, 4, -15), -- wobbles
			k(0.8, S, 0.02, -0.085, 0.02, 0, 1, 5),
			k(0.855, S, 0, -0.05, 0.015, 0, 1, -4),
			k(0.985, S),
			k(1, L),
		},
		hand = {
			hold(0),
			hold(0.03),
			away(0.13, I),
			away(0.4, L),
			showing(0.485, C, Vector3.new(-0.32, -0.78, -1.6), Vector3.new(0.75, 0.25, 0.6), 0),
			showing(0.565, L, Vector3.new(-0.315, -0.778, -1.6), Vector3.new(0.8, 0.2, 0.55), 0),
			onGun(0.65, I, Vector3.new(-1.02, 0.6, -0.42), 8),
			onGun(0.675, C, Vector3.new(-0.74, 0.62, -0.42), 8), -- behind the foam tube: a hand never covers that
			onGun(0.71, L, Vector3.new(-0.72, 0.62, -0.42), 8),
			hold(0.9, S),
			hold(1),
		},
		ammo = {
			model = "ProjectileNoodle",
			from = 0.4,
			on = 0.69,
			to = 0.69,
			scale = 0.72,
			palm = 0.3,
			seat = Vector3.new(-0.3, 0.62, -0.42),
			shrink = { from = 0.652, to = 0.685, size = 0.45 },
		},
		old = {
			model = "ProjectileNoodle",
			t = 0.305,
			life = 0.62,
			at = Vector3.new(0.12, 0.95, -0.35),
			speed = Vector3.new(0.62, 1.75, 0.12),
			fall = 6.2,
			spin = Vector3.new(-560, 40, 200),
			scale = 0.72,
		},
		bits = { { t = 0.308, at = Vector3.new(0.1, 1.12, -0.35), count = 4, color = "noodle", size = 0.034 } },
		ready = { k(0), k(0.035, Q, 0.01, 0.02, 0, 0, 0, -3), k(0.13, S) },
	},
}

for _, reload in RELOADS do
	table.freeze(reload)
end

local DEFAULT = "StarterPistol"

-- The reloads with a toss once more, without it: a flame has to burn upwards, and the big magazine hangs under the gun.
local STEADY: { [string]: Reload } = {}
for id, reload in RELOADS do
	if reload.toss then
		local steady = table.clone(reload)
		steady.gun, steady.hand = reload.calmGun or reload.gun, reload.calmHand or reload.hand
		steady.toss = nil
		STEADY[id] = table.freeze(steady)
	end
end

-- The reload of a weapon id; an unknown id gets the starter pistol's, as ViewmodelMath.tuning does. `changed`: a card has
-- changed the gun (CardGunFx), so it isn't tossed.
function ViewmodelReload.of(weaponId: string?, changed: boolean?): Reload
	local id = if weaponId and RELOADS[weaponId] then weaponId else DEFAULT
	return if changed and STEADY[id] then STEADY[id] else RELOADS[id]
end

--------------------------------------------------------------------------------------------------------------------
-- Time and the gun
--------------------------------------------------------------------------------------------------------------------

-- How a reload lasting `seconds` plays its keys: real seconds for one second of keys outside the pauses, and how many
-- times as long its pauses are. Shorter: the pauses go first, then everything speeds up evenly. Longer: the pauses
-- stretch up to MOST times, then everything slows down evenly.
local function pace(reload: Reload, seconds: number): (number, number)
	local base = reload.base
	local held = 0
	for _, pause in reload.holds do
		held += (pause[2] - pause[1]) * base
	end
	local moving = base - held
	local stretch = if held > 0 then math.clamp((seconds - moving) / held, 0, ViewmodelReload.MOST) else 0
	return (seconds - held * stretch) / moving, stretch
end

-- Real progress (`alpha`, 0..1 of a reload lasting `seconds`) to key time.
function ViewmodelReload.keyTime(reload: Reload, alpha: number, seconds: number): number
	if seconds <= 0 then
		return 1
	end
	local base = reload.base
	local rate, stretch = pace(reload, seconds)
	local real, t = math.clamp(alpha, 0, 1) * seconds, 0
	for _, pause in reload.holds do
		local before = (pause[1] - t) * base * rate
		if real < before then
			return t + real / (base * rate)
		end
		real -= before
		local paused = (pause[2] - pause[1]) * base * stretch
		if real < paused then
			return pause[1] + real / (base * stretch)
		end
		real -= paused
		t = pause[2]
	end
	return math.min(1, t + real / (base * rate))
end

-- The other way round: how many real seconds into a reload lasting `seconds` its key time gets to `t`.
function ViewmodelReload.realTime(reload: Reload, t: number, seconds: number): number
	if seconds <= 0 then
		return 0
	end
	local rate, stretch = pace(reload, seconds)
	local real = t * reload.base * rate
	for _, pause in reload.holds do
		real += math.clamp(t - pause[1], 0, pause[2] - pause[1]) * reload.base * (stretch - rate)
	end
	return real
end

-- Seconds since the key `t` for what flies free of the gun: a faster reload throws it faster, but it goes on through a
-- pause, so a pause that is cut short never makes it skip.
local function since(reload: Reload, t: number, alpha: number, seconds: number): number
	if seconds <= 0 then
		return math.huge
	end
	return (alpha * seconds - ViewmodelReload.realTime(reload, t, seconds)) / (pace(reload, seconds))
end

local function calmDown(p: Pose)
	p.x *= CALM_MOVE
	p.y *= CALM_MOVE
	p.z *= CALM_MOVE
	p.pitch *= CALM_MOVE
	p.yaw *= CALM_TURN
	p.roll *= CALM_TURN
end

-- The gun's pose at key time `t`. It moves far on purpose, so it goes outside ViewmodelMath.limit's box.
function ViewmodelReload.gun(reload: Reload, t: number, calm: boolean, out: Pose): Pose
	ViewmodelMath.sample(if calm and reload.calmGun then reload.calmGun else reload.gun, t, out)
	if calm then
		calmDown(out)
	end
	return out
end

-- How much wider than at 70 the view is: 0 at 70 and below, 1 when it shows twice as much. `fieldOfView` is the
-- player's setting, not the scope's zoom.
function ViewmodelReload.wide(fieldOfView: number): number
	return math.max(0, math.tan(math.rad(fieldOfView) / 2) / math.tan(math.rad(70) / 2) - 1)
end

-- How much lower (like a Pose's y) the reload plays in a wide view, which shows everything nearer the middle.
function ViewmodelReload.low(weaponId: string?, t: number, fieldOfView: number): number
	local most = ViewmodelReload.WIDE.reload[weaponId or DEFAULT] or ViewmodelReload.WIDE.reload[DEFAULT]
	return ViewmodelReload.wide(fieldOfView) * most * ViewmodelMath.ease(S, math.min(t / 0.2, (1 - t) / 0.1))
end

-- The gun's mesh inside the hands, in gun units, while it is tossed: a hop with one roll round the barrel, so the muzzle
-- keeps pointing away from you. Nil when it isn't in the air. Letting go turns it back the short way round, as seen from
-- `letGo`, the key time it happened at (nil: the hand still has the reload).
function ViewmodelReload.tossAt(reload: Reload, t: number, weight: number, calm: boolean, letGo: number?): CFrame?
	local toss = reload.toss
	if calm or not toss or t <= toss.from or t >= toss.to then
		return nil
	end
	local a = (t - toss.from) / (toss.to - toss.from)
	local turn = a
	if letGo then
		turn = if letGo > (toss.from + toss.to) / 2 then a - 1 else a
		weight *= math.min(1, (toss.to - t) / (toss.to - letGo)) -- home by the end, also in a very short reload
	end
	local middle = Vector3.new(0, 0.5, -0.4) -- of the popper's body: it rolls round this
	return CFrame.new(middle + Vector3.new(0, toss.height * 4 * a * (1 - a) * weight, 0))
		* CFrame.Angles(math.rad(8 * math.sin(math.pi * a) * weight), 0, -2 * math.pi * toss.turns * turn * weight)
		* CFrame.new(-middle)
end

-- How much of the empty window's plate shows (COVER_AT), 0..1: it is there until the new dart is in.
function ViewmodelReload.cover(reload: Reload, t: number): number
	return if reload.cover and t < reload.cover then math.clamp(t / 0.04, 0, 1) else 0
end

--------------------------------------------------------------------------------------------------------------------
-- The off hand
--------------------------------------------------------------------------------------------------------------------

local ALONG = CFrame.Angles(math.rad(-90), 0, 0) -- a grip's axes seen from its hand part
local ALONG_BACK = ALONG:Inverse()

-- The hand's grip at `at`: fingers (-Z) along the forearm, palm (+X) toward `palm`, the wrist curled by `bend` degrees.
-- And the same curl as ViewmodelArms.chain takes it, so the forearm still points at the elbow.
local function gripAt(at: Vector3, elbow: Vector3, palm: Vector3, bend: number): (CFrame, CFrame)
	local z = (elbow - at).Unit
	local x = (palm - z * palm:Dot(z)).Unit
	local curl = CFrame.Angles(0, -math.rad(bend), 0)
	return CFrame.fromMatrix(at, x, z:Cross(x), z) * curl, ALONG * curl:Inverse() * ALONG_BACK
end

local function keyAt(key: HandKey, look: Look): (CFrame, CFrame)
	if key.space == "hold" then
		return look.pivot * look.hold, look.wrist
	end
	local at, elbow, palm = key.at, key.elbow * look.viewScale, key.palm
	if look.touch and key.show then
		at += ViewmodelReload.TOUCH
	end
	if key.space == "gun" then
		at = look.pivot:PointToWorldSpace(at * look.scale)
		palm = look.pivot:VectorToWorldSpace(palm)
	elseif key.space == "screen" then
		at = ViewmodelCard.toCamera(at.X, at.Y, -at.Z * look.viewScale, look.fieldOfView, look.aspect)
		elbow = Vector3.new(elbow.X, math.min(elbow.Y, at.Y - 0.3), elbow.Z) -- the forearm always comes from below
	else
		at *= look.viewScale
	end
	local grip, wrist = gripAt(at, elbow, palm, key.bend)
	return grip * look.grip:Inverse(), wrist
end

-- The off hand part at key time `t`, the wrist's bend for ViewmodelArms.chain, and how far the arm has left the gun
-- (0..1). On its hold when the reload has no hand keys. `weight` below 1 brings it back toward the hold.
function ViewmodelReload.handAt(
	reload: Reload,
	t: number,
	look: Look,
	weight: number,
	calm: boolean
): (CFrame, CFrame, number)
	local keys = if calm and reload.calmHand then reload.calmHand else reload.hand
	if not keys then
		return look.pivot * look.hold, look.wrist, 0
	end
	local i = 1
	while i < #keys - 1 and t > keys[i + 1].t do
		i += 1
	end
	local a, b = keys[i], keys[i + 1]
	local w = ViewmodelMath.ease(b.ease, (t - a.t) / (b.t - a.t))
	local handA, wristA = keyAt(a, look)
	local handB, wristB = keyAt(b, look)
	local hand, wrist = handA:Lerp(handB, w), wristA:Lerp(wristB, w)
	if b.arc then
		hand += b.arc * (look.viewScale * 4 * w * (1 - w))
	end
	local off = math.lerp(if a.space == "hold" then 0 else 1, if b.space == "hold" then 0 else 1, w)
	if weight >= 1 then
		return hand, wrist, off
	end
	return (look.pivot * look.hold):Lerp(hand, weight), look.wrist:Lerp(wrist, weight), off * weight
end

--------------------------------------------------------------------------------------------------------------------
-- The ammo and the crumbs
--------------------------------------------------------------------------------------------------------------------

-- Where the ammo sits in a hand part at `hand`: off the palm, further out in a thicker hand.
local function inHand(ammo: Ammo, hand: CFrame, look: Look): Vector3
	local out = (ammo.palm + math.max(0, look.halfHand - HALF_GLOVE)) * PALM_SCALE * look.scale
	return hand:PointToWorldSpace(Vector3.new(out, -0.03, 0))
end

local meetPose = ViewmodelMath.newPose()

-- Where the ammo is, turned like the gun so it reads and lines up, and how big (a factor on the ammo model at
-- `look.scale`, with ammo.scale already in it). Nil when it isn't out. `hand` is this frame's hand part, `low` this
-- frame's `low`, `pivotOf` gives the gun's pivot for a pose, and `letGo` is as in `tossAt`. A throw starts where the hand is at that key, worked out
-- from the table, so a low frame rate never throws it from somewhere else.
function ViewmodelReload.ammoAt(
	reload: Reload,
	t: number,
	look: Look,
	hand: CFrame,
	weight: number,
	calm: boolean,
	low: number,
	pivotOf: (Pose) -> CFrame,
	letGo: number?
): (CFrame?, number)
	local ammo = reload.ammo
	if not ammo or t < ammo.from or t >= ammo.to or weight < 0.05 then
		return nil, 0
	end
	local size = ammo.scale * weight
	local shrink = ammo.shrink
	if shrink then
		size *= 1 + (shrink.size - 1) * math.clamp((t - shrink.from) / (shrink.to - shrink.from), 0, 1)
	end
	local turn = look.pivot.Rotation
	local at: Vector3
	if t >= ammo.on then
		at = look.pivot:PointToWorldSpace(ammo.seat * look.scale)
	elseif ammo.toss and t >= ammo.toss then
		local a = (t - ammo.toss) / (ammo.on - ammo.toss)
		local held = if letGo and letGo < ammo.toss then weight else 1 -- a hand that let go before has less of the throw
		local from = inHand(ammo, (ViewmodelReload.handAt(reload, ammo.toss, look, held, calm)), look)
		local pivot = look.pivot
		if ammo.meet then
			ViewmodelMath.add(ViewmodelMath.clear(meetPose), ammo.meet)
			if calm then
				calmDown(meetPose)
			end
			meetPose.y -= low
			pivot = pivotOf(meetPose)
		end
		at = from:Lerp(pivot:PointToWorldSpace(ammo.seat * look.scale), a)
		if ammo.arc then
			at += (if calm then Vector3.new(ammo.arc.X, 0, ammo.arc.Z) else ammo.arc) * (4 * a * (1 - a))
		end
		if ammo.spin and not calm then
			local spin = ammo.spin * a
			turn *= CFrame.Angles(math.rad(spin.X), math.rad(spin.Y), math.rad(spin.Z))
		end
	else
		at = inHand(ammo, hand, look)
	end
	if ammo.turn then
		turn *= ammo.turn
	end
	return turn + at, size
end

-- What pops out of the gun, `alpha` (0..1) into a reload lasting `seconds`: where it is and how big, as `ammoAt` says it.
-- Nil when it isn't flying. It starts where the gun was at that key time (`pivotAt`) and the gun doesn't pull it along.
-- Not for Reduced Motion.
function ViewmodelReload.oldAt(
	reload: Reload,
	alpha: number,
	seconds: number,
	scale: number,
	pivotAt: (number) -> CFrame
): (CFrame?, number)
	local old = reload.old
	local s = if old then since(reload, old.t, alpha, seconds) else -1
	if not old or s < 0 or s > old.life then
		return nil, 0
	end
	local pivot = pivotAt(old.t)
	local at = pivot:PointToWorldSpace(old.at * scale) + old.speed * s - Vector3.new(0, old.fall / 2 * s * s, 0)
	local spin = old.spin * s
	local turn = pivot.Rotation * CFrame.Angles(math.rad(spin.X), math.rad(spin.Y), math.rad(spin.Z))
	local grown = math.min(1, 0.45 + s / 0.06) -- out of the gun
	return turn + at, old.scale * grown * (1 - 0.7 * math.max(0, (s - old.life + 0.12) / 0.12))
end

function ViewmodelReload.bitCount(reload: Reload): number
	local count = 0
	for _, bit in reload.bits do
		count += bit.count
	end
	return count
end

-- The `i`-th crumb (all `bits` counted through): where it is, its width in studs as drawn, and its colour. Nil when it
-- isn't flying. It starts where the gun was at its hit (`pivotAt` gives the gun's pivot at that key time) and stays behind
-- when the gun moves. Nothing random, so every reload looks alike.
function ViewmodelReload.bitAt(
	reload: Reload,
	i: number,
	alpha: number,
	seconds: number,
	scale: number,
	pivotAt: (number) -> CFrame
): (CFrame?, number, BitColor)
	local n = i - 1 -- counted from 0 within its own hit
	for _, bit in reload.bits do
		if n >= bit.count then
			n -= bit.count
			continue
		end
		local s = since(reload, bit.t, alpha, seconds)
		if s < 0 or s > BIT_SECONDS then
			return nil, 0, bit.color
		end
		local from = pivotAt(bit.t):PointToWorldSpace(bit.at * scale)
		local angle = n / bit.count * 2 * math.pi + 0.7 * n
		local speed = 0.28 + 0.12 * (n * 7 % 5) / 5
		local flown = Vector3.new(
			math.cos(angle) * speed * s,
			(0.42 + 0.1 * (n % 3)) * s - 1.5 * s * s,
			math.sin(angle) * speed * 0.5 * s
		)
		return CFrame.new(from + flown) * CFrame.Angles(math.rad(700 * s + 50 * n), math.rad(500 * s), 0),
			bit.size * (1 - 0.6 * math.max(0, (s - 0.25) / 0.17)),
			bit.color
	end
	return nil, 0, "corn"
end

return ViewmodelReload
