--!strict
-- The killer's pose on the "bonked by" card (#278): both hands on their gun, held under the eyes and pointing at
-- their name. Only for a still copy in a ViewportFrame: it takes the copy's joints out and places the arms
-- itself, whatever the body was doing. Spec: tests/unit/client/ui/Knockouts/KnockoutPose.spec.luau

local KnockoutPose = {}

KnockoutPose.BARREL = Vector3.new(-0.75, 0.25, -0.6).Unit -- from the head: to their left, a little up and forward
local GRIP = Vector3.new(0.1, 0.05, -0.95) -- from between the shoulders, for arms REACH long
local SUPPORT = 0.6 -- how far along the barrel the left hand is
local UNDER = 0.2 -- and how far under it
local REACH = 1.7 -- studs, shoulder to hand
local GUN_LENGTH = 1.15 -- heads, so a long sniper fits the card as well as a pistol
local GUN_WIDE = 0.5 -- shoulder widths, at least: a plain body's thick arms hid a gun sized by its small head
local LOWER = 0.4 -- how far down the gun may go to clear the face: any further and a plain body's thick arms hide it
local SNOUT = 0.3 -- how far a face may stick out past the grip before it hides the gun
local LOWEST = 1.2 -- so then it goes down this far, or the arms don't reach it

type Arm = { upper: BasePart, lower: BasePart, hand: BasePart, shoulder: Vector3, long: number, short: number }

local function part(body: Model, name: string): BasePart?
	local found = body:FindFirstChild(name)
	return if found and found:IsA("BasePart") then found else nil
end

-- An R15 joint's place in `from`, or `height` of its size up where a body has no such attachment.
local function joint(from: BasePart, name: string, height: number): Vector3
	local found = from:FindFirstChild(name .. "RigAttachment")
	return if found and found:IsA("Attachment") then found.Position else Vector3.new(0, from.Size.Y * height, 0)
end

local function arm(body: Model, torso: BasePart, side: string): Arm?
	local upper, lower = part(body, side .. "UpperArm"), part(body, side .. "LowerArm")
	local hand = part(body, side .. "Hand")
	if not (upper and lower and hand) then
		return nil
	end
	local out = (torso.Size.X + upper.Size.X) / 2 * (if side == "Right" then 1 else -1)
	local shoulder = torso:FindFirstChild(side .. "ShoulderRigAttachment")
	local at = if shoulder and shoulder:IsA("Attachment")
		then shoulder.Position
		else Vector3.new(out, torso.Size.Y * 0.35, 0)
	return {
		upper = upper,
		lower = lower,
		hand = hand,
		shoulder = torso.CFrame * at,
		long = (joint(upper, side .. "Shoulder", 0.4) - joint(upper, side .. "Elbow", -0.4)).Magnitude,
		short = (joint(lower, side .. "Elbow", 0.4) - joint(lower, side .. "Wrist", -0.4)).Magnitude
			+ joint(hand, side .. "Wrist", 0.4).Magnitude,
	}
end

-- How wide the body is, arm to arm; 0 without its arms.
function KnockoutPose.shoulders(body: Model): number
	local torso, upper = part(body, "UpperTorso"), part(body, "RightUpperArm")
	return if torso and upper then torso.Size.X + 2 * upper.Size.X else 0
end

-- Where the elbow and the hand go to reach for `target`, the elbow towards `pole`. Too far: a straight arm.
function KnockoutPose.reach(
	from: Vector3,
	target: Vector3,
	long: number,
	short: number,
	pole: Vector3
): (Vector3, Vector3)
	local way = target - from
	local length = math.min(math.max(way.Magnitude, math.abs(long - short) + 0.01), (long + short) * 0.999)
	local along = (long * long - short * short + length * length) / (2 * length)
	local bend = math.sqrt(math.max(long * long - along * along, 0))
	local aim = way.Unit
	return from + aim * along + (pole - aim * pole:Dot(aim)).Unit * bend, from + aim * length
end

-- Hangs `limb` by its point `top` from `from`, with its point `bottom` towards `to`. The line between the two is up to
-- 33 degrees off the limb's own axis (R15 shoulders sit inside the arm).
local function hang(limb: BasePart, top: Vector3, bottom: Vector3, from: Vector3, to: Vector3, facing: CFrame)
	local turn = CFrame.fromRotationBetweenVectors(facing * (bottom - top).Unit, (to - from).Unit)
	limb.CFrame = CFrame.new(from) * turn * facing.Rotation * CFrame.new(-top)
