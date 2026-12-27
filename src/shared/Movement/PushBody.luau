--!strict
-- Does a map piece's push on a body (#101). Runs wherever the body is simulated: on the player's own client
-- (PushController), and on the server for bots.
-- It sets the upward speed directly and puts the Humanoid in Freefall. Jumping by JumpHeight instead was measured
-- twice as high for a small hop (10.2 studs for 5) and would count as a jump in MovementEvidence.
-- A weak LinearVelocity holds the sideways speed. Weak on purpose: a strong one (40000) pressed bodies against a wall
-- so hard that they never slid down.
-- It ends on landing, a dodge (the dash takes over), a knockout (the body drops, as in #164), a newer push, or when
-- PushRules.stopsHolding says so.
-- `throw` (#244, the toaster) aims at a spot instead: the speed comes from where the body really is, and the hold lets
-- go over the spot at the latest, so it can never carry a body on past it (in Studio 1 throw in about 120 went 20
-- studs too far before this; the cause wasn't found). The throw itself lasts until the landing (`thrown`): no air
-- jumps and no slow fall until then, or it would miss the plate.
-- Spec: tests/unit/shared/Movement/PushBody.spec.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local PushRules = require(script.Parent.PushRules)

local NAME = "PiecePush"
local DASH = "DodgePush" -- DodgeController's dash on the same root

local PushBody = {}

type Push = { stop: () -> (), aimed: boolean }

-- The running push by root, so a newer one replaces it.
local running: { [BasePart]: Push } = {}

local function dropSideways(character: Model)
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") and not part.Anchored then
			part.AssemblyLinearVelocity = Vector3.new(0, part.AssemblyLinearVelocity.Y, 0)
		end
	end
end

-- Holds `speed` along `direction` on `root` until something ends it. `spot`: an aimed throw, held only up to there.
local function hold(
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	direction: Vector3,
	speed: number,
	spot: Vector3?
)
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
	local held = true
	local function letGo()
		held = false
		push:Destroy()
		attachment:Destroy()
	end
	local this: Push
	local function stop()
		if running[root] ~= this then
			return
		end
		running[root] = nil
		for _, connection in connections do
			connection:Disconnect()
		end
		letGo()
	end
	this = { stop = stop, aimed = spot ~= nil }
	running[root] = this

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
			if PushRules.landed(new, os.clock() - startedAt) then
				stop()
			end
		end)
	)
	table.insert(
		connections,
		-- not PostSimulation: that never fires in the cloud tests, which run no physics (docs/CI.md)
		RunService.Heartbeat:Connect(function()
			if not held then
				return
			end
			local along = root.AssemblyLinearVelocity:Dot(direction)
			local over = PushRules.stopsHolding(os.clock() - startedAt, along, speed)
			if not spot then
				if over then
					stop()
				end
			elseif over or PushRules.arrived(root.Position, spot, direction) then
				letGo() -- still a throw until it lands
			end
		end)
	)
	table.insert(connections, root.Destroying:Connect(stop))
	if spot then
		task.delay(Config.Push.MaxSeconds, stop) -- in case its landing never comes
	end
end

-- The Humanoid and root of a body that can be pushed; nil when it is gone or knocked out.
local function pushable(character: Model): (Humanoid?, BasePart?)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if
		not humanoid
		or not root
		or not root:IsA("BasePart")
		or humanoid.Health <= 0
		or character:GetAttribute("Ragdolled") == true
	then
		return nil, nil
	end
	return humanoid, root
end

-- Takes `root` off the ground at the speed that peaks at `apexY`, moving `sideways`; ends an earlier push.
local function launch(humanoid: Humanoid, root: BasePart, sideways: Vector3, apexY: number)
	local earlier = running[root]
	if earlier then
		earlier.stop()
	end
	local up = PushRules.upSpeed(apexY, root.Position.Y, workspace.Gravity)
	humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	root.AssemblyLinearVelocity = sideways + Vector3.new(0, up, 0)
end

-- Pushes `character` up to `apexY`, and at `speed` along `direction` (a flat unit vector; nil: straight up, and the
-- player keeps steering). False when the body can't be pushed: gone or knocked out.
function PushBody.start(character: Model, direction: Vector3?, speed: number, apexY: number): boolean
	local humanoid, root = pushable(character)
	if not humanoid or not root then
		return false
	end
	-- a dash still running keeps the way it goes; the push only lifts it
	local way = if root:FindFirstChild(DASH) then nil else direction
	local sideways = if way then way * speed else root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	launch(humanoid, root, sideways, apexY)
	if way then
		hold(character, humanoid, root, way, speed)
	end
	return true
end

-- Throws `character` up to `apexY` and down onto the floor at `spot`, from wherever it is now (#244). False when it
-- can't be thrown: gone, knocked out, or dodging, because that dodge got away.
function PushBody.throw(character: Model, spot: Vector3, apexY: number): boolean
	local humanoid, root = pushable(character)
	if not humanoid or not root or root:FindFirstChild(DASH) then
		return false
	end
	local way, speed = PushRules.aim(root.Position, spot, apexY, workspace.Gravity)
	launch(humanoid, root, if way then way * speed else Vector3.zero, apexY)
	if way then
		hold(character, humanoid, root, way, speed, spot)
	end
	return true
end

-- Is `character` in the air on a `throw`? A dodge ends one, like its landing.
function PushBody.thrown(character: Model): boolean
	local root = character:FindFirstChild("HumanoidRootPart")
	local push = if root and root:IsA("BasePart") then running[root] else nil
	return push ~= nil and push.aimed
end

return table.freeze(PushBody)
