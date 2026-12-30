--!strict
-- The first-person arms (#82): copies of the local player's own R15 arms, so the hands holding the weapon wear
-- their skin colour and shirt, the way Rivals shows your avatar's arms. Viewmodel scales them with the weapon.
--   * Drawn bigger than the weapon's scale (Viewmodel.ARMS_SIZE) so they reach in from the screen's bottom edge.
--   * Built in the weapon's own units around its grip (the weapon model's pivot: barrel -Z, up +Y).
--   * The right hand's GripAttachment sits on POSE.Right.grip and the left one's on POSE.Left.grip; each forearm and
--     upper arm hangs off the hand through the rig's wrist and elbow attachments, bent by `wrist` and `elbow`.
--   * No joints, constraints, scripts or layered-clothing wraps; anchored, out of physics, queries and shadows.
--   * A Humanoid in the model makes the classic Shirt draw on the arms; it shows no name or health and runs no
--     state machine.
-- Spec: tests/unit/client/vfx/Viewmodel/ViewmodelArms.spec.luau

local ViewmodelArms = {}

-- `lean`: see ViewmodelCard.blend.
export type Side = { grip: CFrame, wrist: CFrame, elbow: CFrame, lean: number? }
export type Pose = { Right: Side, Left: Side }

ViewmodelArms.PARTS = table.freeze({
	"RightHand",
	"RightLowerArm",
	"RightUpperArm",
	"LeftHand",
	"LeftLowerArm",
	"LeftUpperArm",
})

