--!strict
-- The starter pistol's look (#178): its hit star, muzzle pop and foam dart, with the agreed sizes and times.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local client = StarterPlayer.StarterPlayerScripts.Client
local CombatFx = require(client.vfx.CombatFx)
local PistolFx = require(client.vfx.PistolFx)
local VfxBudget = require(client.vfx.VfxBudget)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local ME = 1001
local OTHER = 2002

local function hit(weaponId: string?, attacker: number, victim: number, position: Vector3): any
	return { shotId = 1, attacker = attacker, victim = victim, weaponId = weaponId, position = position }
end

local function folder(): Instance?
	return Workspace:FindFirstChild(PistolFx.FOLDER_NAME)
end

local function shown(name: string): { BillboardGui }
	local out: { BillboardGui } = {}
	local f = folder()
	if f == nil then
		return out
	end
	for _, d in f:GetDescendants() do
		if d:IsA("BillboardGui") and d.Name == name and d.Enabled then
			table.insert(out, d)
		end
	end
	return out
end

afterEach(function()
	PistolFx.reset()
	CombatFx.reset()
end)

describe("PistolFx.hitAt", function()
	it("shows a 14 px star and 2 flying chips for 90 ms", function()
		for _, t in { 0, 0.045, 0.089 } do
			local frame = PistolFx.hitAt(t, false) :: any
			expect(frame.star).toBe(14)
			expect(frame.chips ~= nil).toBe(true)
		end
		expect(PistolFx.hitAt(0.09, false)).toBeNil()
		expect(PistolFx.CHIPS).toBe(2)
		expect((PistolFx.hitAt(0.08, false) :: any).chips > (PistolFx.hitAt(0, false) :: any).chips).toBe(true)
	end)

	it("is a still star with no chips under Reduced Motion", function()
		local first, last = PistolFx.hitAt(0, true) :: any, PistolFx.hitAt(0.08, true) :: any
		expect(first.star).toBe(14)
		expect(last.star).toBe(14)
		expect(first.chips).toBeNil()
	end)
end)

describe("PistolFx.muzzleAt", function()
	it("is a 16 px star for 33 ms, then a ring growing from 12 to 22 px until 83 ms", function()
		local star = PistolFx.muzzleAt(0.02, false) :: any
		expect(star.star).toBe(16)
		expect(star.ring).toBeNil()
		local ring = PistolFx.muzzleAt(0.033, false) :: any
		expect(ring.star).toBeNil()
		expect(ring.ring).toBeCloseTo(12, 1)
		expect((PistolFx.muzzleAt(0.0829, false) :: any).ring).toBeCloseTo(22, 0)
		expect(PistolFx.muzzleAt(0.083, false)).toBeNil()
		expect(PistolFx.FLECKS).toBe(2)
	end)

	it("is one still star with no ring under Reduced Motion", function()
		for _, t in { 0, 0.05, 0.08 } do
			local frame = PistolFx.muzzleAt(t, true) :: any
			expect(frame.star).toBe(16)
			expect(frame.ring).toBeNil()
		end
	end)
end)

describe("PistolFx.pixelScale", function()
	it("keeps the agreed size on a 390 px high phone, never goes under it, and grows with a bigger screen", function()
		expect(PistolFx.pixelScale(390)).toBe(1)
		expect(PistolFx.pixelScale(320)).toBe(1)
		expect(PistolFx.pixelScale(1080)).toBeCloseTo(1080 / 390, 3)
	end)
end)

