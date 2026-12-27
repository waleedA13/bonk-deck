--!strict
-- When a held jump may slow this player's own fall (Gravity Is Optional, #205): not on a toaster throw (#244,
-- waleedA13's decision 2026-12-24, the same rule as air jumps), a banana peel spin or a knocked-out body. How much
-- slower: GlideRules.spec.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local PushBody = require(ReplicatedStorage.Shared.Movement.PushBody)
local GlideController = require(StarterPlayer.StarterPlayerScripts.Client.Movement.GlideController)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local made: { Model } = {}

-- Not in Workspace, so nothing moves it.
local function body(): (Model, Humanoid, BasePart)
	local model = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Position = Vector3.new(0, 3, 0)
	root.Parent = model
	local humanoid = Instance.new("Humanoid")
	humanoid.Parent = model
	model.PrimaryPart = root
	table.insert(made, model)
	return model, humanoid, root
end

afterEach(function()
	for _, model in made do
		model:Destroy()
	end
	table.clear(made)
end)

describe("GlideController.mayGlide", function()
	it("is off while the toaster throws the body, and back on when the throw is over", function()
		local model, humanoid, root = body()
		expect(GlideController.mayGlide(model, humanoid, root)).toBe(true)
		PushBody.throw(model, Vector3.new(30, 0, 0), 17)
		expect(GlideController.mayGlide(model, humanoid, root)).toBe(false)
		local dash = Instance.new("LinearVelocity") -- a dodge ends the throw
		dash.Name = "DodgePush"
		dash.Parent = root
		task.wait()
		expect(GlideController.mayGlide(model, humanoid, root)).toBe(true)
	end)

	it("stays on during a trampoline's push, which keeps its extra distance", function()
		local model, humanoid, root = body()
		PushBody.start(model, Vector3.xAxis, 32, 17)
		expect(GlideController.mayGlide(model, humanoid, root)).toBe(true)
	end)

	it("is off while spinning on a peel, knocked out or held in place", function()
		local model, humanoid, root = body()
		model:SetAttribute("SpinEndsAt", workspace:GetServerTimeNow() + 5)
		expect(GlideController.mayGlide(model, humanoid, root)).toBe(false)
		model:SetAttribute("SpinEndsAt", nil)
		model:SetAttribute("Ragdolled", true)
		expect(GlideController.mayGlide(model, humanoid, root)).toBe(false)
		model:SetAttribute("Ragdolled", nil)
		root.Anchored = true
		expect(GlideController.mayGlide(model, humanoid, root)).toBe(false)
		root.Anchored = false
		humanoid.Health = 0
		expect(GlideController.mayGlide(model, humanoid, root)).toBe(false)
	end)
end)

return nil