-- The upper arm is drawn this many times as long: its open shoulder end has to stay off the screen up to a field of view
-- of 110, also while the gun kicks or reloads (#443).
ViewmodelArms.UPPER = 6

local function deg(pitch: number, yaw: number, roll: number): CFrame
	return CFrame.Angles(math.rad(pitch), math.rad(yaw), math.rad(roll))
end

-- Per weapon, in its own units from the grip. A rig hand's grip points the weapon along the hand's -Y, so with no
-- bend the arm runs straight back from the grip; `wrist` and `elbow` tip it down (pitch) and out (roll).
local poses: { [string]: Pose } = {
	-- Two hands round one grip, as a real pistol is held: the left one lies over the right one's fingers, under the
	-- trigger guard. Nearly straight elbows keep the seams of the sleeves shut.
	StarterPistol = {
		Right = { grip = CFrame.new(0, 0.22, 0), wrist = deg(22, 0, -20), elbow = deg(10, 0, -4) },
		Left = {
			grip = CFrame.new(-0.06, -0.06, -0.45) * deg(-15, -62, 6),
			wrist = deg(39, -2, -5),
			elbow = CFrame.identity,
			lean = 30,
		},
	},
	-- The left elbows here bend away from the camera: the other way you look into the open shoulder (#443).
	ChickenBlaster = {
		Right = { grip = CFrame.new(0, 0.22, 0), wrist = deg(15, 0, -20), elbow = deg(30, 0, 0) },
		Left = { grip = CFrame.new(0, 0.68, -1.95) * deg(0, 0, -60), wrist = deg(20, 0, 20), elbow = deg(30, 0, -10) },
	},
	NoodleSniper = {
		Right = { grip = CFrame.new(0, 0.22, 0), wrist = deg(15, 0, -20), elbow = deg(30, 0, -10) },
		Left = { grip = CFrame.new(0, -0.35, -1.75) * deg(0, 0, -60), wrist = deg(20, 0, 20), elbow = deg(30, 0, -10) },
	},
}
ViewmodelArms.POSES = table.freeze(poses)

local function strip(part: BasePart)
	for _, d in part:GetDescendants() do
		if
			d:IsA("JointInstance")
			or d:IsA("Constraint")
			or d:IsA("BaseScript")
			or d:IsA("BaseWrap")
			or d:IsA("ValueBase")
		then
			d:Destroy()
		end
	end
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Massless = true
end

local function attachment(part: BasePart, name: string): CFrame
	local a = part:FindFirstChild(name)
	return if a and a:IsA("Attachment") then a.CFrame else CFrame.identity
end

-- Where a hand holds a tool. Our skins (#30) come without a grip attachment, so they get the stock R15 one:
-- a quarter of the hand down from its centre, turned so the tool points along the hand's -Y.
function ViewmodelArms.grip(hand: BasePart, side: string): CFrame
	local a = hand:FindFirstChild(side .. "GripAttachment")
	if a and a:IsA("Attachment") then
		return a.CFrame
	end
	return CFrame.new(0, -hand.Size.Y / 4, 0) * CFrame.Angles(math.rad(-90), 0, 0)
end

-- Where the forearm and upper arm go for a hand at `handAt`, hung through the rig's wrist and elbow attachments and
-- bent by `wrist` and `elbow`. Viewmodel uses it every frame of a card play (#138) to move the off hand on its own.
function ViewmodelArms.chain(
	hand: BasePart,
	lower: BasePart,
	upper: BasePart,
	side: string,
	handAt: CFrame,
	wrist: CFrame,
	elbow: CFrame
): (CFrame, CFrame)
	local lowerAt = handAt
		* attachment(hand, side .. "WristRigAttachment")
		* wrist
		* attachment(lower, side .. "WristRigAttachment"):Inverse()
	local upperAt = lowerAt
		* attachment(lower, side .. "ElbowRigAttachment")
		* elbow
		* attachment(upper, side .. "ElbowRigAttachment"):Inverse()
	return lowerAt, upperAt
end

-- Hand on its grip, then forearm and upper arm through the wrist and elbow attachments.
local function pose(hand: BasePart, lower: BasePart, upper: BasePart, side: string, at: Side)
	hand.CFrame = at.grip * ViewmodelArms.grip(hand, side):Inverse()
	lower.CFrame, upper.CFrame = ViewmodelArms.chain(hand, lower, upper, side, hand.CFrame, at.wrist, at.elbow)
end

-- Copies `character`'s arms, `size` times their own size, posed by `at` and pivoted at the grip (the origin).
-- Nil if any arm part is missing.
function ViewmodelArms.build(character: Model, at: Pose, size: number): Model?
	for _, name in ViewmodelArms.PARTS do -- check first: the viewmodel retries every frame while arms load
		local part = character:FindFirstChild(name)
		if not part or not part:IsA("BasePart") then
			return nil
		end
	end
	local copies: { [string]: BasePart } = {}
	for _, name in ViewmodelArms.PARTS do
		local source = character:FindFirstChild(name) :: BasePart
		local archivable = source.Archivable
		source.Archivable = true
		local copy = source:Clone()
		source.Archivable = archivable
		strip(copy)
		copies[name] = copy
	end
	local model = Instance.new("Model")
	model.Name = "Arms"
	for _, copy in copies do
		copy.Parent = model
	end
	model:ScaleTo(size) -- before posing: the grips stay in the weapon's units, only the arms grow
	for _, side in { "Right", "Left" } do
		local hand, lower, upper = copies[side .. "Hand"], copies[side .. "LowerArm"], copies[side .. "UpperArm"]
		-- Only the shoulder end moves away: the elbow keeps its distance to the sleeve's edge.
		local more = upper.Size.Y * (ViewmodelArms.UPPER - 1)
		upper.Size += Vector3.new(0, more, 0)
		local elbow = upper:FindFirstChild(side .. "ElbowRigAttachment")
		if elbow and elbow:IsA("Attachment") then
			elbow.Position -= Vector3.new(0, more / 2, 0)
		end
		pose(hand, lower, upper, side, if side == "Right" then at.Right else at.Left)
	end
	local shirt = character:FindFirstChildOfClass("Shirt")
	if shirt then
		shirt:Clone().Parent = model
	end
	local humanoid = Instance.new("Humanoid")
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.EvaluateStateMachine = false
	humanoid.Parent = model
	model.WorldPivot = CFrame.identity
	return model
end

return ViewmodelArms
