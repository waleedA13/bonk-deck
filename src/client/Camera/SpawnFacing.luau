--!strict
-- The first-person view at a spawn (#136). The server marks each new character with `SpawnFacing` (its pad's look
-- vector, RoundService); this turns the camera to it, level, once per spawn. Without it the camera kept the way it
-- pointed in the last life, and in first person the body turns to the camera, so a player could start a fight
-- facing a wall or the sky instead of into the hall.
-- A spawn that lands while a script holds the camera (the main menu's backdrop, spectating) is faced when the
-- camera is handed back, and so is one the menu covered before the body moved. Only a living body is turned to.
-- Every switch to CameraType Custom also re-points CameraSubject at the current character's Humanoid: a respawn
-- while the menu's scripted camera was up left it following the last, removed body until the next respawn. A
-- future Custom-type camera with another subject (a kill cam on the attacker) must set its subject after the
-- switch, or this takes the camera back to the local body.
-- Rules: SpawnFacingRules (spec in tests/unit/client/Camera/).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local SpawnFacingRules = require(script.Parent.SpawnFacingRules)

local SpawnFacing = {}

SpawnFacing.ATTRIBUTE = "SpawnFacing"
-- Roblox's camera turns itself to the body's facing on its first frames with a new character (checked in Studio:
-- the root's look, tipped about 15 degrees down), and the server's turn of the body to the pad can land after
-- that. So the view is held for a few frames after the camera's own update.
SpawnFacing.HOLD_FRAMES = 3
local HOLD_STEP = "BonkSpawnFacing"
local EYE_ABOVE_ROOT = 1.5 -- studs, when the head isn't there yet

local localPlayer = Players.LocalPlayer
local pending: Model? = nil -- a character whose spawn facing is still to be shown
local holding: { character: Model, turn: CFrame, frames: number }? = nil
local shown: { character: Model, spot: Vector3 }? = nil -- where the last spawn view was shown
local started = false

local function eyeOf(character: Model): Vector3?
	local head = character:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head.Position
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position + Vector3.yAxis * EYE_ABOVE_ROOT
	end
	return nil
end

-- Turns a Custom camera to the current character's spawn facing if it hasn't been shown yet, and keeps the camera
-- on that character. True if it turned the camera.
function SpawnFacing.apply(): boolean
	local camera = Workspace.CurrentCamera
	local character = localPlayer.Character
	if camera == nil or character == nil or camera.CameraType ~= Enum.CameraType.Custom then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and camera.CameraSubject ~= humanoid then
		camera.CameraSubject = humanoid
	end
	if pending ~= character or humanoid == nil or humanoid.Health <= 0 then
		return false -- nothing to show, or a dead body (a spectate hand-back): no turn to an old pad's facing
	end
	local facing = character:GetAttribute(SpawnFacing.ATTRIBUTE)
	local eye = eyeOf(character)
	local view = if typeof(facing) == "Vector3" and eye then SpawnFacingRules.view(eye, facing) else nil
	if view == nil then
		return false
	end
	pending = nil
	local root = character:FindFirstChild("HumanoidRootPart")
	shown = if root and root:IsA("BasePart") then { character = character, spot = root.Position } else nil
	camera.CFrame = view
	if holding == nil then
		RunService:BindToRenderStep(HOLD_STEP, Enum.RenderPriority.Camera.Value + 1, function()
			local h = holding
			local cam = Workspace.CurrentCamera
			if
				h == nil
				or cam == nil
				or localPlayer.Character ~= h.character
				or cam.CameraType ~= Enum.CameraType.Custom
				or h.frames <= 0
			then
				holding = nil
				RunService:UnbindFromRenderStep(HOLD_STEP)
				return
			end
			h.frames -= 1
			cam.CFrame = CFrame.new(cam.CFrame.Position) * h.turn
		end)
	end
	holding = { character = character, turn = view.Rotation, frames = SpawnFacing.HOLD_FRAMES }
	return true
end

local function watchCharacter(character: Model)
	pending = nil
	local function marked()
		if character:GetAttribute(SpawnFacing.ATTRIBUTE) ~= nil and localPlayer.Character == character then
			pending = character
			SpawnFacing.apply()
		end
	end
	character:GetAttributeChangedSignal(SpawnFacing.ATTRIBUTE):Connect(marked)
	marked()
	if pending == nil and character:FindFirstChild("HumanoidRootPart") then
		return
	end
	-- The model arrives before its parts (checked in Studio: no Head or root at CharacterAdded), so there is no eye
	-- to look from yet: try again once the root is in.
	task.spawn(function()
		if character:WaitForChild("HumanoidRootPart", 10) and pending == character then
			SpawnFacing.apply()
		end
	end)
end

local cameraConnection: RBXScriptConnection? = nil
local function watchCamera()
	if cameraConnection then
		cameraConnection:Disconnect()
		cameraConnection = nil
	end
	local camera = Workspace.CurrentCamera
	if camera then
		cameraConnection = camera:GetPropertyChangedSignal("CameraType"):Connect(function()
			if camera.CameraType == Enum.CameraType.Custom then
				SpawnFacing.apply()
				return
			end
			-- A script takes the camera (the main menu) before the body has moved off its spawn: show the spawn
			-- view again when it hands the camera back, not the menu's backdrop direction.
			local character = localPlayer.Character
			local s = shown
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if
				s
				and character == s.character
				and humanoid
				and humanoid.Health > 0
				and root
				and root:IsA("BasePart")
				and SpawnFacingRules.stillOnSpawn(s.spot, root.Position)
			then
				pending = character
			end
		end)
	end
end

function SpawnFacing.start()
	if started then
		return
	end
	started = true
	localPlayer.CharacterAdded:Connect(watchCharacter)
	if localPlayer.Character then
		watchCharacter(localPlayer.Character)
	end
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)
	watchCamera()
end

return SpawnFacing
