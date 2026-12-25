--!strict
-- The winner's body on the awards screen (#25): it pops up, strikes a pose and cheers. A ViewportFrame runs no joints
-- and no animations, so this places every part itself from the joints' own offsets: the same whatever the body was
-- doing, a limp ragdoll included. AwardsMotion says which pose when; the arms and the cape follow the chest a little
-- late, which is what makes it look alive.
-- Spec: tests/unit/client/ui/Awards/WinnerPose.spec.luau

local AwardsMotion = require(script.Parent.AwardsMotion)

local WinnerPose = {}

type Pose = { [string]: Vector3 } -- degrees by joint name (CFrame.Angles order); every other joint rests

-- Adds the legs: bent by `bend` with flat feet, `wide` apart.
local function legs(pose: Pose, bend: number, wide: number): Pose
	for side, out in { Right = wide, Left = -wide } :: { [string]: number } do
		pose[side .. "Hip"] = Vector3.new(bend, 0, out)
		pose[side .. "Knee"] = Vector3.new(-2 * bend, 0, 0)
		pose[side .. "Ankle"] = Vector3.new(bend, 0, -out)
	end
	return pose
end

-- The body faces -Z, so its right arm is on the picture's left. Chosen by eye on our seven skins and the bots' block
-- body: the skins' arms are so short that a fist straight up ends in the face or behind a big head.
WinnerPose.POSES = {
	Victory = legs({
		Root = Vector3.new(0, 20, 0),
		Waist = Vector3.new(-6, 4, 8),
		Neck = Vector3.new(4, -22, 2), -- back to the camera
		RightShoulder = Vector3.new(30, 0, 142),
		RightElbow = Vector3.new(0, 0, -20),
		LeftShoulder = Vector3.new(35, -10, -32),
		LeftElbow = Vector3.new(92, 0, 0),
	}, 8, 5),
	Hidden = legs({
		Root = Vector3.new(0, 20, 0),
		Waist = Vector3.new(-24, 0, 0),
		Neck = Vector3.new(10, -10, 0),
		RightShoulder = Vector3.new(25, 0, 25),
		RightElbow = Vector3.new(50, 0, 0),
		LeftShoulder = Vector3.new(25, 0, -25),
		LeftElbow = Vector3.new(50, 0, 0),
	}, 30, 4),
	Pop = legs({
		Root = Vector3.new(0, 14, 0),
		Waist = Vector3.new(8, 0, 4),
		Neck = Vector3.new(8, -16, -4),
		RightShoulder = Vector3.new(15, 0, 136),
		RightElbow = Vector3.new(0, 0, -30),
		LeftShoulder = Vector3.new(15, 0, -128),
		LeftElbow = Vector3.new(0, 0, 25),
		Cape = Vector3.new(-24, 0, 0),
		Capehem = Vector3.new(-14, 0, 0),
	}, 0, 4),
	Squash = legs({
		Root = Vector3.new(0, 20, 0),
		Waist = Vector3.new(-20, 2, 4),
		Neck = Vector3.new(12, -20, 4),
		RightShoulder = Vector3.new(35, 0, 75),
		RightElbow = Vector3.new(0, 0, 45),
		LeftShoulder = Vector3.new(35, 0, -60),
		LeftElbow = Vector3.new(60, 0, 0),
		Cape = Vector3.new(14, 0, 0),
	}, 30, 8),
	Wind = legs({ -- the fist drawn back
		Root = Vector3.new(0, 26, 0),
		Waist = Vector3.new(-14, 10, -4),
		Neck = Vector3.new(8, -32, 6),
		RightShoulder = Vector3.new(20, 0, 60),
		RightElbow = Vector3.new(95, 0, 20),
		LeftShoulder = Vector3.new(30, -20, -30),
		LeftElbow = Vector3.new(95, 0, 0),
		Cape = Vector3.new(8, 0, 0),
	}, 18, 6),
	Punch = legs({ -- and up into the air
		Root = Vector3.new(0, 12, 0),
		Waist = Vector3.new(6, -4, 17),
		Neck = Vector3.new(8, -14, -12),
		RightShoulder = Vector3.new(22, 0, 138),
		RightElbow = Vector3.new(0, 0, -26),
		LeftShoulder = Vector3.new(10, 0, -62),
		LeftElbow = Vector3.new(80, 0, 0),
		Cape = Vector3.new(-14, 0, 4),
		Capehem = Vector3.new(-8, 0, 0),
	}, 8, 9),
	Coil = legs({ -- both arms down
		Root = Vector3.new(0, 14, 0),
		Waist = Vector3.new(-14, 0, 0),
		Neck = Vector3.new(8, -14, 0),
		RightShoulder = Vector3.new(30, 0, 45),
		RightElbow = Vector3.new(60, 0, 0),
		LeftShoulder = Vector3.new(30, 0, -45),
		LeftElbow = Vector3.new(60, 0, 0),
		Cape = Vector3.new(8, 0, 0),
	}, 18, 6),
	Flex = legs({ -- and both fists high: a V, as straight up they end behind a big head
		Root = Vector3.new(0, 6, 0),
		Waist = Vector3.new(9, 0, 0),
		Neck = Vector3.new(0, -6, -8),
		RightShoulder = Vector3.new(15, 0, 136),
		RightElbow = Vector3.new(0, 0, -26),
		LeftShoulder = Vector3.new(15, 0, -128),
		LeftElbow = Vector3.new(0, 0, 24),
		Cape = Vector3.new(-14, 0, 0),
		Capehem = Vector3.new(-8, 0, 0),
	}, 8, 11),
} :: { [string]: Pose }

