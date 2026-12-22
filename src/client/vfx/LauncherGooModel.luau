--!strict
-- The jelly's goo shapes (#157). Pure: every blob is a squashed ball worked out from the seconds since the landing, so
-- two clients draw the same splat, a late client joins it half way, and nothing is simulated.
--   0.00 s  a white-hot core (gone by 0.12 s) with eight fat lumps swelling out of it, on a rising mound
--   0.10 s  the lumps tear off one after another, stretch along their flight and land as the arms' round tips; up to
--           eight small drops shoot out ahead of them; the puddle and its arms run out over the floor (0.4 s)
--   1.20 s  everything rests (SETTLED), then sinks into the floor over the splat's last half second
-- Offsets are from the landing. Nothing reaches past the server's radius.
-- Spec: tests/unit/client/vfx/LauncherGooModel.spec.luau

local LauncherFxModel = require(script.Parent.LauncherFxModel)

local LauncherGooModel = {}

-- One squashed ball: `size` is width, height and length, its length laid along `along`.
export type Blob = { offset: Vector3, size: Vector3, along: Vector3, transparency: number }

local UP = Vector3.yAxis
local TAU = math.pi * 2
local GRAVITY = 60

LauncherGooModel.SETTLED = 1.2 -- seconds after the landing from which the splat holds still until it sinks
LauncherGooModel.CORE_SECONDS = 0.12
LauncherGooModel.SPIT_SECONDS = 0.45
LauncherGooModel.DROPS = 16
LauncherGooModel.BODIES = 3
LauncherGooModel.GLINTS = 4

-- The splat's arms: { turn 0..1, reach as a share of the radius, width in studs }. Uneven on purpose.
LauncherGooModel.ARMS = table.freeze({
	{ 0.00, 0.88, 1.8 },
	{ 0.11, 0.70, 2.3 },
	{ 0.23, 0.84, 1.7 },
	{ 0.37, 0.74, 2.2 },
	{ 0.49, 0.90, 1.8 },
	{ 0.61, 0.68, 2.3 },
	{ 0.74, 0.85, 1.9 },
	{ 0.88, 0.72, 2.1 },
})
-- The loose drops 9 to 16 land between the arms: { turn, reach, width }.
local LOOSE = {
	{ 0.055, 0.82, 1.1 },
	{ 0.55, 0.80, 1.2 },
	{ 0.30, 0.88, 0.9 },
	{ 0.81, 0.87, 1.0 },
	{ 0.17, 0.90, 0.7 },
	{ 0.67, 0.89, 0.8 },
	{ 0.43, 0.84, 0.8 },
	{ 0.94, 0.85, 0.9 },
}

-- The puddle's pieces: { turn, distance from the middle, width, length (shares of the radius), height in studs, how
-- much higher it swells in the blast }.
local BODY = {
	{ 0.07, 0.10, 0.92, 1.12, 1.2, 0.5 },
	{ 0.42, 0.16, 0.86, 1.04, 1.25, 0.5 },
	{ 0.78, 0.09, 0.62, 0.78, 2.1, 1.7 },
}
-- The shine: { turn, distance from the middle (share of the radius), length, width }. 1 and 2 on the mound, 3 and 4 on arms.
local SHINE =
	{ { 0.62, 0.17, 1.9, 0.6 }, { 0.51, 0.19, 0.55, 0.45 }, { 0.74, 0.5, 1.0, 0.3 }, { 0.0, 0.55, 0.9, 0.28 } }
-- How steeply the lumps and the small drops leave, in degrees.
local LUMP_ANGLES = { 58, 35, 70, 22 }
local DROP_ANGLES = { 34, 52, 24, 74 }

local function blob(offset: Vector3, size: Vector3, along: Vector3, transparency: number?): Blob
	return { offset = offset, size = size, along = along, transparency = transparency or 0 }
end

local function around(turn: number): Vector3
	return Vector3.new(math.cos(turn * TAU), 0, math.sin(turn * TAU))
end

local function easeOut(k: number): number
	return 1 - (1 - k) ^ 3
end

-- How far the goo has spread, 0 to 1: a little past it and back, then the arms creep the last bit outward.
local function spread(t: number, motion: number): number
	local rest = math.min(t, LauncherGooModel.SETTLED)
	local over = math.exp(-9 * rest) * (1 - motion + motion * math.cos(10 * rest))
	return math.max(0, 1 - over) * (0.96 + 0.04 * rest / LauncherGooModel.SETTLED)
