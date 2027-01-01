--!strict
-- Wires the HUD (#7) and the storm wall to the server's events. Every rule lives in HudModel, StormMath, Hud and
-- StormWall (all with specs); this file only connects them, so it is checked by eye in Studio (PR checklist).
--   RoundState  -> round, phase countdown, storm countdown; the wall hides outside a round
--   StormUpdate -> the wall (eased) and the red glow when your body is outside the circle and you watch no one
--   CardPicked  -> the local player's own picks join the card fan; CardFx (#138) shows the card as it is played, so no
--                  pop covers it. With hands on (#109) CardPlayed instead: the fan is then this round's played cards
--   local Humanoid -> HP
--   the local player's RoundWins attribute -> the win stars (#13)
--   each Player's and bot's InRound attribute -> the players-left faces under the timer (#19)
--   a Curse on you (popCard) comes from FxController
-- The handlers are public so HudPreview can call them.
-- One render-step function runs while the HUD lives: it rewrites text only when it changes, and moves the wall only
-- while it eases. No world scans.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local Fighters = require(script.Parent.Parent.Fighters)
local Callouts = require(script.Parent.Callouts.Callouts)
local Hud = require(script.Parent.Hud)
local HudModel = require(script.Parent.HudModel)
local ScopedHud = require(script.Parent.ScopedHud)
local UiKit = require(script.Parent.UiKit)
local Sfx = require(script.Parent.Parent.sfx.Sfx)
local HurtFlash = require(script.Parent.Parent.vfx.HurtFlash)
local StormMath = require(script.Parent.Parent.vfx.StormMath)
local StormWall = require(script.Parent.Parent.vfx.StormWall)

local HudController = {}

local RENDER_NAME = "BonkHud"
-- InRound changes are drawn this late: the server clears it for everyone (the winner too) a moment before it sends
-- the Draft phase, so drawing at once would flash the winner grey. Same wait as the spectator (Spectate.luau).
local ROSTER_DELAY = 0.5
local CIRCLE_LATE = 0.1 -- s the storm's circle may arrive after the loss of health it caused; a tick is 0.5

type State = {
	hud: Hud.Hud,
	wall: StormWall.Wall,
	phase: string,
	endsAt: number,
	stormCentre: Vector3?,
	stormRadius: number?,
	pendingStorm: Types.StormUpdatePayload?, -- a StormUpdate sent outside a round, drawn when the round starts
	stormShown: number?, -- the whole seconds the storm chip shows, so it is rewritten only on change
	clockShown: number?, -- the whole seconds the timer shows, so the text is built only when it changes
	waiting: boolean, -- the intermission is waiting for enough players: no countdown, show the count instead
	lastRound: number?, -- the round of the last RoundState, to spot a new match
	copies: { [string]: number }, -- how many of each card the local player holds this match (for the effect line)
	rootPart: BasePart?, -- the local character's root, cached per character (no per-frame lookup)
	healthConnections: { RBXScriptConnection }, -- the current character's Humanoid, dropped on respawn and stop
	humanoid: Humanoid?, -- the body the readout follows
	staleBody: boolean, -- that body is left from the last round: its health is not this fight's
	refreshHealth: (() -> ())?,
	connections: { RBXScriptConnection },
	roundOrder: { number }, -- UserIds in the order they were first seen in this round
	seen: { [number]: boolean },
	watchers: { [Player]: RBXScriptConnection }, -- each player's InRound and InMatch watch, dropped when they leave
	rosterQueued: boolean,
}

local state: State? = nil

local function current(): State
	return assert(state, "HudController.start() has not run")
end

-- Counts Players only: bots (#22) fill the empty slots, nobody waits for them.
local function refreshWaiting(s: State)
	Hud.setWaiting(s.hud, if s.waiting then HudModel.waitingText(HudModel.matchCount(Players:GetPlayers())) else nil)
end

-- The players-left row: everyone seen in the round so far, and who is still in it.
local function refreshRoster(s: State)
	refreshWaiting(s) -- the same player joins and leaves move the waiting count
	if s.phase ~= "Round" then
		Hud.setRoster(s.hud, {})
		return
	end
	local inRound: { [number]: boolean } = {}
	local function count(id: number, fighter: Instance)
		if fighter:GetAttribute("InRound") == true then
			inRound[id] = true
			if not s.seen[id] then
				s.seen[id] = true
				table.insert(s.roundOrder, id)
			end
		end
	end
	for _, player in Players:GetPlayers() do
		count(player.UserId, player)
	end
	for id, body in Fighters.bots() do
		count(id, body)
	end
	Hud.setRoster(s.hud, HudModel.roster(s.roundOrder, inRound))
end

local function refreshRosterSoon(s: State)
	if s.rosterQueued then
		return
	end
	s.rosterQueued = true
	task.delay(ROSTER_DELAY, function()
		s.rosterQueued = false
		if state == s then
			refreshRoster(s)
		end
	end)
end

function HudController.onRoundState(payload: Types.RoundStatePayload)
	local s = current()
	if typeof(payload) ~= "table" or typeof(payload.phase) ~= "string" or typeof(payload.endsAt) ~= "number" then
		return
	end
	if payload.phase == "Round" and s.phase ~= "Round" then
		table.clear(s.seen) -- a new round: a new set of faces
		table.clear(s.roundOrder)
	end
	if payload.phase == "Round" and s.phase ~= "Round" then
		-- The new body is still loading. A hurt winner's old one would play a hit nobody made.
		s.staleBody = s.humanoid ~= nil and s.humanoid.Health < s.humanoid.MaxHealth
	end
	s.phase = payload.phase
	if s.refreshHealth then
		s.refreshHealth()
	end
	s.waiting = payload.waiting == true
	s.clockShown = nil -- redraw the countdown after a wait
	refreshRoster(s)
	s.endsAt = payload.endsAt
	if typeof(payload.round) == "number" then
		Hud.setRound(s.hud, payload.round)
		if HudModel.clearsHand(s.lastRound, payload.round) then
			Hud.clearCards(s.hud) -- a new match: the old hand is gone
			table.clear(s.copies)
			Hud.setWins(s.hud, 0)
		end
		s.lastRound = payload.round
	end
	if payload.phase ~= "Round" then
		if Config.Hands.Enabled then -- the row is this round's plays; the win stars stay
			Hud.clearCards(s.hud)
			table.clear(s.copies)
		end
		StormWall.hide(s.wall)
		s.stormCentre, s.stormRadius, s.pendingStorm = nil, nil, nil
		Hud.setStormWarning(s.hud, false)
	elseif s.pendingStorm then
		local pending = s.pendingStorm
		s.pendingStorm = nil
		HudController.onStormUpdate(pending)
	end
end

function HudController.onStormUpdate(payload: Types.StormUpdatePayload)
	local s = current()
	if typeof(payload) ~= "table" or typeof(payload.centre) ~= "Vector3" or typeof(payload.radius) ~= "number" then
		return
	end
	if not StormMath.valid(payload.centre, payload.radius) then
		return
	end
	if s.phase ~= "Round" then
		s.pendingStorm = payload -- the next circle, sent early: the wall belongs to the round, so draw it then
		return
	end
	s.stormCentre, s.stormRadius = payload.centre, payload.radius
	StormWall.set(s.wall, payload.centre, payload.radius)
end

function HudController.onCardPicked(payload: Types.CardPickedPayload)
	local s = current()
	if not HudModel.ownPick(payload, Players.LocalPlayer.UserId) then
		return -- other players' picks show over their heads (#16), not in this HUD
	end
	local card = Cards.get(payload.cardId)
	if not HudModel.joinsHand(card) then
		return
	end
	local copy = (s.copies[payload.cardId] or 0) + 1
	s.copies[payload.cardId] = copy
	Hud.addCard(s.hud, HudModel.cardInfo(payload.cardId, card, copy), payload.cardId)
end

-- shortcut: does nothing, the ammo count is #82's weapon strip; kept because BlasterController still calls it.
-- Delete it once BlasterController stops calling it.
function HudController.setAmmo(_currentAmmo: number?, _maxAmmo: number?) end

-- For HudPreview; in a match the stars follow the RoundWins attribute.
function HudController.setWins(wins: number)
	Hud.setWins(current().hud, wins)
end

-- A Curse is on you (FxController): its card, with its drawing if `cardId` is given.
function HudController.popCard(info: { name: string, tier: string, effect: string? }, cardId: string?)
	Hud.popCard(current().hud, info, cardId)
end

-- Your health changed: the storm's sound, if you stand `outside` its circle. If you don't, it asks once more: the first
-- loss comes just before the circle that caused it (StormUpdate), and would be silent.
function HudController.lostHealth(before: number, after: number, outside: () -> boolean)
	local function heard(): boolean
		return HudModel.stormHurts(before, after, outside()) and Sfx.play("StormHurt")
	end
	if not heard() then
		task.delay(CIRCLE_LATE, heard)
	end
end

-- Whether you stand outside the storm's circle of this `radius`.
local function inStorm(s: State, radius: number?): boolean
	local centre, root = s.stormCentre, s.rootPart
	if not (centre and radius and root and root.Parent) then
		return false
	end
	return StormMath.warns(centre, radius, root.Position, Players.LocalPlayer:GetAttribute("Spectating") == true)
end

local function render(dt: number)
	local s = state
	if s == nil then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local left = s.endsAt - now
	local clockSeconds = if left > 0 then math.ceil(left) else 0
	if not s.waiting and s.clockShown ~= clockSeconds then
		s.clockShown = clockSeconds
		Hud.setClock(s.hud, clockSeconds)
	end
	local storm = HudModel.stormCountdown(s.phase, s.endsAt, now)
	local stormText = if storm == nil then nil elseif storm > 0 then math.ceil(storm) else 0
	if s.stormShown ~= stormText then
		if HudModel.stormBreaks(s.stormShown, stormText, Players.LocalPlayer:GetAttribute("InRound") == true) then
			Sfx.play("StormStart")
		end
		s.stormShown = stormText
		Hud.setStorm(s.hud, stormText)
	end
	if not StormWall.settled(s.wall) then
		StormWall.step(s.wall, dt)
	end

	-- The red glow, and what to do about it: the local player stands outside the safe circle.
	local out = inStorm(s, s.wall.radius)
	local alive = s.stormCentre ~= nil
		and s.rootPart ~= nil
		and s.rootPart.Parent ~= nil
		and Players.LocalPlayer:GetAttribute("InRound") == true
		and s.humanoid ~= nil
		and s.humanoid.Health > 0
	Hud.setStormWarning(s.hud, out)
	Callouts.storm(out, alive)
end

local function watchCharacter(s: State, character: Model)
	s.rootPart = nil
	local root = character:WaitForChild("HumanoidRootPart", 10)
	-- Only if it is still the current character: a slow old one must not win over a respawn.
	if root and root:IsA("BasePart") and character == Players.LocalPlayer.Character and state == s then
		s.rootPart = root
	end
end

local function dropHealthWatch(s: State)
	for _, connection in s.healthConnections do
		connection:Disconnect()
	end
	table.clear(s.healthConnections)
end

local function watchHealth(s: State, character: Model)
	dropHealthWatch(s)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not (humanoid and humanoid:IsA("Humanoid")) or character ~= Players.LocalPlayer.Character or state ~= s then
		return
	end
	local function update()
		local shown = HudModel.shownHealth(s.phase, humanoid.Health, humanoid.MaxHealth, s.staleBody)
		Hud.setHealth(s.hud, shown, humanoid.MaxHealth)
	end
	s.humanoid, s.staleBody, s.refreshHealth = humanoid, false, update
	update()
	local before = humanoid.Health
	local function changed(health: number)
		HudController.lostHealth(before, health, function()
			-- the server's circle, not the drawn one: that one is still closing in when the first loss comes
			return inStorm(s, s.stormRadius)
		end)
		before = health
		update()
	end
	-- Tracked, not left to the Humanoid: an old character may only be unparented on respawn, not destroyed.
	table.insert(s.healthConnections, humanoid.HealthChanged:Connect(changed))
	table.insert(s.healthConnections, humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(update))
end

function HudController.start()
	if state then
		return
	end
	-- The HUD's own HP replaces the default health bar (one HP readout, in the style sheet's look).
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
	end)
	if Workspace:GetAttribute("PracticeRange") == true then
		return -- #24: no rounds, storm, cards or damage there, and the bar would cover the range's stats on phones
	end
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	UiKit.warmPictures(playerGui, { Hud.HP_HEART, Hud.HP_BURST, HurtFlash.IMAGE })
	local hud = Hud.new(playerGui, {
		memeMode = player:GetAttribute("SettingMemeMode") ~= 0, -- the Meme Mode setting (#18); on until it's set
		reducedMotion = GuiService.ReducedMotionEnabled,
		hands = Config.Hands.Enabled,
	})
	local s: State = {
		hud = hud,
		wall = StormWall.new(Workspace),
		phase = "Intermission",
		endsAt = 0,
		stormCentre = nil,
		stormRadius = nil,
		pendingStorm = nil,
		healthConnections = {},
		humanoid = nil,
		staleBody = false,
		refreshHealth = nil,
		stormShown = -1,
		clockShown = nil,
		waiting = false,
		lastRound = nil,
		copies = {},
		rootPart = nil,
		connections = {},
		roundOrder = {},
		seen = {},
		watchers = {},
		rosterQueued = false,
	}
	state = s

	local scoped = false
	local function fit()
		local screen = hud.edgeGui -- the whole screen, like the crosshair's gui
		local middle = screen.AbsolutePosition + screen.AbsoluteSize / 2 - hud.gui.AbsolutePosition
		local glass = if scoped then middle.X - ScopedHud.glass(screen.AbsoluteSize.Y) else nil
		Hud.applyScale(hud, hud.gui.AbsoluteSize, middle.Y, glass)
		Hud.setTouch(hud, UserInputService.PreferredInput == Enum.PreferredInput.Touch)
	end
	fit()
	local function showVitals()
		hud.vitals.Visible = player:GetAttribute("Spectating") ~= true -- your own 0 health says nothing about who you watch
	end
	showVitals()
	table.insert(s.connections, player:GetAttributeChangedSignal("Spectating"):Connect(showVitals))
	for _, gui in { hud.gui, hud.edgeGui } do
		table.insert(s.connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))
		table.insert(s.connections, gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(fit)) -- `fit` measures from it
	end
	table.insert(s.connections, UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(fit))
	table.insert(
		s.connections,
		ScopedHud.watch(function(on)
			scoped = on
			fit()
		end)
	)

	if player.Character then
		task.spawn(watchHealth, s, player.Character)
		task.spawn(watchCharacter, s, player.Character)
	end
	table.insert(
		s.connections,
		player.CharacterAdded:Connect(function(character)
			task.spawn(watchCharacter, s, character)
			task.spawn(watchHealth, s, character)
		end)
	)

	-- Reduced Motion can change mid-match (Roblox settings menu).
	table.insert(
		s.connections,
		GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(function()
			Hud.setReducedMotion(hud, GuiService.ReducedMotionEnabled)
		end)
	)

	local function watchPlayer(other: Player)
		s.watchers[other] = other.AttributeChanged:Connect(function(name)
			if name == "InMatch" then
				refreshWaiting(s) -- at once: the HUD comes up with PLAY, and must not say 0/2 first
			elseif name == "InRound" then
				refreshRosterSoon(s)
			end
		end)
		refreshRosterSoon(s)
	end
	for _, other in Players:GetPlayers() do
		watchPlayer(other)
	end
	table.insert(s.connections, Players.PlayerAdded:Connect(watchPlayer))
	Fighters.watchBots(s.connections, function(_, body)
		body:GetAttributeChangedSignal("InRound"):Connect(function() -- goes with the body
			refreshRosterSoon(s)
		end)
		refreshRosterSoon(s)
	end)
	table.insert(
		s.connections,
		Players.PlayerRemoving:Connect(function(other)
			local watcher = s.watchers[other]
			if watcher then
				watcher:Disconnect()
				s.watchers[other] = nil
			end
			refreshRosterSoon(s) -- a player who leaves mid-round turns grey
		end)
	)

	-- Remotes waits for the server's folder, so require it only once the HUD is up.
	local Remotes = require(ReplicatedStorage.Shared.Remotes)
	-- #135: MENU mid-match: the server hands your cards to a bot or ends them, so the fan goes too
	table.insert(
		s.connections,
		player:GetAttributeChangedSignal("InMatch"):Connect(function()
			if HudModel.dropsHand(player:GetAttribute("InMatch")) then
				Hud.clearCards(s.hud)
				table.clear(s.copies)
				Hud.setWins(s.hud, 0)
			end
		end)
	)
	local function showWins()
		local wins = player:GetAttribute("RoundWins") -- the server's count; it goes back to 0 for a new match
		Hud.setWins(s.hud, if type(wins) == "number" then wins else 0)
	end
	showWins()
	table.insert(s.connections, player:GetAttributeChangedSignal("RoundWins"):Connect(showWins))
	table.insert(
		s.connections,
		player:GetAttributeChangedSignal("SettingMemeMode"):Connect(function()
			hud.options.memeMode = player:GetAttribute("SettingMemeMode") ~= 0 -- the next card popup uses it
		end)
	)
	table.insert(s.connections, Remotes.RoundState.OnClientEvent:Connect(HudController.onRoundState))
	table.insert(s.connections, Remotes.StormUpdate.OnClientEvent:Connect(HudController.onStormUpdate))
	-- With hands on a pick goes into the hand, and joins the row once it is played (the payload is the same).
	local joins = if Config.Hands.Enabled then Remotes.CardPlayed else Remotes.CardPicked
	table.insert(s.connections, joins.OnClientEvent:Connect(HudController.onCardPicked))

	RunService:BindToRenderStep(RENDER_NAME, Enum.RenderPriority.Camera.Value + 1, render)
end

function HudController.stop()
	local s = state
	if s == nil then
		return
	end
	RunService:UnbindFromRenderStep(RENDER_NAME)
	for _, connection in s.connections do
		connection:Disconnect()
	end
	dropHealthWatch(s)
	for _, watcher in s.watchers do
		watcher:Disconnect()
	end
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, true) -- the default bar comes back with the HUD gone
	end)
	Hud.destroy(s.hud)
	StormWall.destroy(s.wall)
	state = nil
end

return HudController
