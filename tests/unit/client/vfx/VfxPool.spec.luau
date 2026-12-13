--!strict
-- Pooled effect rigs (#7): a fixed number of anchored parts made once and reused, so a hit never creates or
-- destroys instances and the count of live effects can't grow past the pool.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local VfxPool = require(StarterPlayer.StarterPlayerScripts.Client.vfx.VfxPool)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local folder: Folder

beforeEach(function()
	folder = Instance.new("Folder")
end)

afterEach(function()
	folder:Destroy()
end)

local function build(attachment: Attachment): { [string]: ParticleEmitter }
	local e = Instance.new("ParticleEmitter")
	e.Parent = attachment
	return { Puff = e }
end

describe("VfxPool", function()
	it("makes its rigs once: anchored, invisible, and out of collisions, queries and touches", function()
		local pool = VfxPool.new("Test", 3, build, folder)
		expect(#pool.rigs).toBe(3)
		for _, rig in pool.rigs do
			local part = rig.part
			expect(part.Anchored).toBe(true)
			expect(part.CanCollide).toBe(false)
			expect(part.CanQuery).toBe(false)
			expect(part.CanTouch).toBe(false)
			expect(part.CastShadow).toBe(false)
			expect(part.Transparency).toBe(1)
			expect(part.Parent).toBe(folder)
			expect(rig.emitters.Puff.Enabled).toBe(false) -- bursts only, nothing streams
		end
	end)

	it("hands out free rigs, then refuses a normal effect when all are busy", function()
		local pool = VfxPool.new("Test", 2, build, folder)
		local a = VfxPool.acquire(pool, 10, 0.5, false)
		local b = VfxPool.acquire(pool, 10, 0.5, false)
		expect(a).never.toBeNil()
		expect(b).never.toBeNil()
		expect(a).never.toBe(b)
		expect(VfxPool.acquire(pool, 10.1, 0.5, false)).toBeNil()
	end)

	it("lets an important effect take the rig that started first", function()
		local pool = VfxPool.new("Test", 2, build, folder)
		local first = VfxPool.acquire(pool, 10, 0.5, false)
		VfxPool.acquire(pool, 10.2, 0.5, false)
		expect(VfxPool.acquire(pool, 10.3, 0.5, true)).toBe(first)
	end)

	it("clears the live particles of a rig it takes from a running effect, so the cap stays true", function()
		local cleared = 0
		local fake = { Enabled = true, LockedToPart = true }
		function fake.Clear(_self)
			cleared += 1
		end
		local pool = VfxPool.new("Hit", 1, function()
			return { Foam = fake :: any }
		end, folder)
		VfxPool.acquire(pool, 10, 0.5, false)
		expect(cleared).toBe(0) -- a free rig has nothing live to clear
		VfxPool.acquire(pool, 10.1, 0.5, true)
		expect(cleared).toBe(1) -- taken mid-effect: its old burst goes
		VfxPool.acquire(pool, 11, 0.5, false)
		expect(cleared).toBe(1) -- free again: nothing to clear
	end)

	it("frees a rig once its effect's life is over", function()
		local pool = VfxPool.new("Test", 1, build, folder)
		VfxPool.acquire(pool, 10, 0.5, false)
		expect(VfxPool.acquire(pool, 10.4, 0.5, false)).toBeNil()
		expect(VfxPool.acquire(pool, 10.5, 0.5, false)).never.toBeNil()
	end)

	it("adds no instances however many effects play", function()
		local pool = VfxPool.new("Test", 2, build, folder)
		local before = #folder:GetDescendants()
		for i = 1, 50 do
			VfxPool.acquire(pool, i, 0.5, i % 2 == 0)
		end
		expect(#folder:GetDescendants()).toBe(before)
	end)
end)
