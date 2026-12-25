--!strict
-- The jelly's shapes and motion (#157), after the build prompt in vault Design/Bonk Deck Jelly Blast Build Prompt
-- (I-157). Pure: every piece is worked out from the seconds since the launch or the landing, so two clients draw the
-- same blast, a late client joins it half way, and nothing is simulated.
--   wind-up  the jelly is pressed down three times, harder each time
--   flight   it springs tall off the arm, turns over once and is upright again before it lands
--   0.00 s   the same jelly is squashed flat (0.03 s), swells back as the wave falls (0.20 s) and stays as
--            the splat's mound
--   0.03 s   one breaking wave tears up out of it, stands tallest at 0.12 s, tips its heavy lip over into the
--            puddle and is gone by 0.36 s
--   0.08 s   stretched drops of three sizes tear off; five land as blobs round the splat
--   1.20 s   everything rests (SETTLED), then shrinks away over the splat's last half second
-- Sizes are studs for a ring of RADIUS; LauncherGoo scales them to the server's. Offsets are from the landing.
-- `calm` is Reduced Motion: the same jelly and splat, no tumble, no wave, nothing in the air.
-- Spec: tests/unit/client/vfx/LauncherGooModel.spec.luau

local LauncherFxModel = require(script.Parent.LauncherFxModel)

local LauncherGooModel = {}

-- One piece: `size` is width, height and length, its length laid along `along`, `offset` its middle.
export type Blob = { offset: Vector3, size: Vector3, along: Vector3 }
-- What a camera at some distance is shown: see VIEWS.
export type View = {
	within: number,
	core: number,
	near: number,
	side: number,
	far: number,
	drops: number,
	spray: number,
	sparks: number,
	flash: number,
}

local UP = Vector3.yAxis
local TAU = math.pi * 2
local GRAVITY = 60
local keyed = LauncherFxModel.keyed

LauncherGooModel.RADIUS = 8
LauncherGooModel.REST = Vector3.new(3, 2, 3) -- the jelly's own size; the pose tables below are in studs of it
LauncherGooModel.SETTLED = 1.2 -- seconds after the landing from which the splat holds still until it shrinks
LauncherGooModel.SPIT_SECONDS = 0.45
local REST = LauncherGooModel.REST

-- { seconds, width, height, length, studs back from the landing, lean in degrees }
local WIND_UP = {
	{ 0.00, 3.00, 2.00, 3.00, 0.00, 0 },
	{ 0.10, 3.55, 1.43, 3.35, 0.06, 5 },
	{ 0.20, 2.88, 2.20, 2.88, 0.02, -4 },
	{ 0.29, 3.05, 1.94, 3.05, 0.00, 0 },
	{ 0.39, 3.95, 1.13, 3.75, 0.12, -7 },
	{ 0.50, 2.78, 2.34, 2.78, 0.04, 6 },
	{ 0.59, 3.10, 1.90, 3.10, 0.00, 0 },
	{ 0.73, 4.20, 0.98, 4.00, 0.18, 8 },
	{ 0.82, 3.35, 1.65, 3.20, 0.10, -4 },
	{ 0.95, 4.45, 0.88, 4.15, 0.22, 0 },
}
local CALM_WIND_UP = { { 0, 3, 2, 3, 0, 0 }, { 0.95, 3.65, 1.35, 3.65, 0, 0 } }
-- { seconds since it left, width, height, lean in degrees }, for a flight of FLIGHT_SECONDS
local FLIGHT_SECONDS = 1.5
local FLIGHT = {
	{ 0.000, 4.45, 0.88, 0 },
	{ 0.033, 2.45, 3.10, 0 },
	{ 0.050, 2.25, 3.55, 4 },
	{ 0.120, 2.65, 2.65, 2 },
	{ 0.220, 3.15, 1.82, -7 },
	{ 0.450, 2.85, 2.22, 10 },
	{ 0.750, 3.30, 1.68, -12 },
	{ 1.000, 2.90, 2.18, 8 },
	{ 1.250, 2.65, 2.65, -5 },
	{ 1.400, 2.55, 2.85, 0 },
	{ 1.450, 2.70, 2.48, 0 },
	{ 1.500, 3.00, 2.00, 0 },
}
local CALM_FLIGHT = { { 0, 3.65, 1.35, 0 }, { 0.1, 2.8, 2.3, 0 }, { 0.3, 3, 2, 0 } }
local TURN_SECONDS = 1.4

