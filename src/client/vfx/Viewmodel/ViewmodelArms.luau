--!strict
-- The first-person arms (#82): copies of the local player's own R15 arms, so the hands holding the weapon wear
-- their skin colour and shirt, the way Rivals shows your avatar's arms. Viewmodel scales them with the weapon.
--   * Drawn bigger than the weapon's scale (Viewmodel.ARMS_SIZE) so they reach in from the screen's bottom edge.
--   * Built in the weapon's own units around its grip (the weapon model's pivot: barrel -Z, up +Y).
--   * The right hand's GripAttachment sits on POSE.Right.grip and the left one's on POSE.Left.grip; each forearm and
--     upper arm hangs off the hand through the rig's wrist and elbow attachments, bent by `wrist` and `elbow`.
--   * A plain round sleeve goes on from each elbow (#443): the arms end in the picture, the sleeves run out of it.
--   * No joints, constraints, scripts or layered-clothing wraps; anchored, out of physics, queries and shadows.
--   * A Humanoid in the model makes the classic Shirt draw on the arms; it shows no name or health and runs no
--     state machine.
-- Spec: tests/unit/client/vfx/Viewmodel/ViewmodelArms.spec.luau

local ViewmodelArms = {}

-- `lean`: see ViewmodelCard.blend.
export type Side = { grip: CFrame, wrist: CFrame, elbow: CFrame, lean: number? }
export type Pose = { Right: Side, Left: Side }
export type Arm = { hand: BasePart, lower: BasePart, upper: BasePart, sleeve: BasePart }

ViewmodelArms.PARTS = table.freeze({
	"RightHand",
	"RightLowerArm",
	"RightUpperArm",
	"LeftHand",
	"LeftLowerArm",
	"LeftUpperArm",
})

-- How far a sleeve goes, times the way from elbow to shoulder: then its end stays off the screen up to a field of view
-- of 110, also while the gun swaps or reloads or a card is thrown. The upper arm itself can't be drawn longer: the
-- skins' own sleeves have a slanted, uneven edge at the elbow, and stretched it tears (#443).
ViewmodelArms.SLEEVE_LENGTH = 8
ViewmodelArms.SLEEVE_WIDTH = 0.85 -- times the upper arm's depth: about as wide as the skin's own sleeve

-- The colour of each skin's sleeve at the shoulder, read off its texture. A skin that isn't here gets Rook's.
local sleeves: { [string]: Color3 } = {
	SirYapsalot = Color3.fromRGB(41, 37, 49),
	CapyBaraBa = Color3.fromRGB(217, 133, 60),
	LilRizzler = Color3.fromRGB(243, 221, 195),
	Gilt = Color3.fromRGB(41, 37, 50),
	Rook = Color3.fromRGB(37, 35, 51),
	Iris = Color3.fromRGB(102, 54, 160),
	Forge = Color3.fromRGB(41, 36, 49),
}
ViewmodelArms.SLEEVES = table.freeze(sleeves)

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
	ChickenBlaster = {
		Right = { grip = CFrame.new(0, 0.22, 0), wrist = deg(15, 0, -20), elbow = deg(30, 0, -10) },
		Left = { grip = CFrame.new(0, 0.68, -1.95) * deg(0, 0, -60), wrist = deg(20, 0, 20), elbow = deg(30, 0, 10) },
	},
	NoodleSniper = {
		Right = { grip = CFrame.new(0, 0.22, 0), wrist = deg(15, 0, -20), elbow = deg(30, 0, -10) },
		Left = { grip = CFrame.new(0, -0.35, -1.75) * deg(0, 0, -60), wrist = deg(20, 0, 20), elbow = deg(30, 0, 10) },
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

-- From the elbow to the shoulder, in the upper arm's own axes.
local function along(upper: BasePart, side: string): (Vector3, Vector3)
	local elbow = attachment(upper, side .. "ElbowRigAttachment").Position
	local way = attachment(upper, side .. "ShoulderRigAttachment").Position - elbow
	return elbow, if way.Magnitude > 1e-3 then way else Vector3.yAxis * upper.Size.Y / 2
end

-- Puts an arm's parts where they go, and its sleeve with them: from the elbow along the upper arm.
function ViewmodelArms.place(arm: Arm, side: string, handAt: CFrame, lowerAt: CFrame, upperAt: CFrame)
	arm.hand.CFrame, arm.lower.CFrame, arm.upper.CFrame = handAt, lowerAt, upperAt
	local elbow, way = along(arm.upper, side)
	local depth: Vector3 = Vector3.zAxis
	arm.sleeve.CFrame = upperAt
		* CFrame.fromMatrix(elbow + way.Unit * arm.sleeve.Size.X / 2, way.Unit, depth:Cross(way).Unit)
end

-- Our skins are textured; a plain body (a bot's, or somebody's avatar) has only its parts' colours.
local function isSkin(upper: BasePart): boolean
	return upper:FindFirstChildOfClass("SurfaceAppearance") ~= nil
end

local function sleeveFor(character: Model, upper: BasePart, side: string): Part
	local _, way = along(upper, side)
	local sleeve = Instance.new("Part")
	sleeve.Name = side .. "Sleeve"
	sleeve.Shape = Enum.PartType.Cylinder
	sleeve.Size = Vector3.new(
		way.Magnitude * ViewmodelArms.SLEEVE_LENGTH,
		upper.Size.Z * ViewmodelArms.SLEEVE_WIDTH,
		upper.Size.Z * ViewmodelArms.SLEEVE_WIDTH
	)
	sleeve.Material = Enum.Material.Plaster -- matt, as the skins are: plastic shines like a pipe
	-- A skin's colours are in its texture; its part's own Color says nothing. A body somebody wears has that player's
	-- name, so SkinService writes the skin's id on it.
	local skin = (character:GetAttribute("SkinId") :: string?) or character.Name
	sleeve.Color = if isSkin(upper) then ViewmodelArms.SLEEVES[skin] or ViewmodelArms.SLEEVES.Rook else upper.Color
	strip(sleeve)
	return sleeve
end

-- Hand on its grip, then forearm and upper arm through the wrist and elbow attachments.
local function pose(arm: Arm, side: string, at: Side)
	local handAt = at.grip * ViewmodelArms.grip(arm.hand, side):Inverse()
	local lowerAt, upperAt = ViewmodelArms.chain(arm.hand, arm.lower, arm.upper, side, handAt, at.wrist, at.elbow)
	ViewmodelArms.place(arm, side, handAt, lowerAt, upperAt)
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
		local sleeve = sleeveFor(character, upper, side)
		pose(
			{ hand = hand, lower = lower, upper = upper, sleeve = sleeve },
			side,
			if side == "Right" then at.Right else at.Left
		)
		sleeve.Parent = model
		if not isSkin(upper) then
			upper.Transparency = 1 -- a stock shoulder sits to the side, so its cut end would stick out beside the sleeve
		end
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