-- Seconds a joint comes behind the hips.
local LATE: { [string]: number } = {
	Waist = 0.025,
	RightShoulder = 0.04,
	LeftShoulder = 0.04,
	Neck = 0.05,
	RightElbow = 0.06,
	LeftElbow = 0.06,
	Cape = 0.12,
	Capehem = 0.17,
	Plume = 0.1,
}

-- Between the cheers they dance on the spot, down in the knees on every beat: how far, how long one swing takes, and where in it it starts.
local BEAT = 0.7 -- seconds; two to a cheer
local ALIVE: { [string]: { turn: Vector3, period: number, phase: number } } = {
	RightHip = { turn = Vector3.new(7, 0, 0), period = BEAT, phase = 0 },
	RightKnee = { turn = Vector3.new(-14, 0, 0), period = BEAT, phase = 0 },
	RightAnkle = { turn = Vector3.new(7, 0, 0), period = BEAT, phase = 0 },
	LeftHip = { turn = Vector3.new(7, 0, 0), period = BEAT, phase = 0 },
	LeftKnee = { turn = Vector3.new(-14, 0, 0), period = BEAT, phase = 0 },
	LeftAnkle = { turn = Vector3.new(7, 0, 0), period = BEAT, phase = 0 },
	Waist = { turn = Vector3.new(0, 11, 8), period = 2 * BEAT, phase = 0 },
	Neck = { turn = Vector3.new(0, -9, -8), period = 2 * BEAT, phase = -0.06 },
	RightShoulder = { turn = Vector3.new(0, 0, 10), period = BEAT, phase = -0.1 },
	RightElbow = { turn = Vector3.new(0, 0, -12), period = BEAT, phase = -0.2 },
	LeftShoulder = { turn = Vector3.new(10, 0, 0), period = BEAT, phase = 0.4 },
	LeftElbow = { turn = Vector3.new(12, 0, 0), period = BEAT, phase = 0.3 },
	Cape = { turn = Vector3.new(-7, 0, 6), period = 2 * BEAT, phase = -0.12 },
	Capehem = { turn = Vector3.new(-9, 0, 8), period = 2 * BEAT, phase = -0.25 },
	Plume = { turn = Vector3.new(6, 0, 5), period = 1.3, phase = 0.4 },
}

local HOP = 0.12 -- a jump, of the body's height

type Copy = { part: BasePart, offset: Vector3 }
type Link = { -- part = parent * before * the joint's turn * after
	joint: string,
	part: BasePart,
	parent: number, -- in `links`; 0 is the root
	before: CFrame,
	after: CFrame,
	turned: boolean, -- the joint was found from its far end
}
type BoneLink = { name: string, bones: { Bone }, rest: CFrame }

export type Rig = {
	root: BasePart,
	base: CFrame,
	links: { Link }, -- a parent always comes before its children
	frames: { CFrame }, -- where each link's part is now
	feet: { number },
	ground: number, -- how far the feet reach below the root in the calm pose
	height: number,
	bones: { BoneLink },
	copies: { [BasePart]: { Copy } }, -- the white edge: twice as far from the eye, each a little to one side
	eye: Vector3,
}

-- The height of a box's highest (1) or lowest (-1) point, however it is turned.
function WinnerPose.reach(frame: CFrame, size: Vector3, side: number): number
	local half = size / 2
	return frame.Position.Y
		+ side
			* (math.abs(frame.RightVector.Y) * half.X + math.abs(frame.UpVector.Y) * half.Y + math.abs(
				frame.LookVector.Y
			) * half.Z)
end

type Joint = { name: string, a: BasePart, b: BasePart, before: CFrame, after: CFrame }

local function joints(body: Model): { Joint }
	local found: { Joint } = {}
	local function add(name: string, a: Instance?, b: Instance?, before: CFrame, after: CFrame)
		if a and b and a:IsA("BasePart") and b:IsA("BasePart") then
			table.insert(found, { name = name, a = a, b = b, before = before, after = after })
		end
	end
	for _, joint in body:GetDescendants() do
		if joint:IsA("JointInstance") then
			add(joint.Name, joint.Part0, joint.Part1, joint.C0, joint.C1:Inverse())
		elseif joint:IsA("AnimationConstraint") then -- every avatar's joints from February 2027
			local from, to = joint.Attachment0, joint.Attachment1
			if from and to then
				add(joint.Name, from.Parent, to.Parent, from.CFrame, to.CFrame:Inverse())
			end
		elseif joint:IsA("WeldConstraint") and joint.Part0 and joint.Part1 then
			add("", joint.Part0, joint.Part1, joint.Part0.CFrame:ToObjectSpace(joint.Part1.CFrame), CFrame.identity)
		end
	end
	return found
