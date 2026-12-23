--!strict
-- Which way a shot leaves the chest on the client (#221). Pure: BlasterController passes the positions in.
-- Spec: tests/unit/client/Weapons/ShotAim.spec.luau

local ShotAim = {}

-- Closer than this to the chest, the direction to the aimed point means nothing (it can even point sideways).
local MIN_AIM_DISTANCE = 1

-- From the chest to the aimed point, or the camera's `look` when that point is right at the chest: an enemy's body
-- less than a stud away must not stop the shot.
function ShotAim.forward(chest: Vector3, aim: Vector3, look: Vector3): Vector3
	local toAim = aim - chest
	return if toAim.Magnitude < MIN_AIM_DISTANCE then look else toAim.Unit
end

function ShotAim.direction(origin: Vector3, aim: Vector3, forward: Vector3): Vector3
	return if (aim - origin).Magnitude > 1 then (aim - origin).Unit else forward
end

return table.freeze(ShotAim)
