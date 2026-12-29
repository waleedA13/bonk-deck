--!strict
-- The Practice Range's look that has to move with the player (#24); the rest of it is saved in the range place.
--   Floor mirror  Roblox has no mirror for a floor, so the lamps and windows get one soft pool of light each, put where
--                 this player's eye would see the reflection. The world marks each light with a `RangeShine` part (its
--                 place, size and colour; attribute Fade: how see-through its pool is).
--   Speed lines   slim trails behind the strafing buddy. The screen itself is never blurred: that would hurt aiming.
-- The room's floor is at y 0. Spec: tests/unit/client/Range/RangeLook.spec.luau

local RangeLook = {}

RangeLook.SOFT = 6 -- studs of soft edge a pool gets on top of its light's size, before it is made smaller

local GLOW = "rbxassetid://71911825518977" -- BonkDeck_Range_SoftGlow
local LIFT = 0.02 -- studs over the floor, so the pool draws on top of it
local LINE_HEIGHTS = { 1.2, 2.6, 3.9 } -- studs over the feet
local LINE_HALF = 0.09 -- half a line's thickness in studs
local LINE_COLOR = Color3.fromHex("#FFF4DB")

local STILL = 0.02 -- studs the eye has to move before a pool is moved again

export type Mirror = { light: BasePart, pool: BasePart, eye: Vector3? }

-- Where the floor shows a light at `at` to an eye at `eye`, and how much smaller. The mirror image is as far under the
-- floor as the light is over it, so the line to it crosses the floor at eye / (eye + light) of the way.
function RangeLook.spot(eye: Vector3, at: Vector3): (Vector3, number)
	local up = math.max(eye.Y, 0.1)
	local scale = up / (up + math.max(at.Y, 0.1))
	return Vector3.new(eye.X + (at.X - eye.X) * scale, 0, eye.Z + (at.Z - eye.Z) * scale), scale
end

-- The pool for a light that stands square to the room: from its lower edge's reflection to its upper edge's.
function RangeLook.pool(eye: Vector3, light: CFrame, size: Vector3): (Vector3, Vector3)
	local half = Vector3.yAxis * (size.Y / 2)
	local low, lowScale = RangeLook.spot(eye, light.Position - half)
	local high, highScale = RangeLook.spot(eye, light.Position + half)
	local scale = (lowScale + highScale) / 2
	local spread = (low - high):Abs()
	return (low + high) / 2,
		Vector3.new((size.X + RangeLook.SOFT) * scale + spread.X, 0, (size.Z + RangeLook.SOFT) * scale + spread.Z)
end

function RangeLook.addMirror(light: BasePart, parent: Instance): Mirror
	local pool = Instance.new("Part")
	pool.Name = "Shine"
	pool.Anchored = true
	pool.CanCollide = false
	pool.CanQuery = false
	pool.CanTouch = false
	pool.CastShadow = false
	pool.Transparency = 1
	local glow = Instance.new("Decal")
	glow.Face = Enum.NormalId.Top
	glow.Texture = GLOW
	glow.Color3 = light.Color
	local fade = light:GetAttribute("Fade")
	glow.Transparency = if typeof(fade) == "number" then fade else 0.2
	glow.Parent = pool
	pool.Parent = parent
	return { light = light, pool = pool }
end

function RangeLook.moveMirrors(mirrors: { Mirror }, eye: Vector3)
	for _, mirror in mirrors do
		if mirror.eye and (mirror.eye - eye).Magnitude < STILL then
			continue
		end
		mirror.eye = eye
		local at, size = RangeLook.pool(eye, mirror.light.CFrame, mirror.light.Size)
		mirror.pool.Size = Vector3.new(size.X, LIFT, size.Z)
		mirror.pool.CFrame = CFrame.new(at.X, LIFT, at.Z)
	end
end

-- The lines are on from the start; the caller turns them off under Reduced Motion.
function RangeLook.addSpeedLines(model: Model): { Trail }
	local lines: { Trail } = {}
	local body = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	if body == nil then
		return lines
	end
	local feet = body.CFrame:PointToObjectSpace(model:GetPivot().Position)
	for _, height in LINE_HEIGHTS do
		local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
		top.Position = feet + Vector3.yAxis * (height + LINE_HALF)
		bottom.Position = feet + Vector3.yAxis * (height - LINE_HALF)
		top.Parent = body
		bottom.Parent = body
		local line = Instance.new("Trail")
		line.Attachment0 = top
		line.Attachment1 = bottom
		line.Color = ColorSequence.new(LINE_COLOR)
		line.Lifetime = 0.25
		line.LightInfluence = 0.4
		line.MinLength = 0.05
		line.Transparency = NumberSequence.new(0.1, 1)
		line.WidthScale = NumberSequence.new(1.6, 0.4)
		line.Parent = body
		table.insert(lines, line)
	end
	return lines
end

return RangeLook
