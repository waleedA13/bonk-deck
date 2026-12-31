--!strict
-- Wires the pack screen (#111) to #107's remotes. Rules live in PacksModel (spec); PacksScreen draws; this file
-- only connects:
--   PackState  -> the unopened pack count, on the machine and on the menu's PACKS tray
--   VEND press -> OpenPack (no arguments); one request at a time, the server rate limits and judges it
--   PackResult -> the reveal, or the refusal line
-- Between two matches (#367) the same screen opens over the awards and the map vote, with the first pack already on
-- its way. RoundPhase and PhaseEndsAt, the server's, say how long that break still is.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Cards = require(ReplicatedStorage.Shared.Cards)
local CombatInput = require(script.Parent.Parent.Parent.Weapons.CombatInput)
local PackOdds = require(ReplicatedStorage.Shared.Cards.PackOdds)
local PacksModel = require(script.Parent.PacksModel)
local PacksScreen = require(script.Parent.PacksScreen)
local PacksSounds = require(script.Parent.PacksSounds)
local Sfx = require(script.Parent.Parent.Parent.sfx.Sfx)
local Types = require(ReplicatedStorage.Shared.Types)

local PacksController = {}

local EVERY_FRAME = "PacksInMatch"
local ANSWER_TIMEOUT = 5 -- seconds; a lost answer must not lock the machine

-- The machine's hum, here because a SoundManifest entry plays once and this one loops. Creator Store, Roblox-licensed
-- (Pro Sound Effects, uploaded by ProSoundEffects): Transformer Hum 1 (SFX), 36 s; id checked 2026-12-22 (#181).
local HUM = "rbxassetid://9112889082"
local HUM_VOLUME = 2.5 -- the clip is very quiet; measured in game, this sits about 24 dB under the Goated hit

-- What only a real client has (start() brings it): the VEND press's way to the server, and `frame` running after the
-- camera on every frame.
export type Client = { send: () -> (), eachFrame: (on: boolean) -> () }

local screen: PacksScreen.Screen? = nil
local client: Client = { send = function() end, eachFrame = function(_on) end }
local request = 0 -- counts presses, so a late timeout can't end a newer one
local waiting = false
local later: { { Types.PackCard } } = {} -- opened packs that answered too late to show at once
local packs: number? = nil -- the server's last count; nil before the first one
local followers: { (packs: number?) -> () } = {}
local hum: AudioPlayer? = nil
local humming = false
local stopWarm: (() -> ())? = nil

local function refuse(s: PacksScreen.Screen, reason: Types.PackRefusal)
	Sfx.play("Refused")
	PacksScreen.refuse(s, PacksModel.refusal(reason))
end

local function newHum(): AudioPlayer
	local bus = Sfx.bus("Sfx")
	local player = Instance.new("AudioPlayer")
	player.Name = "MachineHum"
	player.Asset = HUM
	player.Volume = HUM_VOLUME
	player.Looping = true
	local wire = Instance.new("Wire")
	wire.SourceInstance = player
	wire.TargetInstance = bus
	wire.Parent = player
	player.Parent = bus.Parent
	hum = player
	return player
end

local function setHum(on: boolean)
	if on == humming then
		return
	end
	humming = on
	local player = hum or newHum()
	if on then
		player:Play()
	else
		player:Stop()
	end
end

-- Runs on every frame the screen is open, with the rows it draws.
function PacksController.cue(rows: string, from: number, to: number, levelUp: boolean)
	setHum(rows == "Idle")
	for _, name in PacksSounds.between(rows, from, to, levelUp) do
		Sfx.play(name)
	end
end

local function skipped()
	for _, name in PacksSounds.SHOW do
		Sfx.cut(name)
	end
end

local function vend()
	local s = screen
	if s == nil or not PacksScreen.ready(s) then
		return
	end
	if (s.packs or 0) <= 0 then
		refuse(s, if s.packs then "NoPacks" else "NotLoaded")
		return
	end
	request += 1
	waiting = true
	local mine = request
	Sfx.play("PackButton")
	PacksScreen.press(s)
	client.send()
	task.delay(ANSWER_TIMEOUT, function()
		if waiting and request == mine then
			waiting = false
			PacksScreen.refuse(s, PacksModel.WORDS.Late) -- the pack may still have opened
		end
	end)
end

local function idle()
	local cards = table.remove(later, 1)
	if screen and cards then
		PacksScreen.reveal(screen, cards)
	end
end

local function setPacks(count: number)
	packs = count
	if screen then
		PacksScreen.setPacks(screen, count)
	end
	for _, changed in followers do
		changed(count)
	end
end

function PacksController.onPackState(payload: unknown)
	local count = PacksModel.packs(payload)
	if count then
		setPacks(count)
	end
end

function PacksController.onPackResult(payload: unknown)
	local result = PacksModel.result(payload)
	if screen == nil or result == nil then
		return
	end
	if result.packs then
		setPacks(result.packs)
	end
	local answer = PacksModel.answer(result.ok and #result.cards > 0, waiting, PacksScreen.ready(screen))
	if answer == "Later" then
		table.insert(later, result.cards)
		return
	end
	waiting = false
	if answer == "Reveal" then
		PacksScreen.reveal(screen, result.cards)
	elseif answer == "Refuse" then
		refuse(screen, result.reason or "BadPayload")
	end
end

-- Whether it covers the main menu.
function PacksController.isOpen(): boolean
	return screen ~= nil and screen.gui.Enabled and not screen.match
end

-- Whether it covers a match's awards and map vote, which then neither sound nor redraw.
function PacksController.coversMatch(): boolean
	return screen ~= nil and screen.gui.Enabled and screen.match
end

local function untilFight(at: number): number
	return PacksModel.untilFight(Workspace:GetAttribute("RoundPhase"), Workspace:GetAttribute("PhaseEndsAt"), at)
end

-- How many packs wait, for a button that can be pressed until `at` (server time): none when an opening begun that
-- late could run into the fight.
function PacksController.openable(at: number): number
	return if screen and PacksModel.fits(untilFight(at)) then screen.packs or 0 else 0
end

-- Every frame while it is open in a match, after the camera: first person's camera locks the mouse again each frame,
-- and Settings and LEAVE THE MATCH? turn shooting back on as they close over it.
function PacksController.frame()
	local s, now = screen, Workspace:GetServerTimeNow()
	if s == nil or not s.match then
		return
	end
	local left, phase = untilFight(now), Workspace:GetAttribute("RoundPhase")
	-- the phase, not `left`: a phase's end may arrive a frame after it, and could close a running opening
	if (phase ~= "MatchEnd" and phase ~= "Intermission") or PacksScreen.shown(s, "MainMenu") then
		PacksScreen.hide(s) -- a pack that still opens is saved, its cards are in the deck
		return
	end
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	local combat = CombatInput.get().Fire.Parent :: InputContext
	combat.Enabled = false
	s.late = not PacksModel.fits(left)
	local voting = PacksScreen.shown(s, "MapVote") and phase == "MatchEnd"
	local endsAt = Workspace:GetAttribute("PhaseEndsAt") :: number
	PacksScreen.setVote(s, if voting then math.max(0, math.ceil(endsAt - now)) else nil)
end

-- `on` while a match's screen offers OPEN PACK: see PacksScreen.warm.
function PacksController.warm(on: boolean)
	if on and screen and not screen.gui.Enabled then
		stopWarm = stopWarm or PacksScreen.warm(screen)
	elseif not on and stopWarm then
		stopWarm()
		stopWarm = nil
	end
end

-- OPEN PACK between two matches: no second press on the machine.
function PacksController.openInMatch()
	local s = screen
	if s and not s.gui.Enabled and PacksController.openable(Workspace:GetServerTimeNow()) > 0 then
		PacksScreen.setMatch(s, true)
		PacksScreen.show(s)
		if stopWarm then
			stopWarm() -- still set, so there is no second copy when the pack closes over the awards
		end
		client.eachFrame(true)
		vend()
	end
end

local function closed(s: PacksScreen.Screen)
	setHum(false) -- a closed screen sends no more cues
	waiting = false -- an answer that still comes is kept for the next visit
	if s.match then
		skipped()
		client.eachFrame(false)
		PacksScreen.setMatch(s, false)
		PacksScreen.setVote(s, nil)
		if not PacksScreen.covered(s) and not PacksScreen.shown(s, "MainMenu") then
			local combat = CombatInput.get().Fire.Parent :: InputContext
			combat.Enabled = true
		end
	end
end

function PacksController.refocus()
	if screen then
		PacksScreen.refocus(screen)
	end
end

-- Shows the pack screen over whatever is up; a gamepad goes back to `from` when it closes.
function PacksController.open(from: GuiButton?)
	if screen then
		screen.from = from
		PacksScreen.show(screen)
	end
end

-- Tells `changed` how many packs wait, now and at every change; nil until the server has said.
function PacksController.followCount(changed: (packs: number?) -> ())
	table.insert(followers, changed)
	changed(packs)
end

function PacksController.build(playerGui: Instance, with: Client): PacksScreen.Screen
	local s: PacksScreen.Screen
	s = PacksScreen.new(
		playerGui,
		PacksModel.oddsRows(PackOdds.tiers(Cards.all())),
		PacksModel.pity(),
		GuiService.ReducedMotionEnabled,
		{
			vend = vend,
			idle = idle,
			skipped = skipped,
			toVote = function()
				Sfx.play("MenuPress")
				PacksScreen.hide(s)
			end,
			cue = PacksController.cue,
			click = function()
				Sfx.play("MenuPress")
			end,
		}
	)
	screen, client = s, with
	s.gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if not s.gui.Enabled then
			closed(s)
		end
	end)
	return s
end

function PacksController.start()
	if screen then
		return
	end
	local send: () -> () = function() end
	local s = PacksController.build(Players.LocalPlayer:WaitForChild("PlayerGui"), {
		send = function()
			send()
		end,
		eachFrame = function(on)
			if on then
				RunService:BindToRenderStep(EVERY_FRAME, Enum.RenderPriority.Camera.Value + 10, PacksController.frame)
			else
				RunService:UnbindFromRenderStep(EVERY_FRAME)
			end
		end,
	})
	GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(function()
		PacksScreen.setReducedMotion(s, GuiService.ReducedMotionEnabled)
	end)

	-- Remotes waits for the server's folder, so connect once the screen is up.
	task.spawn(function()
		local Remotes = require(ReplicatedStorage.Shared.Remotes)
		send = function()
			Remotes.OpenPack:FireServer()
		end
		Remotes.PackState.OnClientEvent:Connect(PacksController.onPackState)
		Remotes.PackResult.OnClientEvent:Connect(PacksController.onPackResult)
	end)
end

return PacksController
