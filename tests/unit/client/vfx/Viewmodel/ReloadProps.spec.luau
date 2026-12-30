--!strict
-- The small things a reload shows in first person: a piece of candy corn, the foam dart, the noodle, the popper's empty
-- window and crumbs. Few plain parts that nothing can touch, the right shape, and no size written twice.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ReloadProps = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ReloadProps)
local ViewmodelReload = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelReload)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local INK = "1a1a2e" -- UiStyle.World.Ink

local world: Folder

-- By its bytes: a part keeps its colour as three of them.
local function hex(color: Color3): string
	return color:ToHex():lower()
end

beforeEach(function()
	world = Instance.new("Folder")
	world.Parent = workspace
end)

afterEach(function()
	world:Destroy()
end)

-- The corners of a prop's parts at scale 1, from the middle of the thing. A wedge has none at its top front edge.
local function corners(prop: ReloadProps.Prop): { Vector3 }
	local out = {}
	for i, part in prop.parts do
		for _, x in { -0.5, 0.5 } do
			for _, y in { -0.5, 0.5 } do
				for _, z in { -0.5, 0.5 } do
					if not (part:IsA("WedgePart") and y > 0 and z < 0) then
						table.insert(out, prop.rest[i] * (prop.sizes[i] * Vector3.new(x, y, z)))
					end
				end
			end
		end
	end
	return out
end

local function most(points: { Vector3 }, of: (Vector3) -> number): number
	local best = -math.huge
	for _, p in points do
		best = math.max(best, of(p))
	end
	return best
end

-- Half the width at height `y`, where a band starts or ends.
local function half(points: { Vector3 }, y: number): number
	return most(points, function(p)
		return if math.abs(p.Y - y) < 1e-3 then p.X else -math.huge
	end)
end

local function up(p: Vector3): number
	return p.Y
end

local function down(p: Vector3): number
	return -p.Y
end

local function thick(p: Vector3): number
	return p.Z
end

