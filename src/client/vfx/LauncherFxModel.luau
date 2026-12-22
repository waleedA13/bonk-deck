--!strict
-- Food launcher picture math (#157). Pure: no services, no instances. Every answer comes from the server's times
-- (`LauncherFiredPayload`, the `ReadyAt` attribute) and the caller's server clock, so a client at 150 ms of ping
-- still fills the ring and lands the jelly in step with the server's hit. Nothing here decides a hit.
-- Spec: tests/unit/client/vfx/LauncherFxModel.spec.luau

local VfxBudget = require(script.Parent.VfxBudget)

local LauncherFxModel = {}

LauncherFxModel.FADE_SECONDS = 0.5 -- the splat fades over its last half second
LauncherFxModel.REDUCED_MOTION = 0.25 -- shake and pulse scale under GuiService.ReducedMotionEnabled
-- Counts at full quality; nothing else in a launch emits. The solid drops count too, though they aren't particles.
-- Touch (quality 0.6): 6 + 7 + 5 + 10 + 1 = 29, under Config.FoodLauncher.MaxPhoneParticles (30). The spec checks it.
LauncherFxModel.PUFF_PARTICLES = 10 -- at the launcher when the jelly leaves
LauncherFxModel.SPLAT_PARTICLES = 12 -- fine spray at the landing
LauncherFxModel.SPARK_PARTICLES = 9 -- streaks at the landing
LauncherFxModel.DROPS = 16 -- LauncherGoo's flying lumps
LauncherFxModel.FLASH_PARTICLES = 1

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

-- The arm's crank, 0 at `steppedAt` to 1 at `firesAt`.
function LauncherFxModel.windUp(payload: any, now: number): number
	return fraction(payload.steppedAt, payload.firesAt, now)
end

-- The landing ring's fill, 0 at `steppedAt` to 1 at `landsAt`: full exactly when the server hits.
function LauncherFxModel.ringFill(payload: any, now: number): number
	return fraction(payload.steppedAt, payload.landsAt, now)
end

-- The jelly's flight, 0 at `firesAt` to 1 at `landsAt` (also the shadow's growth).
function LauncherFxModel.flight(payload: any, now: number): number
	return fraction(payload.firesAt, payload.landsAt, now)
end

-- The jelly's place at flight fraction `t`: the straight line with a parabola `apex` studs high on top.
function LauncherFxModel.arc(payload: any, t: number, apex: number): Vector3
	return payload.origin:Lerp(payload.landing, t) + Vector3.new(0, apex * 4 * t * (1 - t), 0)
end

-- The floor splat's opacity: 1 from `landsAt`, fading over the last FADE_SECONDS of `splatSeconds`.
function LauncherFxModel.splatAlpha(payload: any, now: number, splatSeconds: number): number
	local left = payload.landsAt + splatSeconds - now
	if now < payload.landsAt or left <= 0 then
		return 0
	end
	return math.min(1, left / LauncherFxModel.FADE_SECONDS)
end

-- Scale for the wind-up shake and the ready pulse.
function LauncherFxModel.motion(reducedMotion: boolean): number
	return if reducedMotion then LauncherFxModel.REDUCED_MOTION else 1
end

-- Volume scale for a launcher sound heard `distance` studs away: full close by, quiet across the hall, never
-- silent (the sounds are 2D, like the hit sounds).
function LauncherFxModel.loudness(distance: number): number
	return math.clamp(1 - (distance - 30) / 90 * 0.7, 0.3, 1)
end

-- The launch puff's, the splat's spray and sparks, and the solid drops' counts for this device.
function LauncherFxModel.particles(touch: boolean): (number, number, number, number)
	local detail = VfxBudget.quality(touch)
	return VfxBudget.count(LauncherFxModel.PUFF_PARTICLES, detail),
		VfxBudget.count(LauncherFxModel.SPLAT_PARTICLES, detail),
		VfxBudget.count(LauncherFxModel.SPARK_PARTICLES, detail),
		VfxBudget.count(LauncherFxModel.DROPS, detail)
end

return table.freeze(LauncherFxModel)
