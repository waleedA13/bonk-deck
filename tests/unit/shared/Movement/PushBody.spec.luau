--!strict
-- The push on a body (#101): the holding force, and the ends that need no physics (a knockout, a dodge, a newer push,
-- a removed body). Open Cloud CI doesn't simulate, so the speed reached, landing, walls and Humanoid.Died were checked
-- in Studio.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local PushBody = require(ReplicatedStorage.Shared.Movement.PushBody)
local PushRules = require(ReplicatedStorage.Shared.Movement.PushRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach
local jest = JestGlobals.jest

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
	jest.useRealTimers()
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

describe("PushBody.throw", function()
	local SPOT = Vector3.new(30, 0, 0)

	it("holds the speed that lands on the spot, from where the body really is", function()
		local model, _, root = body()
		expect(PushBody.throw(model, SPOT, 17)).toBe(true)
		local push = hold(root)
		assert(push, "no PiecePush on the root")
		local _, speed = PushRules.aim(root.Position, SPOT, 17, workspace.Gravity)
		expect(math.abs(push.PlaneVelocity.X - speed) < 1e-3).toBe(true)
		expect(PushBody.thrown(model)).toBe(true)
	end)

	it("lets go once the body is over the spot, and still counts as thrown until it lands", function()
		local model, _, root = body()
		PushBody.throw(model, SPOT, 17)
		root.Position = SPOT + Vector3.new(0.5, 6, 0)
		task.wait()
		expect(hold(root)).toBeNil()
		expect(PushBody.thrown(model)).toBe(true)
	end)

	it("is over after a dodge, a knockout or a newer push", function()
		local dodger, _, root = body()
		PushBody.throw(dodger, SPOT, 17)
		local dash = Instance.new("LinearVelocity")
		dash.Name = "DodgePush"
		dash.Parent = root
		task.wait()
		expect(PushBody.thrown(dodger)).toBe(false)

		local knocked = body()
		PushBody.throw(knocked, SPOT, 17)
		knocked:SetAttribute("Ragdolled", true)
		task.wait()
		expect(PushBody.thrown(knocked)).toBe(false)

		local bounced = body()
		PushBody.throw(bounced, SPOT, 17)
		PushBody.start(bounced, Vector3.zAxis, 24, 8)
		expect(PushBody.thrown(bounced)).toBe(false)
	end)

	it("ends on its own when its landing never comes, so air jumps aren't refused for good", function()
		expect(Config.Push.MaxSeconds).toBeLessThan(4.8) -- the fake clock takes any length, Jest's 5 s limit didn't
		jest.useFakeTimers()
		local model, _, root = body()
		PushBody.throw(model, SPOT, 17)
		jest.advanceTimersByTime(Config.Push.MaxSeconds * 500)
		root.AssemblyLinearVelocity = Vector3.zero -- half way, and something is in its way
		for _ = 1, 2 do -- two real frames: in the first, this can wake up before PushBody's own Heartbeat check
			RunService.Heartbeat:Wait()
		end
		expect(hold(root)).toBeNil()
		expect(PushBody.thrown(model)).toBe(true) -- let go, but still a throw
		jest.advanceTimersByTime(Config.Push.MaxSeconds * 500 - 1)
		expect(PushBody.thrown(model)).toBe(true)
		jest.advanceTimersByTime(2)
		expect(PushBody.thrown(model)).toBe(false)
	end)

	it("doesn't throw a body that is dodging: that dodge got away", function()
		local model, _, root = body()
		local dash = Instance.new("LinearVelocity")
		dash.Name = "DodgePush"
		dash.Parent = root
		expect(PushBody.throw(model, SPOT, 17)).toBe(false)
		expect(PushBody.thrown(model)).toBe(false)
	end)

	it("never throws a knocked-out body, and a plain push doesn't count as a throw", function()
		local out, humanoid = body()
		humanoid.Health = 0
		expect(PushBody.throw(out, SPOT, 17)).toBe(false)
		local model = body()
		PushBody.start(model, Vector3.xAxis, 32, 17)
		expect(PushBody.thrown(model)).toBe(false)
	end)
end)

return nil