describe("ReloadProps parts", function()
	it("are out of physics, queries and shadows", function()
		local parts: { BasePart } = {}
		for _, prop in { ReloadProps.corn(), ReloadProps.dart(), ReloadProps.noodle(), ReloadProps.cover() } do
			expect(#prop.rest).toBe(#prop.parts)
			expect(#prop.sizes).toBe(#prop.parts)
			table.move(prop.parts, 1, #prop.parts, #parts + 1, parts)
		end
		for _, bit in ReloadProps.bits(3) do
			table.insert(parts, bit)
		end
		for _, part in parts do
			expect(part.Anchored).toBe(true)
			expect(part.Massless).toBe(true)
			expect(part.CanCollide).toBe(false)
			expect(part.CanTouch).toBe(false)
			expect(part.CanQuery).toBe(false)
			expect(part.CastShadow).toBe(false)
			expect(part.Material).toBe(Enum.Material.SmoothPlastic)
			expect(part.Parent).toBeNil()
		end
	end)
end)

describe("ReloadProps.corn", function()
	local corn = ReloadProps.corn()
	local points = corners(corn)

	it("is few parts", function()
		expect(#corn.parts).toBeLessThanOrEqual(12)
	end)

	it("is 1 stud high and 0.9 wide at the bottom, and gets narrower all the way up", function()
		expect(most(points, up)).toBeCloseTo(0.5, 3)
		expect(most(points, down)).toBeCloseTo(0.5, 3)
		expect(half(points, -0.5)).toBeCloseTo(0.45, 3)
		expect(half(points, -0.12)).toBeCloseTo(0.3284, 3)
		expect(half(points, 0.2)).toBeCloseTo(0.226, 3)
		expect(half(points, 0.5)).toBeCloseTo(0.13, 3)
		expect(most(points, thick)).toBeCloseTo(0.22, 3)
	end)

	it("is yellow, orange and cream from the bottom up", function()
		local heights: { [string]: number } = {}
		for i, part in corn.parts do
			heights[hex(part.Color)] = corn.rest[i].Y
		end
		expect(heights["ffd23f"]).toBeLessThan(heights["ff8a1f"])
		expect(heights["ff8a1f"]).toBeLessThan(heights["fff8e7"])
	end)

	it("is the same on its left and right", function()
		for _, p in points do
			local mirrored = false
			for _, q in points do
				mirrored = mirrored or (q - p * Vector3.new(-1, 1, 1)).Magnitude < 1e-3
			end
			expect(mirrored).toBe(true)
		end
	end)
end)

describe("ReloadProps.dart and noodle", function()
	local weapons: Instance
	local made: Instance? -- by this spec, when the place has no Weapons folder
	local hidden: { Instance } = {}

	beforeEach(function()
		local existing = ReplicatedStorage:FindFirstChild("Weapons")
		if existing then
			weapons, made = existing, nil
		else
			local folder = Instance.new("Folder")
			folder.Name = "Weapons"
			folder.Parent = ReplicatedStorage
			weapons, made = folder, folder
		end
		table.clear(hidden)
		for _, name in { "ProjectileDart", "ProjectileNoodle" } do
			local real = weapons:FindFirstChild(name)
			if real then
				real.Parent = nil
				table.insert(hidden, real)
			end
		end
	end)

	afterEach(function()
		for _, real in hidden do
			real.Parent = weapons
		end
		if made then
			made:Destroy()
		end
	end)

	it("is a copy of the game's own dart, at its own size", function()
		local model = Instance.new("Model")
		model.Name = "ProjectileDart"
		local mesh = Instance.new("Part")
		mesh.Name = "Mesh"
		mesh.Size = Vector3.new(0.4, 0.3, 1.2)
		mesh.CastShadow = true
		mesh:SetAttribute("Real", true)
		mesh.Parent = model
		model.Parent = weapons
		local dart = ReloadProps.dart()
		model:Destroy()
		expect(#dart.parts).toBe(1)
		expect(dart.parts[1]:GetAttribute("Real")).toBe(true)
		expect(dart.parts[1].CastShadow).toBe(false)
		expect((dart.sizes[1] - Vector3.new(0.4, 0.3, 1.2)).Magnitude).toBeLessThan(1e-3)
		expect(dart.rest[1].Position.Magnitude).toBe(0)
	end)

	it("falls back to a stand-in as long as the dart, nose along -Z, without the model", function()
		local dart = ReloadProps.dart()
		local points = corners(dart)
		expect(#dart.parts).toBe(2)
		expect(most(points, thick)).toBeCloseTo(0.575, 3)
		expect(most(points, function(p)
			return -p.Z
		end)).toBeCloseTo(0.575, 3)
		local nose = if dart.rest[1].Z < dart.rest[2].Z then 1 else 2
		expect(hex(dart.parts[nose].Color)).toBe(hex(UiStyle.World.BerryMilk))
	end)

	it("copies the game's own noodle too, so it always matches the gun, with one block to stand in for it", function()
		local block = ReloadProps.noodle()
		expect(#block.parts).toBe(1)
		expect(block.sizes[1].Z).toBeGreaterThan(block.sizes[1].X)
		local model = Instance.new("Model")
		model.Name = "ProjectileNoodle"
		local mesh = Instance.new("Part")
		mesh.Name = "Mesh"
		mesh.Size = Vector3.new(0.7, 1, 2)
		mesh:SetAttribute("Real", true)
		mesh.Parent = model
		model.Parent = weapons
		local noodle = ReloadProps.noodle()
		model:Destroy()
		expect(#noodle.parts).toBe(1)
		expect(noodle.parts[1]:GetAttribute("Real")).toBe(true)
		expect((noodle.sizes[1] - Vector3.new(0.7, 1, 2)).Magnitude).toBeLessThan(1e-3)
	end)

	it("has the thing every gun's reload names", function()
		local names: { [string]: string } = { ProjectileDart = "Dart", Corn = "Corn", ProjectileNoodle = "Noodle" }
		for weaponId in WeaponConfig.Weapons do
			local ammo = ViewmodelReload.of(weaponId).ammo
			assert(ammo, `{weaponId} reloads with nothing`)
			expect(ReloadProps.ammo(ammo.model).parts[1].Name).toBe(names[ammo.model])
		end
	end)
end)

describe("ReloadProps.cover and bits", function()
	it("makes the popper's empty window one dark plate", function()
		local cover = ReloadProps.cover()
		expect(#cover.parts).toBe(1)
		expect(hex(cover.parts[1].Color)).toBe(INK)
		expect((cover.sizes[1] - Vector3.new(0.05, 0.27, 0.92)).Magnitude).toBeLessThan(1e-6)
	end)

	it("has a colour for every crumb a reload throws", function()
		for weaponId in WeaponConfig.Weapons do
			for _, bit in ViewmodelReload.of(weaponId).bits do
				expect(ReloadProps.BIT_COLORS[bit.color]).toBeDefined()
			end
		end
	end)

	it("makes as many crumbs as asked for", function()
		expect(#ReloadProps.bits(12)).toBe(12)
		expect(#ReloadProps.bits(0)).toBe(0)
	end)
end)

describe("ReloadProps.place and hide", function()
	local AT = CFrame.new(3, 40, -7) * CFrame.Angles(0.4, 1.1, -0.3)

	it("puts every part in its place, as big as asked for", function()
		local corn = ReloadProps.corn()
		ReloadProps.place(corn, AT, 0.25, world)
		for i, part in corn.parts do
			local rest = corn.rest[i]
			local want = AT * (rest.Rotation + rest.Position * 0.25)
			expect(part.Parent).toBe(world)
			expect((part.Position - want.Position).Magnitude).toBeLessThan(1e-3)
			expect(part.CFrame.LookVector:Dot(want.LookVector)).toBeGreaterThan(0.9999)
			expect(part.CFrame.UpVector:Dot(want.UpVector)).toBeGreaterThan(0.9999)
			expect((part.Size - corn.sizes[i] * 0.25).Magnitude).toBeLessThan(1e-3)
		end
	end)

	it("writes sizes only when the size changes", function()
		local cover = ReloadProps.cover()
		local part = cover.parts[1]
		ReloadProps.place(cover, AT, 2, world)
		local mark = Vector3.new(5, 5, 5) -- stays only if nothing writes over it
		part.Size = mark
		ReloadProps.place(cover, AT * CFrame.new(0, 1, 0), 2, world)
		expect(part.Size).toBe(mark)
		ReloadProps.place(cover, AT, 1, world)
		expect((part.Size - cover.sizes[1]).Magnitude).toBeLessThan(1e-3)
	end)

	it("fades with the gun, and is solid again without a fade", function()
		local corn = ReloadProps.corn()
		ReloadProps.place(corn, AT, 1, world, 0.6)
		for _, part in corn.parts do
			expect(part.LocalTransparencyModifier).toBeCloseTo(0.6, 3)
		end
		ReloadProps.place(corn, AT, 1, world)
		for _, part in corn.parts do
			expect(part.LocalTransparencyModifier).toBe(0)
		end
	end)

	it("keeps the parts when it hides them, for the next reload", function()
		local corn = ReloadProps.corn()
		ReloadProps.hide(corn) -- not out yet: nothing to do
		ReloadProps.place(corn, AT, 0.5, world)
		ReloadProps.hide(corn)
		expect(#world:GetChildren()).toBe(0)
		ReloadProps.place(corn, AT, 0.5, world)
		expect(#world:GetChildren()).toBe(#corn.parts)
	end)
end)
