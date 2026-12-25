--!strict
-- The winner's victory pose (#25) on a small stand-in for an R15 body: the same pose whatever the body was doing.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local AwardsMotion = require(StarterPlayer.StarterPlayerScripts.Client.ui.Awards.AwardsMotion)
local WinnerPose = require(StarterPlayer.StarterPlayerScripts.Client.ui.Awards.WinnerPose)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- Each joint: its name, the two parts, and where it sits on them (a blocky R15 body's numbers).
local JOINTS: { { any } } = {
	{ "Root", "HumanoidRootPart", "LowerTorso", Vector3.new(0, -1, 0), Vector3.new(0, -0.2, 0) },
	{ "Waist", "LowerTorso", "UpperTorso", Vector3.new(0, 0.2, 0), Vector3.new(0, -0.8, 0) },
	{ "Neck", "UpperTorso", "Head", Vector3.new(0, 0.8, 0), Vector3.new(0, -0.6, 0) },
	{ "RightShoulder", "UpperTorso", "RightUpperArm", Vector3.new(1, 0.56, 0), Vector3.new(-0.5, 0.39, 0) },
	{ "RightElbow", "RightUpperArm", "RightLowerArm", Vector3.new(0, -0.33, 0), Vector3.new(0, 0.26, 0) },
	{ "RightWrist", "RightLowerArm", "RightHand", Vector3.new(0, -0.5, 0), Vector3.new(0, 0.13, 0) },
	{ "LeftShoulder", "UpperTorso", "LeftUpperArm", Vector3.new(-1, 0.56, 0), Vector3.new(0.5, 0.39, 0) },
	{ "LeftElbow", "LeftUpperArm", "LeftLowerArm", Vector3.new(0, -0.33, 0), Vector3.new(0, 0.26, 0) },
	{ "LeftWrist", "LeftLowerArm", "LeftHand", Vector3.new(0, -0.5, 0), Vector3.new(0, 0.13, 0) },
	{ "RightHip", "LowerTorso", "RightUpperLeg", Vector3.new(0.5, -0.2, 0), Vector3.new(0, 0.42, 0) },
}

-- Sir Yapsalot's numbers. Our skins have narrow shoulders and short arms, and the cape is part of the chest.
local SKIN: { { any } } = {
	{ "Root", "HumanoidRootPart", "LowerTorso", Vector3.new(0, -1, 0), Vector3.new(0.02, -0.07, 0.04) },
	{ "Waist", "LowerTorso", "UpperTorso", Vector3.new(0.02, 0.24, 0.04), Vector3.new(0.05, -0.04, -0.33) },
	{ "Neck", "UpperTorso", "Head", Vector3.new(0.05, 1.03, -0.33), Vector3.new(0.14, -0.71, -0.1) },
	{ "RightShoulder", "UpperTorso", "RightUpperArm", Vector3.new(0.51, 0.73, -0.33), Vector3.new(-0.15, 0.25, 0) },
	{ "RightElbow", "RightUpperArm", "RightLowerArm", Vector3.new(0.16, -0.25, 0), Vector3.new(-0.05, 0.17, 0) },
	{ "RightWrist", "RightLowerArm", "RightHand", Vector3.new(0.06, -0.16, -0.08), Vector3.new(-0.07, 0.27, 0.05) },
}

-- `upgraded`: with the joints avatars get from 2027 (AnimationConstraint between attachments).
local function rig(upgraded: boolean?, joints: { { any } }?): Model
	local body = Instance.new("Model")
	local function part(name: string): BasePart
		local found = body:FindFirstChild(name)
		if found then
			return found :: BasePart
		end
		local new = Instance.new("Part")
		new.Name = name
		new.Size = Vector3.one
		new.Parent = body
		return new
	end
	for _, joint in joints or JOINTS do
		local a, b = part(joint[2]), part(joint[3])
		if upgraded then
			local from, to = Instance.new("Attachment"), Instance.new("Attachment")
			from.Position, to.Position = joint[4], joint[5]
			from.Parent, to.Parent = a, b
			local link = Instance.new("AnimationConstraint")
			link.Name = joint[1]
			link.Attachment0, link.Attachment1 = from, to
			link.Parent = b
		else
			local link = Instance.new("Motor6D")
			link.Name = joint[1]
			link.C0, link.C1 = CFrame.new(joint[4]), CFrame.new(joint[5])
			link.Part0, link.Part1 = a, b
			link.Parent = b
		end
	end
	return body
end

local function at(body: Model, name: string): Vector3
	return (body:FindFirstChild(name) :: BasePart).Position
end

describe("WinnerPose.apply", function()
	it("raises one fist beside the head and flexes the other at the shoulder", function()
		local body = rig()
		WinnerPose.apply(body)
		local head, chest = at(body, "Head"), at(body, "UpperTorso")
		expect(at(body, "RightHand").Y).toBeGreaterThan(head.Y + 0.4)
		expect(at(body, "RightHand").X).toBeGreaterThan(head.X + 0.8) -- clear of the face
		expect(at(body, "LeftHand").Y).toBeGreaterThan(chest.Y)
		expect(at(body, "LeftHand").Y).toBeLessThan(head.Y)
		expect(at(body, "LeftHand").Z).toBeLessThan(chest.Z) -- characters face -Z: in front of them
		expect(head.Y).toBeGreaterThan(chest.Y + 1)
	end)

	it("keeps the fist clear of the face on our skins, whose arms are short", function()
		local body = rig(false, SKIN)
		WinnerPose.apply(body)
		local fist, head = at(body, "RightHand"), at(body, "Head")
		expect(fist.X - head.X).toBeGreaterThan(0.9) -- half a head and half a fist are 0.8
		expect(fist.Y).toBeGreaterThan(head.Y)
	end)

	it("is the same for a body that lies limp on the floor", function()
		local standing, limp = rig(), rig()
		for i, item in limp:GetDescendants() do
			if item:IsA("Motor6D") then
				item.Enabled = false
			elseif item:IsA("BasePart") then
				item.CFrame = CFrame.new(i % 3, 0, i % 5) * CFrame.Angles(i, 2 * i, 0)
			end
		end
		WinnerPose.apply(standing)
		WinnerPose.apply(limp)
		for _, name in { "Head", "RightHand", "LeftHand", "RightUpperLeg" } do
			local a = at(standing, name) - at(standing, "HumanoidRootPart")
			local b = at(limp, name) - at(limp, "HumanoidRootPart")
			expect((a - b).Magnitude).toBeLessThan(0.01)
		end
	end)

	it("is the same on an avatar with the new joints", function()
		local old, new = rig(), rig(true)
		WinnerPose.apply(old)
		WinnerPose.apply(new)
		expect((at(old, "RightHand") - at(new, "RightHand")).Magnitude).toBeLessThan(0.01)
		expect((at(old, "RightHand") - at(old, "Head")).Magnitude).toBeGreaterThan(0.8) -- and it is a pose
	end)

	it("keeps a hat on the head, also when its weld starts at the hat", function()
		local body = rig()
		local hat = Instance.new("Part")
		hat.Name = "Handle"
		hat.Parent = body
		local weld = Instance.new("Weld")
		weld.Part0, weld.Part1 = hat, body:FindFirstChild("Head") :: BasePart
		weld.C1 = CFrame.new(0, 0.7, 0)
		weld.Parent = hat
		WinnerPose.apply(body)
		local head = body:FindFirstChild("Head") :: BasePart
		expect((head.CFrame:PointToObjectSpace(hat.Position) - Vector3.new(0, 0.7, 0)).Magnitude).toBeLessThan(0.01)
	end)

	it("moves the arms, the head and the cape while it cheers, and puts its feet back where they stood", function()
		local body = rig()
		local shin = Instance.new("Part")
		shin.Name, shin.Size, shin.Parent = "RightFoot", Vector3.one, body
		local ankle = Instance.new("Motor6D")
		ankle.Name = "RightAnkle"
		ankle.C0, ankle.C1 = CFrame.new(0, -1, 0), CFrame.new()
		ankle.Part0, ankle.Part1, ankle.Parent = body:FindFirstChild("RightUpperLeg") :: BasePart, shin, shin
		local cape = Instance.new("Bone")
		cape.Name = "Cape"
		cape.Parent = body:FindFirstChild("UpperTorso")
		local dancer = WinnerPose.rig(body) :: WinnerPose.Rig
		WinnerPose.place(dancer, math.huge, 0)
		local rest = at(body, "RightHand")
		local ground = at(body, "RightFoot").Y
		expect(cape.Transform).toEqual(CFrame.identity)
		WinnerPose.place(dancer, AwardsMotion.CHEER + 0.3, 0)
		expect((at(body, "RightHand") - rest).Magnitude).toBeGreaterThan(0.1)
		expect(cape.Transform).never.toEqual(CFrame.identity)
		WinnerPose.place(dancer, 1.5, 0)
		expect(math.abs(at(body, "RightFoot").Y - ground)).toBeLessThan(0.05)
		WinnerPose.place(dancer, math.huge, 0)
		expect((at(body, "RightHand") - rest).Magnitude).toBeLessThan(0.001) -- exactly back
	end)

	it("moves the white copies with the body, twice as far away", function()
		local body = rig()
		local dancer = WinnerPose.rig(body) :: WinnerPose.Rig
		local white = Instance.new("Part")
		local head = body:FindFirstChild("Head") :: BasePart
		local eye, side = Vector3.new(0, 1, -9), Vector3.new(0.2, 0, 0)
		dancer.eye = eye
		dancer.copies[head] = { { part = white, offset = side } }
		WinnerPose.place(dancer, AwardsMotion.CHEER + 0.3, 0)
		expect((white.Position - (2 * head.Position - eye + side)).Magnitude).toBeLessThan(0.001)
	end)

	it("knows every pose AwardsMotion asks for", function()
		for step = 0, 600 do
			local from, to = AwardsMotion.pose(step / 100)
			expect(WinnerPose.POSES[from]).toBeDefined()
			expect(WinnerPose.POSES[to]).toBeDefined()
		end
	end)

	it("leaves a body without a root alone", function()
		local body = Instance.new("Model")
		local head = Instance.new("Part")
		head.Position = Vector3.new(1, 2, 3)
		head.Parent = body
		WinnerPose.apply(body)
		expect(head.Position).toEqual(Vector3.new(1, 2, 3))
	end)
end)
