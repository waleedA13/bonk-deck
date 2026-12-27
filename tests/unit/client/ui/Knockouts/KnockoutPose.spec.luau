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

-- Joints as far off the arm's own axis as on a real R15 body and our skins.
local function jointed(): (Model, Part)
	local body, head = fighter()
	local function joint(on: string, name: string, position: Vector3)
		local attachment = Instance.new("Attachment")
		attachment.Name = name .. "RigAttachment"
		attachment.Position = position
		attachment.Parent = body:FindFirstChild(on)
	end
	local sides: { [string]: number } = { Right = 1, Left = -1 }
	for side, out in sides do
		joint("UpperTorso", side .. "Shoulder", Vector3.new(out, 0.55, 0))
		joint(side .. "UpperArm", side .. "Shoulder", Vector3.new(-0.5 * out, 0.4, 0))
		joint(side .. "UpperArm", side .. "Elbow", Vector3.new(0, -0.37, 0))
		joint(side .. "LowerArm", side .. "Elbow", Vector3.new(0, 0.3, 0.1))
		joint(side .. "LowerArm", side .. "Wrist", Vector3.new(0.2 * out, -0.5, 0))
		joint(side .. "Hand", side .. "Wrist", Vector3.new(0, 0.13, 0))
	end
	return body, head
end

describe("KnockoutPose.hold", function()
	it("keeps shoulders, elbows and wrists together, with no gap in an arm", function()
		local body, head = jointed()
		local held = gun(1)
		expect(KnockoutPose.hold(body, held, head)).toBe(true)
		local function place(on: string, name: string): Vector3
			local limb = body:FindFirstChild(on) :: BasePart
			return limb.CFrame * (limb:FindFirstChild(name .. "RigAttachment") :: Attachment).Position
		end
		for _, side in { "Right", "Left" } do
			for _, pair in
				{
					{ "UpperTorso", side .. "UpperArm", side .. "Shoulder" },
					{ side .. "UpperArm", side .. "LowerArm", side .. "Elbow" },
					{ side .. "LowerArm", side .. "Hand", side .. "Wrist" },
				}
			do
				local gap = (place(pair[1], pair[3]) - place(pair[2], pair[3])).Magnitude
				expect(`{pair[3]} {gap < 0.01}`).toBe(`{pair[3]} true`)
			end
		end
		expect((at(body, "RightHand") - held:GetPivot().Position).Magnitude).toBeLessThan(0.3)
	end)

	it("raises both hands to the gun in front of the chest, whatever the gun's length", function()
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
			expect(math.abs(size.Z - 2)).toBeLessThan(0.05) -- half the shoulders' width
			expect(held:IsDescendantOf(body)).toBe(true) -- so the ink outline goes round it too
		end
	end)

	it("holds the gun under the eyes, and right under the chin of a face that sticks out past it", function()
		local body, head = fighter()
		local held = gun(1)
		KnockoutPose.hold(body, held, head)
		local height = held:GetPivot().Position.Y
		expect(height).toBeLessThan(0.5) -- up at the shoulders (0.6) it hid the eyes
		expect(height).toBeGreaterThan(0.1) -- and right under the chin the arms hid it
		local snouted, long = fighter()
		long.Size = Vector3.new(1.2, 1.2, 3.4)
		local under = gun(1)
		KnockoutPose.hold(snouted, under, long)
		local middle, size = under:GetBoundingBox()
		expect(middle.Position.Y + size.Y / 2).toBeLessThan(long.Position.Y - long.Size.Y / 2)
		expect(under:GetPivot().Position.Y).toBeLessThan(0.1) -- lower than for a flat face
		expect((at(snouted, "RightHand") - under:GetPivot().Position).Magnitude).toBeLessThan(0.3)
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
