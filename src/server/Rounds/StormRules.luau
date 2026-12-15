--!strict
-- The Brainrot Storm and the kill floor (#13), pure. The safe circle is full size until Round.StormStartSeconds
-- into the round, then shrinks steadily to Storm.EndRadius as the round ends. Distance is measured on the floor
-- plane, so a player's height never matters. Numbers in Config.Storm (placeholders for #26).
-- Spec: tests/unit/server/Rounds/StormRules.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local StormRules = {}

local START = Config.Round.StormStartSeconds
local LENGTH = Config.Round.RoundSeconds - START

-- The safe circle's radius `elapsed` seconds into the round.
function StormRules.radiusAt(elapsed: number): number
	local s = Config.Storm
	if elapsed ~= elapsed or elapsed <= START then
		return s.StartRadius
	end
	local t = math.min((elapsed - START) / LENGTH, 1)
	if t >= 1 then
		return s.EndRadius
	end
	return s.StartRadius + (s.EndRadius - s.StartRadius) * t
end

-- Whether `position` stands outside the circle (floor plane only).
function StormRules.outside(position: Vector3, centre: Vector3, radius: number): boolean
	local dx, dz = position.X - centre.X, position.Z - centre.Z
	return dx * dx + dz * dz > radius * radius
end

-- Damage for one tick of `seconds` outside the circle.
function StormRules.damage(seconds: number): number
	return Config.Storm.DamagePerSecond * seconds
end

-- One of the map's `StormCenter` points for this round (the world middle when the map has none). It stays put for
-- the whole round: #7's wall snaps when the centre moves.
function StormRules.pickCentre(points: { Vector3 }, rng: Random): Vector3
	if #points == 0 then
		return Vector3.zero
	end
	return points[rng:NextInteger(1, #points)]
end

-- Whether a character at height `y` has reached the kill floor (#6's `KillFloor` slab; `floorTop` nil when the map
-- has none). Anything that reaches it is knocked out.
function StormRules.belowKillFloor(y: number, floorTop: number?): boolean
	return floorTop ~= nil and y <= floorTop
end

return StormRules
