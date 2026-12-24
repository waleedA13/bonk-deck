--!strict
-- Wires the fire, hit, curse and announcer feedback (#7, #23) to the server's events:
--   HitLanded   -> HitFeedback (hitmarker, victim flash, hit-stop, shake; tuned per weapon by HitFeel),
--                  CombatFx.playHit (burst, plus the heavy anime burst for the Noodle Sniper) and the hit sound
--   Knockout    -> Announcer (knockout, two-for-one, Leader down)
--   RoundState  -> Announcer (round start, round winner or nobody, match win)
--   CurseState  -> CurseFx (Sauce Trail splats, Butter Fingers icons) and the announcer's "Leader cursed" call
--   CardPicked  -> CardFx (#138): the card is played, in your hand or over the other player's, once that player has
--                  respawned after the draft; and CardActiveFx, a held card at work (also fed by hits and shots)
--   shotFired(FirePayload) -> Viewmodel.shot + CombatFx.playShot: #4's client calls this next to
--                             Remotes.Fire:FireServer, so your gun kicks and puffs at once
-- Every sound and announcer call has a visual twin (marker, burst, icon, caption), so the game reads with sound off.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Types = require(ReplicatedStorage.Shared.Types)
local Fighters = require(script.Parent.Parent.Fighters)
local PlayerAnimations = require(script.Parent.Parent.Animation.PlayerAnimations)
local Announcer = require(script.Parent.Parent.sfx.Announcer)
local Sfx = require(script.Parent.Parent.sfx.Sfx)
local HudModel = require(script.Parent.Parent.ui.HudModel)
local CombatFx = require(script.Parent.CombatFx)
local CurseFx = require(script.Parent.CurseFx)
local HitFeedback = require(script.Parent.HitFeedback)
local Viewmodel = require(script.Parent.Viewmodel.Viewmodel)
local ViewmodelCard = require(script.Parent.Viewmodel.ViewmodelCard)
local CardActiveFx = require(script.Parent.CardActiveFx)
local CardArt = require(script.Parent.Parent.ui.CardIcons.CardArt)
local CardFx = require(script.Parent.CardFx)
local CardFxModel = require(script.Parent.CardFxModel)

local FxController = {}

local connections: { RBXScriptConnection } = {}
local cards = CardFxModel.new() -- who holds which card, for the active effects
local waiting = CardFxModel.newWaiting(nil) -- picks not played yet
local HAND_WAIT = 2 -- s your card waits for the weapon to come up after a respawn, then it plays without the hand
-- Each player's and bot's body once a card can play on it. `freeAt`: when the card playing on it is done.
type Body = { character: Model, spawnedAt: number, freeAt: number }
local bodies: { [number]: Body } = {}

-- The Practice Range (#24) counts your real shots for its accuracy: RangeController sets this, nil elsewhere.
FxController.onShot = nil :: ((Types.FirePayload) -> ())?

local function cameraPosition(): Vector3?
	local camera = Workspace.CurrentCamera
	return if camera then camera.CFrame.Position else nil
end

function FxController.onHitLanded(payload: Types.HitLandedPayload)
	if not CombatFx.validHit(payload) then
		return
	end
	local plan = HitFeedback.onHit(payload)
	if
		CombatFx.playHit(payload, Players.LocalPlayer.UserId, cameraPosition(), plan.tier.ring)
		or plan.marker
		or plan.hurt
	then
		Sfx.play(plan.tier.sound, plan.volume)
	end
	CardActiveFx.onHit(cards, payload)
end

function FxController.onKnockout(payload: Types.KnockoutPayload)
	local leader = Workspace:GetAttribute("Leader")
	Announcer.onKnockout(payload, if typeof(leader) == "number" and leader ~= 0 then leader else nil)
end

function FxController.onCurseState(payload: Types.CurseStatePayload)
	if #CurseFx.onCurseState(payload) > 0 then
		Announcer.call("LeaderCursed")
	end
end

-- The local player fired (#4 calls this with the same payload it sends to the server). The held weapon (#82) kicks,
-- and the puff comes out of its muzzle.
function FxController.shotFired(payload: Types.FirePayload)
	local boosted = Viewmodel.boostedNow(Players.LocalPlayer)
	local muzzle = Viewmodel.shot(boosted)
	CombatFx.playShot(payload, true, cameraPosition(), muzzle, boosted)
	CardActiveFx.onShot(Players.LocalPlayer.UserId)
	local onShot = FxController.onShot
	if onShot then
		onShot(payload)
	end
end

-- Plays the cards this player's new body owes, one after the other.
local function playDue(playerId: number)
	local body = bodies[playerId]
	if body == nil then
		return
	end
	for _, cardId in CardFxModel.due(waiting, playerId, body.spawnedAt, os.clock()) do
		local at = math.max(body.freeAt, os.clock())
		body.freeAt = at + ViewmodelCard.TIMES.done
		task.delay(at - os.clock(), function()
			local humanoid = body.character:FindFirstChildOfClass("Humanoid")
			local up = humanoid == nil or humanoid.Health > 0 -- nil: its Humanoid is still on its way
			if bodies[playerId] ~= body or waiting.draft.phase ~= "Round" then
				return
			elseif up then
				CardFx.play(cardId, playerId)
			else
				CardFx.keep(cardId, playerId)
			end
		end)
	end
end

local function onBody(id: number, character: Model)
	local spawnedAt = os.clock()
	bodies[id] = nil
	if not character:WaitForChild("HumanoidRootPart", PlayerAnimations.WaitSeconds) then
		return
	end
	local giveUp = os.clock() + HAND_WAIT
	while id == Players.LocalPlayer.UserId and not Viewmodel.isShown() and os.clock() < giveUp do
		task.wait()
	end
	if #connections > 0 and Fighters.find(id) == character then
		bodies[id] = { character = character, spawnedAt = spawnedAt, freeAt = 0 }
		playDue(id)
	end
end

-- This player's cards are over: they left the server, or the match for the menu (#135).
local function dropCards(playerId: number)
	waiting.picks[playerId] = nil
	bodies[playerId] = nil -- a card still waiting its turn is dropped too
	CardFxModel.remove(cards, playerId)
	CardFx.forget(playerId)
	CardActiveFx.refresh(cards)
end

-- A body that is here already is from before any draft we saw, so it has nothing to play.
local function watchPlayer(player: Player)
	table.insert(
		connections,
		player.CharacterAdded:Connect(function(character)
			onBody(player.UserId, character)
		end)
	)
	table.insert(
		connections,
		player:GetAttributeChangedSignal("InMatch"):Connect(function()
			if HudModel.dropsHand(player:GetAttribute("InMatch")) then
				dropCards(player.UserId)
			end
		end)
	)
end

local function roundPhase(): string?
	local phase = Workspace:GetAttribute("RoundPhase")
	return if typeof(phase) == "string" then phase else nil
end

function FxController.onCardPicked(payload: Types.CardPickedPayload)
	if not CardFxModel.onPlayed(cards, payload) then
		return
	end
	CardActiveFx.refresh(cards)
	CardFxModel.hold(waiting, payload.playerId, payload.cardId, os.clock())
	playDue(payload.playerId) -- an auto-pick can arrive after the respawn
end

function FxController.start()
	if #connections > 0 then
		return
	end
	local Remotes = require(ReplicatedStorage.Shared.Remotes)
	waiting = CardFxModel.newWaiting(roundPhase())
	CardArt.preload() -- so a played card (CardFx) never slams in with a blank picture
	task.spawn(CardFx.preload)
	connections = {
		Remotes.HitLanded.OnClientEvent:Connect(FxController.onHitLanded),
		Remotes.Knockout.OnClientEvent:Connect(FxController.onKnockout),
		Remotes.RoundState.OnClientEvent:Connect(function(payload: Types.RoundStatePayload)
			Announcer.onRoundState(payload)
			if payload.phase == "MatchEnd" then -- cards last one match
				CardFxModel.clear(cards)
				CardActiveFx.refresh(cards)
				CardFx.stop() -- and so do their lasting looks
			end
		end),
		Remotes.ShotFired.OnClientEvent:Connect(function(shot: Types.ShotFiredPayload)
			if shot.attacker ~= Players.LocalPlayer.UserId then -- your own shots come through shotFired
				CardActiveFx.onShot(shot.attacker)
			end
		end),
		Remotes.CurseState.OnClientEvent:Connect(FxController.onCurseState),
		Remotes.CardPicked.OnClientEvent:Connect(FxController.onCardPicked),
		Workspace:GetAttributeChangedSignal("RoundPhase"):Connect(function()
			CardFxModel.phase(waiting, roundPhase(), os.clock())
		end),
		Players.PlayerAdded:Connect(watchPlayer),
		Players.PlayerRemoving:Connect(function(player)
			dropCards(player.UserId)
		end),
	}
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Fighters.watchBots(connections, function(id, model)
		task.spawn(onBody, id, model)
	end)
	Sfx.preload()
end

function FxController.stop()
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	table.clear(bodies)
	CombatFx.reset()
	HitFeedback.stop()
	CurseFx.stop()
	CardFx.stop()
	CardActiveFx.stop()
	CardFxModel.clear(cards)
	Announcer.stop()
	Sfx.stop()
end

return FxController
