--!strict
-- Wires the HUD (#7) and the storm wall to the server's events. Every rule lives in HudModel, StormMath, Hud and
-- StormWall (all with specs); this file only connects them, so it is checked by eye in Studio (PR checklist).
--   RoundState  -> round, phase countdown, storm countdown; the wall hides outside a round
--   StormUpdate -> the wall (eased) and the off-screen warning when the local player is outside the circle
--   CardPicked  -> the local player's own picks join the card fan and pop beside the crosshair
--   local Humanoid -> HP
-- Not fed by any server event yet (requests to the programmer in PR #44): round wins
-- (setWins, for #13), a Curse hitting you (popCard, for #17). The handlers are public so HudPreview and those
-- issues can call them.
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
local Types = require(ReplicatedStorage.Shared.Types)
local Hud = require(script.Parent.Hud)
local HudModel = require(script.Parent.HudModel)
local StormMath = require(script.Parent.Parent.vfx.StormMath)
local StormWall = require(script.Parent.Parent.vfx.StormWall)

local HudController = {}

local RENDER_NAME = "BonkHud"
local EDGE_MARGIN = 56 -- px from the screen edge for the warning arrow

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
	lastRound: number?, -- the round of the last RoundState, to spot a new match
	copies: { [string]: number }, -- how many of each card the local player holds this match (for the effect line)
	rootPart: BasePart?, -- the local character's root, cached per character (no per-frame lookup)
	healthConnections: { RBXScriptConnection }, -- the current character's Humanoid, dropped on respawn and stop
	connections: { RBXScriptConnection },
}

local state: State? = nil

local function current(): State
	return assert(state, "HudController.start() has not run")
end

function HudController.onRoundState(payload: Types.RoundStatePayload)
	local s = current()
	if typeof(payload) ~= "table" or typeof(payload.phase) ~= "string" or typeof(payload.endsAt) ~= "number" then
		return
	end
	s.phase = payload.phase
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
		StormWall.hide(s.wall)
		s.stormCentre, s.stormRadius, s.pendingStorm = nil, nil, nil
		Hud.setStormWarning(s.hud, false, nil, nil)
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
		Hud.popCard(s.hud, HudModel.cardInfo(payload.cardId, card, 1)) -- a Curse: seen, but it goes on the Leader
		return
	end
	local copy = (s.copies[payload.cardId] or 0) + 1
	s.copies[payload.cardId] = copy
	local info = HudModel.cardInfo(payload.cardId, card, copy)
	Hud.addCard(s.hud, info)
	Hud.popCard(s.hud, info)
end

-- shortcut: does nothing, the ammo count is #82's weapon strip; kept because BlasterController still calls it.
-- Delete it once BlasterController stops calling it.
function HudController.setAmmo(_currentAmmo: number?, _maxAmmo: number?) end

-- For #13 until a server event carries round wins.
function HudController.setWins(wins: number)
	Hud.setWins(current().hud, wins)
end

-- For #17's Curse hit (the same pop as a draft pick, style sheet).
function HudController.popCard(info: { name: string, tier: string, effect: string? })
	Hud.popCard(current().hud, info)
end

local function render(dt: number)
	local s = state
	if s == nil then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local left = s.endsAt - now
	local clockSeconds = if left > 0 then math.ceil(left) else 0
	if s.clockShown ~= clockSeconds then
		s.clockShown = clockSeconds
		Hud.setClock(s.hud, clockSeconds)
	end
	local storm = HudModel.stormCountdown(s.phase, s.endsAt, now)
	local stormText = if storm == nil then nil elseif storm > 0 then math.ceil(storm) else 0
	if s.stormShown ~= stormText then
		s.stormShown = stormText
		Hud.setStorm(s.hud, stormText)
	end
	if not StormWall.settled(s.wall) then
		StormWall.step(s.wall, dt)
	end

	-- Off-screen warning: the local player stands outside the safe circle.
	local centre, radius = s.stormCentre, s.wall.radius
	local root = s.rootPart
	local camera = Workspace.CurrentCamera
	if centre and radius and root and root.Parent and camera then
		if StormMath.outside(centre, radius, root.Position) then
			local point = camera:WorldToViewportPoint(Vector3.new(centre.X, root.Position.Y, centre.Z))
			local at, angle, onScreen = StormMath.edgeArrow(point, camera.ViewportSize, EDGE_MARGIN)
			if onScreen then
				Hud.setStormWarning(s.hud, true, nil, nil) -- the safe zone is in view: band only, no arrow
			else
				Hud.setStormWarning(s.hud, true, at, angle)
			end
			return
		end
	end
	if s.hud.warning.Visible then
		Hud.setStormWarning(s.hud, false, nil, nil)
	end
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
		Hud.setHealth(s.hud, humanoid.Health, humanoid.MaxHealth)
	end
	update()
	-- Tracked, not left to the Humanoid: an old character may only be unparented on respawn, not destroyed.
	table.insert(s.healthConnections, humanoid.HealthChanged:Connect(update))
	table.insert(s.healthConnections, humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(update))
end

function HudController.start()
	if state then
		return
	end
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local hud = Hud.new(playerGui, {
		memeMode = player:GetAttribute("SettingMemeMode") ~= 0, -- the Meme Mode setting (#18); on until it's set
		reducedMotion = GuiService.ReducedMotionEnabled,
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
		stormShown = -1,
		clockShown = nil,
		lastRound = nil,
		copies = {},
		rootPart = nil,
		connections = {},
	}
	state = s
	-- The HUD's own HP replaces the default health bar (one HP readout, in the style sheet's look).
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
	end)

	local function fit()
		Hud.applyScale(hud, hud.gui.AbsoluteSize)
		Hud.setTouch(hud, UserInputService.PreferredInput == Enum.PreferredInput.Touch)
	end
	fit()
	table.insert(s.connections, hud.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))
	table.insert(s.connections, UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(fit))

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

	-- Remotes waits for the server's folder, so require it only once the HUD is up.
	local Remotes = require(ReplicatedStorage.Shared.Remotes)
	table.insert(
		s.connections,
		player:GetAttributeChangedSignal("SettingMemeMode"):Connect(function()
			hud.options.memeMode = player:GetAttribute("SettingMemeMode") ~= 0 -- the next card popup uses it
		end)
	)
	table.insert(s.connections, Remotes.RoundState.OnClientEvent:Connect(HudController.onRoundState))
	table.insert(s.connections, Remotes.StormUpdate.OnClientEvent:Connect(HudController.onStormUpdate))
	table.insert(s.connections, Remotes.CardPicked.OnClientEvent:Connect(HudController.onCardPicked))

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
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, true) -- the default bar comes back with the HUD gone
	end)
	Hud.destroy(s.hud)
	StormWall.destroy(s.wall)
	state = nil
end

return HudController
