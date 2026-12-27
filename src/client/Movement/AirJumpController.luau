--!strict
-- Air jumps on the client (#66, Triple Jump). The server publishes the allowance as the Player attribute `AirJumps`
-- (0 without the card, at most 2); a jump press while airborne spends one (shared/Movement/AirJumpRules) and makes
-- the Humanoid jump again from mid-air (`ChangeState(Jumping)`, checked in Studio: from Freefall it gives the full
-- jump speed). A landing refills them only when rays down find real floor (normal mostly up), so a wall the
-- Humanoid calls floor never refills them.
-- Input: its own InputContext "Movement" with a Bool action `AirJump` on Space and gamepad A, next to the default
-- controls (not sunk, so the normal ground jump still comes from them). The press that starts a ground jump arrives
-- before the Humanoid leaves the ground, so it never spends an air jump.
-- Touch: #18's JUMP button (Touch.Jump, from TouchControls) spends air jumps through the same handler, so start
-- this after TouchControls. The context follows Combat's `Enabled`, like Touch does: off while settings are open.
-- The flight cap (AirJumpRules.Config.MaxJumpRise): the takeoff is the root's height when the Humanoid leaves the
-- ground (Jumping or Freefall) after a landing on real floor; an air jump that would rise past the cap is lowered to
-- peak at it, and a press with under MinHeadroom left does nothing and keeps its air jump.
-- None during a toaster throw (#244, PushBody.thrown): one would hit the microwave's roof or overshoot the plate.
-- Feel (#18 / #7) owns any air jump puff or sound; nothing here draws one.
-- Spec: tests/unit/client/Movement/AirJumpController.spec.luau

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AirJumpRules = require(ReplicatedStorage.Shared.Movement.AirJumpRules)
local CappedJump = require(script.Parent.CappedJump)
local PushBody = require(ReplicatedStorage.Shared.Movement.PushBody)
local SpinRules = require(ReplicatedStorage.Shared.Movement.SpinRules)
local TouchControls = require(script.Parent.Parent.Input.TouchControls)
local CombatInput = require(script.Parent.Parent.Weapons.CombatInput)

local AirJumpController = {}

-- Ray offsets under the root (the corners and centre of its footprint), so standing on an edge still finds floor.
local FOOT_OFFSETS = {
	Vector3.zero,
	Vector3.new(0.8, 0, 0.4),
	Vector3.new(-0.8, 0, 0.4),
	Vector3.new(0.8, 0, -0.4),
	Vector3.new(-0.8, 0, -0.4),
}
local FLOOR_SLACK = 1.5 -- studs past the feet a ray still counts as floor

local floorParams = RaycastParams.new()
floorParams.FilterType = Enum.RaycastFilterType.Exclude
floorParams.RespectCanCollide = true

-- The most upward floor normal under the character, or nil if no ray finds anything.
local function floorNormalY(character: Model, root: BasePart, humanoid: Humanoid): number?
	floorParams.FilterDescendantsInstances = { character }
	local reach = Vector3.new(0, -(humanoid.HipHeight + root.Size.Y / 2 + FLOOR_SLACK), 0)
	local best: number? = nil
	for _, offset in FOOT_OFFSETS do
		local hit = workspace:Raycast(root.CFrame:PointToWorldSpace(offset), reach, floorParams)
		if hit and (not best or hit.Normal.Y > best) then
			best = hit.Normal.Y
		end
	end
	return best
end

local function airborne(humanoid: Humanoid): boolean
	local state = humanoid:GetState()
	return state == Enum.HumanoidStateType.Freefall or state == Enum.HumanoidStateType.Jumping
end

local function buildAction(player: Player): InputAction
	local context = Instance.new("InputContext")
	context.Name = "Movement"
	local action = Instance.new("InputAction")
	action.Name = "AirJump"
	action.Type = Enum.InputActionType.Bool
	for _, key in { Enum.KeyCode.Space, Enum.KeyCode.ButtonA } do
		local binding = Instance.new("InputBinding")
		binding.KeyCode = key
		binding.Parent = action
	end
	action.Parent = context
	context.Parent = player:WaitForChild("PlayerScripts")
	-- Off with Combat (settings open), so gamepad A in the panel never spends an air jump.
	local combatContext = CombatInput.get().Fire.Parent :: InputContext
	local function follow()
		context.Enabled = combatContext.Enabled
	end
	combatContext:GetPropertyChangedSignal("Enabled"):Connect(follow)
	follow()
	return action
end

-- Does a press in mid-air do nothing now, whatever the cards allow?
function AirJumpController.refused(character: Model): boolean
	return SpinRules.isSpinning(character:GetAttribute("SpinEndsAt"), workspace:GetServerTimeNow())
		or PushBody.thrown(character)
end

function AirJumpController.start()
	local player = Players.LocalPlayer
	local state = AirJumpRules.new()
	-- A new allowance applies at once when standing on real floor (a pick between jumps), else at the next landing.
	local function syncAllowance()
		AirJumpRules.setAllowance(state, player:GetAttribute("AirJumps"))
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if character and humanoid and root and root:IsA("BasePart") and not airborne(humanoid) then
			AirJumpRules.land(state, floorNormalY(character, root, humanoid))
		end
	end
	player:GetAttributeChangedSignal("AirJumps"):Connect(syncAllowance)
	syncAllowance()

	local function onCharacter(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10)
		local root = character:WaitForChild("HumanoidRootPart", 10)
		if not humanoid or not humanoid:IsA("Humanoid") or not root or not root:IsA("BasePart") then
			return
		end
		state.left = state.allowance -- a new life starts with its air jumps
		state.takeoffY = nil
		AirJumpRules.land(state, floorNormalY(character, root, humanoid))
		humanoid.StateChanged:Connect(function(_old: Enum.HumanoidStateType, new: Enum.HumanoidStateType)
			if new == Enum.HumanoidStateType.Landed or new == Enum.HumanoidStateType.Running then
				AirJumpRules.land(state, floorNormalY(character, root, humanoid))
			elseif new == Enum.HumanoidStateType.Jumping or new == Enum.HumanoidStateType.Freefall then
				AirJumpRules.leaveGround(state, root.Position.Y) -- a jump or a ledge: the flight cap counts from here
			end
		end)
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end

	local function onPress()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not character or not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
			return
		end
		local speed = AirJumpRules.airJump(
			state,
			airborne(humanoid),
			AirJumpController.refused(character),
			root.Position.Y,
			CappedJump.serverHeight(humanoid),
			workspace.Gravity
		)
		if speed then
			-- A capped jump lowers JumpHeight for one step (CappedJump). Checked in Studio: 3 and 6 stud targets
			-- rose 3.07 and 6.10.
			CappedJump.apply(humanoid, speed * speed / (2 * workspace.Gravity), function()
				humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
			end, function(restore: () -> ())
				RunService.PostSimulation:Once(restore)
			end)
		end
	end
	buildAction(player).Pressed:Connect(onPress)
	local touchJump = TouchControls.jumpAction
	if touchJump then
		touchJump.Pressed:Connect(onPress)
	end
end

return AirJumpController
