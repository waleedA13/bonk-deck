--!strict
-- What this player's client does with a push (#101, #244). The server decided it one trip ago, so an aimed throw is
-- dropped when the body has left the toaster's tray by now: with lag, someone who dodged or stepped off in time would
-- be thrown from the middle of the room. The move itself: PushBody.spec.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local PushBody = require(ReplicatedStorage.Shared.Movement.PushBody)
local PushController = require(StarterPlayer.StarterPlayerScripts.Client.Movement.PushController)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local TRAY = CFrame.new(20, 0, -28)
local SPOT = Vector3.new(9, 0, 6)
local STAND = Vector3.new(0, Config.Push.StandHeight, 0)
local THROW = { at = 0, speed = 40, apexY = 17, target = SPOT, tray = TRAY }

local made: { Model } = {}

local function body(at: Vector3): Model
	local model = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Position = at
	root.Parent = model
	Instance.new("Humanoid").Parent = model
	model.PrimaryPart = root
	table.insert(made, model)
	return model
end

local function held(model: Model): LinearVelocity?
	return (model.PrimaryPart :: BasePart):FindFirstChild("PiecePush") :: LinearVelocity?
end

afterEach(function()
	for _, model in made do
		model:Destroy()
	end
	table.clear(made)
end)

describe("PushController.push", function()
	it("throws a body that still stands on the tray", function()
		local model = body(TRAY.Position + STAND)
		expect(PushController.push(model, THROW)).toBe(true)
		expect(PushBody.thrown(model)).toBe(true)
	end)

	it("leaves a body alone that stepped, dodged or jumped off the tray before the push arrived", function()
		local off = Config.Toaster.TraySize / 2 + 0.5
		for _, moved in { Vector3.new(off, 0, 0), Vector3.new(0, 0, off + 12), Vector3.new(0, 5, 0) } do
			local model = body(TRAY.Position + STAND + moved)
			expect(PushController.push(model, THROW)).toBe(false)
			expect(PushBody.thrown(model)).toBe(false)
			expect(held(model)).toBeNil()
		end
	end)

	it("does every other push wherever the body is by now", function()
		local model = body(Vector3.new(300, 3, 0))
		expect(PushController.push(model, { at = 0, speed = 11, apexY = 8, direction = Vector3.xAxis })).toBe(true)
		expect((held(model) :: LinearVelocity).PlaneVelocity).toEqual(Vector2.new(11, 0))
	end)

	it("does nothing to a character that lost its body", function()
		local model = body(TRAY.Position + STAND);
		(model.PrimaryPart :: BasePart):Destroy()
		expect(PushController.push(model, THROW)).toBe(false)
	end)
end)

return nil
