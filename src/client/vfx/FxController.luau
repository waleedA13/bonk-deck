--!strict
-- Wires the fire, hit, curse and pop-up feedback (#7, #23) to the server's events:
--   HitLanded   -> HitFeedback (hitmarker, victim flash, hit-stop, shake; tuned per weapon by HitFeel),
--                  CombatFx.playHit (burst, plus the heavy anime burst for the Noodle Sniper), the hit sound, and
--                  HurtFlash (the red screen edge) when it hit you and your shield is not still up;
--                  HitSide points to where a hit on you came from;
--                  a headshot (#115) turns the marker orange-red, swaps the burst for HeadshotFx's sparks and adds the
--                  sting; a hit on a card shield ripples or breaks it (ShieldPopFx)
--   Shield      -> ShieldPopFx: your own shield's number by the health bar (a player attribute, not an event)
--   Knockout    -> Callouts (Leader down)
--   RoundState  -> Callouts (round start, round winner or nobody, match win)
--   CurseState  -> CurseFx (Sauce Trail splats, Butter Fingers icons) and the "Leader cursed" callout; on you, each
--                  Curse's card pops up on your HUD too, once your new body is up
--   AimedCurse  -> the same for a Curse from somebody's hand (#109), on whoever it hit; heard through Curses
--   ShotFired   -> OtherGuns: everyone else's gun, heard from where they stand; your own turning off a wall (Bouncy
--                  Bullets). Your own shot comes in through shotFired
--   LauncherFired -> LauncherFx (#157: wind-up, landing ring, jelly arc, splat and their four sounds)
--   TrampolineBounced, SprinklerBurst, GnomeFired -> BackyardFx (#102: each piece's warning, effect and sounds)
--   ToasterFired, FridgeBlast -> KitchenFx (#102: the same for the Kitchen's pieces, with whose feet are frozen)
--   CardPicked  -> CardFx (#138): the card is played, in your hand or over the other player's, once that player has
--                  respawned after the draft; and CardActiveFx, a held card at work (also fed by hits and shots)
--   CardPlayed  -> the same for a card from the hand (#109), at once; it lasts until the round ends
--   shotFired(FirePayload, weapon) -> Viewmodel.shot + CombatFx.playShot (PistolFx.muzzle for the pistol) + the gun's
--                             sound: #4's client calls this next to Remotes.Fire:FireServer, so your gun kicks, puffs
--                             and is heard at once
-- Every sound has a visual twin (marker, burst, icon, pop-up), so the game reads with sound off.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local Curses = require(script.Parent.Parent.Curses)
local Fighters = require(script.Parent.Parent.Fighters)
local PlayerAnimations = require(script.Parent.Parent.Animation.PlayerAnimations)
local Callouts = require(script.Parent.Parent.ui.Callouts.Callouts)
local Spectate = require(script.Parent.Parent.Camera.Spectate)
local OtherGuns = require(script.Parent.Parent.sfx.OtherGuns)
local Sfx = require(script.Parent.Parent.sfx.Sfx)
local CurseArt = require(script.Parent.Parent.ui.CurseArt)
local HudController = require(script.Parent.Parent.ui.HudController)
local HudModel = require(script.Parent.Parent.ui.HudModel)
local BackyardFx = require(script.Parent.BackyardFx)
local BananaPeelFx = require(script.Parent.BananaPeelFx)
local CombatFx = require(script.Parent.CombatFx)
local CurseFx = require(script.Parent.CurseFx)
local HitFeedback = require(script.Parent.HitFeedback)
local HitFeel = require(script.Parent.HitFeel)
local HitPitch = require(script.Parent.HitPitch)
local HitSheet = require(script.Parent.HitSheet)
local HitSide = require(script.Parent.HitSide)
local HurtFlash = require(script.Parent.HurtFlash)
local KitchenFx = require(script.Parent.KitchenFx)
local LauncherFx = require(script.Parent.LauncherFx)
local MelonHead = require(script.Parent.MelonHead)
local PistolFx = require(script.Parent.PistolFx)
local ShieldPopFx = require(script.Parent.ShieldPopFx)
local VfxWarm = require(script.Parent.VfxWarm)
local Viewmodel = require(script.Parent.Viewmodel.Viewmodel)
local ViewmodelCard = require(script.Parent.Viewmodel.ViewmodelCard)
local CardActiveFx = require(script.Parent.CardActiveFx)
local CardArt = require(script.Parent.Parent.ui.CardIcons.CardArt)
local CardIcons = require(script.Parent.Parent.ui.CardIcons.CardIcons)
local CardFx = require(script.Parent.CardFx)
local CardFxModel = require(script.Parent.CardFxModel)
local CardGunFx = require(script.Parent.CardGunFx)

local FxController = {}

local connections: { RBXScriptConnection } = {}
local cards = CardFxModel.new() -- who holds which card, for the active effects
local waiting = CardFxModel.newWaiting(nil) -- picks not played yet
local HAND_WAIT = 2 -- s your card waits for the weapon to come up after a respawn, then it plays without the hand
-- Each player's and bot's body once a card can play on it. `freeAt`: when the card playing on it is done.
type Body = { character: Model, spawnedAt: number, freeAt: number }
local bodies: { [number]: Body } = {}
local turns: { [number]: number } = {} -- cards from the hand (#109): when each player's next one may play
local stopWarm: (() -> ())? = nil

-- The Practice Range (#24) counts your real shots for its accuracy: RangeController sets this, nil elsewhere.
FxController.onShot = nil :: ((Types.FirePayload) -> ())?

local function cameraPosition(): Vector3?
	local camera = Workspace.CurrentCamera
	return if camera then camera.CFrame.Position else nil
end

local function fieldOfView(): number?
	local camera = Workspace.CurrentCamera
	return if camera then camera.FieldOfView else nil
end

-- A hit is the first the others see of a shield, so one with nothing to show yet goes up just before it.
-- Returns the shield that showed until now.
local function hitShield(payload: Types.HitLandedPayload): number
	local left = payload.shieldLeft
	local body = if left then Fighters.find(payload.victim) else nil
	if not (left and body) then
		return 0
	end
	local before = ShieldPopFx.shieldLeft(body)
	if before <= left then
		ShieldPopFx.set(body, left + 1)
	end
	ShieldPopFx.set(body, left, payload.position)
	return before
end

-- Your own shield while you play a round, with its number in `chipParent`. A loss is left to the hit that took it: that
-- arrives after the attribute does, and knows where it landed. `late`: no hit came, so this is a new life's shield.
function FxController.showShield(body: Model, shield: unknown, playing: boolean, chipParent: Instance, late: boolean?)
	if not playing or (late and shield == 0) then
		ShieldPopFx.clear(body)
	elseif type(shield) == "number" and (late or shield > ShieldPopFx.shieldLeft(body)) then
		ShieldPopFx.set(body, shield, nil, chipParent)
	end
end

function FxController.onHitLanded(payload: Types.HitLandedPayload)
	if not CombatFx.validHit(payload) then
		return
	end
	local before = hitShield(payload)
	local plan, sparked = HitFeedback.onHit(payload)
	local localPlayer, still = Players.LocalPlayer, GuiService.ReducedMotionEnabled
	local userId = localPlayer.UserId
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local look = HitSide.look(payload, before)
	if look == HitSheet.Hurt then
		HurtFlash.show(playerGui, HurtFlash.strength(payload, userId), still)
	end
	local source = HitSide.source(payload, userId)
	if source then
		HitSide.show(playerGui, HitSide.key(payload), source, look, still)
	end
	local shown = CombatFx.playHit(payload, userId, cameraPosition(), plan.tier.ring, still, sparked, fieldOfView())
	if HitFeel.heard(plan, shown, localPlayer:GetAttribute("InMatch") ~= false) then
		Sfx.play(plan.tier.sound, plan.volume, HitPitch.speed(payload, userId))
		local sting = plan.sting
		if sting then
			Sfx.play(sting, plan.volume)
		end
		if plan.hurt then -- also when your shield takes it: the view shakes then too
			Sfx.play(HitFeel.HURT_SOUND)
		end
	end
	CardActiveFx.onHit(cards, payload)
end

-- You hit a Practice Range target (#24): the burst and the sound of your gun's hits in a match. The target is on your
-- screen only, so no HitLanded comes for it and RangeController calls this. No X, number, white flash, headshot or
-- climbing pitch: nobody was hit.
function FxController.practiceHit(payload: any)
	local me, tier = payload.attacker, HitFeel.tier(payload.weaponId)
	local still = GuiService.ReducedMotionEnabled
	CombatFx.playHit(payload, me, cameraPosition(), tier.ring, still, nil, fieldOfView())
	Sfx.play(tier.sound, HitFeel.MY_VOLUME, HitPitch.speed(payload, me))
end

function FxController.onKnockout(payload: Types.KnockoutPayload)
	local leader = Workspace:GetAttribute("Leader")
	local body = Fighters.find(payload.victim)
	if body then
		ShieldPopFx.clear(body) -- the storm and a fall go past a shield, so it can still be up
	end
	Callouts.onKnockout(payload, if typeof(leader) == "number" and leader ~= 0 then leader else nil)
end

local function roundPhase(): string?
	local phase = Workspace:GetAttribute("RoundPhase")
	return if typeof(phase) == "string" then phase else nil
end

-- Curses put on you whose cards you have not been shown yet. The draft's come before your new body does.
local onMe: { string } = {}
local ON_ME_WAIT = 3 -- s: a Curse with no respawn after it shows its card then, as the callout about it has gone (on a phone they share a spot)
local ON_ME_EACH = 1.3 -- s from one card to the next

-- shortcut: the cards alone, not who played them: a draft's Curses reach the client without a name
local function showOnMe()
	for i, cardId in onMe do
		task.delay((i - 1) * ON_ME_EACH, function()
			if #connections > 0 then
				HudController.popCard(HudModel.cardInfo(cardId, Cards.get(cardId), 1), cardId)
			end
		end)
	end
	onMe = {}
end

-- Cards last one match (with hands on, one round), and so does all they left on a body. The server's own Curses run on
-- until the Intermission.
function FxController.matchOver()
	onMe = {}
	table.clear(turns)
	CurseFx.stop()
	CardFx.stop()
	CardFxModel.clear(cards)
	CardActiveFx.refresh(cards)
end

function FxController.onCurseState(payload: Types.CurseStatePayload)
	if roundPhase() == "MatchEnd" then -- a reload in the awards still spends a use; the server ends the Curse after them
		return
	end
	local added = CurseFx.onCurseState(payload)
	if #added > 0 then
		Callouts.call("LeaderCursed")
		if payload.target == Players.LocalPlayer.UserId then
			table.move(added, 1, #added, #onMe + 1, onMe)
			task.delay(ON_ME_WAIT, showOnMe)
		end
	end
end

-- The Curse from the hand on one player changed (#109), and `by` threw it if it is new.
function FxController.onAimedCurse(on: Curses.On)
	CurseFx.onAimed(on)
	local cardId = on.cardId
	if cardId == nil or on.by == nil then
		return
	elseif on.target == Players.LocalPlayer.UserId then
		Curses.whenHit(on.target, function() -- as its card hits you, on the spot the callout would take on a phone
			if Curses.running(on.target, Workspace:GetServerTimeNow()) == cardId then
				HudController.popCard(HudModel.cardInfo(cardId, Cards.get(cardId), 1), cardId)
			end
		end)
	elseif on.target == Workspace:GetAttribute("Leader") then
		Callouts.call("LeaderCursed")
	end
end

-- The local player fired (#4 calls this with the same payload it sends to the server). The held weapon (#82) kicks,
-- the puff (the pistol's own small pop, #178) comes out of its muzzle, and its shot is heard (#181).
function FxController.shotFired(payload: Types.FirePayload, weaponId: string?)
	local boosted = Viewmodel.boostedNow(Players.LocalPlayer)
	local muzzle = Viewmodel.shot(boosted)
	local weapon = HitFeel.shotWeapon(weaponId, Players.LocalPlayer)
	if PistolFx.isPistol(weapon) then
		PistolFx.muzzle(Viewmodel.muzzle())
	else
		CombatFx.playShot(payload, true, cameraPosition(), muzzle, boosted, fieldOfView())
	end
	local sound = HitFeel.FIRE_SOUND[weapon]
	if sound then
		Sfx.play(sound)
	end
	local me = Players.LocalPlayer
	if me then -- always there in the game, not in the specs
		CardActiveFx.onShot(me.UserId)
	end
	local onShot = FxController.onShot
	if onShot then
		onShot(payload)
	end
end

-- Somebody else fired: you hear their gun from where they stand, or as your own while you look out of their eyes.
function FxController.otherShot(shot: Types.ShotFiredPayload)
	local me = Players.LocalPlayer
	local sound = HitFeel.FIRE_SOUND[shot.weaponId]
	if sound == nil or not CombatFx.validShot(shot) or (me and me:GetAttribute("InMatch") == false) then
		return -- in the main menu the match behind it is only a picture
	elseif shot.attacker == Spectate.watched() then
		Sfx.play(sound)
	else
		OtherGuns.play(sound, shot.origin)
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

local function syncShield(late: boolean?)
	local player = Players.LocalPlayer
	local body, playerGui = player.Character, player:FindFirstChildOfClass("PlayerGui")
	if body and playerGui then
		local humanoid = body:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health <= 0 then
			return -- the knockout ended it already
		end
		local playing = roundPhase() == "Round" and player:GetAttribute("Spectating") ~= true
		FxController.showShield(body, player:GetAttribute("Shield"), playing, playerGui, late)
	end
end

local HIT_WAIT = 0.5 -- s after your shield changed: by then the hit that did it has arrived
local shieldChanges = 0
local function onShield()
	syncShield()
	shieldChanges += 1
	local change = shieldChanges
	task.delay(HIT_WAIT, function()
		if change == shieldChanges and #connections > 0 then
			syncShield(true)
		end
	end)
end

local function onBody(id: number, character: Model)
	local spawnedAt = os.clock()
	CardFxModel.body(waiting, id)
	bodies[id] = nil
	if not character:WaitForChild("HumanoidRootPart", PlayerAnimations.WaitSeconds) then
		return
	end
	if id == Players.LocalPlayer.UserId then
		syncShield()
	end
	local giveUp = os.clock() + HAND_WAIT
	while id == Players.LocalPlayer.UserId and not Viewmodel.isShown() and os.clock() < giveUp do
		task.wait()
	end
	if #connections > 0 and Fighters.find(id) == character then
		bodies[id] = { character = character, spawnedAt = spawnedAt, freeAt = 0 }
		playDue(id)
		if id == Players.LocalPlayer.UserId then
			showOnMe()
		end
	end
end

-- This player's cards are over: they left the server, or the match for the menu (#135).
local function dropCards(playerId: number)
	waiting.picks[playerId] = nil
	bodies[playerId], turns[playerId] = nil, nil -- a card still waiting its turn is dropped too
	CardFxModel.remove(cards, playerId)
	CardFx.forget(playerId)
	CardActiveFx.refresh(cards)
end

-- Lets go of the bodies of bots that are gone, from `all`: every bot has its own id, so they would pile up. A player's
-- goes in dropCards.
function FxController.dropGone(all: { [number]: Body })
	for id, body in all do
		if id < 0 and body.character.Parent == nil then
			all[id] = nil
		end
	end
end

-- A body that is here already is from before any draft we saw, so it has nothing to play.
local function watchPlayer(player: Player)
	table.insert(
		connections,
		player.CharacterAdded:Connect(function(character)
			onBody(player.UserId, character)
		end)
	)
	table.insert(connections, player.CharacterRemoving:Connect(ShieldPopFx.clear))
	table.insert(
		connections,
		player:GetAttributeChangedSignal("InMatch"):Connect(function()
			if HudModel.dropsHand(player:GetAttribute("InMatch")) then
				dropCards(player.UserId)
			end
		end)
	)
end

function FxController.onCardPicked(payload: Types.CardPickedPayload)
	if not CardFxModel.onPlayed(cards, payload) then
		return
	end
	CardActiveFx.refresh(cards)
	if CardFxModel.inherits(waiting, payload.playerId, os.clock()) then
		CardFx.keep(payload.cardId, payload.playerId)
		return
	end
	CardFxModel.hold(waiting, payload.playerId, payload.cardId, os.clock())
	playDue(payload.playerId) -- an auto-pick can arrive after the respawn
end

-- Somebody played a card from the hand (#109): it has worked already, so it shows now, or once their last one has hit.
function FxController.onCardPlayed(payload: Types.CardPlayedPayload)
	if not CardFxModel.onPlayed(cards, payload) then
		return
	end
	CardActiveFx.refresh(cards)
	local cardId, id, now = payload.cardId, payload.playerId, os.clock()
	local body, at = Fighters.find(id), CardFxModel.turn(turns[id], now)
	if body == nil or at == nil then -- no body: a leaver's cards, for the bot that takes their slot
		local behind = CardFxModel.behind(turns[id], now)
		if behind > 0 then
			turns[id] += 0.01 -- the next one lands after this one
		end
		CardFx.keep(cardId, id, behind)
		return
	end
	turns[id] = at + CardFxModel.TURN
	local target = Curses.thrownAt(id, cardId) -- now: the same card may be thrown at someone else before its turn
	local function play()
		local humanoid = body:FindFirstChildOfClass("Humanoid")
		if turns[id] == nil then
			return -- the round is over, or they left
		elseif Fighters.find(id) == body and (humanoid == nil or humanoid.Health > 0) then
			CardFx.play(cardId, id, target)
		else
			CardFx.keep(cardId, id)
		end
	end
	if at == now then
		play()
		return
	end
	if target then
		Curses.arrives(target, at - now + Curses.HIT)
		CurseFx.arrives(target, cardId, at - now + Curses.HIT)
	end
	task.delay(at - now, play)
end

-- What is warmed as a mesh: the guns, their food, the launcher's jelly, and what a card leaves on you, which is over
-- before a mesh drawn for the first time would show (#311).
function FxController.shapes(): { Instance }
	local shapes: { Instance } = {}
	for _, name in { "Weapons", "CardModels" } do
		local models = ReplicatedStorage:FindFirstChild(name)
		if models then
			for _, shape in models:GetDescendants() do
				table.insert(shapes, shape)
			end
		end
	end
	return shapes
end

-- Yields for PlayerGui, so start() runs it on its own thread.
local function prepare()
	local mine = connections
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	if connections ~= mine or #mine == 0 then
		return -- stopped (and maybe started again) meanwhile
	end
	local images = CombatFx.Images
	local jelly = LauncherFx.Images
	local curse = CurseFx.Images
	-- the crown: or the first Leader has a gap there; the Curse's marks: or the first aim shows none
	local labels =
		{ HitFeedback.BADGE_IMAGE, CardIcons.CROWN_PICTURE, CurseArt.SHEET, curse.SplatSheet, curse.ButterIcon }
	local card = CardGunFx.Images
	local sprites =
		{ images.Burst, images.Spark, images.HeadStar, images.Popcorn, images.Splat, jelly.Spark, jelly.Flash }
	for _, picture in { card.puff, card.crumb, card.spark, curse.SplatSheet } do
		table.insert(sprites, picture)
	end
	stopWarm = VfxWarm.start(playerGui, labels, sprites, FxController.shapes())
end

local function clearHurt()
	HurtFlash.clear()
	HitSide.clear()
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
			Callouts.onRoundState(payload)
			if payload.phase == "MatchEnd" or (Config.Hands.Enabled and payload.phase ~= "Round") then
				FxController.matchOver()
			end
		end),
		Remotes.ShotFired.OnClientEvent:Connect(function(shot: Types.ShotFiredPayload)
			if shot.attacker ~= Players.LocalPlayer.UserId then -- your own shots come through shotFired
				CardActiveFx.onShot(shot.attacker)
				FxController.otherShot(shot)
			elseif shot.bounces then
				CardActiveFx.onBounces(#shot.bounces)
			end
		end),
		Remotes.CurseState.OnClientEvent:Connect(FxController.onCurseState),
		Remotes.LauncherFired.OnClientEvent:Connect(function(payload)
			LauncherFx.onFired(payload)
		end),
		Remotes.RoundState.OnClientEvent:Connect(LauncherFx.onRoundState),
		Remotes.CardPicked.OnClientEvent:Connect(FxController.onCardPicked),
		Remotes.CardPlayed.OnClientEvent:Connect(FxController.onCardPlayed),
		Workspace:GetAttributeChangedSignal("RoundPhase"):Connect(function()
			CardFxModel.phase(waiting, roundPhase(), os.clock())
			FxController.dropGone(bodies)
			syncShield()
		end),
		Players.LocalPlayer:GetAttributeChangedSignal("Shield"):Connect(onShield),
		Players.LocalPlayer:GetAttributeChangedSignal("Spectating"):Connect(syncShield),
		Players.PlayerAdded:Connect(watchPlayer),
		Players.PlayerRemoving:Connect(function(player)
			dropCards(player.UserId)
		end),
		-- What a hit left on screen never carries over into a new phase or onto the player you watch.
		Remotes.RoundState.OnClientEvent:Connect(clearHurt),
		Players.LocalPlayer:GetAttributeChangedSignal("Spectating"):Connect(clearHurt),
	}
	Curses.listen(FxController.onAimedCurse)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Fighters.watchBots(connections, function(id, model)
		task.spawn(onBody, id, model)
	end)
	Callouts.start()
	LauncherFx.start()
	BackyardFx.start()
	KitchenFx.start()
	BananaPeelFx.start()
	Sfx.preload()
	OtherGuns.start()
	MelonHead.start()
	task.spawn(prepare)
end

function FxController.stop()
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	table.clear(bodies)
	if stopWarm then
		stopWarm()
		stopWarm = nil
	end
	BackyardFx.stop()
	KitchenFx.stop()
	BananaPeelFx.stop()
	CombatFx.reset()
	PistolFx.reset()
	HitFeedback.stop()
	clearHurt()
	local body = Players.LocalPlayer.Character
	if body then
		ShieldPopFx.clear(body)
	end
	MelonHead.stop()
	CurseFx.stop()
	LauncherFx.stop()
	CardFx.stop()
	CardActiveFx.stop()
	CardFxModel.clear(cards)
	Callouts.stop()
	OtherGuns.stop()
	Sfx.stop()
end

return FxController
