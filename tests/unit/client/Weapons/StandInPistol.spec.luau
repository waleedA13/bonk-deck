--!strict
-- The stand-in starter pistol (#177): the weapon model contract (Weapon Models note, version 6) until #176's model
-- lands in ReplicatedStorage.Weapons.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local StandInPistol = require(StarterPlayer.StarterPlayerScripts.Client.Weapons.StandInPistol)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("StandInPistol", function()
	it("follows the weapon model contract: a Model with a Mesh part, Grip and Muzzle, Kind Weapon", function()
		local model = StandInPistol.model()
		expect(model:IsA("Model")).toBe(true)
		expect(model.Name).toBe("StarterPistol")
		expect(model:GetAttribute("Kind")).toBe("Weapon")
		local mesh = model:FindFirstChild("Mesh")
		assert(mesh and mesh:IsA("BasePart"), "expected a Mesh part")
		local grip = mesh:FindFirstChild("Grip")
		local muzzle = mesh:FindFirstChild("Muzzle")
		assert(grip and grip:IsA("Attachment"), "expected a Grip attachment")
		assert(muzzle and muzzle:IsA("Attachment"), "expected a Muzzle attachment")
		-- the pivot sits at the grip, and the barrel points along -Z
		expect((grip.WorldPosition - model:GetPivot().Position).Magnitude).toBeLessThan(0.01)
		expect(muzzle.WorldPosition.Z).toBeLessThan(grip.WorldPosition.Z - 0.8)
		model:Destroy()
	end)

	it("is small and cheap: few parts, nothing collides, touches or casts a shadow", function()
		local model = StandInPistol.model()
		local parts = 0
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				parts += 1
				expect(d.CanCollide).toBe(false)
				expect(d.CanTouch).toBe(false)
				expect(d.CastShadow).toBe(false)
			end
		end
		expect(parts).toBeLessThanOrEqual(6)
		local _, size = model:GetBoundingBox()
		expect(size.Z).toBeLessThan(2) -- the smallest weapon in the kit
		model:Destroy()
	end)

	it("hands out a new model each time, so callers own and destroy theirs", function()
		local a, b = StandInPistol.model(), StandInPistol.model()
		expect(a).never.toBe(b)
		a:Destroy()
		b:Destroy()
	end)
end)

return nil
