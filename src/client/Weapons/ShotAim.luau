--!strict
-- Where the player aims, and which way a shot leaves the chest on the client (#221). Pure: BlasterController passes
-- the camera and positions in.
-- Spec: tests/unit/client/Weapons/ShotAim.spec.luau

local ShotAim = {}

-- Closer than this to the chest, the direction to the aimed point means nothing (it can even point sideways).
local MIN_AIM_DISTANCE = 1

-- The origin and direction the player aims along: the camera's look, or through `mouse` when it is free.
-- Not through ViewportSize / 2: ViewportSize leaves out a phone's notch and system bars, but the camera looks at the
-- centre of the whole screen, so on such a phone that point is about 2 degrees off.
function ShotAim.ray(camera: Camera, mouse: Vector2?): (Vector3, Vector3)
	if mouse then
		local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
		return ray.Origin, ray.Direction
	end
	return camera.CFrame.Position, camera.CFrame.LookVector
end

-- From the chest to the aimed point, or the camera's `look` when that point is right at the chest: an enemy's body
-- less than a stud away must not stop the shot.
function ShotAim.forward(chest: Vector3, aim: Vector3, look: Vector3): Vector3
	local toAim = aim - chest
	return if toAim.Magnitude < MIN_AIM_DISTANCE then look else toAim.Unit
end

-- From the muzzle to the aimed point, or straight on (`forward`) when that point isn't at least a stud past the muzzle
-- (someone nearer than the muzzle): a point behind the muzzle would fire the shot back at the player.
function ShotAim.direction(origin: Vector3, aim: Vector3, forward: Vector3): Vector3
	local toAim = aim - origin
	return if toAim:Dot(forward) < MIN_AIM_DISTANCE then forward else toAim.Unit
end

return table.freeze(ShotAim)
