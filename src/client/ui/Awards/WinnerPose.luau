--!strict
-- The winner's victory pose on the awards screen (#25): one fist up, the other flexed at the shoulder. A
-- ViewportFrame runs no joints, so this places every part itself from the joints' own offsets: the same pose whatever
-- the body was doing, a limp ragdoll included.
-- Spec: tests/unit/client/ui/Awards/WinnerPose.spec.luau

local WinnerPose = {}

local function turn(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

-- By joint name; every other joint rests. The body faces -Z, so its right arm is on the picture's left. Chosen on our
-- seven skins and the bots' block body: the skins' arms are so short that a fist straight up ends in the face.
local POSE: { [string]: CFrame } = {
	Root = turn(0, 20, 0),
	Waist = turn(-6, 4, 8),
	Neck = turn(4, -22, 2), -- back to the camera
	RightShoulder = turn(30, 0, 142),
	RightElbow = turn(0, 0, -20),
	LeftShoulder = turn(15, -25, -12),
	LeftElbow = turn(130, 0, 0),
}

type Link = { a: BasePart, b: BasePart, offset: CFrame } -- b = a * offset

local function links(body: Model): { Link }
	local found: { Link } = {}
	local function add(a: Instance?, b: Instance?, offset: CFrame)
		if a and b and a:IsA("BasePart") and b:IsA("BasePart") then
			table.insert(found, { a = a, b = b, offset = offset })
		end
	end
	for _, joint in body:GetDescendants() do
		local pose = POSE[joint.Name] or CFrame.identity
		if joint:IsA("JointInstance") then
			add(joint.Part0, joint.Part1, joint.C0 * pose * joint.C1:Inverse())
		elseif joint:IsA("AnimationConstraint") then -- every avatar's joints from February 2027
			local from, to = joint.Attachment0, joint.Attachment1
			if from and to then
				add(from.Parent, to.Parent, from.CFrame * pose * to.CFrame:Inverse())
			end
		elseif joint:IsA("WeldConstraint") and joint.Part0 and joint.Part1 then
			add(joint.Part0, joint.Part1, joint.Part0.CFrame:ToObjectSpace(joint.Part1.CFrame))
		end
	end
	return found
end

-- Poses a character that is not in the world, from its HumanoidRootPart outwards.
function WinnerPose.apply(body: Model)
	local root = body:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	local all = links(body) -- before anything moves
	root.CFrame = CFrame.new(root.Position)
	local placed: { [BasePart]: boolean } = { [root] = true }
	local moved = true
	while moved do
		moved = false
		for _, link in all do
			if placed[link.a] and not placed[link.b] then
				link.b.CFrame = link.a.CFrame * link.offset
				placed[link.b], moved = true, true
			elseif placed[link.b] and not placed[link.a] then
				link.a.CFrame = link.b.CFrame * link.offset:Inverse()
				placed[link.a], moved = true, true
			end
		end
	end
end

-- STUBS
export type Rig = { eye: Vector3, copies: { [BasePart]: { { part: BasePart, offset: Vector3 } } } }
WinnerPose.POSES = {} :: { [string]: { [string]: Vector3 } }
function WinnerPose.rig(_body: Model): Rig?
	return { eye = Vector3.zero, copies = {} }
end
function WinnerPose.place(_rig: Rig, _t: number, _out: number) end

return WinnerPose
