--!strict
-- Server-side analytics for the launch gates (#21), all from server state; nothing a client sends is read.
--   Onboarding funnel (new players only): the steps in FunnelSteps, shown in Creator Hub under Analytics > Funnels.
--   MatchesPerSession custom event: on leave, how many matches the player finished this session (0 is a bounce).
--   Brain Cells economy source: each match reward ("MatchReward"), its bonus for knockouts in a row ("StreakBonus",
--   #314) and each pack whose duplicates past the top card
--   level turned into Brain Cells ("PackDuplicate", #107), with the new balance.
--   PackOpened custom event (#107): 1 for each pack the server opened.
--   FirstKnockout, FirstCardPicked and FirstPackOpened custom events (#331): 1 each, once per new player in their first
--   session. Not funnel steps: FunnelSteps says why.
-- D1/D7 retention and first-play bounce come from Creator Hub's own retention and engagement dashboards; the
-- funnel shows where in the first session players leave.
-- Who calls what: DataRuntime calls playerAdded once a profile loads (new = first session of that profile) and
-- playerRemoving on leave; the match loop (#13) calls matchStarted, roundFinished and matchFinished through
-- DataRuntime; combat (#4) calls shotAccepted for a shot the server accepted and knockout for whoever landed one;
-- MatchEntryService calls playPressed; the draft and the hands call cardPicked; DataService reports Brain Cells.
-- Logging goes through injected functions (AnalyticsService in the game, which only logs in published places).
-- A logging error is warned about once per kind (funnel, custom, economy) and never reaches gameplay. Nothing runs per frame.
-- Spec: tests/unit/server/Data/Analytics.spec.luau

local FunnelSteps = require(script.Parent.FunnelSteps)

-- Where Brain Cells came from: the economy event's item SKU, so the dashboard splits the sources.
export type BrainCellSource = "MatchReward" | "StreakBonus" | "PackDuplicate"

export type Deps = {
	logStep: (player: Player, step: number, name: string) -> (),
	logCustom: (player: Player, eventName: string, value: number) -> (),
	logEconomy: (player: Player, amount: number, balance: number, source: BrainCellSource) -> (),
	isInGame: (player: Player) -> boolean,
	warn: ((message: string) -> ())?, -- defaults to the global warn (specs pass a recorder)
}

-- The kinds of logging, each warned about once when it fails.
type Kind = "funnel" | "custom" | "economy"

type FirstEvent = "FirstKnockout" | "FirstCardPicked" | "FirstPackOpened"

type PlayerState = {
	isNew: boolean, -- only new players walk the onboarding funnel
	progress: FunnelSteps.Progress,
	matchesStarted: number,
	matchesFinished: number,
	counted: { [FirstEvent]: boolean }, -- the once-only custom events already logged
}

local Analytics = {}
Analytics.__index = Analytics

export type Analytics = typeof(setmetatable(
	{} :: {
		_deps: Deps,
		_states: { [Player]: PlayerState },
		_warned: { [Kind]: boolean },
	},
	Analytics
))

function Analytics.new(deps: Deps): Analytics
	return setmetatable({ _deps = deps, _states = {}, _warned = {} }, Analytics)
end

local function safely(self: Analytics, kind: Kind, fn: () -> ())
	local ok, err = pcall(function(): nil
		fn()
		return nil
	end)
	if not ok and not self._warned[kind] then
		self._warned[kind] = true
		local message = `[Analytics] {kind} logging failed (further {kind} failures are not shown): {err}`
		local report = self._deps.warn
		if report then
			report(message)
		else
			warn(message)
		end
	end
end

local function reach(self: Analytics, player: Player, id: FunnelSteps.StepId)
	local state = self._states[player]
	if not state or not state.isNew then
		return
	end
	for _, entry in FunnelSteps.reach(state.progress, id) do
		if not self._deps.isInGame(player) then
			return
		end
		safely(self, "funnel", function()
			self._deps.logStep(player, entry.step, entry.name)
		end)
	end
end

-- Logs `event` the first time it happens to a new player.
local function countFirst(self: Analytics, player: Player, event: FirstEvent)
	local state = self._states[player]
	if not state or not state.isNew or state.counted[event] or not self._deps.isInGame(player) then
		return
	end
	state.counted[event] = true
	safely(self, "custom", function()
		self._deps.logCustom(player, event, 1)
	end)
end

-- A player's profile loaded. `isNew`: this is the profile's first session. A player already added is ignored.
function Analytics.playerAdded(self: Analytics, player: Player, isNew: boolean)
	if self._states[player] then
		return
	end
	self._states[player] =
		{ isNew = isNew, progress = FunnelSteps.new(), matchesStarted = 0, matchesFinished = 0, counted = {} }
	reach(self, player, "Joined")
end

-- Players.PlayerRemoving: logs MatchesPerSession and forgets the player.
function Analytics.playerRemoving(self: Analytics, player: Player)
	local state = self._states[player]
	if not state then
		return
	end
	self._states[player] = nil
	safely(self, "custom", function()
		self._deps.logCustom(player, "MatchesPerSession", state.matchesFinished)
	end)
end

-- The server accepted the player's PLAY (#331).
function Analytics.playPressed(self: Analytics, player: Player)
	reach(self, player, "PressedPlay")
end

-- A match started with these players in it. They pressed PLAY to be here, maybe before their save had loaded.
function Analytics.matchStarted(self: Analytics, players: { Player })
	for _, player in players do
		local state = self._states[player]
		if state and state.matchesStarted < 2 then
			state.matchesStarted += 1
			reach(self, player, "PressedPlay")
			reach(self, player, if state.matchesStarted == 1 then "FirstMatchStarted" else "SecondMatchStarted")
		end
	end
end

-- The server accepted a shot from this player (#4).
function Analytics.shotAccepted(self: Analytics, player: Player)
	reach(self, player, "FirstShot")
end

-- A round ended for these players (the ones who were in it, won or knocked out). matchStarted misses a player who
-- pressed PLAY mid-match, or whose save loaded later: their first match starts with the first round they were in (#331).
function Analytics.roundFinished(self: Analytics, players: { Player })
	for _, player in players do
		local state = self._states[player]
		if state and state.matchesStarted == 0 then
			self:matchStarted({ player })
		end
		reach(self, player, "FirstRoundFinished")
	end
end

-- The player picked a card in the draft themselves (never the timer's pick), or played one from the hand (#331).
function Analytics.cardPicked(self: Analytics, player: Player)
	countFirst(self, player, "FirstCardPicked")
end

-- The player knocked somebody out, a bot or another player, in any phase, as shots count (#331).
function Analytics.knockout(self: Analytics, player: Player)
	countFirst(self, player, "FirstKnockout")
end

-- A match ended for these players (the humans still in it). One who never played a round finished nothing.
function Analytics.matchFinished(self: Analytics, players: { Player })
	for _, player in players do
		local state = self._states[player]
		if state then
			state.matchesFinished += 1
			if state.matchesStarted > 0 then
				reach(self, player, "FirstMatchFinished")
			end
		end
	end
end

-- The player earned `amount` Brain Cells from `source` and now has `balance`. Nothing is logged for 0.
function Analytics.brainCellsEarned(
	self: Analytics,
	player: Player,
	amount: number,
	balance: number,
	source: BrainCellSource
)
	if amount <= 0 or not self._deps.isInGame(player) then
		return
	end
	safely(self, "economy", function()
		self._deps.logEconomy(player, amount, balance, source)
	end)
end

-- The server opened one of the player's packs (#107).
function Analytics.packOpened(self: Analytics, player: Player)
	if not self._deps.isInGame(player) then
		return
	end
	safely(self, "custom", function()
		self._deps.logCustom(player, "PackOpened", 1)
	end)
	countFirst(self, player, "FirstPackOpened")
end

-- How many players it holds state for, for specs to catch leaks.
function Analytics.trackedCount(self: Analytics): number
	local n = 0
	for _ in self._states do
		n += 1
	end
	return n
end

return Analytics
