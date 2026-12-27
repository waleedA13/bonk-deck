--!strict
-- The vote for the next map (#128). The round loop opens it when the awards end (#25, `open`); at the start
-- of the Intermission `loadNext` closes it, has MapService.loadForMatch load the winner and announces the map that
-- actually loaded (a winner taken out of storage meanwhile loses to the rotation's pick). Two maps from the
-- rotation (MapService.offer); most votes wins, a tie or no votes plays the rotation's pick, and the first match on
-- a server has no vote. With fewer than two maps no vote opens.
-- The server alone counts: a vote is a player's MapVote request, rate limited, parsed strictly, taken only while the
-- vote is open and only for one of the two maps, one live vote per player. Bots have no Player, so they never vote.
-- Rules: MapVote (pure). Spec: tests/integration/MapVote.spec.luau
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local ShotRules = require(script.Parent.Parent.Combat.ShotRules)
local MapService = require(script.Parent.MapService)
local MapVote = require(script.Parent.MapVote)

export type Reject = MapVote.Reject | "RateLimited" | "BadPayload"
export type Result = { id: string, byVote: boolean }

local MapVoteService = {}

local vote: MapVote.State? = nil
local choices: { Types.MapChosenPayload } = {}
local limits: { [number]: ShotRules.Limit } = {}
local rejects: { [number]: number } = {}
local result: Result? = nil
local started = false
local tallySentAt = -math.huge
local tallyQueued = false

local function refuse(id: number, reason: Reject?): (boolean, Reject?)
	rejects[id] = (rejects[id] or 0) + 1 -- counted, never warned per request
	return false, reason
end

-- Sends the counts to everyone, at most once every Config.MapVote.TallyEverySeconds: a change inside the wait is
-- sent once at its end, so players tapping back and forth don't send one event per tap to every client.
local function sendTally()
	if tallyQueued then
		return
	end
	local wait = tallySentAt + Config.MapVote.TallyEverySeconds - os.clock()
	local function send()
		tallyQueued = false
		local v = vote
		if v then
			tallySentAt = os.clock()
			Remotes.MapVoteTally:FireAllClients({ counts = MapVote.counts(v) })
		end
	end
	if wait <= 0 then
		send()
	else
		tallyQueued = true
		task.delay(wait, send)
	end
end

-- The open vote as clients see it, or nil when none is open.
function MapVoteService.openPayload(): Types.MapVoteOpenPayload?
	local v = vote
	if v == nil then
		return nil
	end
	return { choices = table.clone(choices), endsAt = v.endsAt, counts = MapVote.counts(v) }
end

-- Whether there are two maps to vote on. Opens nothing; `open` then offers the same two.
function MapVoteService.canOpen(): boolean
	return (MapService.offer()) ~= nil
end

-- Opens the vote until `endsAt` (the match end's own end, on the synced clock). False when there are fewer than
-- two maps. Opening again while it is open changes nothing.
function MapVoteService.open(endsAt: number): boolean
	if vote then
		return true
	end
	local offered, fallback = MapService.offer()
	if offered == nil or fallback == nil then
		return false
	end
	local ids: { string } = {}
	for _, choice in offered do
		table.insert(ids, choice.id)
	end
	vote = MapVote.new(ids, fallback, endsAt)
	choices = offered
	result = nil
	Remotes.MapVoteOpen:FireAllClients(MapVoteService.openPayload())
	return true
end

-- The MapVote handler: limit, payload, then the vote. `id` is the voter's UserId. A refusal sends nothing back.
function MapVoteService.vote(id: number, payload: unknown, now: number?): (boolean, Reject?)
	local t = now or workspace:GetServerTimeNow()
	local limit = limits[id] or ShotRules.newLimit()
	limits[id] = limit
	if not ShotRules.allowRequest(limit, t, Config.MapVote.RequestsPerSecond) then
		return refuse(id, "RateLimited")
	end
	local mapId = MapVote.parse(payload)
	if mapId == nil then
		return refuse(id, "BadPayload")
	end
	local v = vote
	if v == nil then
		return refuse(id, "Closed")
	end
	local ok, reason, changed = MapVote.cast(v, id, mapId, t)
	if not ok then
		return refuse(id, reason :: Reject?)
	end
	if changed then
		sendTally()
	end
	return true, nil
end

-- Closes the vote (if one is open) and loads the next match's map: the vote's winner, or the rotation's pick when
-- there was no vote, a tie or no votes. Announces the map that loaded with MapVoteResult. Returns true if a
-- different map went in. A map that fails to load keeps the one in play (MapService warns).
function MapVoteService.loadNext(): boolean
	local v = vote
	vote = nil
	local winner: string?, byVote = nil, false
	if v then
		winner, byVote = MapVote.close(v)
	end
	local ok, changed = pcall(MapService.loadForMatch, winner)
	if not ok then
		warn(`[MapVote] loading the next map failed: {changed}`)
		changed = false
	end
	local playing = MapService.current()
	if v and playing then
		local voted = byVote and playing == winner
		result = { id = playing, byVote = voted }
		Remotes.MapVoteResult:FireAllClients({ id = playing, byVote = voted, counts = MapVote.counts(v) })
	end
	return changed
end

-- The last vote's result, or nil before the first one closes (and after the next one opens).
function MapVoteService.lastResult(): Result?
	return result
end

-- A player left: their vote no longer counts, and their limit goes with them.
function MapVoteService.leave(id: number)
	limits[id] = nil
	if rejects[id] then
		print(`[MapVote] rejects id={id} count={rejects[id]}`) -- once per leaver, never per request
		rejects[id] = nil
	end
	local v = vote
	if v and MapVote.withdraw(v, id) then
		sendTally()
	end
end

-- Specs only: forgets the vote, the limits and the last result.
function MapVoteService.reset()
	vote = nil
	choices = {}
	result = nil
	tallySentAt = -math.huge
	table.clear(limits)
	table.clear(rejects)
end

function MapVoteService.start()
	if started then
		return
	end
	started = true
	Remotes.MapVote.OnServerEvent:Connect(function(player: Player, payload: unknown)
		if player.Parent ~= nil then
			MapVoteService.vote(player.UserId, payload)
		end
	end)
	Players.PlayerAdded:Connect(function(player: Player)
		local open = MapVoteService.openPayload()
		if open then
			Remotes.MapVoteOpen:FireClient(player, open)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		MapVoteService.leave(player.UserId)
	end)
end

return MapVoteService
