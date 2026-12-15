--!strict
-- Sets every player's camera from CameraPolicy (#60): first person locked in real matches, third person only for
-- testing in Studio or BONK DECK Test with Config.Camera.ThirdPersonForTesting on. The server sets the Player
-- properties so every client gets them; StarterPlayer covers players who join later, and the policy is applied
-- again on each respawn. This is a game rule, not anti-cheat: a modified client can always move its own camera.
-- Spec: tests/unit/server/CameraLock.spec.luau

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterPlayer = game:GetService("StarterPlayer")

local CameraPolicy = require(ReplicatedStorage.Shared.CameraPolicy)
local Config = require(ReplicatedStorage.Shared.Config)

local CameraLock = {}

-- Writes the settings onto a Player or StarterPlayer. The engine clamps min and max zoom against each other, so
-- the order depends on the direction: widen the side that moves away first, then the other one.
function CameraLock.apply(target: any, settings: CameraPolicy.Settings)
	if settings.minZoom > target.CameraMaxZoomDistance then
		target.CameraMaxZoomDistance = settings.maxZoom
		target.CameraMinZoomDistance = settings.minZoom
	else
		target.CameraMinZoomDistance = settings.minZoom
		target.CameraMaxZoomDistance = settings.maxZoom
	end
	target.CameraMode = settings.mode
end

local started = false

function CameraLock.start()
	if started then
		return
	end
	started = true
	local allowed =
		CameraPolicy.thirdPersonAllowed(Config.Camera.ThirdPersonForTesting, game.GameId, RunService:IsStudio())
	local settings = CameraPolicy.settings(allowed)
	CameraLock.apply(StarterPlayer, settings)

	local respawns: { [Player]: RBXScriptConnection } = {}
	local function watch(player: Player)
		CameraLock.apply(player, settings)
		if respawns[player] == nil then
			respawns[player] = player.CharacterAdded:Connect(function()
				CameraLock.apply(player, settings)
			end)
		end
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player)
		local connection = respawns[player]
		if connection then
			connection:Disconnect()
			respawns[player] = nil
		end
	end)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	if allowed then
		print("[Server] Third person is on for testing (Config.Camera.ThirdPersonForTesting); Live stays locked")
	end
end

return CameraLock
