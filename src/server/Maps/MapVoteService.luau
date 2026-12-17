--!strict
-- The map vote on the match end screen (#128). The round loop opens it when MatchEnd starts (`open`) and ends it
-- when the next Intermission starts (`close`), before MapService loads the next map. In between:
--   - MapService.offer gives two choices, the rotation's pick first. Fewer than two maps: no vote at all.
--   - `MapVoteOpen` goes to every client, and to anyone who joins while the vote runs.
--   - `MapVote` from a client is rate limited, then counted by MapVote (only an offered id, one live vote each).
--     Bots have no Player, so they never vote. A leaver's vote stops counting.
--   - `MapVoteTally` goes out at most every Config.MapVote.TallySeconds while the count changes.
--   - Config.MapVote.ResultSeconds before the screen ends the vote closes: the winner (a tie or no votes keeps the
--     rotation's pick) goes to MapService.choose and out in `MapVoteResult`. It loads at the next Intermission and
--     `MapChosen` announces it then, as for every map.
-- Rules: MapVote (spec tests/unit/server/Maps/MapVote.spec.luau). Flow: tests/integration/MapVote.spec.luau.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local ShotRules = require(script.Parent.Parent.Combat.ShotRules)
local MapService = require(script.Parent.MapService)
local MapVote = require(script.Parent.MapVote)

local MapVoteService = {}

export type Snapshot = {
	open: boolean,
	choices: { string },
	counts: { number },
	closesAt: number,
	winner: string?, -- set once the vote closed
}

local vote: MapVote.State? = nil
local choices: { Types.MapChosenPayload } = {}
local closesAt = 0
local winner: string? = nil
local dirty = false
local nextTallyAt = 0
local limits: { [number]: ShotRules.Limit } = {}
local started = false

local function openPayload(state: MapVote.State): Types.MapVoteOpenPayload
	return { choices = table.clone(choices), closesAt = closesAt, counts = MapVote.counts(state) }
end

local function sendTally(state: MapVote.State, t: number)
	dirty = false
	nextTallyAt = t + Config.MapVote.TallySeconds
	local payload: Types.MapVoteTallyPayload = { counts = MapVote.counts(state) }
	Remotes.MapVoteTally:FireAllClients(payload)
end

local function finish(state: MapVote.State)
	MapVote.close(state)
	local id = MapVote.winner(state)
	winner = id
	MapService.choose(id)
	local payload: Types.MapVoteResultPayload = { winner = id, counts = MapVote.counts(state) }
	Remotes.MapVoteResult:FireAllClients(payload)
end

-- MatchEnd started at `t` and ends at `endsAt` (both server time). Opens a vote if two or more maps are on offer.
function MapVoteService.open(endsAt: number, t: number)
	MapVoteService.close()
	local offered = MapService.offer()
	if offered == nil then
		return
	end
	local ids: { string } = {}
	for _, choice in offered do
		table.insert(ids, choice.id)
	end
	local state = MapVote.new(ids)
	vote = state
	choices = offered
	closesAt = math.max(t, endsAt - Config.MapVote.ResultSeconds)
	winner = nil
	dirty = false
	nextTallyAt = t
	Remotes.MapVoteOpen:FireAllClients(openPayload(state))
end

-- Every round loop step: closes the vote at `closesAt`, sends the tally when it changed.
function MapVoteService.step(t: number)
	local state = vote
	if state == nil or not MapVote.isOpen(state) then
		return
	end
	if t >= closesAt then
		finish(state)
	elseif dirty and t >= nextTallyAt then
		sendTally(state, t)
	end
end

-- The next Intermission is starting: a vote still open ends now (so its winner loads), and the vote is cleared.
function MapVoteService.close()
	local state = vote
	if state and MapVote.isOpen(state) then
		finish(state)
	end
	vote = nil
	choices = {}
	winner = nil
	dirty = false
end

-- Counts `choice` as `voter`'s vote (after the rate limit; specs call it directly). Returns true if the count
-- changed.
function MapVoteService.cast(voter: number, choice: unknown): boolean
	local state = vote
	if state == nil or not MapVote.cast(state, voter, choice) then
		return false
	end
	dirty = true
	return true
end

-- The MapVote handler: the rate limit first, then the vote. `now` is os.clock().
function MapVoteService.handle(player: Player, choice: unknown, now: number): boolean
	local limit = limits[player.UserId] or ShotRules.newLimit()
	limits[player.UserId] = limit
	if not ShotRules.allowRequest(limit, now, Config.MapVote.RequestsPerSecond) then
		return false
	end
	return MapVoteService.cast(player.UserId, choice)
end

-- A player left: their vote stops counting and their rate limit is dropped.
function MapVoteService.forget(voter: number)
	limits[voter] = nil
	local state = vote
	if state and MapVote.isOpen(state) and MapVote.withdraw(state, voter) then
		dirty = true
	end
end

-- Sends a vote in progress (or its result, during the result seconds) to one player who just joined.
function MapVoteService.sendTo(player: Player)
	local state = vote
	if state == nil then
		return
	end
	Remotes.MapVoteOpen:FireClient(player, openPayload(state))
	if winner then
		local payload: Types.MapVoteResultPayload = { winner = winner, counts = MapVote.counts(state) }
		Remotes.MapVoteResult:FireClient(player, payload)
	end
end

function MapVoteService.snapshot(): Snapshot?
	local state = vote
	if state == nil then
		return nil
	end
	return {
		open = MapVote.isOpen(state),
		choices = MapVote.choices(state),
		counts = MapVote.counts(state),
		closesAt = closesAt,
		winner = winner,
	}
end

-- How many players have a rate limit kept, for specs to catch leaks.
function MapVoteService.trackedCount(): number
	local n = 0
	for _ in limits do
		n += 1
	end
	return n
end

function MapVoteService.start()
	if started then
		return
	end
	started = true
	Remotes.MapVote.OnServerEvent:Connect(function(player: Player, choice: unknown)
		MapVoteService.handle(player, choice, os.clock())
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		MapVoteService.forget(player.UserId)
	end)
end

return MapVoteService
