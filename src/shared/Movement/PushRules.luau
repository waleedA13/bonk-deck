--!strict
-- Pushes from map pieces (#101: the trampolines and the sprinkler; the Kitchen's toaster next), pure.
-- A push peaks at a fixed height above the piece (`apexY`), not at a fixed height above the body, so a jump or Moon
-- Shoes never stacks on it and the 18-stud flight cap (AirJumpRules) holds on its own.
-- Its sideways speed has to be held: a live Humanoid in the air drops back to walk speed within 0.3 s (measured in
-- Studio, #101). The hold ends on landing, or here: when something blocks the body, or after MaxSeconds.
-- Spec: tests/unit/shared/Movement/PushRules.spec.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local P = Config.Push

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

-- Should a push at `speed` let go, `elapsed` seconds in, with the body moving at `along` in its direction?
function PushRules.stopsHolding(elapsed: number, along: number, speed: number): boolean
	return elapsed >= P.MaxSeconds or (elapsed > P.GraceSeconds and along < speed * P.BlockedShare)
end

return table.freeze(PushRules)
