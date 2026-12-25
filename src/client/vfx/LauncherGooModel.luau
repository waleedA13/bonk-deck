--!strict
-- The jelly's shapes and motion (#157), after the build prompt in vault Design/Bonk Deck Jelly Blast Build Prompt
-- (I-157). Pure: every piece is worked out from the seconds since the launch or the landing, so two clients draw the
-- same blast, a late client joins it half way, and nothing is simulated.
--   wind-up  the jelly is pressed down three times, harder each time
--   flight   it springs tall off the arm, turns over once and is upright again before it lands
--   0.00 s   the same jelly is squashed flat (0.03 s), swells back as the sheets fall (0.20 s) and stays as
--            the splat's mound
--   0.03 s   torn sheets shoot up round it, one much taller than the rest, and are gone by 0.36 s
--   0.12 s   heavy drops tear off, bridges of jelly stretching after them; five land as blobs round the splat
--   1.20 s   everything rests (SETTLED), then shrinks away over the splat's last half second
-- Sizes are studs for a ring of RADIUS; LauncherGoo scales them to the server's. Offsets are from the landing.
-- `calm` is Reduced Motion: the same jelly and splat, no tumble, no sheets, nothing in the air.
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
	{ 0.100, 12.6 }, -- wide enough by now for the tallest sheet to stand in
	{ 0.200, 13.2 },
	{ 0.350, 13.8 },
	{ 0.700, 13.4 },
	{ 0.820, 13.65 },
	{ 0.980, 13.47 },
	{ 1.200, 13.5 },
}
local CALM_PUDDLE = { { 0, 2 }, { 0.7, 13.5 } }

-- The torn sheets, uneven on purpose (evenly spaced ones look like a tulip): direction and extra turn in degrees, size,
-- the seconds it starts and stands tallest, and how far out it stands at the start, at its tallest and at the end.
local SHEETS = {
	{
		turn = -42,
		yaw = 0,
		size = Vector3.new(8.4, 9.4, 4.8),
		from = 0.033,
		peak = 0.125,
		r0 = 1.2,
		r1 = 2.2,
		r2 = 2.6,
	},
	{ turn = 62, yaw = 24, size = Vector3.new(5.8, 6.4, 3.4), from = 0.05, peak = 0.15, r0 = 1.4, r1 = 2.7, r2 = 3.2 },
	{ turn = 150, yaw = -20, size = Vector3.new(5, 4.4, 2.8), from = 0.067, peak = 0.16, r0 = 1.6, r1 = 3.1, r2 = 3.4 },
	{ turn = -135, yaw = 0, size = Vector3.new(4.4, 5.2, 2.6), from = 0.06, peak = 0.14, r0 = 1.6, r1 = 3.0, r2 = 3.2 },
}
-- How tall any sheet may still be: { seconds, studs }. They all come down on this, so nobody is hidden for long.
local FALL = { { 0.133, 9.4 }, { 0.167, 7.6 }, { 0.2, 5.8 }, { 0.25, 3 }, { 0.3, 1.4 }, { 0.36, 0 } }
local GONE = 0.36

-- The heavy drops: direction, the seconds it tears off and lands, where it starts, how high it gets, how far out it
-- lands, its share of the full size. The first DOLLOPS stay as blobs, the rest fall into the splat.
local DROPS = {
	{ turn = -64, from = 0.13, lands = 0.58, r0 = 5.0, start = 4.6, apex = 5.8, r1 = 6.45, share = 1 },
	{ turn = 66, from = 0.12, lands = 0.66, r0 = 4.4, start = 4.6, apex = 7.0, r1 = 5.8, share = 0.85 },
	{ turn = 146, from = 0.14, lands = 0.52, r0 = 4.4, start = 3.2, apex = 5.0, r1 = 6.85, share = 0.95 },
	{ turn = 8, from = 0.15, lands = 0.48, r0 = 3.2, start = 3.1, apex = 4.4, r1 = 6.15, share = 0.8 },
	{ turn = -132, from = 0.17, lands = 0.62, r0 = 4.2, start = 4.0, apex = 5.8, r1 = 6.6, share = 0.9 },
	{ turn = 30, from = 0.13, lands = 0.54, r0 = 2.6, start = 3.7, apex = 5.1, r1 = 4.5, share = 0.7 },
	{ turn = -95, from = 0.18, lands = 0.65, r0 = 2.2, start = 5.0, apex = 6.0, r1 = 4.1, share = 0.6 },
}
local WIDTH, STRETCH, FAST = 1.3, 0.55, 36 -- a drop is drawn out by up to STRETCH of its width at FAST studs a second
local LANDED = Vector3.new(1.9, 0.9, 1.5) -- half of its height is under the floor

