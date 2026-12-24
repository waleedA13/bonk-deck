--!strict
-- Does a map piece's push on a body (#101). Runs wherever the body is simulated: on the player's own client
-- (PushController), and on the server for bots.
-- It sets the upward speed directly and puts the Humanoid in Freefall. Jumping by JumpHeight instead was measured
-- twice as high for a small hop (10.2 studs for 5) and would count as a jump in MovementEvidence.
-- A weak LinearVelocity holds the sideways speed. Weak on purpose: a strong one (40000) pressed bodies against a wall
-- so hard that they never slid down.
-- It ends on landing, a dodge (the dash takes over), a knockout (the body drops, as in #164), a newer push, or when
-- PushRules.stopsHolding says so.
-- Spec: tests/unit/shared/Movement/PushBody.spec.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local PushRules = require(script.Parent.PushRules)

local NAME = "PiecePush"
local DASH = "DodgePush" -- DodgeController's dash on the same root

local LANDED: { [Enum.HumanoidStateType]: boolean } = {
	[Enum.HumanoidStateType.Landed] = true,
	[Enum.HumanoidStateType.Running] = true,
	[Enum.HumanoidStateType.Climbing] = true,
	[Enum.HumanoidStateType.Swimming] = true,
}

local PushBody = {}

-- The running push's stop, by root, so a newer push replaces it.
local running: { [BasePart]: () -> () } = {}

local function dropSideways(character: Model)
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") and not part.Anchored then
			part.AssemblyLinearVelocity = Vector3.new(0, part.AssemblyLinearVelocity.Y, 0)
		end
	end
end

-- Holds `speed` along `direction` on `root` until something ends it.
local function hold(character: Model, humanoid: Humanoid, root: BasePart, direction: Vector3, speed: number)
	local attachment = Instance.new("Attachment")
	attachment.Name = `{NAME}Attachment`
	attachment.Parent = root
	local push = Instance.new("LinearVelocity")
	push.Name = NAME
	push.Attachment0 = attachment
	push.RelativeTo = Enum.ActuatorRelativeTo.World
	push.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	push.PrimaryTangentAxis = Vector3.xAxis
	push.SecondaryTangentAxis = Vector3.zAxis
	push.PlaneVelocity = Vector2.new(direction.X, direction.Z) * speed
	push.MaxForce = Config.Push.MaxForce
	push.Parent = root

	local startedAt = os.clock()
	local connections: { RBXScriptConnection } = {}
	local function stop()
		if running[root] ~= stop then
			return
		end
		running[root] = nil
		for _, connection in connections do
			connection:Disconnect()
		end
		push:Destroy()
		attachment:Destroy()
	end
	running[root] = stop

	local function knockedOut()
		stop()
		dropSideways(character)
	end
	table.insert(connections, humanoid.Died:Connect(knockedOut))
	table.insert(
		connections,
		character:GetAttributeChangedSignal("Ragdolled"):Connect(function()
			if character:GetAttribute("Ragdolled") == true then
				knockedOut()
			end
		end)
	)
	table.insert(
		connections,
		root.ChildAdded:Connect(function(child: Instance)
			if child.Name == DASH then
				stop()
			end
		end)
	)
	table.insert(
		connections,
		humanoid.StateChanged:Connect(function(_old: Enum.HumanoidStateType, new: Enum.HumanoidStateType)
			-- the ground it is leaving can still report once right after the start
			if LANDED[new] and os.clock() - startedAt > Config.Push.GraceSeconds then
				stop()
			end
		end)
	)
	table.insert(
		connections,
		RunService.PostSimulation:Connect(function()
			local along = root.AssemblyLinearVelocity:Dot(direction)
			if PushRules.stopsHolding(os.clock() - startedAt, along, speed) then
				stop()
			end
		end)
	)
	table.insert(connections, root.Destroying:Connect(stop))
end

-- Pushes `character` up to `apexY`, and at `speed` along `direction` (a flat unit vector; nil: straight up, and the
-- player keeps steering). False when the body can't be pushed: gone or knocked out.
function PushBody.start(character: Model, direction: Vector3?, speed: number, apexY: number): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if
		not humanoid
		or not root
		or not root:IsA("BasePart")
		or humanoid.Health <= 0
		or character:GetAttribute("Ragdolled") == true
	then
		return false
	end
	local earlier = running[root]
	if earlier then
		earlier()
	end
	local up = PushRules.upSpeed(apexY, root.Position.Y, workspace.Gravity)
	humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	-- a dash still running keeps the way it goes; the push only lifts it
	local way = if root:FindFirstChild(DASH) then nil else direction
	local sideways = if way then way * speed else root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	root.AssemblyLinearVelocity = sideways + Vector3.new(0, up, 0)
	if way then
		hold(character, humanoid, root, way, speed)
	end
	return true
end

return table.freeze(PushBody)
