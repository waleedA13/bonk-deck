--!strict
-- The knockout ragdoll (#12): a knocked-out character goes limp on ball sockets (no blood, no falling apart), and
-- feel's confetti plays on the Knockout event. Ported as our own code from ragdoll-meme-party's
-- src/server/services/RagdollService.luau (its `ragdoll` half; nothing from its third_party/). A knocked-out
-- character never gets up, so there is no recover: the joints and sockets go with the character on respawn.
-- The server sets `Ragdolled = true` on the character; clients only react to it (camera and stars are feel's).
-- Spec: tests/unit/server/Combat/Ragdoll.spec.luau

local Players = game:GetService("Players")

local Ragdoll = {}

-- Joint limits in degrees: loose enough to be funny, tight enough not to fold in half (ragdoll-meme-party's).
local UPPER_ANGLE = 60
local TWIST_LIMIT = 45

-- The root joint stays on so the HumanoidRootPart rides with the body instead of sliding off on its own.
local KEPT_JOINTS = { Root = true, RootJoint = true }

-- Called when a character starts: keep its joints on death, so a knockout ragdolls instead of breaking apart.
function Ragdoll.prepare(model: Model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.BreakJointsOnDeath = false
	end
end

local function addSocket(motor: Motor6D)
	local part0 = motor.Part0 :: BasePart
	local part1 = motor.Part1 :: BasePart

	local a0 = Instance.new("Attachment")
	a0.Name = "RagdollAttachment"
	a0.CFrame = motor.C0
	a0.Parent = part0

	local a1 = Instance.new("Attachment")
	a1.Name = "RagdollAttachment"
	a1.CFrame = motor.C1
	a1.Parent = part1

	local socket = Instance.new("BallSocketConstraint")
	socket.Name = "RagdollSocket"
	socket.Attachment0 = a0
	socket.Attachment1 = a1
	socket.LimitsEnabled = true
	socket.UpperAngle = UPPER_ANGLE
	socket.TwistLimitsEnabled = true
	socket.TwistLowerAngle = -TWIST_LIMIT
	socket.TwistUpperAngle = TWIST_LIMIT
	socket.Parent = part1

	-- Neighbouring limbs overlap at the joint; stop them pushing each other apart.
	local noCollide = Instance.new("NoCollisionConstraint")
	noCollide.Name = "RagdollNoCollide"
	noCollide.Part0 = part0
	noCollide.Part1 = part1
	noCollide.Parent = part1
end

-- Each loose limb is its own assembly and starts on automatic ownership; keep them with the character's player
-- (or the server for a bot). Throws under Server Authority and for parts outside Workspace, so it is pcalled.
local function pinOwnership(model: Model)
	local owner = Players:GetPlayerFromCharacter(model)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.AssemblyRootPart == d and not d.Anchored then
			pcall(d.SetNetworkOwner, d, owner)
		end
	end
end

-- Makes a knocked-out character go limp. Does nothing the second time, or for a model with no Humanoid.
function Ragdoll.knockOut(model: Model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid or model:GetAttribute("Ragdolled") then
		return
	end
	-- Before any joint goes loose, so the Humanoid never sees a broken neck.
	humanoid.RequiresNeck = false
	for _, d in model:GetDescendants() do
		if (d:IsA("Motor6D") or d:IsA("AnimationConstraint")) and KEPT_JOINTS[d.Name] then
			continue
		elseif d:IsA("Motor6D") and d.Enabled and d.Part0 and d.Part1 then
			d.Enabled = false
			addSocket(d)
		elseif d:IsA("AnimationConstraint") and d.Enabled then
			-- Upgraded avatars already have ball sockets; the AnimationConstraint overrides them while on.
			d.Enabled = false
		elseif
			d:IsA("BasePart")
			and d.Name ~= "HumanoidRootPart"
			and not d:FindFirstAncestorOfClass("Accessory") -- colliding hats can prop the body up or fling it
			and not d:FindFirstAncestorOfClass("Tool") -- nor can a held weapon
		then
			d.CanCollide = true
		end
	end
	pinOwnership(model)
	model:SetAttribute("Ragdolled", true)
end

return Ragdoll
