--!strict
-- Dodge on the client (#12): Shift or gamepad B (CombatInput's `Dodge`; #18 adds the touch button to it). A press
-- the shared DodgeRules allow pushes the local character sideways for DashSeconds (a LinearVelocity, so walls and
-- gravity still apply) and sends Remotes.Dodge with the direction. The server owns the charges and the i-frames
-- and publishes them as the Player attributes `DodgeCharges` and `DodgeRechargeAt`; this controller only predicts
-- them so the dash starts at once, and takes the server's numbers whenever they change.
-- Typing: while a TextBox (chat included) has focus the Input Action System doesn't fire `Dodge` (checked in Studio:
-- the keys reach UserInputService as game-processed and no action fires), so no extra guard is needed.
-- First person (#60): the dash goes where the player is moving, or straight ahead (the camera's facing) when
-- standing still, so nothing here assumes a camera mode.
-- Your own gun (Viewmodel), view (DodgeLean) and the sound react with the push, on the press (#296, #181). The body's
-- lean plays on Remotes.Dodged for everyone, including this player, and the HUD's charge pips read the two attributes
-- (#18).
-- A knocked-out body is never pushed: no dash starts on it, and a knockout mid-dash ends the push (#164).
-- Spec: tests/unit/client/Weapons/DodgeController.spec.luau

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DodgeRules = require(ReplicatedStorage.Shared.Weapons.DodgeRules)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local CombatInput = require(script.Parent.CombatInput)
local DodgeLean = require(script.Parent.Parent.Animation.DodgeLean)
local Sfx = require(script.Parent.Parent.sfx.Sfx)
local Viewmodel = require(script.Parent.Parent.vfx.Viewmodel.Viewmodel)

-- A dodge sent and not answered (no `Dodged` echo) for this long was refused; stop counting it. Longer than any
-- round trip a playable connection has.
local PENDING_TIMEOUT = 2

local DodgeController = {}

-- How hard the dash may push (newtons-like engine units); enough for an R15 character, low enough not to fling it.
DodgeController.DashMaxForce = 40000

local function flat(v: Vector3): Vector3?
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 0.1 then f.Unit else nil
end

-- Whether the dash may keep pushing a body (#164): only a live one. `ragdolled` is the character's `Ragdolled`
-- attribute, which the server sets on a knockout (it can arrive before this client sees health reach 0).
function DodgeController.pushMayRun(health: number, ragdolled: unknown): boolean
	return health > 0 and ragdolled ~= true
end

-- How long after the push the dash's speed still carries the body. A live Humanoid brakes it in about 0.1 s (3
-- studs, measured in Studio); a dead one doesn't brake at all.
DodgeController.SettleSeconds = 0.15

-- Takes the sideways speed off every part of a knocked-out body and leaves falling alone. Without it the dash's
-- 60 studs/s carries the ragdoll about 26 studs (measured in Studio, #164), because a dead Humanoid no longer
-- brakes. Its client owns the loose limbs (Ragdoll pins them to the player), so this is where it has to happen.
local function stopSliding(character: Model)
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") and not part.Anchored then
			local v = part.AssemblyLinearVelocity
			part.AssemblyLinearVelocity = Vector3.new(0, v.Y, 0)
		end
	end
end

-- Pushes `root` along `direction` for the dash time, and starts the gun's motion and the view's tilt with it. The
-- pieces go with the character if it is removed first.
-- A knockout (Died, or `Ragdolled` turning true) during the dash or while its speed still carries ends the push
-- and stops the slide, so the ragdoll drops where it is instead of skidding on (#164).
function DodgeController.dash(character: Model, humanoid: Humanoid, root: BasePart, direction: Vector3)
	if not DodgeController.pushMayRun(humanoid.Health, character:GetAttribute("Ragdolled")) then
		return
	end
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
	push.MaxForce = DodgeController.DashMaxForce
	push.Parent = root

	local function endPush()
		push:Destroy()
		attachment:Destroy()
	end
	local died: RBXScriptConnection
	local ragdolled: RBXScriptConnection
	local function stopWatching()
		died:Disconnect()
		ragdolled:Disconnect()
	end
	local function knockedOut()
		stopWatching()
		endPush()
		stopSliding(character)
	end
	died = humanoid.Died:Once(knockedOut)
	ragdolled = character:GetAttributeChangedSignal("Ragdolled"):Connect(function()
		if character:GetAttribute("Ragdolled") == true then
			knockedOut()
		end
	end)
	task.delay(c.DashSeconds, endPush)
	task.delay(c.DashSeconds + DodgeController.SettleSeconds, stopWatching)
	Sfx.play("Dodge")
	Viewmodel.dodge(direction)
	DodgeLean.rollCamera(direction, Viewmodel.scopeAmount)
end

function DodgeController.start()
	local player = Players.LocalPlayer
	local predicted = DodgeRules.new()

	-- Send times of dodges the server hasn't answered yet. The prediction is the server's charges minus these, so a
	-- late answer to dodge 1 never hands back the charge dodge 2 spent (no local dash without a server charge).
	local pending: { number } = {}
	local function syncFromServer()
		local now = workspace:GetServerTimeNow()
		while pending[1] and now - pending[1] > PENDING_TIMEOUT do
			table.remove(pending, 1)
		end
		local charges = player:GetAttribute("DodgeCharges")
		local rechargeAt = player:GetAttribute("DodgeRechargeAt")
		if typeof(charges) == "number" and typeof(rechargeAt) == "number" then
			DodgeRules.sync(predicted, charges, rechargeAt, #pending)
		end
	end
	player:GetAttributeChangedSignal("DodgeCharges"):Connect(syncFromServer)
	player:GetAttributeChangedSignal("DodgeRechargeAt"):Connect(syncFromServer)
	Remotes.Dodged.OnClientEvent:Connect(function(dodged: Types.DodgedPayload)
		if dodged.combatantId == player.UserId then
			table.remove(pending, 1)
			syncFromServer()
		end
	end)
	player.CharacterAdded:Connect(function()
		table.clear(pending) -- a new life starts full on the server
	end)
	syncFromServer()

	CombatInput.get().Dodge.Pressed:Connect(function()
		local character = player.Character
		if not character then
			return
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if
			not root
			or not root:IsA("BasePart")
			or not humanoid
			or not DodgeController.pushMayRun(humanoid.Health, character:GetAttribute("Ragdolled"))
		then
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
		table.insert(pending, workspace:GetServerTimeNow())
		DodgeController.dash(character, humanoid, root, direction)
		-- A refused dodge gets no echo and changes no attribute: drop it from `pending` once it times out.
		task.delay(PENDING_TIMEOUT + 0.05, syncFromServer)
	end)
end

return DodgeController
