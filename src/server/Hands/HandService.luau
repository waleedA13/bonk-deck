--!strict
-- Playing cards from the hand (#105): who holds which cards, and the PlayCard remote. The rules of a hand (deal,
-- carry-over, taking a card out) are HandRules; what a card does is CardBuild; this decides whether a play stands.
--   A play stands when hands are on, the player is alive in a running round and the card is in their hand. It leaves
--     the hand, joins their cards of this round (at the card levels they had at their first play of it, so a pack
--     opened mid-round changes nothing) and goes into combat at once.
--   A Curse is thrown at someone (#106): it goes onto them (Combat/AimedCurses), not into the thrower's build. It
--     needs a target alive in the round, other than the thrower, not immune, in range and in sight.
--   Refused, with the card kept: a Curse that can't land and any card that would add nothing now
--     (hatimthegoat-ui, 2026-12-23): a 2nd Banana Drop, a 3rd Triple Jump, an Underdog Arc while level with the
--     Leader (#205), a weapon card for the weapon already in slot 2 (#177). The other weapon's card replaces slot 2,
--     also when it was played before.
--   The owner alone hears their hand (HandState): after a deal, a play, and a refusal, since the client takes the
--     card out of its bar before it asks. Over the rate limit there is no reply. Everyone hears CardPlayed.
--   The client numbers its requests and each reply says which one it answers, so the bar can keep hiding the cards it
--     is still waiting on. A card id couldn't: two copies of one card look the same, and a request over the limit
--     gets no reply. The number is only echoed to its sender; nothing here trusts it.
--   Everyone hears AimedCurse after each change to the Curse on a player, and a joining player hears where it stands.
-- Nothing here yields, so a card can't be played twice between the check and the change.
-- HandRounds deals the hands and ends the rounds. A bot that takes a leaver's slot (#22) gets their hand through
-- `adopt`; everyone else who leaves the match goes through `forget`.
-- While Config.Hands.Enabled is false the remote is read and dropped, and nothing else here does anything.
-- Specs: tests/unit/server/Hands/HandService.spec.luau (fakes through `use`), tests/integration/PlayCard.spec.luau.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Stacking = require(ReplicatedStorage.Shared.Cards.Stacking)
local Types = require(ReplicatedStorage.Shared.Types)
local CardBuild = require(script.Parent.Parent.Cards.CardBuild)
local AimedCurses = require(script.Parent.Parent.Combat.AimedCurses)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local ShotRules = require(script.Parent.Parent.Combat.ShotRules)
local WeaponStats = require(script.Parent.Parent.Combat.WeaponStats)
local DataRuntime = require(script.Parent.Parent.Data.DataRuntime)
local DraftSession = require(script.Parent.Parent.Draft.DraftSession)
local MatchStats = require(script.Parent.Parent.Rounds.MatchStats)
local RoundService = require(script.Parent.Parent.Rounds.RoundService)
local HandRules = require(script.Parent.HandRules)

export type Reject =
	"Off"
	| "RateLimited"
	| "BadPayload"
	| "NotInRound"
	| "NotAlive"
	| "NotHeld"
	| "NeedsTarget" -- a Curse with no target
	| "BadTarget" -- the thrower, someone not in this round, or any target on an Upgrade
	| "TargetDown"
	| "Immune" -- as many Curses as a round allows landed on them already
	| "TooFar"
	| "NoSight"
	| "WeaponHeld" -- playable again once the other weapon is in slot 2
	| "AddsNothing" -- no use again before the next round

-- Everything the service touches outside itself; specs pass fakes through `use`.
export type Deps = {
	enabled: () -> boolean,
	clock: () -> number, -- server time
	inRound: (id: number) -> boolean, -- a round is running and they are in the match
	alive: (id: number) -> boolean,
	cardOf: (cardId: string) -> CardTypes.Card?,
	cardWeapon: (id: number) -> string?, -- the weapon in slot 2
	winsBehind: (id: number) -> number, -- round wins behind the Leader, as this round started (#205)
	clearKept: (now: number) -> (), -- takes away the card weapons players kept through MENU
	levelsOf: (id: number) -> CardBuild.Levels?, -- nil (bots, saves not loaded): every card at level 1
	setBuild: (id: number, build: CardBuild.Build, now: number, atOnce: boolean?) -> (),
	sendHand: (id: number, payload: Types.HandStatePayload) -> (),
	sendPlayed: (payload: Types.CardPlayedPayload, to: number?) -> (), -- nil: everyone
	countPlay: (id: number) -> (), -- the match summary's card count (#25) and the analytics' first card (#331)
	throwCheck: (from: number, to: number, now: number) -> Reject?, -- range and sight (#106)
	roundEndsAt: () -> number, -- server time; every Curse ends by then
	refreshHeld: (id: number, now: number) -> (), -- publishes their reload time again
	sendCurse: (payload: Types.AimedCursePayload, to: number?) -> (), -- nil: everyone
	log: (line: string) -> (),
}

type Seat = {
	hand: HandRules.Hand,
	played: { CardTypes.Card }, -- this round's cards, in order
	levels: CardBuild.Levels?, -- read at the first play of the round
}

local HandService = {}

-- What a real server runs on. The remotes and the player list come in, so a spec can see who is sent what.
function HandService.defaults(
	remotes: { HandState: RemoteEvent, CardPlayed: RemoteEvent, AimedCurse: RemoteEvent },
	playerOf: (id: number) -> Player?
): Deps
	-- To everyone, or to one player if they are still here.
	local function sendTo(remote: RemoteEvent, payload: any, to: number?)
		local player = if to then playerOf(to) else nil
		if player then
			remote:FireClient(player, payload)
		elseif to == nil then
			remote:FireAllClients(payload)
		end
	end
	return {
		enabled = function()
			return Config.Hands.Enabled
		end,
		clock = function()
			return workspace:GetServerTimeNow()
		end,
		inRound = function(id)
			return RoundService.phase() == "Round" and table.find(RoundService.snapshot().participants, id) ~= nil
		end,
		alive = CombatService.canFight,
		cardOf = Cards.get,
		cardWeapon = WeaponStats.cardWeapon,
		winsBehind = RoundService.winsBehind,
		clearKept = CombatService.newMatch,
		levelsOf = function(id)
			local player = playerOf(id)
			return if player then DataRuntime.cardLevels(player) else nil
		end,
		setBuild = CombatService.setBuild,
		sendHand = function(id, payload)
			local player = playerOf(id)
			if player then
				remotes.HandState:FireClient(player, payload) -- one client: hands are private
			end
		end,
		sendPlayed = function(payload, to)
			sendTo(remotes.CardPlayed, payload, to)
		end,
		countPlay = function(id)
			MatchStats.cardPicked(id)
			local player = playerOf(id)
			if player then
				DataRuntime.cardPicked(player)
			end
		end,
		throwCheck = function(from, to, now)
			return CombatService.throwCheck(from, to, Config.Hands.CurseRange, now)
		end,
		roundEndsAt = function()
			return RoundService.snapshot().endsAt
		end,
		refreshHeld = CombatService.refreshHeld,
		sendCurse = function(payload, to)
			sendTo(remotes.AimedCurse, payload, to)
		end,
		log = function(line)
			print(line)
		end,
	}
end

local deps: Deps = HandService.defaults(Remotes, function(id)
	return Players:GetPlayerByUserId(id)
end)

local seats: { [number]: Seat } = {}
local limits: { [number]: ShotRules.Limit } = {}
local rejects: { [number]: number } = {}
local started = false

function HandService.use(fakes: Deps)
	deps = fakes
end

-- Sorted, as the card bar expects it (feel's DraftModel.handIds): equal cards sit together.
local function send(id: number, answers: number?, refused: Reject?)
	local seat = seats[id]
	if seat then
		local cards = table.clone(seat.hand.cards)
		table.sort(cards)
		deps.sendHand(id, { cards = cards, character = seat.hand.character, answers = answers, refused = refused })
	end
end

-- Gives a participant their dealt hand, before the round starts: no card counts as played yet.
function HandService.give(id: number, hand: HandRules.Hand)
	seats[id] = { hand = hand, played = {}, levels = nil }
	send(id)
end

-- The hand itself, for HandRounds to deal onto and bots to read; nil for someone who has none.
function HandService.handOf(id: number): HandRules.Hand?
	local seat = seats[id]
	return if seat then seat.hand else nil
end

-- Why a Curse can't be thrown at `target` (#106), or nil when it lands. The rays come last. Between the round's end
-- time and the next phase a Curse would be over as it lands, so the card is kept.
local function checkThrow(id: number, target: number?, now: number): Reject?
	if now >= deps.roundEndsAt() then
		return "NotInRound"
	elseif target == nil then
		return "NeedsTarget"
	elseif target == id or not deps.inRound(target) then
		return "BadTarget"
	elseif not deps.alive(target) then
		return "TargetDown"
	elseif AimedCurses.isImmune(target) then
		return "Immune"
	end
	return deps.throwCheck(id, target, now)
end

-- Why `cardId` can't be played now (at `target`, for a Curse), or nil and the card.
local function check(id: number, seat: Seat?, cardId: string, target: number?, now: number): (Reject?, CardTypes.Card?)
	if not deps.inRound(id) then
		return "NotInRound", nil
	elseif not deps.alive(id) then
		return "NotAlive", nil
	end
	local card = deps.cardOf(cardId)
	if seat == nil or card == nil or (seat.hand.character ~= cardId and table.find(seat.hand.cards, cardId) == nil) then
		return "NotHeld", nil
	elseif card.type == "Curse" then
		return checkThrow(id, target, now), card
	elseif target ~= nil then
		return "BadTarget", nil
	end
	local copies = 0 -- played this round, not held
	for _, other in seat.played do
		copies += if other.id == cardId then 1 else 0
	end
	if Stacking.wouldAddNothing(card, copies, deps.cardWeapon(id) or "", deps.winsBehind(id)) then
		for _, effect in card.effects do
			if effect.kind == "weapon" then
				return "WeaponHeld", nil
			end
		end
		return "AddsNothing", nil
	end
	return nil, card
end

-- The card id, request number and target from a PlayCard payload, or nil unless it is exactly { cardId, request } with
-- or without a target: the id as strict as a draft pick's, the number whole and from 1 to MAX_REQUEST, the target
-- whole and small enough to be exact (a bot's id is below 0). Never throws and runs no metamethod.
local MAX_REQUEST = 2 ^ 31 - 1
local MAX_ID = 2 ^ 53
local function parse(payload: unknown): (string?, number?, number?)
	if typeof(payload) ~= "table" or getmetatable(payload :: any) ~= nil then
		return nil, nil, nil
	end
	for key in next, payload :: any do
		if key ~= "cardId" and key ~= "request" and key ~= "target" then
			return nil, nil, nil
		end
	end
	local request = (payload :: any).request
	-- NaN and infinity fail the whole number test
	if typeof(request) ~= "number" or request % 1 ~= 0 or request < 1 or request > MAX_REQUEST then
		return nil, nil, nil
	end
	local target = (payload :: any).target
	if target ~= nil and (typeof(target) ~= "number" or target % 1 ~= 0 or math.abs(target) > MAX_ID) then
		return nil, nil, nil
	end
	return DraftSession.parsePick({ cardId = (payload :: any).cardId }), request, target
end

-- Plays a card for a participant (the remote below, and bots through HandRounds). A refusal changes nothing.
-- `request`: the client's number for this play, for the reply. `target`: who a Curse is thrown at.
function HandService.play(
	id: number,
	cardId: string,
	now: number?,
	request: number?,
	target: number?
): (boolean, Reject?)
	if not deps.enabled() then
		return false, "Off"
	end
	local t = now or deps.clock()
	local seat = seats[id]
	local reason: Reject?, card = check(id, seat, cardId, target, t)
	if reason or card == nil then
		return false, reason
	end
	HandRules.play(seat.hand, cardId)
	if target then -- `check` lets only a Curse have one
		AimedCurses.land(target, card, id, t, deps.roundEndsAt())
	else
		if #seat.played == 0 then
			seat.levels = deps.levelsOf(id)
		end
		table.insert(seat.played, card)
		deps.setBuild(id, CardBuild.new(seat.played, seat.levels), t, true)
	end
	send(id, request)
	deps.sendPlayed({ playerId = id, cardId = cardId })
	deps.countPlay(id)
	return true, nil
end

-- The PlayCard handler: switch, limit, payload, then the play. Refusals are counted, never warned per request.
function HandService.playCard(player: Player, payload: unknown): (boolean, Reject?)
	if not deps.enabled() then
		return false, "Off"
	end
	local id = player.UserId
	local now = deps.clock()
	local limit = limits[id] or ShotRules.newLimit()
	limits[id] = limit
	if not ShotRules.allowRequest(limit, now, Config.Hands.PlayRequestsPerSecond) then
		rejects[id] = (rejects[id] or 0) + 1
		return false, "RateLimited"
	end
	local cardId, request, target = parse(payload)
	local ok: boolean, reason: Reject? = false, "BadPayload"
	if cardId then
		ok, reason = HandService.play(id, cardId, now, request, target)
	end
	if not ok then
		rejects[id] = (rejects[id] or 0) + 1
		send(id, if cardId then request else nil, reason)
	end
	return ok, reason
end

-- The Curse on `id` changed (AimedCurses.onChanged): their reload time follows, and everyone hears what runs on them
-- now. `by` and `replaced` come only with a throw that landed, so clients play its hit effect once.
function HandService.curseChanged(id: number, by: number?, replaced: string?)
	local now = deps.clock()
	deps.refreshHeld(id, now)
	local payload = AimedCurses.state(id, now)
	payload.by, payload.replaced = by, replaced
	deps.sendCurse(payload)
end

-- The round is over: the cards played in it are gone from every build, and every Curse ends. Unplayed cards stay in the hand. Bodies keep
-- their health until the next one, as in the draft. A weapon card lasts the round (#177), so one kept through MENU
-- (#162, the draft's rule) goes too, for players whose hand a bot has by now as well. Nothing while hands are off:
-- the draft keeps that weapon for the whole match.
function HandService.endRound()
	if not deps.enabled() then
		return
	end
	local now = deps.clock()
	for id, seat in seats do
		if #seat.played > 0 then
			table.clear(seat.played)
			seat.levels = nil
			deps.setBuild(id, CardBuild.new({}), now)
		end
	end
	deps.clearKept(now)
	AimedCurses.clear()
end

-- #22: a bot takes a leaver's slot: their hand, and the cards they played this round (counted for the leaver
-- already, #25). Clients drop a leaver's cards, so they hear them again under the bot. A bot has no card levels. The
-- Curse on the leaver and their count go to the bot too (#106).
function HandService.adopt(fromId: number, toId: number)
	AimedCurses.adopt(fromId, toId)
	local seat = seats[fromId]
	if seat == nil then
		return
	end
	seats[fromId], seats[toId] = nil, seat
	seat.levels = nil
	deps.setBuild(toId, CardBuild.new(seat.played), deps.clock())
	for _, card in seat.played do
		deps.sendPlayed({ playerId = toId, cardId = card.id })
	end
end

-- A player joined the server: the cards already played this round, as the draft does with its picks, and everyone
-- cursed or immune.
function HandService.join(id: number)
	for owner, seat in seats do
		for _, card in seat.played do
			deps.sendPlayed({ playerId = owner, cardId = card.id }, id)
		end
	end
	for _, target in AimedCurses.targets() do
		local state = AimedCurses.state(target, deps.clock())
		if state.cardId or state.immune then
			deps.sendCurse(state, id)
		end
	end
end

-- The match is over: no hands, and every owner hears it.
function HandService.clear()
	for id in seats do
		deps.sendHand(id, { cards = {} })
	end
	table.clear(seats)
end

-- Someone left the match (the server, or to the menu): nothing about them stays, and a client still here empties its
-- card bar, also when a bot has the hand by now. Combat forgets their build itself.
function HandService.forget(id: number)
	if rejects[id] then
		deps.log(`[Hands] rejects id={id} count={rejects[id]}`)
	end
	seats[id], limits[id], rejects[id] = nil, nil, nil
	AimedCurses.forget(id)
	if deps.enabled() then
		deps.sendHand(id, { cards = {} })
	end
end

-- Entries kept per player, for leak specs.
function HandService.trackedCount(): number
	local count = 0
	for _, list in { seats, limits, rejects } :: { { [number]: any } } do
		for _ in list do
			count += 1
		end
	end
	return count
end

-- Connected while hands are off too: Roblox queues events for a remote nobody listens to. `players`: the Players
-- service; the specs pass a stand-in.
function HandService.start(players: { PlayerAdded: RBXScriptSignal, PlayerRemoving: RBXScriptSignal }?)
	if started then
		return
	end
	started = true
	AimedCurses.onChanged(HandService.curseChanged)
	local from = players or Players
	Remotes.PlayCard.OnServerEvent:Connect(function(player: Player, payload: unknown)
		if player.Parent ~= nil then -- an event can arrive after the player left
			HandService.playCard(player, payload)
		end
	end)
	from.PlayerAdded:Connect(function(player)
		HandService.join(player.UserId)
	end)
	from.PlayerRemoving:Connect(function(player)
		-- deferred, so a bot taking the slot (RoundService.onLeaving, #22) gets the hand first, whatever order the
		-- PlayerRemoving handlers run in
		task.defer(HandService.forget, player.UserId)
	end)
end

return HandService
