--!strict
-- Map piece pushes on this player's own body (#101). Server Authority is off, so the server decides who is pushed,
-- when and how hard (Remotes.Pushed), and this client does the move at the server time it names. Nothing goes back:
-- a client that ignores a push only skips a bounce, because no damage depends on one.
-- A trampoline sends no direction: the push goes the way the player is moving at take-off.
-- The toaster (#244) sends a `target`: the throw is aimed from where the body really is at take-off. It also sends its
-- `tray`, because the server saw the body there one trip ago: with lag, someone who has dodged or stepped off since
-- would be thrown from the middle of the room. They got away, so nothing happens to them.
-- The move itself is shared/Movement/PushBody.
-- Spec: tests/unit/client/Movement/PushController.spec.luau
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PushBody = require(ReplicatedStorage.Shared.Movement.PushBody)
local PushRules = require(ReplicatedStorage.Shared.Movement.PushRules)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)

local PushController = {}

-- Does `push` on `character` now. False when nothing happens: its body is gone or knocked out, or a throw's tray is no
-- longer under it.
function PushController.push(character: Model, push: Types.PushedPayload): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") then
		return false
	end
	if push.target then
		if push.tray and not PushRules.standsOn(push.tray, Config.Toaster.TraySize, root.Position) then
			return false
		end
		return PushBody.throw(character, push.target, push.apexY)
	end
	local direction = PushRules.direction(push.direction, humanoid.MoveDirection)
	return PushBody.start(character, direction, push.speed, push.apexY)
end

function PushController.start()
	local player = Players.LocalPlayer
	Remotes.Pushed.OnClientEvent:Connect(function(push: Types.PushedPayload)
		local character = player.Character
		if not character then
			return
		end
		task.delay(math.max(push.at - workspace:GetServerTimeNow(), 0), function()
			if player.Character == character then -- else a new life since: that push was the last body's
				PushController.push(character, push)
			end
		end)
	end)
end

return PushController
