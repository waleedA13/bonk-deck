--!strict
-- The banana peel spin on the spinner's own client (#66). When the server sets this character's `SpinEndsAt`, the
-- view turns one full circle by the end time (shared/Movement/SpinRules) and comes back to where it was aimed.
-- How: each frame, after the default camera (render priority Camera + 1), the camera turns about the vertical by
-- the step since the last frame. The default camera reads the current camera when it updates, so the turn adds
-- up, and in first person the Humanoid faces the camera (RotationType CameraRelative), so the character spins for
-- everyone too (both checked in Studio). The server already set walk speed and jump height to 0 for the spin.
-- Feel owns the rest (stars, a slip sound, a spin animation for others reading the same attribute).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SpinRules = require(ReplicatedStorage.Shared.Movement.SpinRules)

local SpinController = {}

local BIND_NAME = "BananaPeelSpin"

function SpinController.start()
	local player = Players.LocalPlayer
	local bound = false

	local function stop()
		if bound then
			RunService:UnbindFromRenderStep(BIND_NAME)
			bound = false
		end
	end

	local function spin(character: Model)
		local endsAt = character:GetAttribute("SpinEndsAt")
		local startedAt = workspace:GetServerTimeNow()
		if typeof(endsAt) ~= "number" or not SpinRules.isSpinning(endsAt, startedAt) then
			return
		end
		stop()
		local applied = 0
		bound = true
		RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Camera.Value + 1, function()
			local camera = workspace.CurrentCamera
			if player.Character ~= character or not camera then
				stop()
				return
			end
			local turn = SpinRules.turnAt(startedAt, endsAt, workspace:GetServerTimeNow())
			local step = turn - applied
			applied = turn
			local cframe = camera.CFrame
			camera.CFrame = CFrame.new(cframe.Position) * CFrame.Angles(0, step, 0) * cframe.Rotation
			if turn >= 2 * math.pi then
				stop()
			end
		end)
	end

	local function onCharacter(character: Model)
		stop()
		character:GetAttributeChangedSignal("SpinEndsAt"):Connect(function()
			spin(character)
		end)
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		onCharacter(player.Character)
	end
end

return SpinController
