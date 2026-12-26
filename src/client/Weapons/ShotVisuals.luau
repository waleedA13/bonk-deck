--!strict
-- PLACEHOLDER projectile visuals (#4): a plain ball that follows the shot's closed-form path (shared ProjectileMath)
-- and stops at the first wall or character it meets. Purely cosmetic: hits are decided on the server.
-- The starter pistol's shot is its foam dart with a short ribbon instead (#178, PistolFx.dart).
-- The real chicken (model #8, VFX and sound #7) replaces the ball; feel hooks hit feedback to HitLanded and Knockout.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ProjectileMath = require(ReplicatedStorage.Shared.Weapons.ProjectileMath)
local PistolFx = require(script.Parent.Parent.vfx.PistolFx)

local ShotVisuals = {}

export type Spawn = {
	origin: Vector3,
	velocity: Vector3,
	gravity: number,
	maxRange: number,
	startedAt: number, -- server time (workspace:GetServerTimeNow())
	ignore: { Instance }, -- the shooter's character
	size: number, -- the ball's diameter in studs (#12: each weapon's projectile size, bigger for a boosted shot)
	weaponId: string?, -- the pistol's shot is a dart; anything else is the ball
}

type Visual = {
	part: BasePart,
	spawn: Spawn,
	endsAt: number,
	lastPosition: Vector3,
	travel: Vector3,
	params: RaycastParams,
}

local MAX_VISUALS = 64 -- oldest is dropped past this, so a flood of shots can't pile up parts

local folder: Folder? = nil
local live: { Visual } = {}
local connection: RBXScriptConnection? = nil

local function visualsFolder(): Folder
	local current = folder
	if current and current.Parent then
		return current
	end
	local created = Instance.new("Folder")
	created.Name = "ShotVisuals"
	created.Parent = workspace
	folder = created
	return created
end

local function remove(index: number)
	local visual = table.remove(live, index)
	if visual then
		visual.part:Destroy()
	end
end

local function update()
	local now = workspace:GetServerTimeNow()
	for i = #live, 1, -1 do
		local visual = live[i]
		local s = visual.spawn
		local t = math.min(now, visual.endsAt)
		local position = ProjectileMath.positionAt(s.origin, s.velocity, s.gravity, t - s.startedAt)
		local hit = workspace:Raycast(visual.lastPosition, position - visual.lastPosition, visual.params)
		if hit or now >= visual.endsAt then
			remove(i)
		else
			visual.part.CFrame = CFrame.lookAlong(position, visual.travel)
			visual.lastPosition = position
		end
	end
	if #live == 0 and connection then
		connection:Disconnect()
		connection = nil
	end
end

local function ball(size: number): BasePart
	local part = Instance.new("Part")
	part.Name = "Shot"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * math.clamp(size, 0.2, 6)
	part.Color = Color3.fromRGB(255, 214, 64)
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

-- Draws one shot. A shot that started in the past (another player's, seen late) is fast-forwarded to now.
function ShotVisuals.spawn(s: Spawn)
	if #live >= MAX_VISUALS then
		remove(1)
	end
	local speed = s.velocity.Magnitude
	if speed <= 0 then
		return
	end
	local container = visualsFolder()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { container, table.unpack(s.ignore) }
	params.RespectCanCollide = true

	local part = if PistolFx.isPistol(s.weaponId) then PistolFx.dart(GuiService.ReducedMotionEnabled) else ball(s.size)
	part.CFrame = CFrame.lookAlong(s.origin, s.velocity.Unit)
	part.Parent = container

	table.insert(live, {
		part = part,
		spawn = s,
		endsAt = s.startedAt + s.maxRange / speed,
		lastPosition = s.origin,
		travel = s.velocity.Unit,
		params = params,
	})
	if not connection and RunService:IsClient() then -- CI runs the specs on a server, which has no RenderStepped
		connection = RunService.RenderStepped:Connect(update)
	end
end

return ShotVisuals
