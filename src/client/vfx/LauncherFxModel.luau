--!strict
-- Food launcher picture math (#157). Pure: no services, no instances. Every answer comes from the server's times
-- (`LauncherFiredPayload`, the `ReadyAt` attribute) and the caller's server clock, so a client at 150 ms of ping
-- still fills the ring and lands the jelly in step with the server's hit. Nothing here decides a hit.
-- Spec: tests/unit/client/vfx/LauncherFxModel.spec.luau

local LauncherFxModel = {}

LauncherFxModel.FADE_SECONDS = 0.5 -- the splat goes over its last half second
LauncherFxModel.REDUCED_MOTION = 0.25 -- the ready pulse's scale under GuiService.ReducedMotionEnabled
-- Everything one launch may have flying or bursting, solid pieces too though they aren't particles; add one each for
-- the jelly, the puddle and the flash. The spec holds the phone's total under Config.FoodLauncher.MaxPhoneParticles (30).
export type Counts = { sheets: number, bridges: number, drops: number, spray: number, sparks: number }
local PHONE: Counts = { sheets = 3, bridges = 2, drops = 5, spray = 6, sparks = 3 }
local FULL: Counts = { sheets = 4, bridges = 3, drops = 7, spray = 12, sparks = 6 }

-- The shadow's share of the ring's diameter by how full the ring is: slow, then rushing up as the jelly comes down.
local SHADOW = {
	{ 0.00, 0.025 },
	{ 0.20, 0.036 },
	{ 0.40, 0.053 },
	{ 0.60, 0.072 },
	{ 0.80, 0.103 },
	{ 0.88, 0.131 },
	{ 0.94, 0.178 },
	{ 0.98, 0.228 },
	{ 1.00, 0.288 },
}

export type Plate = "Off" | "Ready" | "Cooling"
export type Phase = "WindUp" | "Flight" | "Splat" | "Done"

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function finiteVector(v: any): boolean
	return typeof(v) == "Vector3" and finite(v.X) and finite(v.Y) and finite(v.Z)
end

local function fraction(from: number, to: number, now: number): number
	return math.clamp((now - from) / (to - from), 0, 1)
end

-- Whether `payload` is a Types.LauncherFiredPayload this module can draw (times in order, a real ring).
function LauncherFxModel.valid(payload: any): boolean
	if type(payload) ~= "table" or type(payload.launcherId) ~= "string" then
		return false
	end
	if not (finiteVector(payload.origin) and finiteVector(payload.landing)) then
		return false
	end
	if not (finite(payload.radius) and payload.radius > 0) then
		return false
	end
	if not (finite(payload.steppedAt) and finite(payload.firesAt) and finite(payload.landsAt)) then
		return false
	end
	return payload.steppedAt < payload.firesAt and payload.firesAt < payload.landsAt
end

-- The plate's state from the launcher's `ReadyAt` attribute (server time; 0 or missing while switched off).
function LauncherFxModel.plate(readyAt: any, now: number): Plate
	if not finite(readyAt) or readyAt <= 0 then
		return "Off"
	end
	return if now >= readyAt then "Ready" else "Cooling"
end

-- How far the next jelly has risen, 0..1: the cooldown meter.
function LauncherFxModel.meter(readyAt: number, now: number, cooldownSeconds: number): number
	if cooldownSeconds <= 0 then
		return 0
	end
	return math.clamp(1 - (readyAt - now) / cooldownSeconds, 0, 1)
end

function LauncherFxModel.phase(payload: any, now: number, splatSeconds: number): Phase
	if now < payload.firesAt then
		return "WindUp"
	elseif now < payload.landsAt then
		return "Flight"
	elseif now < payload.landsAt + splatSeconds then
		return "Splat"
	end
	return "Done"
end

-- Reads a table of { x, value, value, ... } rows at `x`: straight from row to row, or eased out of and into each one if
-- `smooth`; the first and last rows hold outside it.
function LauncherFxModel.keyed(keys: { { number } }, x: number, column: number, smooth: boolean?): number
	local last = keys[1]
	if x <= last[1] then
		return last[column]
	end
	for _, key in keys do
		if x < key[1] then
			local k = (x - last[1]) / (key[1] - last[1])
			if smooth then
				k = k * k * (3 - 2 * k)
			end
			return last[column] + (key[column] - last[column]) * k
		end
		last = key
	end
	return last[column]
end

-- The arm's crank, 0 at `steppedAt` to 1 at `firesAt`.
function LauncherFxModel.windUp(payload: any, now: number): number
	return fraction(payload.steppedAt, payload.firesAt, now)
end

-- The landing ring's fill, 0 at `steppedAt` to 1 at `landsAt`: full exactly when the server hits.
function LauncherFxModel.ringFill(payload: any, now: number): number
	return fraction(payload.steppedAt, payload.landsAt, now)
end

-- The falling jelly's shadow as a share of the ring's diameter, by the ring's fill.
function LauncherFxModel.shadow(fill: number): number
	return LauncherFxModel.keyed(SHADOW, fill, 2)
end

-- The jelly's flight, 0 at `firesAt` to 1 at `landsAt`.
function LauncherFxModel.flight(payload: any, now: number): number
	return fraction(payload.firesAt, payload.landsAt, now)
end

-- The jelly's place at flight fraction `t`: the straight line with a parabola `apex` studs high on top.
function LauncherFxModel.arc(payload: any, t: number, apex: number): Vector3
	return payload.origin:Lerp(payload.landing, t) + Vector3.new(0, apex * 4 * t * (1 - t), 0)
end

-- How much of the splat is left: 1 from `landsAt`, down to 0 over the last FADE_SECONDS of `splatSeconds`.
function LauncherFxModel.splatAlpha(payload: any, now: number, splatSeconds: number): number
	local left = payload.landsAt + splatSeconds - now
	if now < payload.landsAt or left <= 0 then
		return 0
	end
	return math.min(1, left / LauncherFxModel.FADE_SECONDS)
end

-- Scale for the ready pulse.
function LauncherFxModel.motion(reducedMotion: boolean): number
	return if reducedMotion then LauncherFxModel.REDUCED_MOTION else 1
end

-- Volume scale for a launcher sound heard `distance` studs away: full close by, quiet across the hall, never
-- silent (the sounds are 2D, like the hit sounds).
function LauncherFxModel.loudness(distance: number): number
	return math.clamp(1 - (distance - 30) / 90 * 0.7, 0.3, 1)
end

function LauncherFxModel.counts(touch: boolean): Counts
	return if touch then PHONE else FULL
end

return table.freeze(LauncherFxModel)
