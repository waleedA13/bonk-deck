--!strict
-- The main place's side of the Practice Range (#24): the OpenPracticeRange remote (the main menu's Practice Range
-- card). Rules first (RangeRules.open: rate limit, empty payload, no teleport on its way, the range place made, the
-- player in the menu), then a teleport alone to a new reserved range server (a fresh GUID per trip, never sent to a
-- client), so nobody else is in the player's range. NotReady and InMatch are told to the client
-- (RangeTeleportFailed) so the menu opens again; anything else is dropped without a word and counted. A
-- player who presses PLAY while a retry waits keeps their match: the retries and the "Failed" answer are dropped.
-- Nothing travels in teleport data: the range grants nothing, and the range server reads the player's own save.
-- LeavePracticeRange is the range place's; here it is dropped (a listener, so stray requests don't queue).
-- Rules spec: tests/unit/server/Range/RangeRules.spec.luau. The wiring is checked by hand.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local RoundService = require(script.Parent.Parent.Rounds.RoundService)
local RangeConfig = require(script.Parent.RangeConfig)
local RangeRules = require(script.Parent.RangeRules)
local RangeTravel = require(script.Parent.RangeTravel)

local RangeEntryService = {}

local limits: { [Player]: RangeRules.Limit } = {}
local dropped: { [Player]: number } = {}
local started = false

-- One OpenPracticeRange request from `player`. Returns why it was refused, or nil when the teleport started. `now`
-- (seconds, for the rate limit) defaults to os.clock().
function RangeEntryService.request(player: Player, payload: unknown, now: number?): RangeRules.Refusal?
	local limit = limits[player] or RangeRules.newLimit()
	limits[player] = limit
	local places = RangeRules.placesFor(RangeConfig.Places, game.GameId)
	local reason: RangeRules.Refusal? = RangeRules.open(limit, payload, {
		rangePlaceId = places.Range,
		entered = RoundService.entered(player.UserId),
		busy = RangeTravel.busy(player),
	}, now or os.clock())
	if reason then
		local answer: Types.RangeTeleportRefusal? = RangeRules.clientReason(reason)
		if answer then
			RangeTravel.tell(player, answer)
		else
			dropped[player] = (dropped[player] or 0) + 1
		end
		return reason
	end
	local options = Instance.new("TeleportOptions")
	options.ReservedServerId = HttpService:GenerateGUID(false)
	RangeTravel.go(player, places.Range, options, function(): boolean
		return not RoundService.entered(player.UserId) -- pressed PLAY while a retry waited: stay in the match
	end)
	return nil
end

function RangeEntryService.start()
	if started then
		return
	end
	started = true
	workspace:SetAttribute(RangeConfig.StudioFlag, false) -- not the range: the client's range code stays off
	RangeTravel.start()
	Remotes.OpenPracticeRange.OnServerEvent:Connect(function(player: Player, payload: unknown)
		if player.Parent ~= nil then
			RangeEntryService.request(player, payload)
		end
	end)
	Remotes.LeavePracticeRange.OnServerEvent:Connect(function() end)
	Players.PlayerRemoving:Connect(function(player: Player)
		local count = dropped[player]
		if count then
			print(`[Range] dropped OpenPracticeRange requests id={player.UserId} count={count}`)
		end
		limits[player], dropped[player] = nil, nil
	end)
end

return RangeEntryService
