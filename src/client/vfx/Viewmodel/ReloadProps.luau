--!strict
-- The small things a first-person reload shows: the foam dart, a piece of candy corn, the noodle, the popper's empty
-- window and crumbs. Plain parts and the game's own shots: no uploads and no new meshes. ViewmodelReload says where each
-- one is.
-- Every part is anchored, out of physics, queries and shadows, and made once, then used again for every reload.
-- Spec: tests/unit/client/vfx/Viewmodel/ReloadProps.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local ShotLook = require(script.Parent.Parent.ShotLook)

local ReloadProps = {}

-- `rest` and `sizes` are each part's place and size at scale 1, from the middle of the thing.
export type Prop = {
	parts: { BasePart },
	rest: { CFrame },
	sizes: { Vector3 },
	size: number, -- what `place` wrote last: how many times as big as at scale 1
	fade: number, -- the same, for the parts' LocalTransparencyModifier
}

local INK = UiStyle.World.Ink

-- The candy corn, in studs at scale 1: 1 high, broad end down, its sides straight from LOW to HIGH, each band a little
-- thinner than the one below. No ink edge: from plain parts it is a plate through the middle, and the corn spins in its
-- toss, so from the side it looked like a sandwich.
local LOW, HIGH = 0.45, 0.13 -- half its width at the bottom and at the top
local BANDS = table.freeze({ -- from the bottom up
	table.freeze({ from = -0.5, to = -0.12, thick = 0.44, color = Color3.fromHex("#FFD23F") }),
	table.freeze({ from = -0.12, to = 0.2, thick = 0.4, color = Color3.fromHex("#FF8A1F") }),
	table.freeze({ from = 0.2, to = 0.5, thick = 0.34, color = Color3.fromHex("#FFF8E7") }),
})

-- The crumbs' colours, by the names ViewmodelReload gives them.
ReloadProps.BIT_COLORS = table.freeze({
	corn = BANDS[1].color,
	cream = BANDS[3].color,
	noodle = ShotLook.of("NoodleSniper").color,
}) :: { [string]: Color3 }

local function dress(part: BasePart, name: string)
	part.Name = name
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.Massless = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
end

local function new(): Prop
	return { parts = {}, rest = {}, sizes = {}, size = 1, fade = 0 }
end

local function add(prop: Prop, part: BasePart, name: string, rest: CFrame, size: Vector3, color: Color3)
	dress(part, name)
	part.Size = size
	part.Color = color
	table.insert(prop.parts, part)
	table.insert(prop.rest, rest)
	table.insert(prop.sizes, size)
end

-- Half the corn's width at height `y`.
local function half(y: number): number
	return LOW + (HIGH - LOW) * (y + 0.5)
end

-- One piece of candy corn, 1 stud high at scale 1. Each band is a block with a wedge on both sides.
function ReloadProps.corn(): Prop
	local prop = new()
	for _, band in BANDS do
		local middle, height = (band.from + band.to) / 2, band.to - band.from
		local top = half(band.to)
		local slope = half(band.from) - top
		local block = Vector3.new(2 * top, height, band.thick)
		add(prop, Instance.new("Part"), "Corn", CFrame.new(0, middle, 0), block, band.color)
		for _, side in { 1, -1 } do
			-- A wedge is high at its back (+Z) and runs out at its front: turned so its back is against the block.
			local at = CFrame.new(side * (top + slope / 2), middle, 0) * CFrame.Angles(0, -side * math.pi / 2, 0)
			add(prop, Instance.new("WedgePart"), "Corn", at, Vector3.new(band.thick, height, slope), band.color)
		end
	end
	return prop
end

-- Adds what `weaponId` shoots, nose along -Z, at the size it is shot at: a copy of the drawn shot's food. False where the
-- model isn't there (specs, CI).
local function food(prop: Prop, weaponId: string, name: string): boolean
	local weapons = ReplicatedStorage:FindFirstChild("Weapons")
	local model = weapons and weapons:FindFirstChild(ShotLook.of(weaponId).model)
	local mesh = model and model:FindFirstChild("Mesh")
	if mesh and mesh:IsA("BasePart") then
		add(prop, mesh:Clone(), name, CFrame.identity, mesh.Size, mesh.Color)
		return true
	end
	return false
end

-- The foam dart. Its stand-in is as long as the real one.
function ReloadProps.dart(): Prop
	local prop = new()
	if food(prop, "StarterPistol", "Dart") then
		return prop
	end
	local size, nose = ShotLook.of("StarterPistol").size, 0.2
	local body = Vector3.new(size.X * 0.8, size.Y * 0.8, size.Z - nose)
	add(prop, Instance.new("Part"), "Dart", CFrame.new(0, 0, nose / 2), body, UiStyle.World.SkyTable)
	local tip = CFrame.new(0, 0, (nose - size.Z) / 2)
	add(prop, Instance.new("Part"), "Tip", tip, Vector3.new(size.X, size.Y, nose), UiStyle.World.BerryMilk)
	return prop
end

-- The noodle: the tube that pops out of the sniper and the one that goes in.
function ReloadProps.noodle(): Prop
	local prop = new()
	if not food(prop, "NoodleSniper", "Noodle") then
		local look = ShotLook.of("NoodleSniper")
		add(prop, Instance.new("Part"), "Noodle", CFrame.identity, look.size, look.color)
	end
	return prop
end

-- The thing a reload names (ViewmodelReload's Ammo.model).
function ReloadProps.ammo(model: string): Prop
	if model == "Corn" then
		return ReloadProps.corn()
	elseif model == "ProjectileNoodle" then
		return ReloadProps.noodle()
	end
	return ReloadProps.dart()
end

-- The popper's empty side window: one dark plate over the dart inside, until a new one is patted in.
function ReloadProps.cover(): Prop
	local prop = new()
	add(prop, Instance.new("Part"), "Cover", CFrame.identity, Vector3.new(0.05, 0.27, 0.92), INK)
	return prop
end

-- `count` small blocks for crumbs. The caller writes their colour and size when they fly, and parents them.
function ReloadProps.bits(count: number): { Part }
	local bits = {}
	for i = 1, count do
		local bit = Instance.new("Part")
		dress(bit, "Bit")
		bit.Size = Vector3.one * 0.05
		bits[i] = bit
	end
	return bits
end

-- Puts `prop` at `at`, `size` times as big as at scale 1, in `parent`. `fade`: 0 (or nil) solid, 1 gone, as the gun
-- fades into the scope. Sizes and fades are written only when they change: they cost a cheap phone more than a move.
function ReloadProps.place(prop: Prop, at: CFrame, size: number, parent: Instance, fade: number?)
	local clear = fade or 0
	local resize, refade = size ~= prop.size, clear ~= prop.fade
	prop.size, prop.fade = size, clear
	for i, part in prop.parts do
		local rest = prop.rest[i]
		if resize then
			part.Size = prop.sizes[i] * size
		end
		if refade then
			part.LocalTransparencyModifier = clear
		end
		part.CFrame = at * (rest.Rotation + rest.Position * size)
		if part.Parent ~= parent then
			part.Parent = parent -- last, so it never shows where it was in the reload before
		end
	end
end

-- Out of the world, kept for the next reload. Costs nothing when it is out already.
function ReloadProps.hide(prop: Prop)
	for _, part in prop.parts do
		if part.Parent then
			part.Parent = nil
		end
	end
end

return ReloadProps
