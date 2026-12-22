--!strict
-- Draws the jelly's goo (#157) from LauncherGooModel's blobs: squashed balls made once per launcher and reused, so a
-- launch creates nothing. Glossy opaque parts, not sprites: they take the map's light, which is what makes them look
-- solid. Only the core is ever see-through. No lights, no collisions, no queries.
-- Spec: tests/unit/client/vfx/LauncherFx.spec.luau

local LauncherGooModel = require(script.Parent.LauncherGooModel)

local LauncherGoo = {}

LauncherGoo.SHINE = 0.12 -- Reflectance: wet, not a mirror
local WHITE = Color3.new(1, 1, 1)
local THIN = 0.05 -- a part can't be thinner

export type Goo = {
	folder: Folder,
	core: Part,
	bodies: { Part },
	arms: { Part },
	drops: { Part },
	glints: { Part },
	still: boolean, -- the splat has settled and isn't sinking yet: nothing to move
}

function LauncherGoo.new(name: string, color: Color3, drops: number): Goo
	local folder = Instance.new("Folder")
	folder.Name = name
	local hue, saturation, value = color:ToHSV()
	-- The same pink, richer and darker. Mixing in Ink turned it grey.
	local light, deep = color:Lerp(WHITE, 0.3), Color3.fromHSV(hue, math.min(1, saturation * 1.2), value * 0.94)
	local function ball(partName: string, tint: Color3, material: Enum.Material): Part
		local part = Instance.new("Part")
		part.Name = partName
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = material
		part.Reflectance = if material == Enum.Material.SmoothPlastic then LauncherGoo.SHINE else 0
		part.Color = tint
		part.Transparency = 1
		local mesh = Instance.new("SpecialMesh") -- a Ball part can't be squashed
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
		part.Parent = folder
		return part
	end
	local function set(partName: string, count: number, tint: (number) -> Color3): { Part }
		local parts = {}
		for i = 1, count do
			table.insert(parts, ball(`{partName}{i}`, tint(i), Enum.Material.SmoothPlastic))
		end
		return parts
	end
	return {
		folder = folder,
		core = ball("Core", color:Lerp(WHITE, 0.8), Enum.Material.Neon),
		bodies = set("Body", LauncherGooModel.BODIES, function()
			return color
		end),
		arms = set("Arm", #LauncherGooModel.ARMS, function()
			return color
		end),
		drops = set("Drop", math.min(drops, LauncherGooModel.DROPS), function(i)
			return if i <= #LauncherGooModel.ARMS then color elseif i % 2 == 0 then light else deep
		end),
		glints = set("Glint", LauncherGooModel.GLINTS, function()
			return WHITE
		end),
		still = false,
	}
end

local function show(part: Part, at: CFrame, blob: LauncherGooModel.Blob?)
	if blob == nil or math.min(blob.size.X, blob.size.Y, blob.size.Z) < THIN then
		part.Transparency = 1
		return
	end
	part.Transparency = blob.transparency
	part.Size = blob.size
	part.CFrame = at * CFrame.lookAt(blob.offset, blob.offset + blob.along)
end

function LauncherGoo.clear(goo: Goo)
	for _, part in goo.folder:GetChildren() do
		(part :: Part).Transparency = 1
	end
	goo.still = false
end

-- The splash out of the launcher and the drops trailing the jelly, `since` seconds after it left, `t` of its flight.
function LauncherGoo.flight(goo: Goo, payload: any, since: number, t: number, apex: number)
	local ahead = (payload.landing - payload.origin + Vector3.yAxis * apex * 4).Unit
	for i, part in goo.drops do
		if i <= 4 then
			show(part, CFrame.identity, LauncherGooModel.drip(i, payload, t, apex))
		elseif i <= 10 then
			show(part, CFrame.new(payload.origin), LauncherGooModel.spit(i - 4, since, ahead))
		end
	end
end

-- The blast and the splat at `at` (on the floor), `t` seconds after the landing. `alpha`: the splat's 1 to 0.
function LauncherGoo.splat(goo: Goo, at: CFrame, t: number, alpha: number, radius: number, motion: number)
	local still = t >= LauncherGooModel.SETTLED and alpha >= 1
	if still and goo.still then
		return
	end
	goo.still = still
	show(goo.core, at, LauncherGooModel.core(t, radius, motion))
	for i, part in goo.bodies do
		show(part, at, LauncherGooModel.body(i, t, alpha, radius, motion))
	end
	for i, part in goo.arms do
		show(part, at, LauncherGooModel.arm(i, t, alpha, radius, motion))
	end
	for i, part in goo.drops do
		show(part, at, LauncherGooModel.drop(i, t, alpha, radius, motion))
	end
	for i, part in goo.glints do
		show(part, at, LauncherGooModel.glint(i, t, alpha, radius, motion))
	end
end

return LauncherGoo
