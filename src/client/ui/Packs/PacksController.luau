--!strict
-- Wires the pack screen (#111) to #107's remotes. Rules live in PacksModel (spec); PacksScreen draws; this file
-- only connects:
--   PackState  -> the unopened pack count, on the machine and on the menu's PACKS tray
--   VEND press -> OpenPack (no arguments); one request at a time, the server rate limits and judges it
--   PackResult -> the reveal, or the refusal line

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cards = require(ReplicatedStorage.Shared.Cards)
local PackOdds = require(ReplicatedStorage.Shared.Cards.PackOdds)
local PacksModel = require(script.Parent.PacksModel)
local PacksScreen = require(script.Parent.PacksScreen)
local PacksSounds = require(script.Parent.PacksSounds)
local Sfx = require(script.Parent.Parent.Parent.sfx.Sfx)
local Types = require(ReplicatedStorage.Shared.Types)

local PacksController = {}

local ANSWER_TIMEOUT = 5 -- seconds; a lost answer must not lock the machine

-- The machine's hum, here because a SoundManifest entry plays once and this one loops. Creator Store, Roblox-licensed
-- (Pro Sound Effects, uploaded by ProSoundEffects): Transformer Hum 1 (SFX), 36 s; id checked 2026-12-22 (#181).
local HUM = "rbxassetid://9112889082"
local HUM_VOLUME = 2.5 -- the clip is very quiet; measured in game, this sits about 24 dB under the Goated hit

local screen: PacksScreen.Screen? = nil
local send: () -> () = function() end
local request = 0 -- counts presses, so a late timeout can't end a newer one
local waiting = false
local later: { { Types.PackCard } } = {} -- opened packs that answered too late to show at once
local packs: number? = nil -- the server's last count; nil before the first one
local followers: { (packs: number?) -> () } = {}
local hum: AudioPlayer? = nil
local humming = false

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
	send()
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

function PacksController.isOpen(): boolean
	return screen ~= nil and screen.gui.Enabled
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

function PacksController.start()
	if screen then
		return
	end
	local s = PacksScreen.new(
		Players.LocalPlayer:WaitForChild("PlayerGui"),
		PacksModel.oddsRows(PackOdds.tiers(Cards.all())),
		PacksModel.pity(),
		GuiService.ReducedMotionEnabled,
		{ vend = vend, idle = idle, skipped = skipped, cue = PacksController.cue }
	)
	screen = s
	GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(function()
		PacksScreen.setReducedMotion(s, GuiService.ReducedMotionEnabled)
	end)
	s.gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if not s.gui.Enabled then
			setHum(false) -- a closed screen sends no more cues
		end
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
