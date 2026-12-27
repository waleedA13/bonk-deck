--!strict
-- The bodies map pieces act on, and how a push reaches one (#101, #244). A push is decided on the server and done
-- where the body is simulated: on the player's own client (Remotes.Pushed), or here for a bot
-- (shared/Movement/PushBody).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PushBody = require(ReplicatedStorage.Shared.Movement.PushBody)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local BotConfig = require(script.Parent.Parent.Bots.BotConfig)
local RoundService = require(script.Parent.Parent.Rounds.RoundService)
local LauncherRules = require(script.Parent.LauncherRules)

type Body = LauncherRules.Body

local PieceBodies = {}

-- Everyone still in the round, where the server has them.
function PieceBodies.standing(): { Body }
	local bodies = {}
	for id, model in RoundService.standing() do
		local root = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			table.insert(bodies, { id = id, position = root.Position, model = model })
		end
	end
	return bodies
end

-- Bot ids count down from FirstId. Below 0 isn't enough: Studio's test players are -1 to -8.
function PieceBodies.isBot(id: number): boolean
	return id <= BotConfig.FirstId
end

-- A bot is pushed at once, whatever `payload.at` says; no piece aims one at a `target`.
function PieceBodies.push(body: Body, payload: Types.PushedPayload)
	if PieceBodies.isBot(body.id) then
		if body.model then
			PushBody.start(body.model, payload.direction, payload.speed, payload.apexY)
		end
		return
	end
	local player = Players:GetPlayerByUserId(body.id)
	if player then
		Remotes.Pushed:FireClient(player, payload)
	end
end

return table.freeze(PieceBodies)
