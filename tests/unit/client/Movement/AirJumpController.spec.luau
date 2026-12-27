--!strict
-- When a jump press in mid-air does nothing, whatever the cards say: during a banana peel spin (#66) and on a toaster
-- throw (#244, waleedA13's decision 2026-12-24). How many air jumps and how high: AirJumpRules.spec.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local PushBody = require(ReplicatedStorage.Shared.Movement.PushBody)
local AirJumpController = require(StarterPlayer.StarterPlayerScripts.Client.Movement.AirJumpController)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local made: { Model } = {}

-- Not in Workspace, so nothing moves it.
local function body(): (Model, BasePart)
	local model = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Position = Vector3.new(0, 3, 0)
	root.Parent = model
	Instance.new("Humanoid").Parent = model
	model.PrimaryPart = root
	table.insert(made, model)
	return model, root
end

afterEach(function()
	for _, model in made do
		model:Destroy()
	end
	table.clear(made)
end)

describe("AirJumpController.refused", function()
	it("is on while the toaster throws the body, until the throw is over", function()
		local model, root = body()
		expect(AirJumpController.refused(model)).toBe(false)
		PushBody.throw(model, Vector3.new(30, 0, 0), 17)
		expect(AirJumpController.refused(model)).toBe(true)
		local dash = Instance.new("LinearVelocity") -- a dodge ends the throw
		dash.Name = "DodgePush"
		dash.Parent = root
		task.wait()
		expect(AirJumpController.refused(model)).toBe(false)
	end)

	it("is on while spinning on a peel, and off during a trampoline's push", function()
		local model = body()
		PushBody.start(model, Vector3.xAxis, 32, 17)
		expect(AirJumpController.refused(model)).toBe(false)
		model:SetAttribute("SpinEndsAt", workspace:GetServerTimeNow() + 5)
		expect(AirJumpController.refused(model)).toBe(true)
	end)
end)

return nil