end

-- The joint's turn in degrees at `t`, `out` seconds into the way out.
local function angles(name: string, t: number, out: number): Vector3
	local from, to, share = AwardsMotion.pose(t - (LATE[name] or 0))
	local poses = WinnerPose.POSES
	local turn = (poses[from][name] or Vector3.zero):Lerp(poses[to][name] or Vector3.zero, share)
	local alive = ALIVE[name]
	if alive then
		turn += alive.turn * AwardsMotion.sway(t, AwardsMotion.TITLE, alive.period, alive.phase)
	end
	if out > 0 then
		turn = turn:Lerp(poses.Hidden[name] or Vector3.zero, AwardsMotion.leave(out, "Winner"))
	end
	return turn
end

local function rotation(turn: Vector3): CFrame
	return CFrame.Angles(math.rad(turn.X), math.rad(turn.Y), math.rad(turn.Z))
end

-- Works out where every part goes, from the root outwards. Returns how low the feet reach.
local function solve(rig: Rig, t: number, out: number): number
	for i, link in rig.links do
		local parent = if link.parent == 0 then CFrame.identity else rig.frames[link.parent]
		local turn = if link.joint == "" then CFrame.identity else rotation(angles(link.joint, t, out))
		local step = link.before * turn * link.after
		rig.frames[i] = parent * (if link.turned then step:Inverse() else step)
	end
	local low = math.huge
	for _, foot in rig.feet do
		low = math.min(low, WinnerPose.reach(rig.frames[foot], rig.links[foot].part.Size, -1))
	end
	return low
end

-- Reads a character that is not in the world, once. Nil without a HumanoidRootPart.
function WinnerPose.rig(body: Model): Rig?
	local root = body:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return nil
	end
	local rig: Rig = {
		root = root,
		base = CFrame.new(root.Position),
		links = {},
		frames = {},
		feet = {},
		ground = 0,
		height = 0,
		bones = {},
		copies = {},
		eye = Vector3.zero,
	}
	local all = joints(body)
	local index: { [BasePart]: number } = { [root] = 0 }
	local found = true
	while found do
		found = false
		for _, joint in all do
			local turned = index[joint.b] ~= nil
			local near, far = if turned then joint.b else joint.a, if turned then joint.a else joint.b
			if index[near] and not index[far] then
				table.insert(rig.links, {
					joint = joint.name,
					part = far,
					parent = index[near],
					before = joint.before,
					after = joint.after,
					turned = turned,
				})
				index[far], found = #rig.links, true
				if string.find(far.Name, "Foot$") then
					table.insert(rig.feet, #rig.links)
				end
			end
		end
	end
	for _, bone in body:GetDescendants() do
		if bone:IsA("Bone") and (LATE[bone.Name] or ALIVE[bone.Name]) then
			local rest, above = bone.CFrame.Rotation, bone.Parent
			while above and above:IsA("Bone") do
				rest = above.CFrame.Rotation * rest
				above = above.Parent
			end
			table.insert(rig.bones, { name = bone.Name, bones = { bone }, rest = rest })
		end
	end
	rig.ground = solve(rig, math.huge, 0)
	local head = body:FindFirstChild("Head")
	if #rig.feet > 0 and head and head:IsA("BasePart") and index[head] and index[head] > 0 then
		rig.height = rig.frames[index[head]].Position.Y - rig.ground
	end
	return rig
end

-- Puts every part, bone and white copy where it belongs `t` seconds in. The feet stay on the ground but for a hop.
function WinnerPose.place(rig: Rig, t: number, out: number)
	local low = solve(rig, t, out)
	local up = if low < math.huge then rig.ground - low else 0
	local base = rig.base + Vector3.yAxis * (up + HOP * rig.height * AwardsMotion.hop(t))
	local eye = rig.eye
	local function put(part: BasePart, frame: CFrame)
		part.CFrame = frame
		local copies = rig.copies[part]
		if copies then
			local back = frame + (frame.Position - eye)
			for _, copy in copies do
				copy.part.CFrame = back + copy.offset
			end
		end
	end
	put(rig.root, base)
	for i, link in rig.links do
		put(link.part, base * rig.frames[i])
	end
	for _, link in rig.bones do
		local turn = link.rest:Inverse() * rotation(angles(link.name, t, out)) * link.rest -- its own axes lie anyhow
		for _, bone in link.bones do
			bone.Transform = turn
		end
	end
end

-- The finished pose, once.
function WinnerPose.apply(body: Model)
	local rig = WinnerPose.rig(body)
	if rig then
		WinnerPose.place(rig, math.huge, 0)
	end
end

return WinnerPose
