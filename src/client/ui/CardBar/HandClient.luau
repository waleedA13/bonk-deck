--!strict
-- Connects the card bar (#109) to the server's hand (#105): HandState fills it, a card you use goes out as PlayCard.
-- The server decides every play; HandSync keeps the bar steady while it does. Between rounds and while you are out the
-- bar is blocked, and a refused card comes back selected, with the reason (Refusals). Hands off: no bar, nothing connected.
-- CardPlayed (what everyone sees of a play) is not read here: that is the card effects' (#138).
-- Spec: tests/unit/client/ui/CardBar/HandClient.spec.luau

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local CardBarController = require(script.Parent.CardBarController)
local HandSync = require(script.Parent.HandSync)
local Refusals = require(script.Parent.Refusals)

local HandClient = {}

local started = false

function HandClient.start(enabled: boolean)
	if not enabled or started then
		return
	end
	started = true
	local sync = HandSync.new()
	local function show()
		CardBarController.setHand(HandSync.shown(sync))
	end
	CardBarController.start()
	CardBarController.setSender(function(cardId: string)
		local payload = HandSync.play(sync, cardId)
		Remotes.PlayCard:FireServer(payload)
		task.delay(HandSync.WAIT_SECONDS, function()
			if HandSync.giveUp(sync, payload.request) then
				show()
				CardBarController.giveBack(cardId, nil)
			end
		end)
	end)
	Remotes.HandState.OnClientEvent:Connect(function(payload: Types.HandStatePayload)
		local refused = HandSync.receive(sync, payload)
		show()
		if refused then
			CardBarController.giveBack(refused, payload.refused)
		end
	end)
	local player = Players.LocalPlayer
	local function block()
		CardBarController.setBlocked(
			Refusals.blocked(
				Workspace:GetAttribute("RoundPhase") :: string?,
				player:GetAttribute("InRound") == true,
				true
			)
		)
	end
	Workspace:GetAttributeChangedSignal("RoundPhase"):Connect(block)
	player:GetAttributeChangedSignal("InRound"):Connect(block)
	block()
end

return HandClient