-- The jelly from the landing on: { seconds, width, height }.
local CORE = {
	{ 0.000, 3.00, 2.00 },
	{ 0.033, 5.20, 0.62 },
	{ 0.067, 5.60, 1.10 },
	{ 0.133, 6.60, 1.30 },
	{ 0.200, 7.40, 1.80 },
	{ 0.250, 7.25, 1.70 },
	{ 0.350, 6.70, 1.50 },
	{ 0.580, 6.35, 1.28 },
	{ 0.700, 6.30, 1.14 },
	{ 0.820, 6.70, 1.36 },
	{ 0.980, 6.25, 1.12 },
	{ 1.200, 6.40, 1.20 },
}
local CALM_CORE = { { 0, 3, 2 }, { 0.1, 4.5, 0.85 }, { 0.35, 5.5, 2.2 }, { 0.7, 6.4, 1.2 } }
-- The puddle: { seconds, width }.
local PUDDLE = {
	{ 0.000, 2.0 },
	{ 0.033, 4.8 },
	{ 0.100, 12.6 }, -- wide enough by now for the wave to stand in
	{ 0.200, 13.2 },
	{ 0.350, 13.8 },
	{ 0.700, 13.4 },
	{ 0.820, 13.65 },
	{ 0.980, 13.47 },
	{ 1.200, 13.5 },
}
local CALM_PUDDLE = { { 0, 2 }, { 0.7, 13.5 } }

-- The wave: { seconds, width, height, depth, how far its lip has tipped over in degrees }. It turns about its foot, so it
-- stretches up and back, rolls forward to the full wave, then folds over instead of only getting shorter.
local WAVE = {
	{ 0.033, 3.0, 0.5, 2.0, -14 },
	{ 0.050, 5.5, 3.8, 3.2, -14 },
	{ 0.085, 9.0, 8.0, 5.2, -9 },
	{ 0.120, 11.6, 9.4, 7.2, 0 }, -- the mesh's own size
	{ 0.160, 10.6, 8.4, 6.2, 14 },
	{ 0.200, 10.0, 6.8, 5.4, 31 },
	{ 0.240, 9.0, 5.9, 4.8, 57 },
	{ 0.280, 8.4, 5.8, 4.2, 74 },
	{ 0.320, 8.0, 5.6, 2.6, 81 },
	{ 0.360, 7.0, 4.6, 0.2, 84 },
}
local WAVE_TURN, WAVE_BACK = -42, 1.2 -- which way it breaks, and how far behind the landing its foot stands
LauncherGooModel.FOOT = Vector3.new(0, -0.5, 0.3) -- the back of its foot in the mesh's box, whose front is the curl

