--!strict
-- Banana Drop's peels (#66): spawn, the per-player cap, the lifetime, who slips (never the dropper) and cleanup.
-- Feet are plain parts tagged with a combatant id; the real characters are CombatService's (its integration spec).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local BananaPeels = require(ServerScriptService.Server.Movement.BananaPeels)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local C = BananaPeels.Config
local BASE = Vector3.new(-3000, 50, 0)
local OWNER, ENEMY, OTHER = 1, 2, 3

local feet: { Instance } = {}
local params = OverlapParams.new()
params.FilterType = Enum.RaycastFilterType.Include

-- A foot of combatant `id` standing on the floor at BASE + offset.
local function foot(id: number, offset: Vector3): BasePart
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.Size = Vector3.new(1, 1, 1)
	part.Position = BASE + offset + Vector3.new(0, 0.5, 0)
	part:SetAttribute("TestCombatant", id)
	part.Parent = workspace
	table.insert(feet, part)
	params.FilterDescendantsInstances = feet
	return part
end

local function idOf(part: BasePart): number?
	local id = part:GetAttribute("TestCombatant")
	return if typeof(id) == "number" then id else nil
end

afterEach(function()
	BananaPeels.clear()
	for _, part in feet do
		part:Destroy()
	end
	table.clear(feet)
end)

describe("BananaPeels.drop", function()
	it("puts a non-blocking peel part on the floor point it is given", function()
		local peel = BananaPeels.drop(OWNER, BASE, 1, 100)
		expect(BananaPeels.countOf(OWNER)).toBe(1)
		expect(peel.part.Parent).never.toBe(nil)
		expect((peel.part.Position - BASE).Magnitude < 1).toBe(true)
		expect(peel.part.Anchored).toBe(true)
		expect(peel.part.CanCollide).toBe(false)
		expect(peel.part.CanQuery).toBe(false)
		expect(peel.part.CanTouch).toBe(false)
		expect(peel.expiresAt).toBe(100 + C.LifetimeSeconds)
	end)

	it("keeps at most MaxPerPlayer peels per player, removing the oldest", function()
		local first = BananaPeels.drop(OWNER, BASE, 1, 100)
		for i = 2, C.MaxPerPlayer + 1 do
			BananaPeels.drop(OWNER, BASE + Vector3.new(i * 5, 0, 0), 1, 100 + i)
		end
		BananaPeels.drop(ENEMY, BASE + Vector3.new(0, 0, 20), 1, 100)
		expect(BananaPeels.countOf(OWNER)).toBe(C.MaxPerPlayer)
		expect(BananaPeels.countOf(ENEMY)).toBe(1)
		expect(first.part.Parent).toBe(nil)
	end)
end)

describe("BananaPeels.step", function()
	it("makes an enemy who steps on a peel slip, with the peel's spin, and uses the peel up", function()
		BananaPeels.drop(OWNER, BASE, 1, 100)
		foot(ENEMY, Vector3.zero)
		local slips = BananaPeels.step(100.1, params, idOf)
		expect(#slips).toBe(1)
		expect(slips[1].victim).toBe(ENEMY)
		expect(slips[1].owner).toBe(OWNER)
		expect(slips[1].spinSeconds).toBe(1)
		expect(BananaPeels.countOf(OWNER)).toBe(0)
	end)

	it("never makes the dropper slip on their own peel", function()
		BananaPeels.drop(OWNER, BASE, 1, 100)
		foot(OWNER, Vector3.zero)
		expect(#BananaPeels.step(100.1, params, idOf)).toBe(0)
		expect(BananaPeels.countOf(OWNER)).toBe(1)
	end)

	it("ignores feet off the peel and feet a jump's height above it", function()
		BananaPeels.drop(OWNER, BASE, 1, 100)
		foot(ENEMY, Vector3.new(5, 0, 0))
		foot(OTHER, Vector3.new(0, 4, 0))
		expect(#BananaPeels.step(100.1, params, idOf)).toBe(0)
	end)

	it("lets an enemy slip on only one peel at a time", function()
		BananaPeels.drop(OWNER, BASE, 1, 100)
		BananaPeels.drop(OWNER, BASE + Vector3.new(0.5, 0, 0), 1, 100)
		foot(ENEMY, Vector3.zero)
		expect(#BananaPeels.step(100.1, params, idOf)).toBe(1)
		expect(BananaPeels.countOf(OWNER)).toBe(1)
	end)

	it("skips anyone the callback says can't slip", function()
		BananaPeels.drop(OWNER, BASE, 1, 100)
		foot(ENEMY, Vector3.zero)
		expect(#BananaPeels.step(100.1, params, function()
			return nil
		end)).toBe(0)
	end)

	it("removes a peel once its lifetime is over", function()
		local peel = BananaPeels.drop(OWNER, BASE, 1, 100)
		BananaPeels.step(100 + C.LifetimeSeconds + 0.01, params, idOf)
		expect(BananaPeels.countOf(OWNER)).toBe(0)
		expect(peel.part.Parent).toBe(nil)
	end)
end)

describe("BananaPeels cleanup", function()
	it("clears one player's peels on leave and everyone's on a round change", function()
		BananaPeels.drop(OWNER, BASE, 1, 100)
		BananaPeels.drop(ENEMY, BASE + Vector3.new(10, 0, 0), 1, 100)
		BananaPeels.clearOwner(OWNER)
		expect(BananaPeels.countOf(OWNER)).toBe(0)
		expect(BananaPeels.countOf(ENEMY)).toBe(1)
		BananaPeels.clear()
		expect(BananaPeels.countOf(ENEMY)).toBe(0)
	end)
end)
