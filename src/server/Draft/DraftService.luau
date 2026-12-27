--!strict
-- The draft between rounds (#16). Listens to the round loop (RoundService.onPhase) and owns the only draft state:
-- each player's cards this match, kills this match (the last-place tie-break), the open draft and its hidden picks.
--   Draft: deals each participant private offers (DraftRules, Offers) and sends them to humans only. Last place
--     counts only players who were in the round that just ended, so a mid-round joiner gets a normal seat. Nobody
--     who joins during the draft is dealt. No Curse offers while there is no Leader, and none to the Leader.
--   A pick (PickCard, or `pick` for a bot) goes through DraftSession.pick; only the picker hears about it until the
--     close. Nothing goes into combat during the draft: combat publishes weapon stats as Player attributes that
--     every client can read, so an early build would show other players the picks.
--   Round: closes the draft, auto-picks unused picks, builds every changed hand into combat (CombatService.setBuild),
--     shows every pick to every human who hasn't had it, and puts the Curses picked this draft on the Leader for
--     that round (LeaderCurses.set), unless the Leader changed during the draft (then they fizzle). The round loop
--     runs this before anyone spawns, and nothing here yields, so the next character gets the new cards.
--   MatchEnd during a draft: closes it with no auto-picks, builds or reveal; the Intermission clears the cards.
--   Intermission: empties every build and the curse list.
-- Clients get DraftOffers, CardPicked and CurseState; each joining player gets the public cards and the curses.
-- The time is server time (workspace:GetServerTimeNow()), the same clock as the round loop's endsAt; there is no
-- grace after it. A refused pick gets no reply. Log lines for #26: pick, curse and winspread.
-- Bots (#22): they are dealt like anyone without a send; read `offersFor(id)`, call `pick(id, cardId)`, or leave
-- the auto-pick to take the first Upgrade offered. `adopt(fromId, toId)` hands a leaver's cards and Curses to a bot.
-- Spec: tests/unit/server/Draft/DraftService.spec.luau (with fakes through `use`); tests/integration/DraftRound.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cards = require(ReplicatedStorage.Shared.Cards)
local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local CardBuild = require(script.Parent.Parent.Cards.CardBuild)
local LeaderCurses = require(script.Parent.Parent.Cards.LeaderCurses)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local ShotRules = require(script.Parent.Parent.Combat.ShotRules)
local DataRuntime = require(script.Parent.Parent.Data.DataRuntime)
local MatchStats = require(script.Parent.Parent.Rounds.MatchStats)
local RoundService = require(script.Parent.Parent.Rounds.RoundService)
local DraftRules = require(script.Parent.DraftRules)
local DraftSession = require(script.Parent.DraftSession)
local Offers = require(script.Parent.Offers)

local DraftService = {}

export type Reject = DraftSession.Reject | "RateLimited" | "BadPayload"

-- Everything the service touches outside itself; specs pass fakes through `use`.
export type Deps = {
	rng: Random,
	clock: () -> number,
	pool: { CardTypes.Card },
	humans: () -> { number }, -- the UserIds of the players in the server
	sendOffers: (id: number, payload: Types.DraftOffersPayload) -> (),
	sendPicked: (to: number, payload: Types.CardPickedPayload) -> (),
	sendCurses: (to: number?, payload: Types.CurseStatePayload) -> (), -- nil: everyone
	setBuild: (id: number, build: CardBuild.Build, now: number) -> (),
	refreshHeld: (id: number, now: number) -> (),
	log: (line: string) -> (),
	-- #107: a human's card levels for their build (nil for bots, leavers and saves not loaded: every card at level 1)
	levelsOf: ((id: number) -> CardBuild.Levels?)?,
	-- #177: a new match started; combat drops every card weapon kept through MENU (players with no cards included)
	newMatch: (now: number) -> (),
	-- #105: hands replace the offers (HandRounds deals); the rest of the match reset stays here. nil: off
	handsOn: (() -> boolean)?,
	-- #331: a human picked a card themselves, for the analytics; never the timer's pick
	countPick: ((id: number) -> ())?,
}

type Hidden = { id: number, cardId: string, auto: boolean }

local function fire(remote: RemoteEvent, id: number, payload: any)
	local player = Players:GetPlayerByUserId(id)
	if player then
		remote:FireClient(player, payload)
	end
end

local deps: Deps = {
	rng = Random.new(),
	clock = function()
		return workspace:GetServerTimeNow()
	end,
	pool = table.freeze(DraftRules.starterPool(Cards.all())), -- #205: never a card that only packs give
	humans = function()
		local ids = {}
		for _, player in Players:GetPlayers() do
			table.insert(ids, player.UserId)
		end
		return ids
	end,
	sendOffers = function(id, payload)
		fire(Remotes.DraftOffers, id, payload)
	end,
	sendPicked = function(to, payload)
		fire(Remotes.CardPicked, to, payload)
	end,
	sendCurses = function(to, payload)
		if to then
			fire(Remotes.CurseState, to, payload)
		else
			Remotes.CurseState:FireAllClients(payload)
		end
	end,
	setBuild = CombatService.setBuild,
	refreshHeld = CombatService.refreshHeld,
	newMatch = CombatService.newMatch,
	log = function(line: string)
		print(line)
	end,
	levelsOf = function(id: number)
		local player = Players:GetPlayerByUserId(id)
		return if player then DataRuntime.cardLevels(player) else nil
	end,
	countPick = function(id: number)
		local player = Players:GetPlayerByUserId(id)
		if player then
			DataRuntime.cardPicked(player)
		end
	end,
	handsOn = function()
		return Config.Hands.Enabled
	end,
}

DraftService.Defaults = deps -- what a real match runs on, before any `use`; for the spec

local session: DraftSession.Session? = nil -- the last draft; closed once its round starts
local hidden: { Hidden } = {} -- picks in the open draft that not everyone has seen yet
local cards: { [number]: { CardTypes.Card } } = {} -- each player's picks this match, in order
local public: { [number]: number } = {} -- how many of cards[id] every client has seen
local kills: { [number]: number } = {} -- this match, counted only during rounds
local left: { [number]: boolean } = {} -- players who left; their cards stay until pruned (for adopt), never sent
local currentPhase: Types.RoundPhase = "Intermission"
local draftLeader: number? = nil -- the Leader when the open draft was dealt (who the Curse offers were against)
local roster: { [number]: boolean } = {} -- who started the last round
local limits: { [number]: ShotRules.Limit } = {}
local rejects: { [number]: number } = {}
local draftRound = 0
local lastPlace: number? = nil
local round2Leader: number? = nil
local started = false

local function isCurse(cardId: string): boolean
	local card = Cards.get(cardId)
	return card ~= nil and card.type == "Curse"
end

-- A seat's build from its picks at its card levels (#107). A bot that took a leaver's seat has no levels.
local function buildOf(id: number): CardBuild.Build
	return CardBuild.new(cards[id] or {}, if deps.levelsOf then deps.levelsOf(id) else nil)
end

local function isHuman(id: number): boolean
	return table.find(deps.humans(), id) ~= nil
end

-- Takes back a player's picks in the open draft (they leave or a bot takes the slot): never shown, never applied.
local function dropOpenPicks(id: number)
	if session then
		DraftSession.drop(session, id)
	end
	for i = #hidden, 1, -1 do
		if hidden[i].id == id then
			table.remove(hidden, i)
		end
	end
	local owned = cards[id]
	if owned then
		for i = #owned, (public[id] or 0) + 1, -1 do
			owned[i] = nil
		end
	end
end

-- Forgets anyone no longer in the match, at each phase change (not on leave, so #22's adopt can run first).
local function prune(participants: { number })
	for id in cards do
		if not table.find(participants, id) then
			dropOpenPicks(id)
			cards[id], public[id] = nil, nil
		end
	end
	for id in left do
		if not table.find(participants, id) then
			left[id] = nil
		end
	end
	if session then
		for id in session.seats do
			if not table.find(participants, id) then
				dropOpenPicks(id)
			end
		end
	end
end

-- A pick DraftSession accepted: store it and tell only the picker. Combat gets it at the close.
local function record(id: number, cardId: string, auto: boolean)
	local seat = (session :: DraftSession.Session).seats[id]
	local card = Cards.get(cardId) :: CardTypes.Card -- offers come from the catalog
	local owned = cards[id] or {}
	cards[id] = owned
	table.insert(owned, card)
	table.insert(hidden, { id = id, cardId = cardId, auto = auto })
	if not auto and isHuman(id) then
		deps.sendPicked(id, { playerId = id, cardId = cardId })
		if deps.countPick then
			deps.countPick(id)
		end
	end
	deps.log(
		`[Draft] pick round={draftRound} id={id} card={cardId} auto={auto} offers={table.concat(seat.offers, ",")} picks={seat.picks} lastPlace={id == lastPlace}`
	)
end

function DraftService.use(fakes: Deps)
	deps = fakes
end

function DraftService.open(snapshot: RoundService.Snapshot)
	LeaderCurses.clear()
	draftRound = snapshot.round
	draftLeader = snapshot.leader
	if snapshot.round == 2 then
		round2Leader = snapshot.leader
	end
	if deps.handsOn and deps.handsOn() then
		return -- no session: no offers, no picks and no auto-picks
	end
	local s = DraftSession.new(snapshot.endsAt)
	session = s
	table.clear(hidden)
	local inRound = {}
	for _, id in snapshot.participants do
		if roster[id] then
			table.insert(inRound, id)
		end
	end
	local standing: DraftRules.Standing =
		{ participants = inRound, wins = snapshot.wins, knockoutOrder = snapshot.knockoutOrder, kills = kills }
	lastPlace = DraftRules.lastPlace(standing, deps.rng)
	local humans = deps.humans()
	for _, id in snapshot.participants do
		local owned = {}
		local mine: { CardTypes.Card } = cards[id] or {}
		for _, card in mine do
			owned[card.id] = (owned[card.id] or 0) + 1
		end
		local offers = Offers.generate({
			pool = deps.pool,
			owned = owned,
			count = DraftRules.offerCount(standing, id),
			allowCurses = snapshot.leader ~= nil and id ~= snapshot.leader,
			weights = Config.Draft.RarityWeights,
			maxCurses = Config.Draft.MaxCursesPerOffer,
		}, deps.rng)
		local picks = DraftRules.pickCount(id, lastPlace, #offers)
		DraftSession.deal(s, id, offers, picks)
		if table.find(humans, id) then
			deps.sendOffers(id, { offers = offers, picks = picks, endsAt = snapshot.endsAt })
		end
	end
end

function DraftService.pick(id: number, cardId: string, now: number?): (boolean, Reject?)
	local t = now or deps.clock()
	local ok, reason = DraftSession.pick(session, id, cardId, t)
	if ok then
		record(id, cardId, false)
	end
	return ok, reason :: Reject?
end

local function refuse(id: number, reason: Reject?): (boolean, Reject?)
	rejects[id] = (rejects[id] or 0) + 1 -- counted, never warned per request
	return false, reason
end

-- The PickCard handler: limit, payload, then the pick. A refusal sends nothing back.
function DraftService.pickCard(player: Player, payload: unknown): (boolean, Reject?)
	local id = player.UserId
	local now = deps.clock()
	local limit = limits[id] or ShotRules.newLimit()
	limits[id] = limit
	if not ShotRules.allowRequest(limit, now, Config.Draft.PickRequestsPerSecond) then
		return refuse(id, "RateLimited")
	end
	local cardId = DraftSession.parsePick(payload)
	if cardId == nil then
		return refuse(id, "BadPayload")
	end
	local ok, reason = DraftService.pick(id, cardId, now)
	if not ok then
		return refuse(id, reason :: Reject?)
	end
	return true, nil
end

function DraftService.close(
	snapshot: RoundService.Snapshot,
	phase: Types.RoundPhase,
	roundStart: number,
	roundEnd: number,
	now: number
)
	local s = session
	if s == nil or not s.open then
		return
	end
	DraftSession.close(s)
	if phase ~= "Round" then
		-- the match ended during the draft: nothing more is shown or built, and the picks go with the match
		for id, owned in cards do
			for i = #owned, (public[id] or 0) + 1, -1 do
				owned[i] = nil
			end
		end
		table.clear(hidden)
		return
	end
	for id in s.seats do
		for _, cardId in DraftSession.autoPick(s, id, isCurse) do
			record(id, cardId, true)
		end
	end
	local changed: { [number]: boolean } = {}
	for _, p in hidden do
		changed[p.id] = true
		MatchStats.cardPicked(p.id)
	end
	for id in changed do
		deps.setBuild(id, buildOf(id), now) -- CardBuild skips Curses: those go on the Leader
	end
	local humans = deps.humans()
	local curses, curseIds = {}, {}
	for _, p in hidden do
		for _, to in humans do
			if p.auto or to ~= p.id then
				deps.sendPicked(to, { playerId = p.id, cardId = p.cardId })
			end
		end
		if isCurse(p.cardId) then
			table.insert(curses, Cards.get(p.cardId) :: CardTypes.Card)
			table.insert(curseIds, p.cardId)
		end
	end
	table.clear(hidden)
	for id, owned in cards do
		public[id] = #owned
	end
	if #curses > 0 then
		-- The Curses were offered against the Leader at the deal. If the Leader changed during the draft (they left
		-- and nobody took the slot), the Curses fizzle: the new Leader may have picked one of them. A bot that took
		-- the Leader's slot (adopt) is still the Leader they were cast against, so they land on it.
		local target = if snapshot.leader == draftLeader then snapshot.leader else nil
		if target then
			LeaderCurses.set(target, curses, roundStart, roundEnd)
		end
		deps.log(
			`[Draft] curse round={snapshot.round + 1} target={target or "none"} cards={table.concat(curseIds, ",")}`
		)
	end
end

-- A new match: no cards, kills or curses.
function DraftService.reset(now: number)
	for id, owned in cards do
		if #owned > 0 then
			deps.setBuild(id, CardBuild.new({}), now)
		end
	end
	table.clear(cards)
	table.clear(public)
	table.clear(kills)
	table.clear(roster)
	table.clear(left)
	table.clear(hidden)
	session, lastPlace, round2Leader, draftLeader = nil, nil, nil, nil
	LeaderCurses.clear()
	deps.newMatch(now) -- #177: for everyone, not only the ids with cards above
end

-- The round loop's phase listener. Runs before anyone spawns for the phase and never yields.
function DraftService.phase(phase: Types.RoundPhase, snapshot: RoundService.Snapshot)
	local now = deps.clock()
	currentPhase = phase
	prune(snapshot.participants)
	if phase == "Draft" then
		DraftService.open(snapshot)
	elseif phase == "Intermission" then
		DraftService.reset(now)
	else
		local roundEnd = snapshot.endsAt
		DraftService.close(snapshot, phase, roundEnd - Config.Round.RoundSeconds, roundEnd, now)
		if phase == "Round" then
			table.clear(roster)
			for _, id in snapshot.participants do
				roster[id] = true
			end
		else
			local humans, bots = 0, 0
			for _, id in snapshot.participants do
				if isHuman(id) then
					humans += 1
				else
					bots += 1
				end
			end
			deps.log(
				`[Draft] winspread round2Leader={round2Leader or "none"} winner={snapshot.winner or "none"} rounds={snapshot.round} humans={humans} bots={bots}`
			)
		end
	end
end

-- The player's offers in the current draft (frozen), or nil without a seat. For bots (#22).
function DraftService.offersFor(id: number): { string }?
	return if session then DraftSession.offersOf(session, id) else nil
end

function DraftService.cardsOf(id: number): { CardTypes.Card }
	return cards[id] or {}
end

-- A player left: their open-draft seat and picks go, and their curses if they were the target. Their earlier cards
-- stay until the next phase change, so #22's adopt can still take them.
function DraftService.forget(id: number)
	dropOpenPicks(id)
	roster[id], limits[id] = nil, nil
	if cards[id] then
		left[id] = true
	end
	if rejects[id] then
		deps.log(`[Draft] rejects id={id} count={rejects[id]}`)
		rejects[id] = nil
	end
	LeaderCurses.forget(id)
end

-- #22: a bot takes a leaver's slot with their cards, kills and Curses (running ones, and the open draft's if the
-- leaver was its Leader). Picks in an open draft are not carried over; the bot is dealt from the next draft.
function DraftService.adopt(fromId: number, toId: number)
	dropOpenPicks(fromId)
	dropOpenPicks(toId)
	cards[toId], public[toId], kills[toId], roster[toId] = cards[fromId], public[fromId], kills[fromId], roster[fromId]
	cards[fromId], public[fromId], kills[fromId], roster[fromId] = nil, nil, nil, nil
	left[fromId], left[toId] = nil, nil
	deps.setBuild(toId, buildOf(toId), deps.clock())
	-- the slot keeps its round wins, so it stays the Leader: running curses and the draft's Curses follow it
	LeaderCurses.handOver(fromId, toId)
	if draftLeader == fromId then
		draftLeader = toId
	end
	-- clients dropped these cards with the leaver; show them again under the bot
	local moved = cards[toId] or {}
	for _, to in deps.humans() do
		for i = 1, public[toId] or 0 do
			deps.sendPicked(to, { playerId = toId, cardId = moved[i].id })
		end
	end
end

-- #135: a player pressed PLAY and joins the match. They start with no cards or kills, like a rejoin: one who went
-- back to the menu mid-match and whose slot no bot took doesn't get the old build back. Nothing is sent (clients
-- already hold every public card), and a running draft has no seat for them until the next one.
function DraftService.enter(id: number)
	dropOpenPicks(id)
	cards[id], public[id], kills[id], roster[id], left[id] = nil, nil, nil, nil, nil
end

-- A player joined: every card already public (never a pick still hidden in an open draft), and the curses.
function DraftService.join(id: number)
	cards[id], public[id], kills[id] = nil, nil, nil -- a rejoin starts fresh, like their wins
	for owner, owned in cards do
		if left[owner] then
			continue
		end
		for i = 1, public[owner] or 0 do
			deps.sendPicked(id, { playerId = owner, cardId = owned[i].id })
		end
	end
	deps.sendCurses(id, LeaderCurses.state(deps.clock()))
end

function DraftService.knockout(_victim: number, attacker: number?)
	if currentPhase ~= "Round" or attacker == nil then
		return -- lobby and draft-phase knockouts don't count toward last place
	end
	kills[attacker] = (kills[attacker] or 0) + 1
end

-- LeaderCurses changed: republish the old and new target's held weapon, then send everyone the whole state.
function DraftService.cursesChanged(previous: number?)
	local now = deps.clock()
	local state = LeaderCurses.state(now)
	if previous then
		deps.refreshHeld(previous, now)
	end
	if state.target and state.target ~= previous then
		deps.refreshHeld(state.target, now)
	end
	deps.sendCurses(nil, state)
end

function DraftService.start()
	if started then
		return
	end
	started = true
	RoundService.onPhase(DraftService.phase)
	CombatService.onKnockout(DraftService.knockout)
	LeaderCurses.onChanged(DraftService.cursesChanged)
	Remotes.PickCard.OnServerEvent:Connect(function(player: Player, payload: unknown)
		if player.Parent ~= nil then
			DraftService.pickCard(player, payload)
		end
	end)
	Players.PlayerAdded:Connect(function(player: Player)
		DraftService.join(player.UserId)
	end)
	for _, player in Players:GetPlayers() do
		DraftService.join(player.UserId)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		-- deferred, so a bot taking the slot (RoundService.onLeaving, #22) moves the cards and curses first,
		-- whatever order the PlayerRemoving handlers run in
		task.defer(DraftService.forget, player.UserId)
	end)
end

return DraftService
