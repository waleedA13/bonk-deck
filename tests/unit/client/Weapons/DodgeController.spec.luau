--!strict
-- The dodge push (#12) only ever moves a live body (#164): a knockout mid-dash ends the push and takes the dash's
-- sideways speed off the body, so the ragdoll drops where it is instead of sliding on. Physics doesn't run in CI,
-- so these check the stop rule, the push's removal and the velocities set; the slide itself is a Studio check.
-- Humanoid.Died never fires in these runs (no humanoid stepping), so the Died path is checked in Studio.
-- The gun's dodge, the view's tilt and the sound start with the push, on the press.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local DodgeRules = require(ReplicatedStorage.Shared.Weapons.DodgeRules)
local Client = StarterPlayer.StarterPlayerScripts.Client
local DodgeController = require(Client.Weapons.DodgeController)
local DodgeLean = require(Client.Animation.DodgeLean)
local Sfx = require(Client.sfx.Sfx)
local Viewmodel = require(Client.vfx.Viewmodel.Viewmodel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach
local beforeEach = JestGlobals.beforeEach

describe("DodgeController.pushMayRun", function()
	it("lets the push run on a live body", function()
		expect(DodgeController.pushMayRun(100, nil)).toBe(true)
		expect(DodgeController.pushMayRun(1, false)).toBe(true)
	end)

	it("stops it once the body is dead", function()
		expect(DodgeController.pushMayRun(0, nil)).toBe(false)
		expect(DodgeController.pushMayRun(-5, nil)).toBe(false)
	end)

	it("stops it once the body is ragdolled, even before health reaches 0 here", function()
		expect(DodgeController.pushMayRun(100, true)).toBe(false)
	end)
end)

describe("DodgeController.dash", function()
	local character: Model? = nil

	local function body(): (Model, Humanoid, BasePart)
		local model = Instance.new("Model")
		model.Name = "DodgeSpecBody"
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Anchored = true
		root.Parent = model
		local humanoid = Instance.new("Humanoid")
		humanoid.Parent = model
		model.PrimaryPart = root
		character = model
		return model, humanoid, root
	end

	afterEach(function()
		if character then
			character:Destroy()
			character = nil
		end
		Sfx.stop() -- the dodge is heard for real, and another spec would find this mixer
	end)

	it("pushes along the direction at dash speed with the capped force in Plane mode", function()
		local model, humanoid, root = body()
		DodgeController.dash(model, humanoid, root, Vector3.xAxis)
		local push = root:FindFirstChild("DodgePush")
		expect(push).never.toBeNil()
		assert(push and push:IsA("LinearVelocity"), "DodgePush is a LinearVelocity")
		expect(push.VelocityConstraintMode).toBe(Enum.VelocityConstraintMode.Plane)
		expect(push.RelativeTo).toBe(Enum.ActuatorRelativeTo.World)
		expect(push.PlaneVelocity).toEqual(Vector2.new(DodgeRules.Config.DashSpeed, 0))
		expect(push.MaxForce).toBe(DodgeController.DashMaxForce)
		expect(root:FindFirstChild("DodgeAttachment")).never.toBeNil()
	end)

	it("removes the push and its attachment when the dash time is up", function()
		local model, humanoid, root = body()
		DodgeController.dash(model, humanoid, root, Vector3.xAxis)
		task.wait(DodgeRules.Config.DashSeconds + 0.1)
		expect(root:FindFirstChild("DodgePush")).toBeNil()
		expect(root:FindFirstChild("DodgeAttachment")).toBeNil()
	end)

	it("removes the push at once when the body is ragdolled mid-dash", function()
		local model, humanoid, root = body()
		DodgeController.dash(model, humanoid, root, Vector3.xAxis)
		model:SetAttribute("Ragdolled", true)
		task.wait() -- attribute signals are deferred
		expect(root:FindFirstChild("DodgePush")).toBeNil()
		expect(root:FindFirstChild("DodgeAttachment")).toBeNil()
	end)

	it("keeps pushing when Ragdolled changes to anything but true", function()
		local model, humanoid, root = body()
		DodgeController.dash(model, humanoid, root, Vector3.xAxis)
		model:SetAttribute("Ragdolled", false)
		task.wait()
		expect(root:FindFirstChild("DodgePush")).never.toBeNil()
	end)

	-- A loose limb moving at dash speed, the way a body is when the knockout lands mid-dash.
	local function movingLimb(model: Model): BasePart
		local limb = Instance.new("Part")
		limb.Name = "LeftHand"
		limb.Anchored = false
		limb.Parent = model
		model.Parent = workspace
		limb.AssemblyLinearVelocity = Vector3.new(DodgeRules.Config.DashSpeed, -5, 0)
		return limb
	end

	it("takes the dash's sideways speed off the body on a knockout, so it drops in place", function()
		local model, humanoid, root = body()
		local limb = movingLimb(model)
		DodgeController.dash(model, humanoid, root, Vector3.xAxis)
		model:SetAttribute("Ragdolled", true)
		task.wait()
		local v = limb.AssemblyLinearVelocity
		expect(math.abs(v.X)).toBeLessThan(0.01)
		expect(math.abs(v.Z)).toBeLessThan(0.01)
		expect(v.Y).toBeLessThan(-1) -- falling is left alone (gravity may add to it where physics runs)
	end)

	it("still stops the slide when the knockout lands just after the push, while the dash speed carries", function()
		local model, humanoid, root = body()
		local limb = movingLimb(model)
		DodgeController.dash(model, humanoid, root, Vector3.xAxis)
		task.wait(DodgeRules.Config.DashSeconds + 0.03)
		limb.AssemblyLinearVelocity = Vector3.new(DodgeRules.Config.DashSpeed, -5, 0)
		model:SetAttribute("Ragdolled", true)
		task.wait()
		expect(math.abs(limb.AssemblyLinearVelocity.X)).toBeLessThan(0.01)
	end)

	it("leaves a later knockout alone once the dash has settled", function()
		local model, humanoid, root = body()
		local limb = movingLimb(model)
		DodgeController.dash(model, humanoid, root, Vector3.xAxis)
		task.wait(DodgeRules.Config.DashSeconds + DodgeController.SettleSeconds + 0.1)
		limb.AssemblyLinearVelocity = Vector3.new(20, 0, 0)
		model:SetAttribute("Ragdolled", true)
		task.wait()
		expect(limb.AssemblyLinearVelocity.X).toBeCloseTo(20, 1)
	end)

	it("does not touch the body's speed when a dash ends normally", function()
		local model, humanoid, root = body()
		local limb = movingLimb(model)
		DodgeController.dash(model, humanoid, root, Vector3.xAxis)
		task.wait(DodgeRules.Config.DashSeconds + DodgeController.SettleSeconds + 0.1)
		expect(limb.AssemblyLinearVelocity.X).toBeCloseTo(DodgeRules.Config.DashSpeed, 1)
	end)

	it("does not push a body that is already ragdolled", function()
		local model, humanoid, root = body()
		model:SetAttribute("Ragdolled", true)
		DodgeController.dash(model, humanoid, root, Vector3.xAxis)
		expect(root:FindFirstChild("DodgePush")).toBeNil()
		expect(root:FindFirstChild("DodgeAttachment")).toBeNil()
	end)
end)

describe("DodgeController.dash on your own screen", function()
	local realGun, realView, realPlay = Viewmodel.dodge, DodgeLean.rollCamera, Sfx.play
	local gun: { Vector3 }, view: { Vector3 }, played: { string } = {}, {}, {}
	local model: Model

	beforeEach(function()
		gun, view, played = {}, {}, {}
		Viewmodel.dodge = function(direction: Vector3)
			table.insert(gun, direction)
		end
		DodgeLean.rollCamera = function(direction: Vector3)
			table.insert(view, direction)
		end
		Sfx.play = function(name: string)
			table.insert(played, name)
			return true
		end
		model = Instance.new("Model")
	end)

	afterEach(function()
		Viewmodel.dodge, DodgeLean.rollCamera, Sfx.play = realGun, realView, realPlay
		model:Destroy()
	end)

	local function dash(direction: Vector3): BasePart
		local root = Instance.new("Part")
		root.Anchored = true
		root.Parent = model
		local humanoid = Instance.new("Humanoid")
		humanoid.Parent = model
		DodgeController.dash(model, humanoid, root, direction)
		return root
	end

	it("starts the gun's dodge and the view's tilt with the push, along the dash", function()
		local direction = Vector3.new(0.6, 0, -0.8)
		-- Nothing waits here: the gun and the view have to be moving by the time the push is there.
		expect(dash(direction):FindFirstChild("DodgePush")).never.toBeNil()
		expect(gun).toEqual({ direction })
		expect(view).toEqual({ direction })
	end)

	it("is heard with the push, once (#181)", function()
		dash(Vector3.xAxis)
		expect(played).toEqual({ "Dodge" })
	end)

	it("starts none of them on a body that is already ragdolled", function()
		model:SetAttribute("Ragdolled", true)
		dash(Vector3.xAxis)
		expect(#gun).toBe(0)
		expect(#view).toBe(0)
		expect(#played).toBe(0)
	end)
end)
