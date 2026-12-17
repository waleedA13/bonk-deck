--!strict
-- The first-person view at a spawn (#136), pure: level, along the spawn pad's facing (HANDOFF §6 spawn facings).
-- Spec: tests/unit/client/Camera/SpawnFacingRules.spec.luau

local SpawnFacingRules = {}

-- The camera CFrame at `eye` looking along `facing` flattened onto the floor plane, or nil when `facing` has no
-- direction there (straight up or down, zero, NaN).
function SpawnFacingRules.view(eye: Vector3, facing: Vector3): CFrame?
	local flat = Vector3.new(facing.X, 0, facing.Z)
	local length = flat.Magnitude
	if not (length > 1e-3) then -- also false for NaN
		return nil
	end
	return CFrame.lookAt(eye, eye + flat / length)
end

-- How far (studs, on the floor plane) a body can be from where its spawn view was shown and still count as not
-- having moved: a menu opened then closed on the spawn shows the spawn view again.
SpawnFacingRules.STILL_STUDS = 2

function SpawnFacingRules.stillOnSpawn(spot: Vector3, at: Vector3): boolean
	return Vector3.new(at.X - spot.X, 0, at.Z - spot.Z).Magnitude <= SpawnFacingRules.STILL_STUDS
end

return SpawnFacingRules