LauncherGooModel.SHEETS = #SHEETS
LauncherGooModel.DROPS = #DROPS
LauncherGooModel.DOLLOPS = 5
LauncherGooModel.BRIDGES = 3 -- bridge i hangs between sheet i and drop i

-- What a camera `within` so many studs of the landing is shown, so a player in the ring can still aim: how tall the jelly
-- may stand, each sheet's share of its height on the camera's side, sideways and beyond the landing, which drops fly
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

-- Sheet `i`'s share of its height; `toward` points from the landing to the camera.
function LauncherGooModel.share(view: View, i: number, toward: Vector3): number
	local facingCamera = around(SHEETS[i].turn):Dot(toward)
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

-- Torn sheet `i`, at `share` of its height.
function LauncherGooModel.sheet(i: number, t: number, share: number): Blob?
	local spec = SHEETS[i]
	if t <= spec.from or t >= GONE or share <= 0 then
		return nil
	end
	local rise = easeOut(math.min((t - spec.from) / (spec.peak - spec.from), 1))
	local fall = math.max((t - spec.peak) / (GONE - spec.peak), 0)
	local tall = math.min(spec.size.Y * share * (0.05 + 0.95 * rise), keyed(FALL, t, 2))
	local wide = (0.25 + 0.75 * rise) * (1 - 0.5 * fall)
	local out = spec.r0 + (spec.r1 - spec.r0) * rise + (spec.r2 - spec.r1) * fall
	return {
		offset = around(spec.turn) * out + UP * tall / 2,
		size = Vector3.new(spec.size.X * wide, tall, spec.size.Z * wide),
		along = around(spec.turn + spec.yaw),
	}
end

-- Heavy drop `i`: through the air if `flies`, then a low blob on the floor.
function LauncherGooModel.drop(i: number, t: number, flies: boolean, calm: boolean): Blob?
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
		local height, climb -- and how fast it changes over the drop's own time
		if k < 0.32 then
			local left = 1 - k / 0.32
			height, climb = spec.apex - (spec.apex - spec.start) * left ^ 2, (spec.apex - spec.start) * 2 * left / 0.32
		else
			local down = (k - 0.32) / 0.68
			height, climb = spec.apex * (1 - down ^ 2), -spec.apex * 2 * down / 0.68
		end
		local velocity = (out * (spec.r1 - spec.r0) * 2 * (1 - k) + UP * climb) / (spec.lands - spec.from)
		local long = 1 + STRETCH * math.min(velocity.Magnitude / FAST, 1) ^ 2
		local grown = WIDTH * spec.share * math.min(0.4 + 4 * k, 1) -- small as it tears off
		return { offset = out * place + UP * height, size = Vector3.new(1, 1, long) * grown, along = velocity.Unit }
	end
	if i > LauncherGooModel.DOLLOPS then
		return nil
	end
	local since = t - spec.lands
	local flat = easeOut(math.min(since / 0.15, 1))
	local wobble = 1 + 0.25 * math.exp(-7 * since) * math.sin(22 * since)
	local fallen = Vector3.new(1, 1 + STRETCH, 1) * WIDTH -- as it came down, on end
	local size = if flies then fallen:Lerp(LANDED, flat) else LANDED * flat
	return { offset = out * spec.r1, size = size * Vector3.new(1, wobble, 1) * spec.share, along = out }
end

-- The stretching strand between sheet `i` and the drop it lost. It thins, then snaps back to the sheet. None to a sheet
-- the camera sees cut down, or to a drop that isn't shown.
function LauncherGooModel.bridge(i: number, t: number, share: number, flies: boolean): Blob?
	local sheet, drop = LauncherGooModel.sheet(i, t, share), LauncherGooModel.drop(i, t, flies, false)
	if sheet == nil or drop == nil or share < 0.85 or t > 0.18 then
		return nil
	end
	local from = sheet.offset + sheet.along * sheet.size.Z * 0.4 + UP * sheet.size.Y * 0.26 -- its lip
	local snap = math.max((t - 0.14) / 0.04, 0)
	local line = drop.offset:Lerp(from, snap) - from
	local length = math.min(line.Magnitude, 4.2)
	if length < 0.2 then
		return nil
	end
	local thin = 0.36 - 0.12 * math.clamp((t - 0.1) / 0.08, 0, 1) - 0.18 * snap
	return { offset = from + line.Unit * length / 2, size = Vector3.new(thin, thin, length), along = line.Unit }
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