end

-- The goo's height, wobbling as it settles.
local function wobble(t: number, motion: number): number
	if t >= LauncherGooModel.SETTLED then
		return 1
	end
	local left = 1 - t / LauncherGooModel.SETTLED
	return 1 + 0.55 * motion * left * math.exp(-3 * t) * math.cos(15 * t)
end

-- A puddle blob as it sinks: `alpha` is the splat's 1 to 0.
local function sink(size: Vector3, alpha: number): Vector3
	local wide = 0.85 + 0.15 * alpha
	return Vector3.new(size.X * wide, size.Y * alpha, size.Z * wide)
end

-- The jelly in the air at flight fraction `t`: stretched along its path at the fast ends, jiggling, and tumbling over
-- once near the top so it lands right way up. Reduced Motion: upright, barely moving.
function LauncherGooModel.flight(payload: any, t: number, apex: number, motion: number): (CFrame, Vector3)
	local position = LauncherFxModel.arc(payload, t, apex)
	local line = payload.landing - payload.origin
	local flat = Vector3.new(line.X, 0, line.Z)
	local ahead = if flat.Magnitude > 0.01 then flat.Unit else Vector3.zAxis
	local cframe = CFrame.lookAt(position, position + ahead)
	if motion >= 1 then
		local pitch = math.atan2(line.Y + apex * 4 * (1 - 2 * t), flat.Magnitude)
		local k = math.clamp((t - 0.25) / 0.5, 0, 1)
		cframe *= CFrame.Angles(pitch - math.pi / 2 - math.pi * k * k * (3 - 2 * k), 0, 0)
	end
	local tall = 1 + motion * (0.3 * (1 - 2 * t) ^ 2 + 0.1 * math.sin(t * TAU * 4) * (1 - t))
	local wide = 1 / math.sqrt(tall)
	return cframe, Vector3.new(wide, tall, wide)
end

-- The white flash in the middle. Left out under Reduced Motion.
function LauncherGooModel.core(t: number, radius: number, motion: number): Blob?
	local k = t / LauncherGooModel.CORE_SECONDS
	if k < 0 or k >= 1 or motion < 1 then
		return nil
	end
	local wide = radius * (0.3 + 0.5 * easeOut(k))
	return blob(UP * wide * 0.25, Vector3.one * wide, Vector3.zAxis, k ^ 3)
end

-- The puddle: three overlapping pieces, off centre so its edge isn't a circle. One colour, so they read as one.
function LauncherGooModel.body(i: number, t: number, alpha: number, radius: number, motion: number): Blob
	local spec = BODY[i]
	local out = around(spec[1])
	local grown = radius * spread(t, motion)
	local swell = 1 + spec[6] * motion * math.exp(-((t - 0.13) / 0.1) ^ 2)
	local size = Vector3.new(spec[3] * grown, spec[5] * wobble(t, motion) * swell, spec[4] * grown)
	return blob(out * spec[2] * grown, sink(size, alpha), out)
end

-- An arm of the splat, running out from the middle over the floor, each at its own pace.
function LauncherGooModel.arm(i: number, t: number, alpha: number, radius: number, motion: number): Blob
	local spec = LauncherGooModel.ARMS[i]
	local along = around(spec[1])
	local k = math.clamp((t - 0.05) / (0.26 + 0.04 * ((i - 1) * 3 % 4)), 0, 1)
	local creep = 0.96 + 0.04 * math.min(t, LauncherGooModel.SETTLED) / LauncherGooModel.SETTLED
	local length = radius * spec[2] * (1 - (1 - k) ^ 2) * creep
	local size = Vector3.new(spec[3] * (0.6 + 0.4 * k), 0.95 * wobble(t, motion), length)
	return blob(along * length * 0.5, sink(size, alpha), along)
end

