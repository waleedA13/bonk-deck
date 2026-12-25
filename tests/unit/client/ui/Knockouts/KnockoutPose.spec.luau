--!strict
-- The killer's hands on their gun, on a plain block body.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local KnockoutPose = require(StarterPlayer.StarterPlayerScripts.Client.ui.Knockouts.KnockoutPose)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function block(parent: Instance, name: string, size: Vector3, at: Vector3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Position = at
	part.Parent = parent
	return part
end

local function fighter(): (Model, Part)
	local body = Instance.new("Model")
	block(body, "UpperTorso", Vector3.new(2, 1.6, 1), Vector3.zero)
	local sides: { [string]: number } = { Right = 1.5, Left = -1.5 }
	for side, x in sides do
		block(body, side .. "UpperArm", Vector3.new(1, 1.2, 1), Vector3.new(x, 0.2, 0))
		block(body, side .. "LowerArm", Vector3.new(1, 1, 1), Vector3.new(x, -0.7, 0))
		block(body, side .. "Hand", Vector3.new(1, 0.3, 1), Vector3.new(x, -1.3, 0))
	end
	return body, block(body, "Head", Vector3.one * 1.2, Vector3.new(0, 1.4, 0))
end

local function gun(length: number): Model
	local model = Instance.new("Model")
	model.PrimaryPart = block(model, "Body", Vector3.new(0.3, 0.5, length), Vector3.new(0, 30, 0))
	return model
end

local function at(body: Model, name: string): Vector3
	return (body:FindFirstChild(name) :: BasePart).Position
end

describe("KnockoutPose.hold", function()
	it("raises both hands to the gun in front of the shoulders, whatever the gun's length", function()
		for _, length in { 1, 6 } do
			local body, head = fighter()
			local held = gun(length)
			expect(KnockoutPose.hold(body, held, head)).toBe(true)
			local grip = held:GetPivot()
			expect((at(body, "RightHand") - grip.Position).Magnitude).toBeLessThan(0.3)
			expect((at(body, "LeftHand") - grip.Position).Magnitude).toBeLessThan(1)
			expect(at(body, "LeftHand").Y).toBeGreaterThan(-0.3) -- it hung at -1.3
			expect(grip.Position.Z).toBeLessThan(-0.5) -- in front of the chest
			expect(grip.LookVector:Dot(KnockoutPose.BARREL)).toBeGreaterThan(0.99)
			local _, size = held:GetBoundingBox()
			expect(math.abs(size.Z - 1.56)).toBeLessThan(0.05)
			expect(held:IsDescendantOf(body)).toBe(true) -- so the ink outline goes round it too
		end
	end)

	it("takes a welded glove along", function()
		local body, head = fighter()
		local hand = body:FindFirstChild("LeftHand") :: BasePart
		local accessory = Instance.new("Accessory")
		accessory.Parent = body
		local glove = block(accessory, "Handle", Vector3.one, hand.Position + Vector3.new(0, 0.2, 0))
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1 = glove, hand
		weld.Parent = glove
		KnockoutPose.hold(body, gun(1), head)
		expect(math.abs((glove.Position - hand.Position).Magnitude - 0.2)).toBeLessThan(0.01)
	end)

	it("leaves a body without arms as it is", function()
		local body, head = fighter()
		local hand = body:FindFirstChild("LeftHand") :: BasePart
		hand.Parent = nil
		local before = at(body, "RightHand")
		local held = gun(1)
		expect(KnockoutPose.hold(body, held, head)).toBe(false)
		expect(at(body, "RightHand")).toEqual(before)
		expect(held.Parent).toBeNil()
	end)
end)

describe("KnockoutPose.reach", function()
	it("keeps both halves of the arm their length, and straightens for something too far", function()
		local pole = Vector3.new(0, -1, 0)
		local elbow, hand = KnockoutPose.reach(Vector3.zero, Vector3.new(1, 0, 0), 0.9, 0.8, pole)
		expect(math.abs(elbow.Magnitude - 0.9)).toBeLessThan(0.001)
		expect(math.abs((hand - elbow).Magnitude - 0.8)).toBeLessThan(0.001)
		expect(elbow.Y).toBeLessThan(0)
		local _, far = KnockoutPose.reach(Vector3.zero, Vector3.new(9, 0, 0), 0.9, 0.8, pole)
		expect(math.abs(far.X - 1.7)).toBeLessThan(0.01)
	end)
end)
