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

-- A body with health left. `leaving`: the last round's body while it goes, which is still player.Character.
function HandClient.alive(character: Model?, leaving: Model?): boolean
	local humanoid = if character and character ~= leaving then character:FindFirstChildOfClass("Humanoid") else nil
	return humanoid ~= nil and humanoid.Health > 0
end

function HandClient.start(enabled: boolean)
	if not enabled or started then
		return
	end
	started = true
	local sync = HandSync.new()
	local function show(dealt: boolean?)
		local ids, character = HandSync.shown(sync)
		CardBarController.setHand(ids, character, dealt)
	end
	CardBarController.start()
	CardBarController.setSender(function(cardId: string, target: number?)
		local payload = HandSync.play(sync, cardId, target)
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
		show(payload.answers == nil) -- a hand that answers no play is a deal
		if refused then
			CardBarController.giveBack(refused, payload.refused)
		end
	end)
	local player = Players.LocalPlayer
	local leaving: Model? = nil
	local function block()
		CardBarController.setBlocked(
			Refusals.blocked(
				Workspace:GetAttribute("RoundPhase") :: string?,
				player:GetAttribute("InRound") == true,
				HandClient.alive(player.Character, leaving)
			)
		)
	end
	Workspace:GetAttributeChangedSignal("RoundPhase"):Connect(block)
	player:GetAttributeChangedSignal("InRound"):Connect(block)
	local function watch(character: Model)
		block()
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.HealthChanged:Connect(block) -- goes with the body
			block()
		end
	end
	player.CharacterAdded:Connect(watch)
	player.CharacterRemoving:Connect(function(character)
		leaving = character
		block()
	end)
	if player.Character then
		task.spawn(watch, player.Character)
	end
	block()
end

return HandClient