-- The heavy drops: direction, the seconds it tears off and lands, where it starts, how high it gets, how far out it
-- lands, its share of the full size (three sizes, in uneven groups). None flies across the wave's face. The first DOLLOPS
-- stay as blobs, the rest fall into the splat. A phone gets the first ones only.
local DROPS = {
	{ turn = 55, from = 0.085, lands = 0.50, r0 = 2.6, start = 8.4, apex = 10.6, r1 = 6.3, share = 1 },
	{ turn = 150, from = 0.100, lands = 0.46, r0 = 2.2, start = 5.0, apex = 9.4, r1 = 6.6, share = 1 },
	{ turn = -120, from = 0.130, lands = 0.42, r0 = 2.5, start = 4.0, apex = 7.6, r1 = 6.8, share = 0.7 },
	{ turn = 20, from = 0.145, lands = 0.42, r0 = 3.0, start = 4.0, apex = 6.6, r1 = 6.6, share = 0.7 },
	{ turn = -170, from = 0.150, lands = 0.40, r0 = 2.4, start = 4.5, apex = 7.0, r1 = 5.6, share = 0.7 },
	{ turn = -95, from = 0.140, lands = 0.52, r0 = 3.0, start = 6.5, apex = 9.8, r1 = 5.0, share = 1 },
	{ turn = 75, from = 0.130, lands = 0.33, r0 = 3.2, start = 2.5, apex = 4.6, r1 = 6.9, share = 0.48 },
	{ turn = 125, from = 0.110, lands = 0.32, r0 = 3.0, start = 2.5, apex = 4.8, r1 = 6.8, share = 0.48 },
	{ turn = -145, from = 0.120, lands = 0.30, r0 = 3.4, start = 2.0, apex = 3.6, r1 = 7.0, share = 0.48 },
	{ turn = 100, from = 0.160, lands = 0.42, r0 = 2.4, start = 5.0, apex = 8.0, r1 = 5.0, share = 0.7 },
	{ turn = 38, from = 0.170, lands = 0.35, r0 = 3.0, start = 3.4, apex = 5.4, r1 = 5.2, share = 0.48 },
	{ turn = -110, from = 0.180, lands = 0.36, r0 = 3.4, start = 3.0, apex = 4.6, r1 = 6.9, share = 0.48 },
}
local WIDTH, LONG, STRETCH, FAST = 1.1, 1.4, 0.75, 40 -- a drop is LONG times its width, and up to STRETCH more at FAST studs/s
local LANDED = Vector3.new(1.9, 0.9, 1.5) -- half of its height is under the floor

LauncherGooModel.DROPS = #DROPS
LauncherGooModel.DOLLOPS = 5

-- What a camera `within` so many studs of the landing is shown, so a player in the ring can still aim: how tall the jelly
-- may stand, the wave's share of its size if it breaks towards the camera, sideways or away from it, which drops fly
-- (up to this facing, see `flies`), and the most spray, sparks and flash.
local FREE = math.huge
local VIEWS: { View } = {
	{ within = 3, core = 0.9, near = 0, side = 0, far = 0, drops = -2, spray = 0, sparks = 0, flash = 0 },
	{ within = 8, core = 1.35, near = 0, side = 0.25, far = 0.5, drops = -0.25, spray = 2, sparks = 0, flash = 0 },
	{ within = 12, core = FREE, near = 0, side = 0.6, far = 0.85, drops = 0.25, spray = 3, sparks = 1, flash = 0 },
	{ within = 16, core = FREE, near = 0.35, side = 0.85, far = 1, drops = 2, spray = 4, sparks = 2, flash = 1 },
	{ within = math.huge, core = FREE, near = 1, side = 1, far = 1, drops = 2, spray = 99, sparks = 99, flash = 1 },
}

local function around(degrees: number): Vector3
	return Vector3.new(math.sin(math.rad(degrees)), 0, math.cos(math.rad(degrees)))
end

local function easeOut(k: number): number
	return 1 - (1 - k) ^ 3
end

-- Level, looking from the launcher to the landing.
local function facing(payload: any): CFrame
	local line = payload.landing - payload.origin
	local flat = Vector3.new(line.X, 0, line.Z)
	return CFrame.lookAt(Vector3.zero, if flat.Magnitude > 0.01 then flat else Vector3.zAxis)
end

-- The jelly on the arm at `k` (0 to 1) of the wind-up, from its resting place and size. Its lowest point stays put.
function LauncherGooModel.windUp(payload: any, k: number, rest: CFrame, size: Vector3, calm: boolean): (CFrame, Vector3)
	local keys = if calm then CALM_WIND_UP else WIND_UP
	local function at(column: number): number
		return keyed(keys, k, column, true)
	end
	local now = size * Vector3.new(at(2), at(3), at(4)) / REST
	local ahead = facing(payload).LookVector
	local lean = math.rad(at(6))
	local leaned = CFrame.fromAxisAngle(ahead, lean) * rest.Rotation
	local tall = math.abs(leaned.RightVector.Y) * now.X
		+ math.abs(leaned.UpVector.Y) * now.Y
		+ math.abs(leaned.LookVector.Y) * now.Z
	return leaned + rest.Position + UP * (tall - size.Y) / 2 - ahead * at(5), now