end

-- Gloves and sleeves welded to an arm, which have to come along.
local function worn(body: Model, arms: { [BasePart]: boolean }): { { item: BasePart, on: BasePart, offset: CFrame } }
	local list = {}
	for _, weld in body:GetDescendants() do
		if weld:IsA("JointInstance") or weld:IsA("WeldConstraint") then
			local a, b = weld.Part0, weld.Part1
			for _, pair in { { a, b }, { b, a } } do
				local on, item = pair[1], pair[2]
				if on and item and arms[on] and item.Parent ~= body then
					table.insert(list, { item = item, on = on, offset = on.CFrame:ToObjectSpace(item.CFrame) })
				end
			end
		end
	end
	return list
end

-- Puts `gun` (pivot at its grip, barrel -Z) in the hands of `body`, who looks along `head`. False, with nothing
-- changed, when the body has no R15 arms.
function KnockoutPose.hold(body: Model, gun: Model, head: BasePart): boolean
	local torso = part(body, "UpperTorso")
	local right = torso and arm(body, torso, "Right")
	local left = torso and arm(body, torso, "Left")
	if not (right and left) then
		return false
	end
	local moved: { [BasePart]: boolean } = {}
	for _, side in { right, left } do
		moved[side.upper], moved[side.lower], moved[side.hand] = true, true, true
	end
	local extras = worn(body, moved)
	for _, item in body:GetDescendants() do
		if item:IsA("JointInstance") or item:IsA("Constraint") or item:IsA("WeldConstraint") then
			item:Destroy()
		end
	end

	local facing = head.CFrame.Rotation
	local unit = (right.long + right.short) / REACH
	local grip = (right.shoulder + left.shoulder) / 2 + facing * GRIP * unit
	local barrel = facing * KnockoutPose.BARREL
	local _, size = gun:GetBoundingBox()
	local long = math.max(GUN_LENGTH * head.Size.Y, GUN_WIDE * KnockoutPose.shoulders(body))
	gun:ScaleTo(gun:GetScale() * long / math.max(size.Z, 0.01))
	gun:PivotTo(CFrame.lookAlong(grip, barrel, facing.UpVector))
	local snout = head.Size.Z / 2 - (grip - head.Position):Dot(facing.LookVector) > SNOUT * unit
	local middle, box = gun:GetBoundingBox()
	local up = middle:VectorToObjectSpace(facing.UpVector):Abs()
	local top = (middle.Position - head.Position):Dot(facing.UpVector) + up:Dot(box) / 2
	grip -= facing.UpVector * math.clamp(top + head.Size.Y / 2, 0, (if snout then LOWEST else LOWER) * unit)
	gun:PivotTo(CFrame.lookAlong(grip, barrel, facing.UpVector))
	gun.Parent = body

	local arms: { [string]: Arm } = { Right = right, Left = left }
	for name, side in arms do
		local target = if name == "Right" then grip else grip + (barrel * SUPPORT - facing.UpVector * UNDER) * unit
		local pole = facing * Vector3.new(if name == "Right" then 0.6 else -0.6, -1, 0.1)
		local elbow, hand = KnockoutPose.reach(side.shoulder, target, side.long, side.short, pole)
		local lowerTop, lowerEnd = joint(side.lower, name .. "Elbow", 0.4), joint(side.lower, name .. "Wrist", -0.4)
		local wrist = elbow + (hand - elbow).Unit * (lowerEnd - lowerTop).Magnitude
		hang(
			side.upper,
			joint(side.upper, name .. "Shoulder", 0.4),
			joint(side.upper, name .. "Elbow", -0.4),
			side.shoulder,
			elbow,
			facing
		)
		hang(side.lower, lowerTop, lowerEnd, elbow, wrist, facing)
		hang(side.hand, joint(side.hand, name .. "Wrist", 0.4), Vector3.zero, wrist, hand, facing)
	end
	for _, extra in extras do
		extra.item.CFrame = extra.on.CFrame * extra.offset
	end
	return true
end

return table.freeze(KnockoutPose)
