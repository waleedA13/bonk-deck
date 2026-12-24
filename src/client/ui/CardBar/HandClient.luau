--!strict
-- Connects the card bar (#109) to the server's hand (#105): HandState fills it, a card you use goes out as PlayCard.
-- The server decides every play; HandSync keeps the bar steady while it does. Hands off: no bar, nothing connected.
-- CardPlayed (what everyone sees of a play) is not read here: that is the card effects' (#138).
-- Spec: tests/unit/client/ui/CardBar/HandClient.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local CardBarController = require(script.Parent.CardBarController)
local HandSync = require(script.Parent.HandSync)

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
			end
		end)
	end)
	Remotes.HandState.OnClientEvent:Connect(function(payload: Types.HandStatePayload)
		HandSync.receive(sync, payload)
		show()
	end)
end

return HandClient
