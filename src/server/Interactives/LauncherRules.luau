--!strict
-- A food launcher's rules (#84), pure: no instances, no clock. Time is server time, passed in.
--   A plate works ArmDelaySeconds after the round starts. Whoever stands on it (nearest its centre) starts a launch:
--   WindUpSeconds of wind-up, FlightSeconds of flight, then everyone inside the ring (HitRadius round the landing
--   point on the floor plane, height ignored) takes the hit. The plate works again CooldownSeconds after the launch.
--   The knockout goes to whoever stepped on the plate, never to the victim themself.
-- Numbers: Config.FoodLauncher. Spec: tests/unit/server/Interactives/LauncherRules.spec.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local C = Config.FoodLauncher

-- A root below the plate by more than this is under the floor (falling), not on the plate.
local BELOW_PLATE = 1

export type Body = { id: number, position: Vector3, model: Model? } -- `model`: only BackyardService reads it, to push a bot

export type Launch = {
	stepper: number,
	steppedAt: number,
	firesAt: number,
	landsAt: number,
	readyAt: number,
}

export type State = {
	readyAt: number, -- the plate works from here, once no launch is pending
	pending: Launch?, -- wound up or in the air, until its landing is collected
}

export type TargetProblem = "NearSpawn" | "OffGuide"

local LauncherRules = {}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function flatDistance(a: Vector3, b: Vector3): number
	return flat(a - b).Magnitude
end

-- A launcher at the start of a round that started at `roundStart`.
function LauncherRules.new(roundStart: number): State
	return { readyAt = roundStart + C.ArmDelaySeconds, pending = nil }
end

function LauncherRules.ready(state: State, t: number): boolean
	return state.pending == nil and t >= state.readyAt
end

-- `stepper` stood on the plate at `t`. The caller checks `ready` first.
function LauncherRules.trigger(state: State, t: number, stepper: number): Launch
	local firesAt = t + C.WindUpSeconds
	local launch: Launch = {
		stepper = stepper,
		steppedAt = t,
		firesAt = firesAt,
		landsAt = firesAt + C.FlightSeconds,
		readyAt = firesAt + C.CooldownSeconds,
	}
	state.readyAt = launch.readyAt
	state.pending = launch
	return launch
end

-- The pending launch if it has landed by `t`, once; nil otherwise.
function LauncherRules.landing(state: State, t: number): Launch?
	local launch = state.pending
	if launch and t >= launch.landsAt then
		state.pending = nil
		return launch
	end
	return nil
end

-- Drops a launch still winding up or in the air (the round ended).
function LauncherRules.cancel(state: State)
	state.pending = nil
end

-- Is a root at `position` standing on the plate centred at `plate`?
function LauncherRules.onPlate(plate: Vector3, position: Vector3): boolean
	local height = position.Y - plate.Y
	return flatDistance(position, plate) <= C.PlateRadius and height <= C.PlateMaxHeight and height >= -BELOW_PLATE
end

-- Who is on the plate: the body nearest its centre, the lowest id on a tie; nil when nobody is.
function LauncherRules.stepperOn(plate: Vector3, bodies: { Body }): number?
	local best: number? = nil
	local bestDistance = math.huge
	for _, b in bodies do
		if LauncherRules.onPlate(plate, b.position) then
			local d = flatDistance(b.position, plate)
			if d < bestDistance or (d == bestDistance and best ~= nil and b.id < best) then
				best, bestDistance = b.id, d
			end
		end
	end
	return best
end

-- Everyone inside the ring round `centre` when the jelly lands, by id.
function LauncherRules.victims(centre: Vector3, bodies: { Body }): { number }
	local hit = {}
	for _, b in bodies do
		if flatDistance(b.position, centre) <= C.HitRadius then
			table.insert(hit, b.id)
		end
	end
	table.sort(hit)
	return hit
end

-- Who gets the knockout of `victim`: the stepper, unless it is the victim or credit is off.
function LauncherRules.credit(stepper: number, victim: number, creditStepper: boolean): number?
	return if creditStepper and stepper ~= victim then stepper else nil
end

-- A launcher with no `Target` marker lands FallbackTargetOffset from itself, on its floor.
function LauncherRules.fallbackTarget(launcher: Vector3, floorY: number): Vector3
	return Vector3.new(launcher.X, floorY, launcher.Z) + C.FallbackTargetOffset
end

-- A launcher with no `Plate` has it FallbackPlateDistance in front of it, toward its target, on its floor.
function LauncherRules.fallbackPlate(launcher: Vector3, target: Vector3, floorY: number): Vector3
	local toward = flat(target - launcher)
	if toward.Magnitude < 1e-3 then
		toward = flat(C.FallbackTargetOffset)
	end
	if toward.Magnitude < 1e-3 then
		toward = Vector3.zAxis
	end
	return Vector3.new(launcher.X, floorY, launcher.Z) + toward.Unit * C.FallbackPlateDistance
end

-- May the launcher at `launcher` land on `target`? Not within MinTargetToSpawn of a spawn pad ("NearSpawn": the
-- launcher stays off). Outside the TargetDistance guide it still works, flagged "OffGuide" for a warning.
function LauncherRules.checkTarget(launcher: Vector3, target: Vector3, spawns: { Vector3 }): (boolean, TargetProblem?)
	for _, pad in spawns do
		if flatDistance(pad, target) < C.MinTargetToSpawn then
			return false, "NearSpawn"
		end
	end
	local reach = flatDistance(launcher, target)
	if reach < C.TargetDistanceMin or reach > C.TargetDistanceMax then
		return true, "OffGuide"
	end
	return true, nil
end

return LauncherRules
