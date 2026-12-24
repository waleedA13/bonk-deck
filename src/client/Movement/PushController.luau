--!strict
-- Map piece pushes on this player's own body (#101). Server Authority is off, so the server decides who is pushed,
-- when and how hard (Remotes.Pushed), and this client does the move at the server time it names. Nothing goes back:
-- a client that ignores a push only skips a bounce, because no damage depends on one.
-- A trampoline sends no direction: the push goes the way the player is moving at take-off.
-- The move itself is shared/Movement/PushBody.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PushBody = require(ReplicatedStorage.Shared.Movement.PushBody)
local PushRules = require(ReplicatedStorage.Shared.Movement.PushRules)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)

local PushController = {}

function PushController.start()
	local player = Players.LocalPlayer
	Remotes.Pushed.OnClientEvent:Connect(function(push: Types.PushedPayload)
		local character = player.Character
		if not character then
			return
		end
		task.delay(math.max(push.at - workspace:GetServerTimeNow(), 0), function()
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if player.Character ~= character or not humanoid then
				return -- a new life since: that push was the last body's
			end
			PushBody.start(
				character,
				PushRules.direction(push.direction, humanoid.MoveDirection),
				push.speed,
				push.apexY
			)
		end)
	end)
end

return PushController
