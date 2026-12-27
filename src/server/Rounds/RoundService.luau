--!strict
-- The round and match loop on the server (#13). Owns the phase (RoundFlow), the match score and the Leader
-- (MatchRules), the Brainrot Storm and the kill floor (StormRules), who spawns where, and when anyone respawns.
--   Intermission: everyone runs around the map and can pick a weapon (CombatService picks open). It waits for
--     Config.Match.MinPlayers, then counts down. A knockout here respawns after Round.IntermissionRespawnSeconds.
--   Round: everyone in the match respawns on their own `Spawn` pad (shuffled each round). A knocked-out player stays
--     out until the next round. Last standing wins; see MatchRules for no-winner rounds. The storm circle stays
--     full until StormStartSeconds, then shrinks round a `StormCenter` point picked for the round; outside it hurts.
--     Once no player is standing, only bots, the clock skips to its last Round.BotsOnlySeconds, storm included (#332).
--   Draft: the draft (#16) runs between rounds. MatchEnd: the awards (#25), then the vote for the next map (#128; none
--   with fewer than two maps), then a new Intermission, which loads the winning map.
-- Anyone reaching the `KillFloor` is knocked out in every phase. A storm or kill-floor knockout fires `Knockout`
-- with no attacker (combat fires the ones a weapon causes).
-- Clients get `RoundState`, `StormUpdate` and `LeaderChanged`, and each joining player gets the current ones. Also
-- published as attributes: on workspace `RoundPhase`, `Round`, `PhaseEndsAt`, `Leader` (0 for nobody); on each
-- Player `RoundWins` and `InRound` (still standing in this round, for the spectator camera, #19).
-- The server spawns every character itself (Players.CharacterAutoLoads off), so nobody spawns mid-round.
-- Participants are CombatantIds. A player who joins the server sits in the main menu, out of the match, until they
-- press PLAY (#135, `enterMatch`, from MatchEntryService); opening the menu again takes them out like a leaver
-- (`leaveMatch`). A PLAY while the match is full (Config.Match.MaxPlayers) waits for a seat: one that frees, or a
-- fill bot the seat maker (BotService) removes at the next phase start. Bots (#22) and Studio checks join with
-- `addParticipant` and their own respawn function. Other systems listen with `onPhase` (the draft, #16; bots, #22)
-- and read `snapshot` (wins, the Leader, who was knocked out first this round, for #16's offers and last place).
-- #21: matchStarted when round 1 starts, roundFinished after each round, matchFinished at MatchEnd.
-- #25: MatchStats counts what everyone does in the match; at MatchEnd each player gets it with their own reward
-- (`MatchSummary`), after the RoundState. It says when the awards end (`awardsEndAt`): the vote opens then.
-- #177: no weapon pick before a match any more: everyone spawns with the starter pistol, and weapon cards from the
-- draft give the others (DraftService -> CombatService.setBuild). The draft's reset at a new match takes them away.
-- #98: each match's Intermission starts by loading the next map (MapService), before anyone respawns, and the loop
-- only uses the loaded map's `Spawn`, `StormCenter` and `KillFloor` parts.
-- #136: outside a round a respawn takes the pad with the most room (SpawnRules); each player's new character gets
-- `SpawnFacing` (the pad's look vector), which the client turns its first-person camera to.
-- #182: players spawn through SkinService.spawn, in the skin they picked (a pick shows from the next spawn).
-- Rules: MatchRules, StormRules, RoundFlow, SpawnRules, RoundReport (specs in tests/unit/server/Rounds/). The
-- wiring is checked in Studio.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local DeviceHits = require(script.Parent.Parent.Combat.DeviceHits)
local DodgeCount = require(script.Parent.Parent.Combat.DodgeCount)
local DataRuntime = require(script.Parent.Parent.Data.DataRuntime)
local MapService = require(script.Parent.Parent.Maps.MapService)
local MapVoteService = require(script.Parent.Parent.Maps.MapVoteService)
local MatchRules = require(script.Parent.MatchRules)
local MatchStats = require(script.Parent.MatchStats)
local SkinService = require(script.Parent.Parent.Skins.SkinService)
local RoundFlow = require(script.Parent.RoundFlow)
local RoundReport = require(script.Parent.RoundReport)
local SpawnRules = require(script.Parent.SpawnRules)
local StormRules = require(script.Parent.StormRules)

-- How a participant comes back to life: spawn at `at` and return the new character (nil if it couldn't).
-- May yield.
export type Respawn = (at: CFrame) -> Model?
-- #135: frees one seat for a player waiting to enter a full match (removes a bot); false if none can go.
export type SeatMaker = (phase: Types.RoundPhase) -> boolean

type Participant = {
	id: number,
	name: string, -- for the match summary (#25)
	player: Player?,
	respawn: Respawn,
	character: Model?,
	died: RBXScriptConnection?,
	respawning: boolean,
	-- Where the latest spawn request wants this participant. A spawn still loading when a newer request comes in
	-- (a lobby respawn when round 1 starts) moves the character here once it loads, so the round's pad wins.
	spawnTarget: CFrame?,
	-- The body held still while the map changed under it (#98): the kill floor ignores it until a new one spawns.
	held: Model?,
}

export type Snapshot = {
	phase: Types.RoundPhase,
	endsAt: number, -- server time this phase ends; 0 while the Intermission waits for players
	round: number, -- rounds played so far in this match
	-- In a Draft, the winner of the round that just ended; in MatchEnd, the match winner. nil: nobody won.
	winner: number?,
	wins: { [number]: number },
	leader: number?,
	knockoutOrder: { number }, -- this round's knockouts, first first
	participants: { number },
}

export type PhaseListener = (phase: Types.RoundPhase, snapshot: Snapshot) -> ()
export type LeavingListener = (id: number) -> ()

local ROOT_ABOVE_PAD = 3 -- studs from a pad's top to a standing character's root
local KNOCKOUT_BEAT = 1 -- seconds the last player out sees their knockout before the clock skips (#332)

local RoundService = {}

local participants: { [number]: Participant } = {}
local phase: Types.RoundPhase = "Intermission"
local phaseEndsAt = 0
local waiting = true
local match = MatchRules.newMatch()
local matchId: string? = nil
local summary: Types.MatchSummaryPayload? = nil -- the match that just ended (#25), during MatchEnd only
local voteOpensAt: number? = nil -- #25: when this MatchEnd's awards make way for the map vote; nil: no vote, or it opened
local roundStartedAt = 0
-- #332: when only bots were left in this round, and how many seconds its clock then skipped.
local botsOnlySince: number? = nil
local skippedSeconds = 0
local alive: { [number]: boolean } = {}
-- #205: how many round wins each participant is behind the Leader, as this round started (Underdog Arc): 0 for the
-- Leader and anyone tied with them. Empty outside a round.
local behind: { [number]: number? } = {}
local roster: { [number]: boolean } = {} -- who started this round (late joiners wait for the next one)
-- The kill floor's top, read when each phase starts (not every frame). Cafeteria Clash has one slab under the
-- whole map, so one height is enough; a map with kill floors at different heights needs a per-part test.
local killFloorY: number? = nil
local knockoutOrder: { number } = {}
-- #136: this round's knockouts with their causes, printed when it ends (RoundReport), and the cause marked for a
-- death waiting for its Died event (weapon from CombatService.onKnockout, storm or kill floor from knockOutByMap).
local knockouts: { RoundReport.Knockout } = {}
local markedCause: { [number]: RoundReport.Cause } = {}
local stormCentre = Vector3.zero
local nextStormTick = 0
local lastWinner: number? = nil
local leader: number? = nil
local listeners: { PhaseListener } = {}
local leavingListeners: { LeavingListener } = {}
local rng = Random.new()
local started = false
local queue: { Player } = {} -- #135: pressed PLAY while the match was full, first come first seated
local admitting = false
local seatMaker: SeatMaker? = nil
local loading: { [Player]: boolean } = {} -- a LoadCharacterAsync is running for this player

local function now(): number
	return workspace:GetServerTimeNow()
end

local function count(): number
	local n = 0
	for _ in participants do
		n += 1
	end
	return n
end

local function queuedAt(id: number): number?
	for i, player in queue do
		if player.UserId == id then
			return i
		end
	end
	return nil
end

local function ids(): { number }
	local list = {}
	for id in participants do
		table.insert(list, id)
	end
	table.sort(list)
	return list
end

local function aliveIds(): { number }
	local list = {}
	for id in alive do
		table.insert(list, id)
	end
	table.sort(list)
	return list
end

local function aliveCount(): number
	local n = 0
	for _ in alive do
		n += 1
	end
	return n
end

-- The humans in the match (DataRuntime takes Players).
local function humans(only: { [number]: boolean }?): { Player }
	local list = {}
	for id, p in participants do
		if p.player and (only == nil or only[id]) then
			table.insert(list, p.player)
		end
	end
	return list
end

-- The phase alone, for code that runs every frame: `snapshot` builds a new set of tables (#170).
function RoundService.phase(): Types.RoundPhase
	return phase
end

function RoundService.snapshot(): Snapshot
	return {
		phase = phase,
		endsAt = if phase == "Intermission" and waiting then 0 else phaseEndsAt,
		round = match.round,
		winner = if phase == "Draft" or phase == "MatchEnd" then lastWinner else nil,
		wins = table.clone(match.wins),
		leader = leader,
		knockoutOrder = table.clone(knockoutOrder),
		participants = ids(),
	}
end

-- `callback(phase, snapshot)` runs each time a phase starts (the draft, #16, on "Draft"), BEFORE anyone spawns
-- for that phase: whatever a listener does before its first yield (applying the cards picked at the draft close)
-- is in place when combat reads a new character's max health and shield. Returns a function that stops it.
function RoundService.onPhase(callback: PhaseListener): () -> ()
	table.insert(listeners, callback)
	return function()
		local i = table.find(listeners, callback)
		if i then
			table.remove(listeners, i)
		end
	end
end

local function roundStatePayload(): Types.RoundStatePayload
	local round = if phase == "Intermission" then 1 elseif phase == "Round" then match.round + 1 else match.round
	return {
		phase = phase,
		round = math.max(round, 1),
		endsAt = if waiting then 0 else phaseEndsAt,
		waiting = if phase == "Intermission" then waiting else nil,
		winner = if phase == "Draft" or phase == "MatchEnd" then lastWinner else nil,
	}
end

local function stormPayload(t: number): Types.StormUpdatePayload
	return { centre = stormCentre, radius = StormRules.radiusAt(t - roundStartedAt) }
end

local function publishRoundState()
	local payload = roundStatePayload()
	workspace:SetAttribute("RoundPhase", payload.phase)
	workspace:SetAttribute("Round", payload.round)
	workspace:SetAttribute("PhaseEndsAt", payload.endsAt)
	Remotes.RoundState:FireAllClients(payload)
end

local function publishLeader()
	local current = MatchRules.leader(match)
	for id, p in participants do
		if p.player then
			p.player:SetAttribute("RoundWins", MatchRules.winsOf(match, id))
		end
	end
	if current ~= leader then
		leader = current
		workspace:SetAttribute("Leader", current or 0)
		local payload: Types.LeaderChangedPayload = { leader = current }
		Remotes.LeaderChanged:FireAllClients(payload)
	end
end

local function setInRound(id: number, value: boolean)
	local p = participants[id]
	if p and p.player then
		p.player:SetAttribute("InRound", value)
	end
end

-- The map's spawn pads, in SpawnIndex order (#6: six `Spawn` SpawnLocations).
local function spawnPads(): { BasePart }
	local pads: { BasePart } = {}
	for _, pad in CollectionService:GetTagged("Spawn") do
		if pad:IsA("BasePart") and pad:IsDescendantOf(workspace) and MapService.contains(pad) then
			table.insert(pads, pad)
		end
	end
	table.sort(pads, function(a, b)
		return (tonumber(a:GetAttribute("SpawnIndex")) or 0) < (tonumber(b:GetAttribute("SpawnIndex")) or 0)
	end)
	return pads
end

local function padCFrame(pad: BasePart): CFrame
	return pad.CFrame * CFrame.new(0, pad.Size.Y / 2 + ROOT_ABOVE_PAD, 0)
end

-- Spawns asked for while a phase starts; they run after the phase listeners (see onPhase).
local pendingSpawns: { { p: Participant, at: CFrame } } = {}

-- Where everyone but `p` is or is about to be: a queued or loading spawn's pad, else a living body.
local function bodiesBut(p: Participant?): { Vector3 }
	local bodies: { Vector3 } = {}
	local queued: { [Participant]: boolean } = {}
	for _, job in pendingSpawns do
		queued[job.p] = true
		if job.p ~= p then
			table.insert(bodies, job.at.Position)
		end
	end
	for _, other in participants do
		if other == p or queued[other] then
			continue
		end
		local target = other.spawnTarget
		local character = other.character
		local root = if character and character.Parent then character.PrimaryPart else nil
		if other.respawning and target then
			table.insert(bodies, target.Position)
		elseif root then
			table.insert(bodies, root.Position)
		end
	end
	return bodies
end

-- The pad with the most room for `p`'s respawn outside a round (#136: a random pad stacked bodies on one pad).
local function anySpawn(p: Participant?): CFrame
	local pads = spawnPads()
	local spots = table.create(#pads)
	for i, pad in pads do
		spots[i] = pad.Position
	end
	local i = SpawnRules.roomiest(spots, bodiesBut(p), rng)
	if i == nil then
		return CFrame.new(0, ROOT_ABOVE_PAD + 5, 0)
	end
	return padCFrame(pads[i])
end

local function stormCentres(): { Vector3 }
	local points = {}
	for _, part in CollectionService:GetTagged("StormCenter") do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) and MapService.contains(part) then
			table.insert(points, part.Position)
		end
	end
	return points
end

-- The top of the map's kill floor, or nil.
local function killFloorTop(): number?
	local top: number? = nil
	for _, part in CollectionService:GetTagged("KillFloor") do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) and MapService.contains(part) then
			local y = part.Position.Y + part.Size.Y / 2
			if top == nil or y > top then
				top = y
			end
		end
	end
	return top
end

local function humanoidOf(p: Participant): Humanoid?
	local character = p.character
	if character and character.Parent then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			return humanoid
		end
	end
	return nil
end

local scheduleRespawn: (p: Participant) -> ()

-- Someone in the match is down. In a round they stay out until the next one; outside a round they come back.
-- `cause` is for the round-end log (RoundReport.cause: a marked cause wins, then `cause`, else "other").
local function knockedOut(p: Participant, cause: RoundReport.Cause?)
	local why: RoundReport.Cause = RoundReport.cause(markedCause[p.id], cause)
	markedCause[p.id] = nil
	if phase == "Round" and alive[p.id] then
		alive[p.id] = nil
		table.insert(knockoutOrder, p.id)
		table.insert(knockouts, { id = p.id, cause = why })
		MatchStats.knockedOut(p.id, why)
		setInRound(p.id, false)
	elseif phase == "Intermission" then
		scheduleRespawn(p)
	end
end

-- Whether `p`'s body is down or gone though its Died may not be handled yet. A body still loading isn't.
local function isOut(p: Participant): boolean
	return not p.respawning and p.character ~= nil and humanoidOf(p) == nil
end

-- How many round wins `id` is behind the Leader now (#205): 0 for the Leader and anyone tied with them.
local function winsBehind(id: number): number
	local first = MatchRules.leader(match)
	return if first then MatchRules.winsOf(match, first) - MatchRules.winsOf(match, id) else 0
end

-- Keeps a participant's round wins behind the Leader for this round (nil: none) and tells combat (#205).
local function setBehind(id: number, wins: number?)
	behind[id] = wins
	CombatService.setWinsBehind(id, wins or 0)
end

-- Spawns `p` at `at` and watches the new character. A request while a spawn is loading only moves the target.
local function spawnAt(p: Participant, at: CFrame)
	p.spawnTarget = at
	if p.respawning then
		return
	end
	p.respawning = true
	local ok, character = pcall(p.respawn, at)
	p.respawning = false
	if participants[p.id] ~= p then
		-- left while spawning: a player's character goes with the player, a bot's model is ours to clear, and a
		-- player who went back to the menu (#135) keeps no body: not in the menu, and not after a quick PLAY again
		-- either, unless that new entry's own spawn is loading and will replace it. A body outside the match could
		-- still shoot the players in it.
		local player = p.player
		local current = participants[p.id]
		if ok and character then
			if player == nil then
				character:Destroy()
			elseif
				player.Parent ~= nil
				and character.Parent ~= nil
				and not (current and (current.respawning or current.character == character))
			then
				if player.Character == character then
					player.Character = nil
				end
				if current == nil or current.character == nil then
					CombatService.untrack(p.id) -- combat tracked it on CharacterAdded; nothing else is tracked for them
				end
				character:Destroy()
			end
		end
		return
	end
	local target = p.spawnTarget
	if ok and character and target and target ~= at then
		character:PivotTo(target) -- a newer request (the round's pad) came in while it loaded
	end
	if not ok or character == nil then
		local held = p.held
		p.held = nil
		if held and p.character == held then
			-- not left hanging where the old map was: with no body, the Intermission respawn tries again
			held:Destroy()
			p.character = nil
		end
		warn(`[Rounds] couldn't spawn {p.id}: {if ok then "no character" else character}`)
		knockedOut(p, "noCharacter")
		return
	end
	if p.died then
		p.died:Disconnect()
	end
	p.character = character
	p.held = nil
	MatchStats.spawned(p.id)
	if p.player then
		-- #136: the pad's facing, for the client to turn its camera to (in first person the body follows the
		-- camera, which otherwise keeps whatever way it pointed before: at the sky, at a wall)
		character:SetAttribute("SpawnFacing", (target or at).LookVector)
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		p.died = humanoid.Died:Connect(function()
			if SpawnRules.deathCounts(p.character, character, p.respawning) then
				knockedOut(p)
			elseif p.character == character then
				-- last round's body, dying while the new one loads (#136): a cause marked for it isn't the new body's
				markedCause[p.id] = nil
			end
		end)
	end
end

scheduleRespawn = function(p: Participant)
	task.delay(Config.Round.IntermissionRespawnSeconds, function()
		if participants[p.id] == p and phase == "Intermission" and humanoidOf(p) == nil then
			spawnAt(p, anySpawn(p))
		end
	end)
end

-- Knocks out `p` from a storm or kill floor: no attacker, so combat fires no Knockout for it.
local function knockOutByMap(p: Participant, humanoid: Humanoid, cause: RoundReport.Cause)
	markedCause[p.id] = cause -- read by knockedOut when Died fires
	MatchStats.knockedOut(p.id, cause)
	humanoid.Health = 0
	local payload: Types.KnockoutPayload = { victim = p.id, attacker = nil, weaponId = nil }
	Remotes.Knockout:FireAllClients(payload)
end

local function notify()
	local snap = RoundService.snapshot()
	for _, listener in table.clone(listeners) do
		task.spawn(listener, phase, snap)
	end
end

local enter: (next: Types.RoundPhase, t: number) -> ()

-- Calls a #21 hook without letting an error stop the loop (a throw mid-transition would leave the phase stuck and
-- count the same round again on the next step).
-- Returns what the hook returned, or nil if it failed.
local function guarded<A>(name: string, hook: (A) -> any, arg: A): any
	local ok, result = pcall(hook, arg)
	if not ok then
		warn(`[Rounds] DataRuntime.{name} failed: {result}`)
		return nil
	end
	return result
end

local playerRespawn: (player: Player) -> Respawn

local addParticipant: (id: number, respawn: Respawn, player: Player?, spawn: boolean, name: string?) -> ()

-- #135: seats players waiting to enter, while there is room. `free`: the seat maker may remove a bot for them (in
-- the lobby, or at a phase start before anyone spawns or the draft deals). `atStart`: a phase is starting, and its
-- own spawns cover them. Otherwise they spawn now in the Intermission, or play from the next round like a late joiner.
local function admit(free: boolean, atStart: boolean?)
	if admitting then
		return -- a bot removed by the seat maker frees the seat the loop below is filling
	end
	admitting = true
	while #queue > 0 do
		if count() >= Config.Match.MaxPlayers then
			local maker = seatMaker
			if not free or maker == nil then
				break
			end
			local ok, freed = pcall(maker, phase)
			if not ok then
				warn(`[Rounds] the seat maker failed: {freed}`)
			end
			if not (ok and freed and count() < Config.Match.MaxPlayers) then
				break
			end
		end
		local player = table.remove(queue, 1) :: Player
		player:SetAttribute("MatchQueued", false)
		if player.Parent ~= nil then
			addParticipant(player.UserId, playerRespawn(player), player, phase == "Intermission" and not atStart)
		end
	end
	admitting = false
end

local function startRound(t: number)
	if match.round == 0 then
		matchId = HttpService:GenerateGUID(false)
		guarded("matchStarted", DataRuntime.matchStarted, humans())
		MatchStats.matchStarted()
	end
	table.clear(alive)
	table.clear(roster)
	table.clear(knockoutOrder)
	table.clear(knockouts)
	table.clear(markedCause)
	roundStartedAt = t
	botsOnlySince = nil
	skippedSeconds = 0
	nextStormTick = t
	stormCentre = StormRules.pickCentre(stormCentres(), rng)
	local entrants: { MatchStats.Entrant } = {}
	for id, p in participants do
		table.insert(entrants, { id = id, name = p.name, isBot = p.player == nil })
	end
	MatchStats.roundStarted(entrants)
	local pads = spawnPads()
	-- shuffle the pads so nobody keeps the same corner
	for i = #pads, 2, -1 do
		local j = rng:NextInteger(1, i)
		pads[i], pads[j] = pads[j], pads[i]
	end
	local noPads = RoundReport.noPads(match.round + 1, #pads) -- #136: the match's map went in at its Intermission
	if noPads then
		warn(noPads)
	end
	for i, id in ids() do
		local p = participants[id]
		alive[id] = true
		roster[id] = true
		setInRound(id, true)
		setBehind(id, winsBehind(id))
		local at = if #pads > 0 then padCFrame(pads[(i - 1) % #pads + 1]) else anySpawn()
		table.insert(pendingSpawns, { p = p, at = at })
	end
end

local function finishRound(winner: number?, t: number, timedOut: boolean)
	MatchRules.recordRound(match, winner)
	MatchStats.roundFinished()
	-- #136: one line per round for the server console (F9), so a playtest shows why each round ended. Someone
	-- whose health hit 0 this frame (Died not handled yet) is logged as down, not counted as alive; the round rule
	-- itself is unchanged.
	local report = table.clone(knockouts)
	local standing = 0
	for _, id in aliveIds() do
		local p = participants[id]
		local humanoid = p and p.character and p.character:FindFirstChildOfClass("Humanoid")
		if p and not p.respawning and humanoid and humanoid.Health <= 0 then
			table.insert(report, { id = id, cause = RoundReport.cause(markedCause[id], nil) })
		else
			standing += 1
		end
	end
	print(RoundReport.line(match.round, t - roundStartedAt - skippedSeconds, standing, timedOut, report))
	print(DodgeCount.line()) -- #205: every dodge since the server started
	print(DeviceHits.line()) -- #309: every shot in a round since the server started
	lastWinner = winner
	guarded("roundFinished", DataRuntime.roundFinished, humans(roster))
	publishLeader()
	local over, matchWinner = MatchRules.matchOver(match)
	local nextPhase: Types.RoundPhase = RoundFlow.after("Round", { players = count(), matchOver = over })
	if nextPhase == "MatchEnd" then
		lastWinner = if over then matchWinner else nil -- a match cut short by leavers has no winner
	end
	enter(nextPhase, t)
end

-- Pays the match and sums it up (#25). Returns each player's reward.
local function finishMatch(): { [Player]: Types.MatchReward }
	local granted: { [Player]: Types.MatchReward }? = nil
	if matchId then
		local winnerPlayer = if lastWinner and participants[lastWinner] then participants[lastWinner].player else nil
		granted = guarded(
			"matchFinished",
			DataRuntime.matchFinished,
			{ matchId = matchId, finishers = humans(), winner = winnerPlayer }
		)
		summary = {
			matchId = matchId,
			winner = lastWinner,
			rounds = match.round,
			players = MatchStats.lines(ids(), match.wins),
			awardsEndAt = voteOpensAt or phaseEndsAt,
		}
		matchId = nil
	end
	return granted or {}
end

-- Who gets the match summary and how it is sent (#25); specs pass fakes through `useSummarySends`.
export type SummarySends = {
	players: () -> { Player },
	send: (player: Player, payload: Types.MatchSummaryPayload) -> (),
}
local summarySends: SummarySends = {
	players = function()
		return Players:GetPlayers()
	end,
	send = function(player, payload)
		Remotes.MatchSummary:FireClient(player, payload)
	end,
}

-- Specs only. Returns a function that puts the real ones back.
function RoundService.useSummarySends(fakes: SummarySends): () -> ()
	local real = summarySends
	summarySends = fakes
	return function()
		summarySends = real
	end
end

-- #25: the summary of the match that just ended to one player, with their own reward. Nothing outside MatchEnd.
function RoundService.sendSummaryTo(player: Player, reward: Types.MatchReward?)
	if summary then
		summarySends.send(player, MatchStats.withReward(summary, reward))
	end
end

-- Holds every body still while the map under it changes: the round loop respawns everyone on the new map in this
-- same step, and a body left to fall before then could reach the kill floor and count as a knockout.
local function holdBodies()
	for _, p in participants do
		local root = if p.character then p.character.PrimaryPart else nil
		if root then
			root.Anchored = true
			p.held = p.character
		end
	end
end

-- Loads the next match's map (the map vote's winner, #128, or the rotation's pick); true if it changed. A failure
-- keeps the map in play rather than stopping the loop.
local function loadMap(): boolean
	local ok, changed = pcall(MapVoteService.loadNext)
	if not ok then
		warn(`[Rounds] loading the next map failed: {changed}`)
		return false
	end
	return changed
end

-- Whether a map vote can follow the awards. A failure means no vote rather than a stopped loop.
local function voteFollows(): boolean
	local ok, result = pcall(MapVoteService.canOpen)
	if not ok then
		warn(`[Rounds] asking for the map vote failed: {result}`)
		return false
	end
	return result
end

-- Opens the vote for the next map (#128) once the awards are over (#25). It closes when MatchEnd ends.
local function openVote()
	voteOpensAt = nil
	local opened, err = pcall(MapVoteService.open, phaseEndsAt)
	if not opened then
		warn(`[Rounds] opening the map vote failed: {err}`)
	end
end

enter = function(next: Types.RoundPhase, t: number)
	if next == "Intermission" and loadMap() then
		holdBodies()
	end
	phase = next
	local vote = next == "MatchEnd" and voteFollows()
	phaseEndsAt = t + RoundFlow.duration(next, vote)
	voteOpensAt = if vote then t + Config.Round.AwardsSeconds else nil
	summary = nil
	local rewards: { [Player]: Types.MatchReward } = {}
	killFloorY = killFloorTop()
	if next ~= "Round" then
		for id in behind do
			setBehind(id, nil) -- Underdog Arc ends with the round
		end
	end
	if next ~= "MatchEnd" then
		admit(true, true) -- before the round's pads, the draft's deal and the spawns below
	end
	if next == "Intermission" then
		match = MatchRules.newMatch()
		lastWinner = nil
		table.clear(alive)
		table.clear(knockoutOrder)
		publishLeader()
		waiting = count() < Config.Match.MinPlayers
		for _, p in participants do
			setInRound(p.id, false)
			table.insert(pendingSpawns, { p = p, at = anySpawn(p) }) -- everyone fresh for the new match
		end
	elseif next == "Round" then
		waiting = false
		startRound(t)
	elseif next == "Draft" then
		for id in alive do
			setInRound(id, false)
		end
	elseif next == "MatchEnd" then
		for id in alive do
			setInRound(id, false)
		end
		table.clear(alive)
		rewards = finishMatch()
	end
	publishRoundState()
	if next == "MatchEnd" then
		-- to everyone in the server, after the RoundState, so clients already know the match is over
		for _, player in summarySends.players() do
			RoundService.sendSummaryTo(player, rewards[player])
		end
	end
	if next == "Round" then
		Remotes.StormUpdate:FireAllClients(stormPayload(t))
	end
	notify()
	local spawns = table.clone(pendingSpawns)
	table.clear(pendingSpawns)
	for _, job in spawns do
		task.spawn(spawnAt, job.p, job.at)
	end
end

-- Storm damage and the shrinking circle, every Storm.TickSeconds of a round.
local function stormTick(t: number)
	if t < nextStormTick then
		return
	end
	local tick = Config.Storm.TickSeconds
	nextStormTick = t + tick
	local payload = stormPayload(t)
	if t - roundStartedAt > Config.Round.StormStartSeconds then
		Remotes.StormUpdate:FireAllClients(payload)
	end
	for id in alive do
		local p = participants[id]
		local humanoid = if p then humanoidOf(p) else nil
		local root = if p and p.character then p.character.PrimaryPart else nil
		if humanoid and root and StormRules.outside(root.Position, payload.centre, payload.radius) then
			humanoid:TakeDamage(StormRules.damage(tick))
			if humanoid.Health <= 0 then
				knockOutByMap(p, humanoid, "storm")
			end
		end
	end
end

local function killFloorCheck()
	local top = killFloorY
	if top == nil then
		return
	end
	for _, p in participants do
		-- a body that is being replaced (#136: last round's, while the new round's loads) counts for nothing
		local humanoid = if p.respawning then nil else humanoidOf(p)
		local root = if p.character and p.character ~= p.held then p.character.PrimaryPart else nil
		if humanoid and root and StormRules.belowKillFloor(root.Position.Y, top) then
			knockOutByMap(p, humanoid, "killFloor")
		end
	end
end

-- Whether players are in the match and none of them is standing in this round.
local function onlyBotsFight(): boolean
	local watching = false
	for id, p in participants do
		if p.player then
			if alive[id] then
				return false
			end
			watching = true
		end
	end
	return watching
end

-- #332: only bots fight on, so skip the round's clock to its last BotsOnlySeconds. The start moves with the end, so
-- the storm is where it would be with that much time left, and the HUD, which counts from the end, agrees.
local function skipBotsFight(t: number)
	local skip = phaseEndsAt - t - Config.Round.BotsOnlySeconds
	if skip <= 0 or not onlyBotsFight() then
		return
	end
	local since = botsOnlySince or t
	botsOnlySince = since
	if t - since >= KNOCKOUT_BEAT then
		skippedSeconds += skip
		roundStartedAt -= skip
		phaseEndsAt -= skip
		publishRoundState()
	end
end

-- One step of the loop (every Heartbeat). `t` defaults to the server clock.
function RoundService.step(at: number?)
	local t = at or now()
	killFloorCheck()
	if phase == "Intermission" then
		local short = count() < Config.Match.MinPlayers
		if short ~= waiting then
			waiting = short
			phaseEndsAt = t + RoundFlow.duration("Intermission")
			publishRoundState()
		end
		if not waiting and t >= phaseEndsAt then
			enter(RoundFlow.after("Intermission", { players = count(), matchOver = false }), t)
		end
	elseif phase == "Round" then
		-- a character that went away without dying (a bot model destroyed, a failed load) is out too
		-- (collected first, because knockedOut changes `alive`; no table on a frame where everyone is still there, #170)
		local gone: { Participant }? = nil
		for id in alive do
			local p = participants[id]
			if p and isOut(p) then
				gone = gone or {}
				table.insert(gone :: { Participant }, p)
			end
		end
		if gone then
			for _, p in gone do
				-- a Humanoid at 0 health is a death whose Died hasn't fired yet: its cause is the map mark or combat
				local character = p.character :: Model
				local humanoid = if character.Parent then character:FindFirstChildOfClass("Humanoid") else nil
				knockedOut(p, if humanoid then nil else "noCharacter")
			end
		end
		stormTick(t)
		skipBotsFight(t)
		local timedOut = t >= phaseEndsAt
		if timedOut or aliveCount() <= 1 then -- otherwise MatchRules.roundOver can't be true: skip building its list
			local over, winner = MatchRules.roundOver(aliveIds(), timedOut)
			if over then
				finishRound(winner, t, timedOut)
			end
		end
	elseif t >= phaseEndsAt then
		local nextPhase: Types.RoundPhase = RoundFlow.after(phase, { players = count(), matchOver = false })
		if phase == "Draft" and nextPhase == "MatchEnd" then
			lastWinner = nil -- too few left after the draft: no winner
		end
		enter(nextPhase, t)
	elseif voteOpensAt and t >= voteOpensAt then
		openVote()
	end
end

-- Adds a participant: it plays from the next round (or now, in the Intermission). Bots (#22) pass their own
-- respawn; players are added on join.
addParticipant = function(id: number, respawn: Respawn, player: Player?, spawn: boolean, name: string?)
	if participants[id] then
		return
	end
	local p: Participant = {
		id = id,
		name = if player then player.DisplayName else name or "Bot",
		player = player,
		respawn = respawn,
		respawning = false,
	}
	participants[id] = p
	if player then
		player:SetAttribute("RoundWins", 0)
		player:SetAttribute("InRound", false)
	end
	if spawn then
		task.spawn(spawnAt, p, anySpawn(p))
	end
end

-- `name`: a bot's name, for the match summary (#25); a player's is their DisplayName.
function RoundService.addParticipant(id: number, respawn: Respawn, player: Player?, name: string?)
	addParticipant(id, respawn, player, phase == "Intermission", name)
end

-- #84: the participants still standing in this round (players and bots), with their characters. Empty outside a
-- Round. A character that is loading, gone or at 0 health is left out. The food launchers read it for their plates
-- and rings.
function RoundService.standing(): { [number]: Model }
	local list: { [number]: Model } = {}
	if phase ~= "Round" then
		return list
	end
	for id in alive do
		local p = participants[id]
		if p and humanoidOf(p) then
			list[id] = p.character :: Model
		end
	end
	return list
end

-- #205: how many are left in this round, bots and bodies still loading included; 0 outside a Round. Someone at 0 health
-- is out at once, so a shot landing later in the same step already counts without them.
function RoundService.playersLeft(): number
	if phase ~= "Round" then
		return 0
	end
	local left = 0
	for id in alive do
		local p = participants[id]
		if p and not isOut(p) then
			left += 1
		end
	end
	return left
end

-- #105: how many round wins `id` was behind the Leader as this round started; 0 outside a round.
function RoundService.winsBehind(id: number): number
	return behind[id] or 0
end

-- The storm circle now (#22's bots stay inside it): its centre and radius during a Round, nil otherwise.
function RoundService.storm(at: number?): (Vector3?, number?)
	if phase ~= "Round" then
		return nil, nil
	end
	local payload = stormPayload(at or now())
	return payload.centre, payload.radius
end

-- Whether `position` is outside the storm circle at server time `at`; false outside a Round. Combat asks it before a
-- healing card gives health (#105: healing pauses out there, owner on #113).
function RoundService.outsideStorm(position: Vector3, at: number): boolean
	return phase == "Round" and StormRules.outside(position, stormCentre, StormRules.radiusAt(at - roundStartedAt))
end

-- `callback(id)` runs when a player leaves, before the round loop removes them, so #22 can hand the slot to a bot:
-- `DraftService.adopt` first (the cards), then `handOver`, so the bot's first life already has the leaver's build.
-- It must not yield (one that does gets a warning, and the slot is removed without waiting). Returns a function
-- that stops it.
function RoundService.onLeaving(callback: LeavingListener): () -> ()
	table.insert(leavingListeners, callback)
	return function()
		local i = table.find(leavingListeners, callback)
		if i then
			table.remove(leavingListeners, i)
		end
	end
end

-- Where a character stands, even one already taken out of the workspace (a leaver's, by the time PlayerRemoving
-- handlers run); nil when it has no root left to ask.
local function lastPivot(character: Model?): CFrame?
	local root = character and (character.PrimaryPart or character:FindFirstChild("HumanoidRootPart"))
	return if root and root:IsA("BasePart") then root.CFrame else nil
end

-- A bot (#22) takes the slot of `fromId`, who is leaving: their round wins (so the Leader), their place in this
-- round's knockout order, and, mid-round, their life. A leaver still standing in a round is replaced by the bot
-- standing where they were (`at`, else where their living character stands, or the pad a spawn still loading them
-- was headed for); one knocked out stays out until the next round.
-- In the Intermission the bot spawns like anyone who joins. Returns false if `fromId` isn't in the match or
-- `toId` is. `name`: the bot's, for the match summary (#25), where it counts from zero and the leaver keeps their line.
function RoundService.handOver(fromId: number, toId: number, respawn: Respawn, at: CFrame?, name: string?): boolean
	local p = participants[fromId]
	if not p or participants[toId] then
		return false
	end
	-- Died fired this frame but its handler hasn't run yet: the leaver is out, as `step` would count them
	local humanoid = p.character and p.character:FindFirstChildOfClass("Humanoid")
	if phase == "Round" and alive[fromId] and not p.respawning and humanoid and humanoid.Health <= 0 then
		knockedOut(p)
	end
	local where = at or (if p.respawning then p.spawnTarget else lastPivot(p.character))
	participants[fromId] = nil
	if p.died then
		p.died:Disconnect()
	end
	local bot: Participant = { id = toId, name = name or "Bot", player = nil, respawn = respawn, respawning = false }
	participants[toId] = bot
	MatchRules.handOver(match, fromId, toId)
	for i, id in knockoutOrder do
		if id == fromId then
			knockoutOrder[i] = toId
		end
	end
	if roster[fromId] then
		roster[fromId], roster[toId] = nil, true
		MatchStats.played({ id = toId, name = bot.name, isBot = true })
	end
	if lastWinner == fromId then
		lastWinner = toId
	end
	setBehind(toId, behind[fromId])
	setBehind(fromId, nil)
	local wasAlive = alive[fromId]
	alive[fromId] = nil
	markedCause[fromId] = nil
	if phase == "Round" and wasAlive then
		alive[toId] = true
		task.spawn(spawnAt, bot, where or anySpawn(bot))
	elseif phase == "Intermission" then
		task.spawn(spawnAt, bot, anySpawn(bot))
	end
	publishLeader()
	return true
end

-- Removes a participant (a player left and nobody took the slot). Their round wins go with them.
function RoundService.removeParticipant(id: number)
	local p = participants[id]
	if not p then
		return
	end
	participants[id] = nil
	if p.died then
		p.died:Disconnect()
	end
	if phase == "Round" and alive[id] then
		-- Died fired this frame but its handler hasn't run yet (a death and a quit together): log the death, as
		-- handOver does
		local humanoid = p.character and p.character:FindFirstChildOfClass("Humanoid")
		local down = not p.respawning and humanoid ~= nil and humanoid.Health <= 0
		local cause: RoundReport.Cause = if down then RoundReport.cause(markedCause[id], nil) else "left"
		table.insert(knockouts, { id = id, cause = cause })
		MatchStats.knockedOut(id, cause)
	end
	alive[id] = nil
	markedCause[id] = nil
	roster[id] = nil
	setBehind(id, nil)
	MatchRules.remove(match, id)
	publishLeader()
	admit(false)
end

-- A player is leaving: out of the line for a seat (#135); the leaving listeners may hand the slot over (#22); whoever
-- is still in the match is removed.
function RoundService.playerLeaving(id: number)
	local at = queuedAt(id) -- #135: still waiting for a seat: just out of the line
	if at then
		table.remove(queue, at)
	end
	for _, listener in table.clone(leavingListeners) do
		-- its own thread: an error is caught, and a yield can't hold up the removal below (the rest of a yielding
		-- listener runs later, against a slot that is already gone, so it gets a warning)
		local thread = coroutine.create(listener)
		local ok, err = coroutine.resume(thread, id)
		if not ok then
			warn(`[Rounds] a leaving listener failed: {err}`)
		elseif coroutine.status(thread) ~= "dead" then
			warn("[Rounds] a leaving listener yielded; listeners must not yield")
		end
	end
	RoundService.removeParticipant(id)
end

playerRespawn = function(player: Player): Respawn
	return function(at: CFrame): Model?
		if player.Parent == nil then
			return nil
		end
		local body = player.Character
		local standing = body ~= nil and body.PrimaryPart ~= nil
		if workspace.StreamingEnabled and (phase == "Intermission" or not standing) then
			-- the floor round the spot must be on the player's device before the body lands there, or it falls
			-- through (a new map's pads are far from the old map). Up to 2 s, then it spawns anyway. Not for a
			-- round-start spawn of someone already standing on this map: the wait would leave their old body open
			-- to shots, and the pads round them are streamed in. Someone with no body yet (joined mid-match) waits.
			pcall(player.RequestStreamAroundAsync, player, at.Position, 2)
			if not player:IsDescendantOf(game) then -- left while it waited
				return nil
			end
		end
		-- one load at a time per player: a quick MENU then PLAY can ask for a second body while the first still
		-- loads, and LoadCharacterAsync replaces whatever body is there, so the older load must not land last
		while loading[player] and player:IsDescendantOf(game) do
			task.wait(0.05)
		end
		if not player:IsDescendantOf(game) then -- left while the older load ran
			return nil
		end
		loading[player] = true
		-- #182: in the player's picked skin; SkinService runs one load at a time
		local ok, err = pcall(function(): nil
			SkinService.spawn(player)
			return nil
		end)
		loading[player] = nil
		if not ok then
			error(err, 0)
		end
		local character = player.Character
		if character then
			character:PivotTo(at)
		end
		return character
	end
end

-- Sends the current phase, circle and Leader to one player who just joined.
local function catchUp(player: Player)
	MapService.sendTo(player)
	Remotes.RoundState:FireClient(player, roundStatePayload())
	if phase == "Round" then
		Remotes.StormUpdate:FireClient(player, stormPayload(now()))
	end
	local payload: Types.LeaderChangedPayload = { leader = leader }
	Remotes.LeaderChanged:FireClient(player, payload)
	RoundService.sendSummaryTo(player) -- #25: joined during MatchEnd: the awards, no reward
end

-- #25: the summary of the match that just ended, without anyone's reward; nil outside MatchEnd.
function RoundService.matchSummary(): Types.MatchSummaryPayload?
	return summary
end

-- #135: whether `id` is in the match (a player who pressed PLAY, or a bot).
function RoundService.inMatch(id: number): boolean
	return participants[id] ~= nil
end

-- #135: whether `id` pressed PLAY and hasn't gone back to the menu: in the match, or waiting for a seat.
function RoundService.entered(id: number): boolean
	return participants[id] ~= nil or queuedAt(id) ~= nil
end

-- #135: how many players wait for a seat in a full match.
function RoundService.queued(): number
	return #queue
end

-- #135: who frees a seat for a waiting player (BotService). nil: nobody, they wait for a seat to free.
function RoundService.setSeatMaker(maker: SeatMaker?)
	seatMaker = maker
end

-- #135: the players in the match (pressed PLAY, not back in the menu). Bot fill (#22) counts these, not the server.
function RoundService.players(): { Player }
	return humans()
end

-- #135: the player pressed PLAY. They join like a late joiner: they spawn now in the Intermission, otherwise they
-- play from the next round (a running draft has no seat for them; the next one deals them a full one). In a full
-- match they wait for a seat (`MatchQueued` true): in the lobby a bot makes room at once, otherwise at the next
-- phase start, or sooner if someone leaves. `InMatch` is true either way (they pressed PLAY: no menu, they watch).
-- False if they already entered or are gone.
function RoundService.enterMatch(player: Player): boolean
	if RoundService.entered(player.UserId) or player.Parent == nil then
		return false
	end
	player:SetAttribute("InMatch", true)
	player:SetAttribute("MatchQueued", true)
	table.insert(queue, player)
	admit(phase == "Intermission")
	return true
end

-- #135: the player opened the main menu. They leave the match the way a leaver does (the leaving listeners may hand
-- the slot to a bot, #22; else their round wins go), but stay in the server, in the menu, with no character. The
-- caller also clears their draft and combat state, as PlayerRemoving does. False if they weren't in.
function RoundService.leaveMatch(player: Player): boolean
	local at = queuedAt(player.UserId)
	if at then
		table.remove(queue, at)
		player:SetAttribute("InMatch", false)
		player:SetAttribute("MatchQueued", false)
		return true
	end
	local p = participants[player.UserId]
	if not p or p.player ~= player then
		return false
	end
	RoundService.playerLeaving(player.UserId)
	player:SetAttribute("InMatch", false)
	player:SetAttribute("MatchQueued", false)
	player:SetAttribute("InRound", false)
	player:SetAttribute("RoundWins", 0)
	local body = player.Character
	if body then
		player.Character = nil
		body:Destroy()
	end
	return true
end

-- A player joined the server: they start in the main menu, out of the match, until PLAY (#135).
local function join(player: Player)
	player:SetAttribute("InMatch", false)
	player:SetAttribute("MatchQueued", false)
	player:SetAttribute("InRound", false)
	player:SetAttribute("RoundWins", 0)
	catchUp(player)
end

-- When the module loads, not in start(), so the specs run on this wiring (tests/integration/HealOverTime.spec.luau,
-- PackCards.spec.luau).
CombatService.setHealPause(RoundService.outsideStorm)
CombatService.setPlayersLeft(RoundService.playersLeft)

function RoundService.start()
	if started then
		return
	end
	started = true
	Players.CharacterAutoLoads = false
	MapVoteService.start()
	-- #136: mark combat knockouts for the round-end log, in either order: with deferred signals this runs before
	-- the Died handler reads the mark; if Died was handled first (immediate signals), its "other" entry is fixed.
	-- A storm or kill-floor mark set first is kept. A food launcher's knockout is logged as "launcher" (#84).
	CombatService.onKnockout(function(victim: number, _attacker: number?, weaponId: string?)
		local cause: RoundReport.Cause = RoundReport.combatCause(weaponId)
		if RoundReport.markWeapon(knockouts, victim, cause) then
			return
		end
		if participants[victim] and not markedCause[victim] then
			markedCause[victim] = cause
		end
	end)
	enter("Intermission", now())
	Players.PlayerAdded:Connect(join)
	for _, player in Players:GetPlayers() do
		join(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		RoundService.playerLeaving(player.UserId)
	end)
	RunService.Heartbeat:Connect(function()
		RoundService.step()
	end)
end

return RoundService
