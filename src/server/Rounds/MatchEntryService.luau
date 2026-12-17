--!strict
-- The SetReady remote (#135): moves a player into the match when they press PLAY and out of it when they open the
-- main menu. The rules (rate limit, strict parse, repeats ignored) are MatchEntry's; this file is the wiring.
--   Join:  DraftService.enter (a fresh start, no leftover cards), then RoundService.enterMatch (spawns now in the
--          Intermission, else plays from the next round).
--   Leave: RoundService.leaveMatch (the leaving listeners hand the slot to a bot first, #22, then the character
--          goes), then the draft and combat forget the player, as they do on PlayerRemoving.
-- A refusal sends nothing back. Refusals other than repeats are counted per player and logged once on leave. The
-- client learns the result from the Player attribute `InMatch`.
-- Rules spec: tests/unit/server/Rounds/MatchEntry.spec.luau. The wiring is checked in Studio.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local DraftService = require(script.Parent.Parent.Draft.DraftService)
local MatchEntry = require(script.Parent.MatchEntry)
local RoundService = require(script.Parent.RoundService)

local MatchEntryService = {}

local limits: { [Player]: MatchEntry.Limit } = {}
local rejects: { [Player]: number } = {}
local started = false

-- One SetReady request from `player`. `now` (seconds, for the rate limit) defaults to os.clock().
function MatchEntryService.request(
	player: Player,
	payload: unknown,
	now: number?
): (MatchEntry.Action, MatchEntry.Reject?)
	local limit = limits[player] or MatchEntry.newLimit()
	limits[player] = limit
	local action: MatchEntry.Action, reason: MatchEntry.Reject? =
		MatchEntry.request(limit, RoundService.inMatch(player.UserId), payload, now or os.clock())
	if action == "Join" then
		DraftService.enter(player.UserId)
		RoundService.enterMatch(player)
	elseif action == "Leave" then
		RoundService.leaveMatch(player)
		DraftService.forget(player.UserId)
		CombatService.forget(player :: any)
	elseif reason ~= nil and reason ~= "Repeat" then
		rejects[player] = (rejects[player] or 0) + 1
	end
	return action, reason
end

function MatchEntryService.start()
	if started then
		return
	end
	started = true
	Remotes.SetReady.OnServerEvent:Connect(function(player: Player, payload: unknown)
		if player.Parent ~= nil then -- arrived after the player left: nothing to move
			MatchEntryService.request(player, payload)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		local count = rejects[player]
		if count then
			print(`[MatchEntry] rejects id={player.UserId} count={count}`)
		end
		limits[player], rejects[player] = nil, nil
	end)
end

return MatchEntryService
