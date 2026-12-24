--!strict
-- The push on a body (#101): the holding force, and the ends that need no physics (a knockout, a dodge, a newer push,
-- a removed body). Open Cloud CI doesn't simulate, so the speed reached, landing, walls and Humanoid.Died were checked
-- in Studio.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local PushBody = require(ReplicatedStorage.Shared.Movement.PushBody)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local made: { Model } = {}

local function body(): (Model, Humanoid, BasePart)
	local model = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Position = Vector3.new(0, 3, 0)
	root.Parent = model
	local humanoid = Instance.new("Humanoid")
	humanoid.Parent = model
	model.PrimaryPart = root
	table.insert(made, model)
	return model, humanoid, root
end

local function hold(root: BasePart): LinearVelocity?
	return root:FindFirstChild("PiecePush") :: LinearVelocity?
end

afterEach(function()
	for _, model in made do
		model:Destroy()
	end
	table.clear(made)
end)

describe("PushBody.start", function()
	it("holds the sideways speed along the direction", function()
		local model, _, root = body()
		expect(PushBody.start(model, Vector3.xAxis, 32, 17)).toBe(true)
		local push = hold(root)
		assert(push, "no PiecePush on the root")
		expect(push.VelocityConstraintMode).toBe(Enum.VelocityConstraintMode.Plane)
		expect(push.PlaneVelocity).toEqual(Vector2.new(32, 0))
	end)

	it("only goes up when there is no direction, so the player can still steer", function()
		local model, _, root = body()
		expect(PushBody.start(model, nil, 32, 17)).toBe(true)
		expect(hold(root)).toBeNil()
	end)

	it("never pushes a knocked-out body", function()
		local model, humanoid, root = body()
		humanoid.Health = 0
		expect(PushBody.start(model, Vector3.xAxis, 32, 17)).toBe(false)
		local other, _, otherRoot = body()
		other:SetAttribute("Ragdolled", true)
		expect(PushBody.start(other, Vector3.xAxis, 32, 17)).toBe(false)
		expect(hold(root)).toBeNil()
		expect(hold(otherRoot)).toBeNil()
	end)

	it("ends at once when the body is ragdolled mid-push", function()
		local model, _, root = body()
		PushBody.start(model, Vector3.xAxis, 32, 17)
		model:SetAttribute("Ragdolled", true)
		task.wait()
		expect(hold(root)).toBeNil()
	end)

	it("hands over to a dodge", function()
		local model, _, root = body()
		PushBody.start(model, Vector3.xAxis, 32, 17)
		local dash = Instance.new("LinearVelocity")
		dash.Name = "DodgePush"
		dash.Parent = root
		task.wait()
		expect(hold(root)).toBeNil()
	end)

	it("only lifts a body that is already dodging, and leaves the way to the dash", function()
		local model, _, root = body()
		local dash = Instance.new("LinearVelocity")
		dash.Name = "DodgePush"
		dash.Parent = root
		expect(PushBody.start(model, Vector3.xAxis, 32, 17)).toBe(true)
		expect(hold(root)).toBeNil()
	end)

	it("lets go of a body that is removed, and can push the next one", function()
		local model, _, root = body()
		PushBody.start(model, Vector3.xAxis, 32, 17)
		model:Destroy()
		task.wait()
		expect(hold(root)).toBeNil()
		local nextModel, _, nextRoot = body()
		expect(PushBody.start(nextModel, Vector3.xAxis, 32, 17)).toBe(true)
		expect(hold(nextRoot)).never.toBeNil()
	end)

	it("replaces a push still running instead of adding to it", function()
		local model, _, root = body()
		PushBody.start(model, Vector3.xAxis, 32, 17)
		PushBody.start(model, Vector3.zAxis, 24, 8)
		local count = 0
		for _, child in root:GetChildren() do
			if child.Name == "PiecePush" then
				count += 1
			end
		end
		expect(count).toBe(1)
		expect((hold(root) :: LinearVelocity).PlaneVelocity).toEqual(Vector2.new(0, 24))
	end)
end)

return nil
