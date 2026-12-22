--!strict
-- Draws the jelly's blast and splat (#157) from LauncherGooModel's shapes: parts made once per launcher and reused, so a
-- launch creates nothing. Glossy and solid, not sprites: they take the map's light, which is what makes them look 3D.
-- The torn sheets and the puddle are the art's meshes (ReplicatedStorage.Weapons, white, tinted here, with one skin: a
-- SurfaceAppearance, deep where the jelly is thick). Without them the puddle is a flat ball and there are no sheets. No lights, no collisions, no queries.
-- Spec: tests/unit/client/vfx/LauncherFx.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local LauncherFxModel = require(script.Parent.LauncherFxModel)
local LauncherGooModel = require(script.Parent.LauncherGooModel)

local LauncherGoo = {}

-- Models with one MeshPart `Mesh`, as the other projectiles. Base on the floor side, the sheet's curl towards its front.
LauncherGoo.SHEET_PREFAB = "JellyFold"
LauncherGoo.PUDDLE_PREFAB = "JellyPuddle"
LauncherGoo.SHINE = 0.12 -- Reflectance: wet, not a mirror
-- Deeper than the ring's BerryMilk, which reads as chewing gum on something this big. Not red: a red splat reads as blood.
LauncherGoo.COLOR = Color3.fromHex("#FA5091")
local SEE_THROUGH = 0.02 -- the least Transparency at which Roblox blends a skin's thin edges instead of cutting them off
local THIN = 0.05 -- a part can't be thinner

-- One tint per piece, all from the one jelly pink: the thin sheets lighter (their skin darkens them again where they are
-- thick), what lies below and behind darker, so the blast has a light and a dark side before the map's light adds its own.
local COLOR = LauncherGoo.COLOR
local hue, saturation, value = COLOR:ToHSV()
local function paler(share: number): Color3
	return COLOR:Lerp(Color3.new(1, 1, 1), share)
end
local LIGHT, PALE = paler(0.18), paler(0.3)
local DEEP = Color3.fromHSV(hue, math.min(1, saturation * 1.3), value * 0.8)
local PAINT = UiStyle.World.BerryMilk -- what the flying jelly's mesh is painted; its part's colour multiplies that
local REPAINT = Color3.new(COLOR.R / PAINT.R, COLOR.G / PAINT.G, COLOR.B / PAINT.B)
local SHEET_TINTS = { PALE, paler(0.45), LIGHT, paler(0.12) }
local BRIDGE_TINTS = { PALE, LIGHT, LIGHT }
local DROP_TINTS = { COLOR, PALE, LIGHT, COLOR, LIGHT, PALE, COLOR }

export type Goo = {
	folder: Folder,
	jelly: BasePart, -- the one that flew: it is the blast's middle, then the splat's mound
	puddles: { BasePart },
	sheets: { BasePart },
	bridges: { BasePart },
	drops: { BasePart },
	-- Set once at the landing, so nothing pops while the camera moves.
	at: CFrame,
	view: LauncherGooModel.View,
	shares: { number },
	flying: { boolean },
	still: boolean, -- the splat has settled and isn't shrinking yet: nothing to move
}

