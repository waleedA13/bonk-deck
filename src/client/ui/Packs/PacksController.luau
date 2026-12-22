--!strict
-- Wires the pack screen (#111) to #107's remotes. Rules live in PacksModel (spec); PacksScreen draws; this file
-- only connects:
--   PackState  -> the unopened pack count, on the machine and on the menu button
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

local screen: PacksScreen.Screen? = nil
local send: () -> () = function() end
local request = 0 -- counts presses, so a late timeout can't end a newer one
local waiting = false

local function refuse(s: PacksScreen.Screen, reason: Types.PackRefusal)
	Sfx.play("Refused")
	PacksScreen.refuse(s, PacksModel.refusal(reason))
end

local function cue(rows: string, from: number, to: number, levelUp: boolean)
	for _, name in PacksSounds.between(rows, from, to, levelUp) do
		Sfx.play(name)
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
			refuse(s, "BadPayload")
		end
	end)
end

function PacksController.onPackState(payload: unknown)
	local packs = PacksModel.packs(payload)
	if screen and packs then
		PacksScreen.setPacks(screen, packs)
	end
end

function PacksController.onPackResult(payload: unknown)
	local result = PacksModel.result(payload)
	if screen == nil or result == nil then
		return
	end
	if result.packs then
		PacksScreen.setPacks(screen, result.packs)
	end
	if not waiting then
		return -- answered after the timeout: the cards are saved, only the show is skipped
	end
	waiting = false
	if result.ok and #result.cards > 0 then
		PacksScreen.reveal(screen, result.cards)
	else
		refuse(screen, result.reason or "BadPayload")
	end
end

-- The menu's PACKS button, or nil before start(); the menu places and sizes it.
function PacksController.menuButton(parent: Instance): TextButton?
	return if screen then PacksScreen.menuButton(screen, parent) else nil
end

-- For the Studio preview: where a press goes instead of the server.
function PacksController.setSender(new: () -> ())
	send = new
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
		{ vend = vend, cue = cue }
	)
	screen = s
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
