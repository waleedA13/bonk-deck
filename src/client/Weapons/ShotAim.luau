--!strict
-- Which way a shot leaves the chest on the client (#221). Pure: BlasterController passes the positions in.
-- Spec: tests/unit/client/Weapons/ShotAim.spec.luau

local ShotAim = {}

function ShotAim.forward(chest: Vector3, aim: Vector3, _look: Vector3): Vector3
	return (aim - chest).Unit
end

return table.freeze(ShotAim)
