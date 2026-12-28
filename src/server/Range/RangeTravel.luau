--!strict
-- The Practice Range's teleports on a live server (#24), used by both sides: RangeEntryService (main place, to the
-- range) and RangeService (range place, back). Wiring only; the retry rules are RangeTeleport's (spec).
--   go      teleports one player, marks them busy so a repeat request is dropped, and tries again on a late
--           TeleportInitFailed (capped). Busy ends when the player leaves, when the teleport gives up, or
--           BUSY_SECONDS after Roblox accepted it, so one it never reports on can't lock the player out. `wanted`
--           (optional) is checked before every try and before telling the client "Failed": once it says no (the player
--           pressed PLAY while a retry waited), the trip is dropped without a word, so it never pulls them out of a
--           match.
--   tell    RangeTeleportFailed to that player (a refusal, or "Failed" after the retries).
-- Checked by hand: Studio can't teleport an unpublished file.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local RangeTeleport = require(script.Parent.RangeTeleport)

local RangeTravel = {}

local BUSY_SECONDS = 30

local busyUntil: { [Player]: number } = {}
local lateUsed: { [Player]: number } = {}
local wantedBy: { [Player]: (() -> boolean)? } = {}
local started = false

local deps: RangeTeleport.Deps = {
	teleport = function(placeId: number, players: { Player }, options: TeleportOptions?)
		TeleportService:TeleportAsync(placeId, players, options)
	end,
	wait = function(seconds: number)
		task.wait(seconds)
	end,
}

function RangeTravel.tell(player: Player, reason: Types.RangeTeleportRefusal)
	if player.Parent ~= nil then
		local payload: Types.RangeTeleportFailedPayload = { reason = reason }
		Remotes.RangeTeleportFailed:FireClient(player, payload)
	end
end

-- Whether a teleport for this player is on its way.
function RangeTravel.busy(player: Player): boolean
	local untilAt = busyUntil[player]
	return untilAt ~= nil and os.clock() < untilAt
end

local function forget(player: Player)
	busyUntil[player], lateUsed[player], wantedBy[player] = nil, nil, nil
end

-- Whether `player` still wants the trip: still here, and `go`'s `wanted` (if any) agrees.
local function stillWanted(player: Player): boolean
	local wanted = wantedBy[player]
	return player.Parent ~= nil and (wanted == nil or wanted())
end

local function giveUp(player: Player)
	local tell = stillWanted(player)
	forget(player)
	if tell then
		RangeTravel.tell(player, "Failed")
	end
end

local function send(player: Player, placeId: number, options: TeleportOptions?)
	local result = RangeTeleport.send(deps, placeId, { player }, options, function(): boolean
		return stillWanted(player)
	end)
	if result == "Failed" then
		giveUp(player)
	elseif result == "Cancelled" then
		forget(player)
	elseif busyUntil[player] then
		busyUntil[player] = os.clock() + BUSY_SECONDS -- the tries before this one may have used up seconds of it
	end
end

-- Teleports `player` to `placeId` (with `options`, for a reserved server). `wanted`: see the header.
function RangeTravel.go(player: Player, placeId: number, options: TeleportOptions?, wanted: (() -> boolean)?)
	busyUntil[player] = os.clock() + BUSY_SECONDS
	lateUsed[player] = 0
	wantedBy[player] = wanted
	task.spawn(send, player, placeId, options)
end

function RangeTravel.start()
	if started then
		return
	end
	started = true
	TeleportService.TeleportInitFailed:Connect(
		function(
			player: Player,
			result: Enum.TeleportResult,
			message: string,
			placeId: number,
			options: TeleportOptions
		)
			if not RangeTravel.busy(player) then
				return -- not a range teleport (or one whose busy window ran out)
			end
			local used = lateUsed[player] or 0
			local delay = RangeTeleport.lateRetryDelay(result, used)
			warn(`[Range] teleport of {player.UserId} to {placeId} failed late: {result.Name} {message}`)
			if not delay then
				giveUp(player)
				return
			end
			lateUsed[player] = used + 1
			busyUntil[player] = os.clock() + delay + BUSY_SECONDS
			task.delay(delay, function()
				if busyUntil[player] ~= nil then
					send(player, placeId, options) -- Roblox's options: the same reserved server; send checks wanted
				end
			end)
		end
	)
	-- Deferred, so every other PlayerRemoving handler still sees `busy`: it tells DataRuntime a trip from a quit.
	Players.PlayerRemoving:Connect(function(player: Player)
		task.defer(forget, player)
	end)
end

return RangeTravel
