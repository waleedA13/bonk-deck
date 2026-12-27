--!strict
-- The Kitchen's spinning plate (#244), pure. It always turns at Config.SpinningPlate.DegreesPerSecond, and its angle
-- comes from the server time alone, so every client draws the same plate with no network traffic.
-- Two halves: the solid disc never moves, only its surface has a velocity, so it works like a conveyor belt and
-- carries whoever stands on it without turning their view (measured in Studio, #244); the parts drawn on it turn.
-- Both take their direction from the sign of DegreesPerSecond: negative is clockwise seen from above.
-- Spec: tests/unit/shared/Movement/PlateRules.spec.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local SPEED = math.rad(Config.SpinningPlate.DegreesPerSecond)
local TURN_SECONDS = 2 * math.pi / math.abs(SPEED)

local PlateRules = {}

-- The `Kind` of the `Interactive` tag.
PlateRules.KIND = "SpinningPlate"

-- The plate's angle at server time `t`, in radians: positive is counter-clockwise seen from above.
function PlateRules.angle(t: number): number
	return (t % TURN_SECONDS) * SPEED
end

-- The disc's AssemblyAngularVelocity.
function PlateRules.velocity(): Vector3
	return Vector3.new(0, SPEED, 0)
end

-- A turn by `angle` round the upright axis through `centre`: a part built at `home` is then at `turn * home`.
function PlateRules.turn(centre: Vector3, angle: number): CFrame
	return CFrame.new(centre) * CFrame.Angles(0, angle, 0) * CFrame.new(-centre)
end

return table.freeze(PlateRules)