-- A lump of jelly: swelling on the blast, then through the air, then a round blob on the floor. 1 to 8 are the big ones
-- and land as the arms' round ends; 9 to 16 are small, leave first and land in the gaps.
function LauncherGooModel.drop(i: number, t: number, alpha: number, radius: number, motion: number): Blob
	t = math.min(t, LauncherGooModel.SETTLED)
	local big = i <= #LauncherGooModel.ARMS
	local spec = if big then LauncherGooModel.ARMS[i] else LOOSE[i - #LauncherGooModel.ARMS]
	local out = around(spec[1])
	local wide = if big then 1.7 + 0.25 * (i % 3) else spec[3]
	local rest = radius * spec[2] - (if big then 0.8 else 0)
	local leaves = if big then 0.1 + 0.02 * (i * 3 % 4) else 0.05
	local air = if big then 0.38 + 0.06 * (i * 3 % 4) else 0.5 + 0.07 * (i % 4)
	local since = t - leaves
	if since < air then
		local angle = math.rad((if big then LUMP_ANGLES else DROP_ANGLES)[(i - 1) % 4 + 1])
		local pushed = radius * (0.12 + 0.26 * easeOut(math.min(1, t / leaves)))
		local from, up = pushed * math.cos(angle), 0.7 + pushed * math.sin(angle) * 1.15
		since = math.max(since, 0)
		local rise = (GRAVITY * air * air / 2 - up) / air
		local velocity = out * (rest - from) / air + UP * (rise - GRAVITY * since)
		-- Fat and round on the blast; once free it thins and stretches along its path.
		local free = math.min(1, since / 0.07)
		local width = wide
			* (if big then 1.5 else 1)
			* math.min(1, 0.35 + t / 0.08)
			* (1 - (if big then 0.55 else 0.3) * free)
		local length = width * (1 + velocity.Magnitude * 0.1 * free)
		-- Held back so its outer end stays inside the ring.
		local level = velocity.Unit:Dot(out)
		local half = math.sqrt((length * level) ^ 2 + width * width * (1 - level * level)) / 2
		local place = out * math.min(from + (rest - from) * since / air, radius - half)
		local height = up + rise * since - GRAVITY * since * since / 2
		return blob(place + UP * height, Vector3.new(width, width, length), velocity.Unit)
	end
	since -= air
	local flat = 0.7 + 0.5 * (1 - math.exp(-14 * since))
	local size = Vector3.new(wide * flat, wide * 0.6 * wobble(since, motion), wide * flat)
	return blob(out * rest, sink(size, alpha), out)
end

-- The shine: soft white streaks lying on the mound and two arms, riding its height.
function LauncherGooModel.glint(i: number, t: number, alpha: number, radius: number, motion: number): Blob
	local grown = spread(t, motion)
	local spot = SHINE[i]
	local out = around(spot[1])
	local share = spot[2] / 0.33 -- of the mound's half width
	local tall = if i <= 2 then 1.05 * math.sqrt(1 - math.min(share, 1) ^ 2) else 0.47
	local size = Vector3.new(spot[4], 0.16, spot[3])
	-- The arms' shine waits until the arms are down.
	local shown = if i <= 2 then math.min(1, grown) else math.clamp((t - 0.5) / 0.15, 0, 1)
	return blob(
		out * radius * spot[2] * grown + UP * tall * wobble(t, motion) * alpha,
		size * shown * alpha,
		if i <= 2 then Vector3.new(-out.Z, 0, out.X) else out
	)
end

-- Six drops spat out with the jelly, `t` seconds after it left, `ahead` its first direction.
function LauncherGooModel.spit(i: number, t: number, ahead: Vector3): Blob?
	local k = t / LauncherGooModel.SPIT_SECONDS
	if k < 0 or k >= 1 then
		return nil
	end
	local out = around(i / 6 + 0.04 * (i % 3))
	local velocity = ahead * (13 + 3 * (i % 3)) + out * 7
	local now = velocity - UP * GRAVITY * 0.7 * t
	local width = (0.55 + 0.15 * (i % 3)) * (1 - k * k)
	local offset = velocity * t - UP * GRAVITY * 0.35 * t * t
	return blob(offset, Vector3.new(width, width, width * (1 + now.Magnitude * 0.05)), now.Unit)
end

-- Four drops trailing the jelly down its path; `offset` is a place in the world here.
function LauncherGooModel.drip(i: number, payload: any, t: number, apex: number): Blob?
	local behind = t - 0.035 * i
	if behind <= 0 or t >= 1 then
		return nil
	end
	local width = 1.15 - 0.22 * i
	local velocity = payload.landing - payload.origin + UP * apex * 4 * (1 - 2 * behind)
	local place = LauncherFxModel.arc(payload, behind, apex) - UP * 0.25 * i
	return blob(place, Vector3.new(width, width, width * 1.7), velocity.Unit)
end

return table.freeze(LauncherGooModel)
