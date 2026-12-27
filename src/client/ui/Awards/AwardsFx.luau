--!strict
-- The small effect pieces of the awards screen (#25) and the map vote, all plain frames: no live 3D and no particles
-- (ParticleEmitter2D can't be published yet). The awards take the fan and the glint and move them on their own
-- timeline (AwardsMotion). For the vote an AwardsFx turns the rays and runs the shine: one Heartbeat, only while the
-- screen shows; under reduced motion it never starts, and shines and rings are left out.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local WHITE = Color3.new(1, 1, 1)
local CENTRE = Vector2.new(0.5, 0.5)

local SHINE_EVERY = 3.2 -- s between two shines on one piece
local SHINE_SECONDS = 0.7

local AwardsFx = {}
AwardsFx.__index = AwardsFx

type Step = (t: number) -> ()

export type AwardsFx = typeof(setmetatable(
	{} :: {
		reduced: boolean, -- the screen sets it on every show, so a live Reduce Motion change is followed
		_steps: { Step },
		_connection: RBXScriptConnection?,
	},
	AwardsFx
))

function AwardsFx.new(reducedMotion: boolean): AwardsFx
	return setmetatable({
		reduced = reducedMotion,
		_steps = {},
		_connection = nil :: RBXScriptConnection?,
	}, AwardsFx)
end

local function rounded(object: GuiObject, radius: UDim)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = object
end

-- Light rays round `position`: bars that fade out at both ends and stay clear at the centre, where they cross.
-- `size` is a share of the parent's width. Returns the hub that holds the bars.
function AwardsFx.fan(
	parent: Instance,
	position: UDim2,
	size: number,
	color: Color3,
	transparency: number,
	bars: number
): Frame
	local clip = Instance.new("Frame") -- keeps the rays inside their piece
	clip.Name = "RayClip"
	clip.BackgroundTransparency = 1
	clip.Size = UDim2.fromScale(1, 1)
	clip.ClipsDescendants = true
	local hub = Instance.new("Frame")
	hub.Name = "Rays"
	hub.BackgroundTransparency = 1
	hub.AnchorPoint = CENTRE
	hub.Position = position
	hub.Size = UDim2.fromScale(size, size)
	hub.SizeConstraint = Enum.SizeConstraint.RelativeXX
	for i = 1, bars do
		local bar = Instance.new("Frame")
		bar.AnchorPoint = CENTRE
		bar.Position = UDim2.fromScale(0.5, 0.5)
		bar.Size = UDim2.fromScale(1, 0.75 / bars)
		bar.Rotation = i * 180 / bars
		bar.BorderSizePixel = 0
		bar.BackgroundColor3 = color
		local fade = Instance.new("UIGradient")
		fade.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.22, transparency),
			NumberSequenceKeypoint.new(0.5, 1),
			NumberSequenceKeypoint.new(0.78, transparency),
			NumberSequenceKeypoint.new(1, 1),
		})
		fade.Parent = bar
		bar.Parent = hub
	end
	hub.Parent = clip
	clip.Parent = parent
	return hub
end

-- A fan that keeps turning.
function AwardsFx.rays(
	self: AwardsFx,
	parent: Instance,
	position: UDim2,
	size: number,
	color: Color3,
	transparency: number,
	bars: number
)
	local hub = AwardsFx.fan(parent, position, size, color, transparency, bars)
	table.insert(self._steps, function(t)
		hub.Rotation = t * 14 % 360
	end)
end

-- One small four-point glint, still without a size.
function AwardsFx.glint(parent: Instance, color: Color3): Frame
	local glint = Instance.new("Frame")
	glint.Name = "Glint"
	glint.BackgroundTransparency = 1
	glint.AnchorPoint = CENTRE
	glint.Size = UDim2.fromOffset(0, 0)
	for _, rotation in { 0, 90 } do
		local arm = Instance.new("Frame")
		arm.AnchorPoint = CENTRE
		arm.Position = UDim2.fromScale(0.5, 0.5)
		arm.Size = UDim2.fromScale(1, 0.16)
		arm.Rotation = rotation
		arm.BackgroundColor3 = WHITE
		arm.BorderSizePixel = 0
		local taper = Instance.new("UIGradient")
		taper.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, color),
			ColorSequenceKeypoint.new(0.5, WHITE),
			ColorSequenceKeypoint.new(1, color),
		})
		taper.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		taper.Parent = arm
		arm.Parent = glint
	end
	local core = Instance.new("Frame") -- a small diamond, so the arms read as one glint and not a plus sign
	core.AnchorPoint = CENTRE
	core.Position = UDim2.fromScale(0.5, 0.5)
	core.Size = UDim2.fromScale(0.24, 0.24)
	core.Rotation = 45
	core.BackgroundColor3 = WHITE
	core.BorderSizePixel = 0
	core.Parent = glint
	glint.Parent = parent
	return glint
end

-- A white band that runs across `object` every few seconds, following its rounded corners.
function AwardsFx.shine(self: AwardsFx, object: GuiObject, delaySeconds: number)
	if self.reduced then
		return
	end
	local glass = Instance.new("Frame")
	glass.Name = "Shine"
	glass.Size = UDim2.fromScale(1, 1)
	glass.BackgroundColor3 = WHITE
	local corner = object:FindFirstChildOfClass("UICorner")
	rounded(glass, if corner then corner.CornerRadius else UDim.new())
	local band = Instance.new("UIGradient")
	band.Rotation = 20
	band.Offset = Vector2.new(-1, 0)
	band.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.38, 1),
		NumberSequenceKeypoint.new(0.5, 0.45),
		NumberSequenceKeypoint.new(0.62, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	band.Parent = glass
	glass.Visible = false -- hidden between passes, so the idle layer costs nothing to draw
	glass.Parent = object
	table.insert(self._steps, function(t)
		local since = (t - 1.8 - delaySeconds) % SHINE_EVERY
		local moving = t > 1.8 and since < SHINE_SECONDS
		if moving then
			band.Offset = Vector2.new(since / SHINE_SECONDS * 2 - 1, 0)
		end
		if glass.Visible ~= moving then
			glass.Visible = moving
		end
	end)
end

-- One ring that grows out of `object` and fades as it pops in.
function AwardsFx.ring(self: AwardsFx, object: GuiObject, color: Color3)
	if self.reduced then
		return
	end
	local ring = Instance.new("Frame")
	ring.Name = "Ring"
	ring.BackgroundTransparency = 1
	ring.AnchorPoint = CENTRE
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromScale(0.5, 0.5)
	rounded(ring, UDim.new(0.2, 0))
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 10
	stroke.Parent = ring
	ring.Parent = object
	local info = TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(ring, info, { Size = UDim2.fromScale(1.25, 1.25) }):Play()
	local fade = TweenService:Create(stroke, info, { Transparency = 1, Thickness = 1 })
	fade.Completed:Once(function()
		ring:Destroy()
	end)
	fade:Play()
end

function AwardsFx.start(self: AwardsFx)
	if self.reduced or self._connection then
		return
	end
	local began = os.clock()
	local function run()
		debug.profilebegin("AwardsFx")
		local t = os.clock() - began
		for _, step in self._steps do
			step(t)
		end
		debug.profileend()
	end
	run() -- place every piece before the first frame draws
	self._connection = RunService.Heartbeat:Connect(run)
end

-- Stops moving everything and forgets it; the screen rebuilds its pieces on the next show.
function AwardsFx.stop(self: AwardsFx)
	if self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
	table.clear(self._steps)
end

return AwardsFx
