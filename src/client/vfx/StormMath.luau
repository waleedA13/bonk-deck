--!strict
-- Storm wall and off-screen warning math (#7). Pure: no services, no instances.
-- Spec: tests/unit/client/vfx/StormMath.spec.luau

local StormMath = {}

-- Studs. The style sheet wants hazards and the storm wall at least 1.5x player height (about 5 studs); a tall
-- wall also reads from across the hall and over cover.
StormMath.WALL_HEIGHT = 40
StormMath.PANEL_THICKNESS = 0.4
StormMath.SNAP = 0.05 -- studs: closer than this to the target radius snaps onto it
StormMath.EASE_RATE = 6 -- per second: about 0.4 s to cover most of a shrink step

local function finite(n: number): boolean
	return n == n and n ~= math.huge and n ~= -math.huge
end

function StormMath.valid(centre: Vector3, radius: number): boolean
	return finite(centre.X) and finite(centre.Y) and finite(centre.Z) and finite(radius) and radius > 0
end

export type Panel = { cframe: CFrame, size: Vector3 }

-- `count` flat panels on the circle, each facing the centre and wide enough to close the ring (a little
-- overlap hides the seams), standing on the centre's height.
function StormMath.segments(centre: Vector3, radius: number, count: number, height: number): { Panel }
	local panels: { Panel } = {}
	local width = 2 * radius * math.tan(math.pi / count) + StormMath.PANEL_THICKNESS
	local size = Vector3.new(width, height, StormMath.PANEL_THICKNESS)
	local y = centre.Y + height / 2
	for i = 0, count - 1 do
		local angle = i * 2 * math.pi / count
		local position = Vector3.new(centre.X + math.cos(angle) * radius, y, centre.Z + math.sin(angle) * radius)
		local inward = Vector3.new(centre.X, y, centre.Z)
		table.insert(panels, { cframe = CFrame.lookAt(position, inward), size = size })
	end
	return panels
end

-- Whether a position is outside the safe circle, measured flat (height doesn't matter).
function StormMath.outside(centre: Vector3, radius: number, position: Vector3): boolean
	local dx, dz = position.X - centre.X, position.Z - centre.Z
	return dx * dx + dz * dz > radius * radius
end

-- Eases `current` toward `target`, frame-rate independent, never past it, snapping when close.
function StormMath.approach(current: number, target: number, dt: number): number
	local nextValue = current + (target - current) * (1 - math.exp(-StormMath.EASE_RATE * math.max(dt, 0)))
	if math.abs(target - nextValue) < StormMath.SNAP then
		return target
	end
	return nextValue
end

-- Where to draw an edge arrow for a point the camera projected to `viewportPoint` (X, Y in pixels, Z = depth;
-- Camera:WorldToViewportPoint). Returns the arrow's position, its rotation in degrees (0 = pointing right,
-- 90 = down) and whether the point is on screen (then no arrow is needed).
function StormMath.edgeArrow(viewportPoint: Vector3, viewport: Vector2, margin: number): (Vector2, number, boolean)
	local centre = viewport / 2
	local point = Vector2.new(viewportPoint.X, viewportPoint.Y)
	local behind = viewportPoint.Z < 0
	local inside = point.X >= margin
		and point.X <= viewport.X - margin
		and point.Y >= margin
		and point.Y <= viewport.Y - margin
	if inside and not behind then
		return point, 0, true
	end
	local direction = point - centre
	if behind then
		direction = -direction -- a point behind the camera projects mirrored
	end
	if direction.Magnitude < 1e-3 then
		direction = Vector2.new(0, 1) -- straight behind: point down, toward "turn around"
	end
	local half = centre - Vector2.new(margin, margin)
	-- Scale the direction until it touches the margin rectangle.
	local sx = if math.abs(direction.X) > 1e-6 then half.X / math.abs(direction.X) else math.huge
	local sy = if math.abs(direction.Y) > 1e-6 then half.Y / math.abs(direction.Y) else math.huge
	local edge = centre + direction * math.min(sx, sy)
	return edge, math.deg(math.atan2(direction.Y, direction.X)), false
end

return StormMath
