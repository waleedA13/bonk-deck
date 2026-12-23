--!strict
-- The Backyard pieces' rules (#101), pure: no instances, no clock. Time is server time, passed in.
--   Trampoline: whoever stands on the mat dips for DipSeconds, then flies. The same body can go again once the
--   server has seen it fly, and no sooner than RebounceSeconds after take-off (or after LOST_SECONDS: a lost push).
--   Sprinkler: a burst every EverySeconds, the first FirstBurstSeconds into the round, each with a WarnSeconds warning.
--   Gnome turret: someone on the plate makes it lock onto the nearest body it can see (never them), warn for
--   WarnSeconds, then spray a wedge once. The direction never follows anyone after the lock.
-- Numbers: Config.Trampoline, Config.Sprinkler, Config.GnomeTurret (approved on #101).
-- Spec: tests/unit/server/Interactives/BackyardRules.spec.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local LauncherRules = require(script.Parent.LauncherRules)

local T, S, G = Config.Trampoline, Config.Sprinkler, Config.GnomeTurret
local STAND = Config.Push.StandHeight
-- A root this far off its standing height still counts as standing: hip heights differ between skins, and the mat
-- sinks. Under half a normal jump, so jumping over a mat doesn't set it off.
local STAND_SLACK = 1.5
-- A thrown body the server never saw fly may try again this long after take-off: its push got lost.
local LOST_SECONDS = 2
-- Studs over standing that only a throw (Rise, 14) reaches, not a plain jump (7.2). Jump cards can reach it too, which
-- only matters for a hop during the dip at a very high ping.
local FLOWN_HEIGHT = 9
local HALF_WEDGE = math.cos(math.rad(G.WedgeDegrees / 2))

type Body = LauncherRules.Body

export type Mat = { thrown: { [number]: { launchesAt: number, left: boolean } } } -- the last bounce, by body id
export type Timer = { burstsAt: number, warned: boolean }
export type Shot = { stepper: number, direction: Vector3, steppedAt: number, spraysAt: number, readyAt: number }
export type Gnome = { readyAt: number, pending: Shot? }

local BackyardRules = {}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Trampoline -------------------------------------------------------------------------------------------------------

function BackyardRules.newMat(): Mat
	return { thrown = {} }
end

-- Is a root at `position` standing on the mat whose top centre is `mat`?
function BackyardRules.onMat(mat: Vector3, position: Vector3): boolean
	local height = position.Y - mat.Y
	return flat(position - mat).Magnitude <= T.PadRadius and math.abs(height - STAND) <= STAND_SLACK
end

-- `id` is on the mat at `t`: when it flies, or nil while its last bounce still counts. At a high ping the server
-- sees a thrown body on the mat until well after RebounceSeconds (measured at 0.3 s each way), so time alone would
-- throw it again from wherever it landed.
function BackyardRules.bounce(mat: Mat, id: number, t: number): number?
	local last = mat.thrown[id]
	if last and t < last.launchesAt + (if last.left then T.RebounceSeconds else LOST_SECONDS) then
		return nil
	end
	local launchesAt = t + T.DipSeconds
	mat.thrown[id] = { launchesAt = launchesAt, left = false }
	return launchesAt
end

-- Where the server sees `id` at `t`. Only a body FLOWN_HEIGHT up after take-off has flown: stepping off the edge or
-- hopping during the dip says nothing about the throw still to come.
function BackyardRules.watch(mat: Mat, top: Vector3, id: number, position: Vector3, t: number)
	local last = mat.thrown[id]
	if last and t >= last.launchesAt and position.Y - top.Y > STAND + FLOWN_HEIGHT then
		last.left = true
	end
end

-- Sprinkler --------------------------------------------------------------------------------------------------------

function BackyardRules.newTimer(roundStart: number): Timer
	return { burstsAt = roundStart + S.FirstBurstSeconds, warned = false }
end

-- What is due at `t`: "Warn" once per burst, then "Burst", which moves `burstsAt` on to the next one.
function BackyardRules.tick(timer: Timer, t: number): ("Warn" | "Burst")?
	if not timer.warned and t >= timer.burstsAt - S.WarnSeconds then
		timer.warned = true
		return "Warn"
	elseif timer.warned and t >= timer.burstsAt then
		timer.warned = false
		timer.burstsAt += S.EverySeconds
		return "Burst"
	end
	return nil
end

-- Does the water reach a root at `position`? Inside the ring, and not above where the hop itself peaks, so nobody
-- is knocked off the top of tall cover.
function BackyardRules.inSpray(centre: Vector3, position: Vector3): boolean
	return flat(position - centre).Magnitude <= S.Radius and position.Y - centre.Y <= STAND + S.Rise
end

-- Straight away from the middle; any fixed way from dead centre.
function BackyardRules.outward(centre: Vector3, position: Vector3): Vector3
	local away = flat(position - centre)
	return if away.Magnitude > 0.1 then away.Unit else Vector3.xAxis
end

-- Gnome turret -----------------------------------------------------------------------------------------------------

function BackyardRules.newGnome(roundStart: number): Gnome
	return { readyAt = roundStart + G.ArmDelaySeconds, pending = nil }
end

function BackyardRules.gnomeReady(gnome: Gnome, t: number): boolean
	return gnome.pending == nil and t >= gnome.readyAt
end

-- The way from the gnome to the nearest body in range that `sees` can see, never `stepper`; the lowest id on a tie.
-- nil: nobody, so the plate keeps its shot.
function BackyardRules.aim(gnome: Vector3, stepper: number, bodies: { Body }, sees: (Vector3) -> boolean): Vector3?
	local inRange: { { body: Body, distance: number } } = {}
	for _, body in bodies do
		local distance = flat(body.position - gnome).Magnitude
		if body.id ~= stepper and distance <= G.Range and distance > 0.1 then
			table.insert(inRange, { body = body, distance = distance })
		end
	end
	table.sort(inRange, function(a, b)
		return if a.distance == b.distance then a.body.id < b.body.id else a.distance < b.distance
	end)
	for _, candidate in inRange do -- nearest first, so most looks need one sight check
		if sees(candidate.body.position) then
			return flat(candidate.body.position - gnome).Unit
		end
	end
	return nil
end

-- `stepper` set the gnome off at `t`, locked on `direction`. The caller checks `gnomeReady` first.
function BackyardRules.trigger(gnome: Gnome, t: number, stepper: number, direction: Vector3): Shot
	local spraysAt = t + G.WarnSeconds
	local shot: Shot = {
		stepper = stepper,
		direction = direction,
		steppedAt = t,
		spraysAt = spraysAt,
		readyAt = spraysAt + G.CooldownSeconds,
	}
	gnome.readyAt = shot.readyAt
	gnome.pending = shot
	return shot
end

-- The pending shot once its warning is over, one time only.
function BackyardRules.spray(gnome: Gnome, t: number): Shot?
	local shot = gnome.pending
	if shot and t >= shot.spraysAt then
		gnome.pending = nil
		return shot
	end
	return nil
end

function BackyardRules.inWedge(gnome: Vector3, direction: Vector3, position: Vector3): boolean
	local to = flat(position - gnome)
	local distance = to.Magnitude
	return distance <= G.Range and distance > 0.1 and to.Unit:Dot(direction) >= HALF_WEDGE
end

return table.freeze(BackyardRules)
