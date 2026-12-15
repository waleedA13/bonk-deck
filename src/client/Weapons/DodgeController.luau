--!strict
-- Dodge on the client (#12): Shift or gamepad B (CombatInput's `Dodge`; #18 adds the touch button to it). A press
-- the shared DodgeRules allow pushes the local character sideways for DashSeconds (a LinearVelocity, so walls and
-- gravity still apply) and sends Remotes.Dodge with the direction. The server owns the charges and the i-frames
-- and publishes them as the Player attributes `DodgeCharges` and `DodgeRechargeAt`; this controller only predicts
-- them so the dash starts at once, and takes the server's numbers whenever they change.
-- First person (#60): the dash goes where the player is moving, or straight ahead (the camera's facing) when
-- standing still, so nothing here assumes a camera mode.
-- Feel (#18) owns the dodge animation (Remotes.Dodged for everyone, including this player) and the charge pips on
-- the HUD (from the two attributes).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DodgeRules = require(ReplicatedStorage.Shared.Weapons.DodgeRules)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local CombatInput = require(script.Parent.CombatInput)

-- How hard the dash may push (newtons-like engine units); enough for an R15 character, low enough not to fling it.
local DASH_MAX_FORCE = 40000
-- After a dodge, re-read the server's charges this long later (longer than a round trip on a slow phone).
local RESYNC_SECONDS = 0.6

local DodgeController = {}

local function flat(v: Vector3): Vector3?
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 0.1 then f.Unit else nil
end

-- Pushes `root` along `direction` for the dash time. The pieces go with the character if it is removed first.
local function dash(root: BasePart, direction: Vector3)
	local c = DodgeRules.Config
	local attachment = Instance.new("Attachment")
	attachment.Name = "DodgeAttachment"
	attachment.Parent = root
	local push = Instance.new("LinearVelocity")
	push.Name = "DodgePush"
	push.Attachment0 = attachment
	push.RelativeTo = Enum.ActuatorRelativeTo.World
	push.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	push.PrimaryTangentAxis = Vector3.xAxis
	push.SecondaryTangentAxis = Vector3.zAxis
	push.PlaneVelocity = Vector2.new(direction.X, direction.Z) * c.DashSpeed
	push.MaxForce = DASH_MAX_FORCE
	push.Parent = root
	task.delay(c.DashSeconds, function()
		push:Destroy()
		attachment:Destroy()
	end)
end

function DodgeController.start()
	local player = Players.LocalPlayer
	local predicted = DodgeRules.new()

	local function syncFromServer()
		local charges = player:GetAttribute("DodgeCharges")
		local rechargeAt = player:GetAttribute("DodgeRechargeAt")
		if typeof(charges) == "number" and typeof(rechargeAt) == "number" then
			predicted.charges = charges
			predicted.rechargeAt = rechargeAt
		end
	end
	player:GetAttributeChangedSignal("DodgeCharges"):Connect(syncFromServer)
	player:GetAttributeChangedSignal("DodgeRechargeAt"):Connect(syncFromServer)
	syncFromServer()

	CombatInput.get().Dodge.Pressed:Connect(function()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
			return
		end
		if not DodgeRules.tryUse(predicted, workspace:GetServerTimeNow()) then
			return
		end
		local camera = workspace.CurrentCamera
		local direction = flat(humanoid.MoveDirection)
			or (camera and flat(camera.CFrame.LookVector))
			or flat(root.CFrame.LookVector)
			or Vector3.new(0, 0, -1)
		local payload: Types.DodgePayload = { direction = direction }
		Remotes.Dodge:FireServer(payload)
		dash(root, direction)
		-- A refused dodge changes no attribute, so take the server's numbers again once it has answered.
		task.delay(RESYNC_SECONDS, syncFromServer)
	end)
end

return DodgeController
