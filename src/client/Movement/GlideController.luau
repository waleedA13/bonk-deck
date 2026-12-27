--!strict
-- Gravity Is Optional on the client (#205): while jump is held, this player's own body falls slower by the share the
-- server publishes as the Player attribute `FallSpeedCut` (the rule: shared/Movement/GlideRules).
-- Held jump is `Humanoid.Jump`: the default controls (Space, gamepad A) and #18's JUMP button (TouchControls) both
-- write it every frame.
-- Never on a knocked-out body, during a banana peel spin or on a toaster throw (#244, PushBody.thrown: a slowed throw
-- landed 8 studs past its spot, measured in Studio). It only touches the up and down speed, so the dodge dash and
-- the map pushes (PushBody) keep their sideways speed.
-- An air jump out of a glide gets no lift: the Humanoid is already Jumping on the step that applies it (checked in
-- Studio), so the flight cap holds.
-- Bots have no client, so a bot with this card (from a leaver's deck, say) plays it and nothing happens.
-- Feel (#207) draws the parachute from the falling speed; nothing here draws one.
-- Spec: tests/unit/client/Movement/GlideController.spec.luau

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GlideRules = require(ReplicatedStorage.Shared.Movement.GlideRules)
local PushBody = require(ReplicatedStorage.Shared.Movement.PushBody)
local SpinRules = require(ReplicatedStorage.Shared.Movement.SpinRules)

local GlideController = {}

local function liftOn(root: BasePart): VectorForce
	local attachment = Instance.new("Attachment")
	attachment.Name = "GlideAttachment"
	attachment.Parent = root
	local lift = Instance.new("VectorForce")
	lift.Name = "GlideLift"
	lift.Attachment0 = attachment
	lift.ApplyAtCenterOfMass = true
	lift.RelativeTo = Enum.ActuatorRelativeTo.World
	lift.Force = Vector3.zero
	lift.Parent = root
	return lift
end

-- May a held jump slow this body's fall now?
function GlideController.mayGlide(character: Model, humanoid: Humanoid, root: BasePart): boolean
	return humanoid.Health > 0
		and not root.Anchored
		and character:GetAttribute("Ragdolled") ~= true
		and not PushBody.thrown(character)
		and not SpinRules.isSpinning(character:GetAttribute("SpinEndsAt"), workspace:GetServerTimeNow())
end

function GlideController.start()
	local player = Players.LocalPlayer
	local state = GlideRules.new()
	local lift: VectorForce? = nil
	local stepping: RBXScriptConnection? = nil

	local function step()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = humanoid and humanoid.RootPart
		if not character or not humanoid or not root then
			return
		end
		if not lift or lift.Parent ~= root then
			lift = liftOn(root) -- a new character; the old one went with its force
			state = GlideRules.new()
		end
		local falling = humanoid:GetState() == Enum.HumanoidStateType.Freefall
		-- Apart from `falling`, so a fall is still followed through a spin and slows to the right speed after it.
		local held = humanoid.Jump and GlideController.mayGlide(character, humanoid, root)
		local velocity = root.AssemblyLinearVelocity
		local cut = GlideRules.cut(player:GetAttribute("FallSpeedCut"))
		local up, speed = GlideRules.step(state, falling, held, cut, root.Position.Y, velocity.Y, workspace.Gravity);
		(lift :: VectorForce).Force = if up > 0 then Vector3.new(0, up * root.AssemblyMass, 0) else Vector3.zero
		if speed then
			root.AssemblyLinearVelocity = Vector3.new(velocity.X, speed, velocity.Z)
		end
	end

	-- Runs only while the player has the card.
	local function follow()
		local has = GlideRules.cut(player:GetAttribute("FallSpeedCut")) > 0
		if has and not stepping then
			stepping = RunService.PreSimulation:Connect(step)
		elseif not has and stepping then
			stepping:Disconnect()
			stepping = nil
			if lift then
				local attachment = lift.Attachment0
				if attachment then -- gone already when the body went first (back to the menu)
					attachment:Destroy()
				end
				lift:Destroy()
				lift = nil
			end
		end
	end
	player:GetAttributeChangedSignal("FallSpeedCut"):Connect(follow)
	follow()
end

return GlideController
