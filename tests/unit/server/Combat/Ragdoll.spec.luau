--!strict
-- The knockout ragdoll (#12), ported from ragdoll-meme-party's RagdollService as our own code: a knocked-out
-- character goes limp on ball sockets instead of falling apart. Uses a small hand-built rig far from other specs.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Ragdoll = require(ServerScriptService.Server.Combat.Ragdoll)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local made: { Instance } = {}

afterEach(function()
	for _, instance in made do
		instance:Destroy()
	end
	table.clear(made)
end)

local function part(model: Model, name: string, y: number): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = Vector3.new(2, 1, 1)
	p.Position = Vector3.new(-3000, 300 + y, 0)
	p.CanCollide = false
	p.Parent = model
	return p
end

local function motor(name: string, part0: BasePart, part1: BasePart): Motor6D
	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = part0
	m.Part1 = part1
	m.C0 = CFrame.new(0, 0.5, 0)
	m.C1 = CFrame.new(0, -0.5, 0)
	m.Parent = part1
	return m
end

-- Root, lower torso, upper torso and head joined by Root, Waist and Neck, plus a hat.
local function rig(): (Model, { [string]: Motor6D }, { [string]: BasePart })
	local model = Instance.new("Model")
	model.Name = "RagdollRig"
	local root = part(model, "HumanoidRootPart", 0)
	root.Anchored = true
	local lower = part(model, "LowerTorso", 0)
	local upper = part(model, "UpperTorso", 1)
	local head = part(model, "Head", 2)
	local hat = Instance.new("Accessory")
	local handle = part(model, "Handle", 3)
	handle.Parent = hat
	hat.Parent = model
	local motors = {
		Root = motor("Root", root, lower),
		Waist = motor("Waist", lower, upper),
		Neck = motor("Neck", upper, head),
	}
	Instance.new("Humanoid").Parent = model
	model.Parent = workspace
	table.insert(made, model)
	return model, motors, { root = root, lower = lower, upper = upper, head = head, handle = handle }
end

local function humanoidOf(model: Model): Humanoid
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	assert(humanoid, "rig has no Humanoid")
	return humanoid
end

local function count(model: Model, className: string): number
	local n = 0
	for _, d in model:GetDescendants() do
		if d:IsA(className) then
			n += 1
		end
	end
	return n
end

describe("Ragdoll.prepare", function()
	it("keeps a character's joints on death, so a knockout can ragdoll it instead of it falling apart", function()
		local model = rig()
		local humanoid = humanoidOf(model)
		expect(humanoid.BreakJointsOnDeath).toBe(true)
		Ragdoll.prepare(model)
		expect(humanoid.BreakJointsOnDeath).toBe(false)
	end)
end)

describe("Ragdoll.knockOut", function()
	it("swaps every joint but the root for a limited ball socket", function()
		local model, motors = rig()
		Ragdoll.knockOut(model)
		expect(motors.Root.Enabled).toBe(true)
		expect(motors.Waist.Enabled).toBe(false)
		expect(motors.Neck.Enabled).toBe(false)
		expect(count(model, "BallSocketConstraint")).toBe(2)
		for _, d in model:GetDescendants() do
			if d:IsA("BallSocketConstraint") then
				expect(d.LimitsEnabled).toBe(true)
				expect(d.TwistLimitsEnabled).toBe(true)
			end
		end
	end)

	it("makes the limbs collide so the body lands on the floor, but not the root part or a hat", function()
		local model, _, parts = rig()
		Ragdoll.knockOut(model)
		expect(parts.lower.CanCollide).toBe(true)
		expect(parts.upper.CanCollide).toBe(true)
		expect(parts.head.CanCollide).toBe(true)
		expect(parts.root.CanCollide).toBe(false)
		expect(parts.handle.CanCollide).toBe(false)
	end)

	it("leaves a held Tool's parts alone, so a weapon handle doesn't collide or prop the body up", function()
		local model = rig()
		local tool = Instance.new("Tool")
		local handle = part(model, "Handle", 1)
		handle.Parent = tool
		tool.Parent = model
		Ragdoll.knockOut(model)
		expect(handle.CanCollide).toBe(false)
	end)

	it("marks the character Ragdolled and turns off RequiresNeck, so the loose neck kills nothing", function()
		local model = rig()
		Ragdoll.knockOut(model)
		expect(model:GetAttribute("Ragdolled")).toBe(true)
		expect(humanoidOf(model).RequiresNeck).toBe(false)
	end)

	it("does nothing the second time (a hit and the Died event both ask)", function()
		local model = rig()
		Ragdoll.knockOut(model)
		Ragdoll.knockOut(model)
		expect(count(model, "BallSocketConstraint")).toBe(2)
	end)

	it("ignores a model with no Humanoid", function()
		local model = Instance.new("Model")
		model.Parent = workspace
		table.insert(made, model)
		Ragdoll.knockOut(model)
		expect(model:GetAttribute("Ragdolled")).toBe(nil)
	end)
end)

return nil