function LauncherGoo.prop(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
end

local function meshOf(prefab: string): BasePart?
	local weapons = ReplicatedStorage:FindFirstChild("Weapons")
	local model = weapons and weapons:FindFirstChild(prefab)
	local mesh = model and model:FindFirstChild("Mesh")
	return if mesh and mesh:IsA("BasePart") then mesh else nil
end

-- One piece of jelly: a copy of the art's mesh when the place has it, else a ball. No `tint`: the jelly that flies.
function LauncherGoo.piece(name: string, prefab: string?, tint: Color3?): BasePart
	local mesh = if prefab then meshOf(prefab) else nil
	local part: BasePart
	if mesh then
		part = mesh:Clone()
	else
		part = Instance.new("Part")
		part.Size = LauncherGooModel.REST
		local round = Instance.new("SpecialMesh") -- a Ball part can't be squashed
		round.MeshType = Enum.MeshType.Sphere
		round.Parent = part
	end
	if tint or not mesh then
		part.Color = tint or COLOR
		part.Reflectance = LauncherGoo.SHINE
	else
		part.Color = REPAINT
	end
	local skin = part:FindFirstChildOfClass("SurfaceAppearance")
	if skin and tint then
		skin.Color = tint -- a skin hides the part's own colour
	end
	part.Name = name
	LauncherGoo.prop(part)
	return part
end

function LauncherGoo.new(name: string, jelly: BasePart, counts: LauncherFxModel.Counts): Goo
	local folder = Instance.new("Folder")
	folder.Name = name
	local function set(pieceName: string, tints: { Color3 }, count: number, prefab: string?): { BasePart }
		local parts = {}
		for i = 1, count do
			local part = LauncherGoo.piece(`{pieceName}{i}`, prefab, tints[i])
			part.Transparency = 1
			part.Parent = folder
			table.insert(parts, part)
		end
		return parts
	end
	local torn = meshOf(LauncherGoo.SHEET_PREFAB) ~= nil -- a ball that tall is no torn sheet: better none
	return {
		folder = folder,
		jelly = jelly,
		puddles = set("Puddle", { DEEP, paler(0.16) }, 2, LauncherGoo.PUDDLE_PREFAB),
		sheets = set("Sheet", SHEET_TINTS, if torn then counts.sheets else 0, LauncherGoo.SHEET_PREFAB),
		bridges = set("Bridge", BRIDGE_TINTS, if torn then counts.bridges else 0),
		drops = set("Drop", DROP_TINTS, counts.drops),
		at = CFrame.identity,
		view = LauncherGooModel.view(math.huge),
		shares = {},
		flying = {},
		still = false,
	}
end

local function show(part: BasePart, at: CFrame, blob: LauncherGooModel.Blob?, scale: number, transparency: number?)
	if blob == nil or math.min(blob.size.X, blob.size.Y, blob.size.Z) * scale < THIN then
		part.Transparency = 1
		return
	end
	local offset = blob.offset * scale
	part.Transparency = transparency or 0
	part.Size = blob.size * scale
	part.CFrame = at * CFrame.lookAt(offset, offset + blob.along)
end

function LauncherGoo.clear(goo: Goo)
	for _, part in goo.folder:GetChildren() do
		(part :: BasePart).Transparency = 1
	end
	goo.jelly.Transparency = 0
	goo.still = false
end

-- The splash out of the launcher and the drops trailing the jelly, `since` seconds after it left, `t` of its flight.
function LauncherGoo.flight(goo: Goo, payload: any, since: number, t: number, apex: number, calm: boolean)
	local ahead = (payload.landing - payload.origin + Vector3.yAxis * apex * 4).Unit
	for i, part in goo.drops do
		if calm then
			part.Transparency = 1
		elseif i <= 3 then
			show(part, CFrame.identity, LauncherGooModel.drip(i, payload, t, apex), 1)
		else
			show(part, CFrame.new(payload.origin), LauncherGooModel.spit(i - 3, since, ahead), 1)
		end
	end
end

-- The jelly hit the floor at `at`: settles what a camera there is shown of the blast.
function LauncherGoo.land(goo: Goo, at: CFrame, camera: Vector3?)
	LauncherGoo.clear(goo)
	local away = if camera then at:VectorToObjectSpace((camera - at.Position) * Vector3.new(1, 0, 1)) else Vector3.zero
	local toward = if away.Magnitude > 0.01 then away.Unit else Vector3.zero
	goo.at = at
	goo.view = LauncherGooModel.view(if camera then away.Magnitude else math.huge)
	for i in goo.sheets do
		goo.shares[i] = LauncherGooModel.share(goo.view, i, toward)
	end
	for i in goo.drops do
		goo.flying[i] = LauncherGooModel.flies(goo.view, i, toward)
	end
end

-- The blast and the splat, `t` seconds after the landing. `alpha`: the splat's 1 to 0. `calm`: Reduced Motion.
function LauncherGoo.splat(goo: Goo, t: number, alpha: number, radius: number, calm: boolean)
	local still = t >= LauncherGooModel.SETTLED and alpha >= 1
	if still and goo.still then
		return
	end
	goo.still = still
	local at, scale = goo.at, radius / LauncherGooModel.RADIUS * LauncherGooModel.shrink(alpha)
	show(goo.jelly, at, LauncherGooModel.core(t, goo.view, calm), scale)
	for i, part in goo.puddles do
		show(part, at, LauncherGooModel.puddle(i, t, calm), scale)
	end
	for i, part in goo.sheets do
		show(part, at, if calm then nil else LauncherGooModel.sheet(i, t, goo.shares[i]), scale, SEE_THROUGH)
	end
	for i, part in goo.bridges do
		show(part, at, if calm then nil else LauncherGooModel.bridge(i, t, goo.shares[i], goo.flying[i]), scale)
	end
	for i, part in goo.drops do
		show(part, at, LauncherGooModel.drop(i, t, goo.flying[i], calm), scale)
	end
end

return LauncherGoo
