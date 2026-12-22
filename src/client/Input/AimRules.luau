--!strict
-- Turning and auto-fire maths for touch and gamepad (#18). Pure: AimController feeds it the camera and targets.
-- No aim assist (the person's call, 2026-12-14): a touch or gamepad turn is scaled only by the Sensitivity
-- setting and, while scoped, by the zoom ratio (as the mouse already is), so nothing ever steers the camera.
-- Auto-fire only fires, it never aims: on touch, when the crosshair is on a target's body.
-- Spec: tests/unit/client/Input/AimRules.spec.luau

local AimRules = {}

local PITCH_LIMIT = math.rad(80)

AimRules.Config = table.freeze({
	ConeDegrees = 6, -- targets further than this from the crosshair aren't checked for auto-fire
	BodyWidth = 2, -- studs, an R15 character across, for auto-fire
	SnapDegrees = 45, -- a bigger change in one frame (respawn, teleport) is left alone
})

local MOUSE = Enum.PreferredInput.KeyboardAndMouse

-- How far off the crosshair, in degrees, is still on a body `width` studs across.
local function halfWidth(distance: number, width: number): number
	return math.deg(math.atan(width / 2 / distance))
end

-- The nearest target in range whose body the crosshair is on (it hides any behind it): its index and how far off
-- the crosshair it is, in degrees.
function AimRules.pickTarget(origin: Vector3, look: Vector3, targets: { Vector3 }, maxRange: number): (number?, number)
	local best, bestAngle, bestDistance = nil, math.huge, maxRange
	local config = AimRules.Config
	for i, position in targets do
		local offset = position - origin
		local distance = offset.Magnitude
		if distance >= 0.5 and distance <= bestDistance then
			local angle = math.deg(math.acos(math.clamp(offset.Unit:Dot(look.Unit), -1, 1)))
			if angle <= math.min(config.ConeDegrees, halfWidth(distance, config.BodyWidth)) then
				best, bestAngle, bestDistance = i, angle, distance
			end
		end
	end
	return best, bestAngle
end

-- The multiplier for this frame's camera turn on touch and gamepad: the Sensitivity setting times the scope's
-- zoom ratio. The mouse is always 1: it gets both through UserInputService.MouseDeltaSensitivity instead.
function AimRules.turnScale(device: Enum.PreferredInput, sensitivity: number, scopeRatio: number): number
	if device == MOUSE then
		return 1
	end
	return sensitivity * scopeRatio
end

-- Auto-fire (touch only, setting on): the crosshair is within the target's half-width at its distance.
function AimRules.shouldAutoFire(
	device: Enum.PreferredInput,
	enabled: boolean,
	targetAngle: number?,
	distance: number,
	width: number
): boolean
	if device ~= Enum.PreferredInput.Touch or not enabled or not targetAngle or distance <= 0 then
		return false
	end
	return targetAngle <= halfWidth(distance, width)
end

local function yawPitch(look: Vector3): (number, number)
	return math.atan2(-look.X, -look.Z), math.asin(math.clamp(look.Y, -1, 1))
end

-- The camera's new look after scaling this frame's turn from `before` to `after` by `scale`.
function AimRules.scaleTurn(before: Vector3, after: Vector3, scale: number): Vector3
	if scale == 1 then
		return after
	end
	local turned = math.deg(math.acos(math.clamp(before.Unit:Dot(after.Unit), -1, 1)))
	if turned > AimRules.Config.SnapDegrees then
		return after
	end
	local yaw0, pitch0 = yawPitch(before)
	local yaw1, pitch1 = yawPitch(after)
	local dYaw = (yaw1 - yaw0 + math.pi) % (2 * math.pi) - math.pi -- the short way round
	-- Roblox's camera stops at 80 degrees up or down; past it the view would bounce or flip round.
	local pitch = math.clamp(pitch0 + (pitch1 - pitch0) * scale, -PITCH_LIMIT, PITCH_LIMIT)
	return CFrame.fromOrientation(pitch, yaw0 + dYaw * scale, 0).LookVector
end

return AimRules
