--!strict
-- PLACEHOLDER projectile visuals (#4): a plain ball that flies from the muzzle to where the shot ended, in
-- FLIGHT_SECONDS however far that is, because the shot has landed already (#309). Purely cosmetic: hits are decided on the
-- server. #311 replaces it with a trail.
-- The starter pistol's shot is its foam dart with a short ribbon instead (#178, PistolFx.dart).
-- The real chicken (model #8, VFX and sound #7) replaces the ball; feel hooks hit feedback to HitLanded and Knockout.

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")

local PistolFx = require(script.Parent.Parent.vfx.PistolFx)

local ShotVisuals = {}

-- How long the drawn shot takes to its end.
ShotVisuals.FLIGHT_SECONDS = 0.1

export type Spawn = {
	origin: Vector3,
	endPosition: Vector3,
	muzzle: Vector3?, -- your own shot: the drawn gun's muzzle. The dart starts there, so its back end doesn't cover the
	-- target (#178); a ball that near the camera would fill the screen, so it keeps the origin
	hit: any?,
	normal: Vector3?,
	boosted: boolean?,
	size: number?, -- the ball's diameter in studs (#12: each weapon's projectile size, bigger for a boosted shot)
	weaponId: string?, -- the pistol's shot is a dart; anything else is the ball
}

type Visual = {
	part: BasePart,
	from: Vector3,
	to: Vector3,
	age: number, -- seconds since it was drawn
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

-- Moves every drawn shot on by `dt` seconds and removes those at their end. Called every frame while there are any.
function ShotVisuals.update(dt: number)
	for i = #live, 1, -1 do
		local visual = live[i]
		visual.age += dt
		if visual.age >= ShotVisuals.FLIGHT_SECONDS then
			remove(i)
		else
			visual.part.Position = visual.from:Lerp(visual.to, visual.age / ShotVisuals.FLIGHT_SECONDS)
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

-- Draws one shot, from now on: a shot seen late still flies its whole way.
function ShotVisuals.spawn(s: Spawn)
	local isDart = PistolFx.isPistol(s.weaponId)
	local from = if isDart and s.muzzle then s.muzzle else s.origin
	local path = s.endPosition - from
	if path.Magnitude <= 0 then
		return
	end
	if #live >= MAX_VISUALS then
		remove(1)
	end
	local part = if isDart then PistolFx.dart(GuiService.ReducedMotionEnabled) else ball(s.size or 1)
	part.CFrame = CFrame.lookAlong(from, path.Unit)
	part.Parent = visualsFolder()

	table.insert(live, { part = part, from = from, to = s.endPosition, age = 0 })
	if not connection and RunService:IsClient() then -- CI runs the specs on a server, which has no RenderStepped
		connection = RunService.RenderStepped:Connect(ShotVisuals.update)
	end
end

function ShotVisuals.reset() end

return ShotVisuals
