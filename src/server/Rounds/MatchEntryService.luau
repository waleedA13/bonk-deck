--!strict
-- The SetReady remote (#135): moves a player into the match when they press PLAY and out of it when they open the
-- main menu. The rules (rate limit, strict parse, repeats ignored) are MatchEntry's; this file is the wiring.
--   Join:  DraftService.enter (a fresh start, no leftover cards), then RoundService.enterMatch (spawns now in the
--          Intermission, else plays from the next round), then the funnel's Pressed PLAY (#331).
--   Leave: RoundService.leaveMatch (the leaving listeners hand the slot to a bot first, #22, then the character
--          goes), then the draft, the hands and combat forget the player, as they do on PlayerRemoving.
-- A refusal sends nothing back. Refusals other than repeats are counted per player and logged once on leave. The
-- client learns the result from the Player attribute `InMatch`. A valid request over the rate limit isn't lost: the
-- latest one is kept and applied once the player's window reopens (still at most RequestsPerSecond changes a
-- second), so a quick MENU, PLAY, MENU ends with the server where the client's menu is.
-- Rules spec: tests/unit/server/Rounds/MatchEntry.spec.luau. The wiring is checked in Studio.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local DataRuntime = require(script.Parent.Parent.Data.DataRuntime)
local DraftService = require(script.Parent.Parent.Draft.DraftService)
local HandService = require(script.Parent.Parent.Hands.HandService)
local MatchEntry = require(script.Parent.MatchEntry)
local RoundService = require(script.Parent.RoundService)

local MatchEntryService = {}

local limits: { [Player]: MatchEntry.Limit } = {}
local rejects: { [Player]: { malformed: number, limited: number } } = {}
local pending: { [Player]: boolean } = {} -- the latest rate-limited wish, applied when the window reopens
local started = false

local retry: (player: Player) -> ()

-- One SetReady request from `player`. `now` (seconds, for the rate limit) defaults to os.clock().
function MatchEntryService.request(
	player: Player,
	payload: unknown,
	now: number?
): (MatchEntry.Action, MatchEntry.Reject?)
	local limit = limits[player] or MatchEntry.newLimit()
	limits[player] = limit
	local t = now or os.clock()
	local action: MatchEntry.Action, reason: MatchEntry.Reject?, wish: boolean? =
		MatchEntry.request(limit, RoundService.entered(player.UserId), payload, t)
	if reason == "RateLimited" and wish ~= nil then
		local scheduled = pending[player] ~= nil
		pending[player] = wish
		if not scheduled then
			task.delay(math.max(MatchEntry.reopensAt(limit) - t, 0) + 0.05, retry, player)
		end
	elseif reason ~= "RateLimited" then
		pending[player] = nil -- a request that went through replaces any older wish
	end
	if action == "Join" then
		DraftService.enter(player.UserId)
		RoundService.enterMatch(player)
		DataRuntime.playPressed(player)
	elseif action == "Leave" then
		RoundService.leaveMatch(player)
		DraftService.forget(player.UserId)
		HandService.forget(player.UserId)
		CombatService.forget(player :: any, true) -- keeps the card weapon for this match (#162, #177)
	elseif reason == "BadPayload" or reason == "RateLimited" then
		-- counted apart: a bad payload is never an honest client, a burst over the limit can be
		local counts = rejects[player] or { malformed = 0, limited = 0 }
		rejects[player] = counts
		if reason == "BadPayload" then
			counts.malformed += 1
		else
			counts.limited += 1
		end
	end
	return action, reason
end

-- Rejected requests from `player` so far: bad payloads, and requests over the rate limit.
function MatchEntryService.rejects(player: Player): (number, number)
	local counts = rejects[player]
	return if counts then counts.malformed else 0, if counts then counts.limited else 0
end

retry = function(player: Player)
	local wish = pending[player]
	pending[player] = nil
	if wish ~= nil and player.Parent ~= nil then
		local payload: Types.SetReadyPayload = { ready = wish }
		MatchEntryService.request(player, payload)
	end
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
		local counts = rejects[player]
		if counts then
			print(`[MatchEntry] rejects id={player.UserId} malformed={counts.malformed} limited={counts.limited}`)
		end
		limits[player], rejects[player], pending[player] = nil, nil, nil
	end)
end

return MatchEntryService