describe("PistolFx hits", function()
	it("plays for the pistol in place of the foam burst, and only for the pistol", function()
		expect(CombatFx.playHit(hit("StarterPistol", ME, OTHER, Vector3.new(0, 5, -40)), ME, Vector3.zero)).toBe(true)
		expect(#shown("Hit")).toBe(1)
		expect(CombatFx.lastRig("Hit")).toBeNil()
		PistolFx.reset()
		expect(CombatFx.playHit(hit("ChickenBlaster", ME, OTHER, Vector3.new(0, 5, -40)), ME, Vector3.zero)).toBe(true)
		expect(#shown("Hit")).toBe(0)
	end)

	it("leaves a headshot to its sparks (#115), and shows the star only when they could not play", function()
		local head = hit("StarterPistol", ME, OTHER, Vector3.new(0, 5, -40))
		expect(CombatFx.playHit(head, ME, Vector3.zero, false, false, true)).toBe(true) -- true: it still sounds
		expect(#shown("Hit")).toBe(0)
		expect(CombatFx.playHit(head, ME, Vector3.zero, false, false, false)).toBe(true) -- a wall hides the head
		expect(#shown("Hit")).toBe(1)
	end)

	it("draws the star in screen pixels, so it is the same size at 130 studs as up close", function()
		local sizes = {}
		for _, distance in { 5, 130 } do
			PistolFx.reset()
			CombatFx.playHit(hit("StarterPistol", ME, OTHER, Vector3.new(0, 0, -distance)), ME, Vector3.zero)
			local gui = shown("Hit")[1]
			expect(gui.Size.X.Scale).toBe(0)
			expect(gui.MaxDistance >= 130).toBe(true)
			table.insert(sizes, gui.Size.X.Offset)
		end
		expect(sizes[1]).toBe(sizes[2])
	end)

	it("hides a star behind walls, so it never gives away a player you can't see", function()
		CombatFx.playHit(hit("StarterPistol", OTHER, 3003, Vector3.new(0, 0, -40)), ME, Vector3.zero)
		expect(shown("Hit")[1].AlwaysOnTop).toBe(false)
	end)

	it("skips other players' far hits but never yours, and never fills your own view", function()
		local far = Vector3.new(0, 0, -(VfxBudget.CULL_DISTANCE + 10))
		expect(CombatFx.playHit(hit("StarterPistol", OTHER, 3003, far), ME, Vector3.zero)).toBe(false)
		expect(CombatFx.playHit(hit("StarterPistol", ME, OTHER, far), ME, Vector3.zero)).toBe(true)
		expect(CombatFx.playHit(hit("StarterPistol", OTHER, ME, Vector3.new(0, 0, -1)), ME, Vector3.zero)).toBe(false)
	end)

	it("never makes more than its fixed pool, however many hits land", function()
		for i = 1, 30 do
			CombatFx.playHit(hit("StarterPistol", ME, OTHER, Vector3.new(i, 0, -40)), ME, Vector3.zero)
		end
		expect(#shown("Hit") <= PistolFx.HIT_POOL).toBe(true)
	end)

	it("clears itself when its time is up", function()
		CombatFx.playHit(hit("StarterPistol", ME, OTHER, Vector3.new(0, 0, -40)), ME, Vector3.zero)
		PistolFx.step(os.clock() + 1)
		expect(#shown("Hit")).toBe(0)
	end)
end)

describe("PistolFx.muzzle", function()
	it("sits on the gun's own muzzle, so it moves with the gun and stays off the crosshair", function()
		local part = Instance.new("Part")
		local muzzle = Instance.new("Attachment")
		muzzle.Parent = part
		part.Parent = Workspace
		PistolFx.muzzle(muzzle)
		expect(shown("Muzzle")[1].Adornee).toBe(muzzle)
		part:Destroy()
	end)

	it("is drawn in front of the gun at the same spot on screen", function()
		local at = Vector3.new(0.15, -0.2, -1.03) -- the muzzle in camera space
		local drawn = at + PistolFx.clearOfGun(at)
		expect(drawn.X / drawn.Z).toBeCloseTo(at.X / at.Z, 4)
		expect(drawn.Y / drawn.Z).toBeCloseTo(at.Y / at.Z, 4)
		expect(-drawn.Z < 0.85).toBe(true) -- nearer than the front of the gun
		expect(-drawn.Z > 0.3).toBe(true)
	end)

	it("isn't an always-on-top billboard: the engine doesn't draw those this close to the camera", function()
		local muzzle = Instance.new("Attachment")
		muzzle.Parent = Workspace.Terrain
		PistolFx.muzzle(muzzle)
		expect(shown("Muzzle")[1].AlwaysOnTop).toBe(false)
		muzzle:Destroy()
	end)

	it("plays nothing when no gun shows", function()
		PistolFx.muzzle(nil)
		expect(#shown("Muzzle")).toBe(0)
	end)
end)

describe("PistolFx.dart", function()
	it("carries one ribbon that lasts 60 ms and no particles", function()
		local dart = PistolFx.dart(false)
		local trails, emitters = 0, 0
		for _, d in dart:GetDescendants() do
			if d:IsA("Trail") then
				trails += 1
				expect(d.Lifetime).toBeCloseTo(0.06, 3)
				-- 32 px on a 390 px phone at 20 studs, however fast the dart flies (a Trail has no cap by default)
				local pixelsPerStud = 390 / (2 * math.tan(math.rad(35)) * 20)
				expect(math.abs(d.MaxLength * pixelsPerStud - 32) < 1).toBe(true)
			elseif d:IsA("ParticleEmitter") then
				emitters += 1
			end
		end
		expect(trails).toBe(1)
		expect(emitters).toBe(0)
		expect(dart.Anchored).toBe(true)
		expect(dart.CanCollide or dart.CanQuery or dart.CanTouch).toBe(false)
		dart:Destroy()
	end)

	it("has no ribbon under Reduced Motion", function()
		local dart = PistolFx.dart(true)
		expect(dart:FindFirstChildWhichIsA("Trail", true)).toBeNil()
		dart:Destroy()
	end)

	it("uses the real dart model once it is in ReplicatedStorage.Weapons", function()
		local existing = ReplicatedStorage:FindFirstChild("Weapons")
		local weapons = existing or Instance.new("Folder")
		weapons.Name = "Weapons"
		local model = Instance.new("Model")
		model.Name = "ProjectileDart"
		local mesh = Instance.new("Part")
		mesh.Name = "Mesh"
		mesh:SetAttribute("Real", true)
		mesh.Parent = model
		model.Parent = weapons
		weapons.Parent = ReplicatedStorage
		local dart = PistolFx.dart(false)
		expect(dart:GetAttribute("Real")).toBe(true)
		dart:Destroy()
		model:Destroy()
		if not existing then
			weapons:Destroy()
		end
	end)
end)
