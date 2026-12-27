--!strict
-- Playing cards from the hand (#105): who holds which cards, and the PlayCard remote. The rules of a hand (deal,
-- carry-over, taking a card out) are HandRules; what a card does is CardBuild; this decides whether a play stands.
--   A play stands when hands are on, the player is alive in a running round and the card is in their hand. It leaves
--     the hand, joins their cards of this round (at the card levels they had at their first play of it, so a pack
--     opened mid-round changes nothing) and goes into combat at once.
--   Refused, with the card kept: a Curse (#106 gives it a target) and any card that would add nothing now
--     (hatimthegoat-ui, 2026-12-23): a 2nd Banana Drop, a 3rd Triple Jump, an Underdog Arc while level with the
--     Leader (#205), a weapon card for the weapon already in slot 2 (#177). The other weapon's card replaces slot 2,
--     also when it was played before.
--   The owner alone hears their hand (HandState): after a deal, a play, and a refusal, since the client takes the
--     card out of its bar before it asks. Over the rate limit there is no reply. Everyone hears CardPlayed.
--   The client numbers its requests and each reply says which one it answers, so the bar can keep hiding the cards it
--     is still waiting on. A card id couldn't: two copies of one card look the same, and a request over the limit
--     gets no reply. The number is only echoed to its sender; nothing here trusts it.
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
	| "NeedsTarget"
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
	remotes: { HandState: RemoteEvent, CardPlayed: RemoteEvent },
	playerOf: (id: number) -> Player?
): Deps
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
			local player = if to then playerOf(to) else nil
			if player then
				remotes.CardPlayed:FireClient(player, payload)
			elseif to == nil then
				remotes.CardPlayed:FireAllClients(payload)
			end
		end,
		countPlay = function(id)
			MatchStats.cardPicked(id)
			local player = playerOf(id)
			if player then
				DataRuntime.cardPicked(player)
			end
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

-- Why `cardId` can't be played now, or nil and the card. #106: a Curse with a valid target passes here.
local function check(id: number, seat: Seat?, cardId: string): (Reject?, CardTypes.Card?)
	if not deps.inRound(id) then
		return "NotInRound", nil
	elseif not deps.alive(id) then
		return "NotAlive", nil
	end
	local card = deps.cardOf(cardId)
	if seat == nil or card == nil or (seat.hand.character ~= cardId and table.find(seat.hand.cards, cardId) == nil) then
		return "NotHeld", nil
	elseif card.type == "Curse" then
		return "NeedsTarget", nil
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

-- The card id and request number from a PlayCard payload, or nil unless it is exactly { cardId, request }: the id as
-- strict as a draft pick's, the number whole and from 1 to MAX_REQUEST. Never throws and runs no metamethod.
local MAX_REQUEST = 2 ^ 31 - 1
local function parse(payload: unknown): (string?, number?)
	if typeof(payload) ~= "table" or getmetatable(payload :: any) ~= nil then
		return nil, nil
	end
	for key in next, payload :: any do
		if key ~= "cardId" and key ~= "request" then
			return nil, nil
		end
	end
	local request = (payload :: any).request
	-- NaN and infinity fail the whole number test
	if typeof(request) ~= "number" or request % 1 ~= 0 or request < 1 or request > MAX_REQUEST then
		return nil, nil
	end
	return DraftSession.parsePick({ cardId = (payload :: any).cardId }), request
end

-- Plays a card for a participant (the remote below, and bots through HandRounds). A refusal changes nothing.
-- `request`: the client's number for this play, for the reply.
function HandService.play(id: number, cardId: string, now: number?, request: number?): (boolean, Reject?)
	if not deps.enabled() then
		return false, "Off"
	end
	local seat = seats[id]
	local reason: Reject?, card = check(id, seat, cardId)
	if reason or card == nil then
		return false, reason
	end
	HandRules.play(seat.hand, cardId)
	if #seat.played == 0 then
		seat.levels = deps.levelsOf(id)
	end
	table.insert(seat.played, card)
	deps.setBuild(id, CardBuild.new(seat.played, seat.levels), now or deps.clock(), true)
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
	local cardId, request = parse(payload)
	local ok: boolean, reason: Reject? = false, "BadPayload"
	if cardId then
		ok, reason = HandService.play(id, cardId, now, request)
	end
	if not ok then
		rejects[id] = (rejects[id] or 0) + 1
		send(id, if cardId then request else nil, reason)
	end
	return ok, reason
end

-- The round is over: the cards played in it are gone from every build. Unplayed cards stay in the hand. Bodies keep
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
end

-- #22: a bot takes a leaver's slot: their hand, and the cards they played this round (counted for the leaver
-- already, #25). Clients drop a leaver's cards, so they hear them again under the bot. A bot has no card levels.
function HandService.adopt(fromId: number, toId: number)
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

-- A player joined the server: the cards already played this round, as the draft does with its picks.
function HandService.join(id: number)
	for owner, seat in seats do
		for _, card in seat.played do
			deps.sendPlayed({ playerId = owner, cardId = card.id }, id)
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