end

-- The jelly in the air at flight fraction `t`: its place and turn, and its size as a share of its own. Its base follows
-- the arc, so it lands on the floor and not in it.
function LauncherGooModel.flight(payload: any, t: number, apex: number, calm: boolean): (CFrame, Vector3)
	local keys = if calm then CALM_FLIGHT else FLIGHT
	local since = t * FLIGHT_SECONDS
	local wide, tall = keyed(keys, since, 2, true), keyed(keys, since, 3, true)
	local cframe = facing(payload) + LauncherFxModel.arc(payload, t, apex) + UP * tall / 2
	if not calm then
		local k = math.min(since / TURN_SECONDS, 1)
		cframe *= CFrame.Angles(-TAU * k * k * (3 - 2 * k), 0, math.rad(keyed(keys, since, 4, true)))
	end
	return cframe, Vector3.new(wide, tall, wide) / REST
end

-- What a camera `distance` studs from the landing is shown.
function LauncherGooModel.view(distance: number): View
	for _, view in VIEWS do
		if distance < view.within then
			return view
		end
	end
	return VIEWS[#VIEWS]
end

-- The wave's share of its size; `toward` points from the landing to the camera.
function LauncherGooModel.share(view: View, toward: Vector3): number
	local facingCamera = around(WAVE_TURN):Dot(toward)
	return if facingCamera > 0.25 then view.near elseif facingCamera < -0.25 then view.far else view.side
end

-- Whether drop `i` is shown in the air. If not, its blob grows out of the floor instead.
function LauncherGooModel.flies(view: View, i: number, toward: Vector3): boolean
	return around(DROPS[i].turn):Dot(toward) <= view.drops
end

-- How many particles the landing throws: at most the device's `most` and what the camera's `view` allows.
function LauncherGooModel.burst(most: LauncherFxModel.Counts, view: View, calm: boolean): { [string]: number }
	return if calm
		then {}
		else {
			Splat = math.min(most.spray, view.spray),
			Spark = math.min(most.sparks, view.sparks),
			Flash = view.flash,
		}
end

-- The jelly itself from the landing on: squashed, jumping up, then the mound in the splat.
function LauncherGooModel.core(t: number, view: View, calm: boolean): Blob
	local keys = if calm then CALM_CORE else CORE
	local wide, tall = keyed(keys, t, 2), math.min(keyed(keys, t, 3), view.core)
	local bottom = 0.16 * math.clamp((t - 0.033) / 0.167, 0, 1) -- the puddle runs in under it
	return { offset = UP * (bottom + tall / 2), size = Vector3.new(wide, tall, wide), along = Vector3.zAxis }
end

-- The wave, at `share` of its height and depth.
function LauncherGooModel.wave(t: number, share: number): Blob?
	if t <= WAVE[1][1] or t >= WAVE[#WAVE][1] or share <= 0 then
		return nil
	end
	local size = Vector3.new(keyed(WAVE, t, 2), keyed(WAVE, t, 3) * share, keyed(WAVE, t, 4) * share)
	local ahead, tip = around(WAVE_TURN), math.rad(keyed(WAVE, t, 5))
	local along = ahead * math.cos(tip) - UP * math.sin(tip)
	local axes = CFrame.lookAt(Vector3.zero, along)
	return {
		offset = -ahead * WAVE_BACK - axes:VectorToWorldSpace(LauncherGooModel.FOOT * size),
		size = size,
		along = along,
	}
end

-- Heavy drop `i`: through the air if `flies`, then a low blob on the floor. It tears off as high as the wave's `share` is.
function LauncherGooModel.drop(i: number, t: number, flies: boolean, calm: boolean, share: number): Blob?
	t = math.min(t, LauncherGooModel.SETTLED)
	local spec = DROPS[i]
	local out = around(spec.turn)
	local k = (t - spec.from) / (spec.lands - spec.from)
	flies = flies and not calm
	if k < 1 then
		if not flies or k < 0 then
			return nil
		end
		local place = spec.r0 + (spec.r1 - spec.r0) * (1 - (1 - k) ^ 2)
		local start = math.max(spec.start * share, 1) -- without a wave: out of the mound
		local height, climb -- and how fast it changes over the drop's own time
		if k < 0.32 then
			local left = 1 - k / 0.32
			height, climb = spec.apex - (spec.apex - start) * left ^ 2, (spec.apex - start) * 2 * left / 0.32
		else
			local down = (k - 0.32) / 0.68
			height, climb = spec.apex * (1 - down ^ 2), -spec.apex * 2 * down / 0.68
		end
		local velocity = (out * (spec.r1 - spec.r0) * 2 * (1 - k) + UP * climb) / (spec.lands - spec.from)
		local long = LONG + STRETCH * math.min(velocity.Magnitude / FAST, 1) ^ 2
		local grown = WIDTH * spec.share * math.min(0.4 + 4 * k, 1) -- small as it tears off
		return { offset = out * place + UP * height, size = Vector3.new(1, 1, long) * grown, along = velocity.Unit }
	end
	if i > LauncherGooModel.DOLLOPS then
		return nil
	end
	local since = t - spec.lands
	local flat = easeOut(math.min(since / 0.15, 1))
	local wobble = 1 + 0.25 * math.exp(-7 * since) * math.sin(22 * since)
	local fallen = Vector3.new(1.3, 0.5, 1.3) * WIDTH -- hits flat, then swells: it fell more than its length in a frame
	local size = if flies then fallen:Lerp(LANDED, flat) else LANDED * flat
	return { offset = out * spec.r1, size = size * Vector3.new(1, wobble, 1) * spec.share, along = out }
end

function LauncherGooModel.puddle(t: number, calm: boolean): Blob
	local wide = keyed(if calm then CALM_PUDDLE else PUDDLE, t, 2)
	local tall = 0.5 * math.min(wide / 11, 1)
	return { offset = UP * (0.015 + tall / 2), size = Vector3.new(wide, tall, wide), along = Vector3.zAxis }
end

-- The whole splat's scale over its last half second; `alpha` runs 1 to 0.
function LauncherGooModel.shrink(alpha: number): number
	return 1 - (1 - alpha) ^ 2
end

-- Drops spat out with the jelly, `t` seconds after it left, `ahead` its first direction.
function LauncherGooModel.spit(i: number, t: number, ahead: Vector3): Blob?
	local k = t / LauncherGooModel.SPIT_SECONDS
	if k < 0 or k >= 1 then
		return nil
	end
	local velocity = ahead * (13 + 3 * (i % 3)) + around(100 * i) * 7
	local now = velocity - UP * GRAVITY * 0.7 * t
	local width = (0.55 + 0.15 * (i % 3)) * (1 - k * k)
	local offset = velocity * t - UP * GRAVITY * 0.35 * t * t
	return { offset = offset, size = Vector3.new(width, width, width * (1 + now.Magnitude * 0.05)), along = now.Unit }
end

-- Drops trailing the jelly down its path; `offset` is a place in the world here.
function LauncherGooModel.drip(i: number, payload: any, t: number, apex: number): Blob?
	local behind = t - 0.035 * i
	if behind <= 0 or t >= 1 then
		return nil
	end
	local width = 1.15 - 0.22 * i
	local velocity = payload.landing - payload.origin + UP * apex * 4 * (1 - 2 * behind)
	local place = LauncherFxModel.arc(payload, behind, apex) - UP * 0.25 * i
	return { offset = place, size = Vector3.new(width, width, width * 1.7), along = velocity.Unit }
end

return table.freeze(LauncherGooModel)
