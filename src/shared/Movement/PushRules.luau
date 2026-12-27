--!strict
-- Pushes from map pieces (#101: the trampolines and the sprinkler; #244: the toaster's throw at a spot), pure.
-- A push peaks at a fixed height above the piece (`apexY`), not at a fixed height above the body, so a jump or Moon
-- Shoes never stacks on it and the 18-stud flight cap (AirJumpRules) holds on its own.
-- Its sideways speed has to be held: a live Humanoid in the air drops back to walk speed within 0.3 s (measured in
-- Studio, #101). The hold ends on landing, or here: when something blocks the body, or after MaxSeconds.
-- Spec: tests/unit/shared/Movement/PushRules.spec.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local P = Config.Push
-- A root this far off its standing height still counts as standing: hip heights differ.
local STAND_SLACK = 1.5

local LANDED: { [Enum.HumanoidStateType]: boolean } = {
	[Enum.HumanoidStateType.Landed] = true,
	[Enum.HumanoidStateType.Running] = true,
	[Enum.HumanoidStateType.Climbing] = true,
	[Enum.HumanoidStateType.Swimming] = true,
}

local PushRules = {}

-- The upward speed that takes a root at `rootY` to `apexY` under `gravity`; 0 when it is already there or above.
function PushRules.upSpeed(apexY: number, rootY: number, gravity: number): number
	return math.sqrt(2 * gravity * math.max(apexY - rootY, 0))
end

-- The way a push goes: `given` if the piece sets one, else the way the player is moving; flat and unit length. nil:
-- standing still, so straight up.
function PushRules.direction(given: Vector3?, moving: Vector3): Vector3?
	local way = given or moving
	local flat = Vector3.new(way.X, 0, way.Z)
	return if flat.Magnitude > 0.1 then flat.Unit else nil
end

-- Seconds in the air for a root at `rootY` pushed to `apexY` that comes down with its root at `landY`.
function PushRules.airSeconds(apexY: number, rootY: number, landY: number, gravity: number): number
	return PushRules.upSpeed(apexY, rootY, gravity) / gravity + math.sqrt(2 * math.max(apexY - landY, 0) / gravity)
end

-- An aimed throw (#244): the flat way and the speed that bring a root at `root`, pushed to `apexY`, down standing on
-- the floor at `spot`. nil and 0: it is already over the spot, so straight up.
function PushRules.aim(root: Vector3, spot: Vector3, apexY: number, gravity: number): (Vector3?, number)
	local way = Vector3.new(spot.X - root.X, 0, spot.Z - root.Z)
	local seconds = PushRules.airSeconds(apexY, root.Y, spot.Y + P.StandHeight, gravity)
	if way.Magnitude < 0.1 or seconds <= 0 then
		return nil, 0
	end
	return way.Unit, way.Magnitude / seconds
end

-- Is a root at `position` standing on the square `pad`, `size` studs wide, with its middle on the floor (#244, the
-- toaster's tray)? The server asks before a throw, and the thrown player's client again when the push arrives.
function PushRules.standsOn(pad: CFrame, size: number, position: Vector3): boolean
	local at = pad:PointToObjectSpace(position)
	return math.abs(at.X) <= size / 2 and math.abs(at.Z) <= size / 2 and math.abs(at.Y - P.StandHeight) <= STAND_SLACK
end

-- Has a body thrown along `direction` reached `spot`? Level with it or past it; height doesn't matter.
function PushRules.arrived(root: Vector3, spot: Vector3, direction: Vector3): boolean
	return (spot - root):Dot(direction) <= 0
end

-- Is a push over because its body landed, now that the Humanoid turned to `state`, `elapsed` seconds in? The ground it
-- is leaving can still report once right after the start.
function PushRules.landed(state: Enum.HumanoidStateType, elapsed: number): boolean
	return LANDED[state] == true and elapsed > P.GraceSeconds
end

-- Should a push at `speed` let go, `elapsed` seconds in, with the body moving at `along` in its direction?
function PushRules.stopsHolding(elapsed: number, along: number, speed: number): boolean
	return elapsed >= P.MaxSeconds or (elapsed > P.GraceSeconds and along < speed * P.BlockedShare)
end

return table.freeze(PushRules)
