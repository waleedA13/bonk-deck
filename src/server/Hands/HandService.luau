--!strict
-- Playing cards from the hand (#105): who holds which cards, and the PlayCard remote. The rules of a hand (deal,
-- carry-over, taking a card out) are HandRules; what a card does is CardBuild; this decides whether a play stands.
--   A play stands when hands are on, the player is alive in a running round and the card is in their hand. It leaves
--     the hand, joins their cards of this round (at the card levels they had at their first play of it, so a pack
--     opened mid-round changes nothing) and goes into combat at once.
--   Refused, with the card kept: a Curse (#106 gives it a target) and a weapon card for the weapon already in
--     slot 2 (#177). The other weapon's card replaces slot 2, also when it was played before.
--   The owner alone hears their hand (HandState): after a deal, a play, and a refusal, since the client takes the
--     card out of its bar before it asks. Over the rate limit there is no reply. Everyone hears CardPlayed.
-- Nothing here yields, so a card can't be played twice between the check and the change.
-- Not wired to the round loop yet: `give` (a dealt hand), `endRound` and bots' `play` are for the next part of #105.
-- While Config.Hands.Enabled is false the remote is read and dropped.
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
	| "WeaponHeld"

-- Everything the service touches outside itself; specs pass fakes through `use`.
export type Deps = {
	enabled: () -> boolean,
	clock: () -> number, -- server time
	inRound: (id: number) -> boolean, -- a round is running and they are in the match
	alive: (id: number) -> boolean,
	cardWeapon: (id: number) -> string?, -- the weapon in slot 2
	levelsOf: (id: number) -> CardBuild.Levels?, -- nil (bots, saves not loaded): every card at level 1
	setBuild: (id: number, build: CardBuild.Build, now: number, atOnce: boolean?) -> (),
	sendHand: (id: number, payload: Types.HandStatePayload) -> (),
	sendPlayed: (payload: Types.CardPlayedPayload) -> (),
	log: (line: string) -> (),
}

type Seat = {
	hand: HandRules.Hand,
	played: { CardTypes.Card }, -- this round's cards, in order
	levels: CardBuild.Levels?, -- read at the first play of the round
}

local deps: Deps = {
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
	cardWeapon = WeaponStats.cardWeapon,
	levelsOf = function(id)
		local player = Players:GetPlayerByUserId(id)
		return if player then DataRuntime.cardLevels(player) else nil
	end,
	setBuild = CombatService.setBuild,
	sendHand = function(id, payload)
		local player = Players:GetPlayerByUserId(id)
		if player then
			Remotes.HandState:FireClient(player, payload)
		end
	end,
	sendPlayed = function(payload)
		Remotes.CardPlayed:FireAllClients(payload)
	end,
	log = function(line)
		print(line)
	end,
}

local seats: { [number]: Seat } = {}
local limits: { [number]: ShotRules.Limit } = {}
local rejects: { [number]: number } = {}
local started = false

local HandService = {}

function HandService.use(fakes: Deps)
	deps = fakes
end

-- Sorted, as the card bar expects it (feel's DraftModel.handIds): equal cards sit together.
local function send(id: number, refused: Reject?)
	local seat = seats[id]
	if seat then
		local cards = table.clone(seat.hand.cards)
		table.sort(cards)
		deps.sendHand(id, { cards = cards, character = seat.hand.character, refused = refused })
	end
end

-- Gives a participant their dealt hand, before the round starts: no card counts as played yet.
function HandService.give(id: number, hand: HandRules.Hand)
	seats[id] = { hand = hand, played = {}, levels = nil }
	send(id)
end

-- Why `cardId` can't be played now, or nil and the card. #106: a Curse with a valid target passes here.
local function check(id: number, seat: Seat?, cardId: string): (Reject?, CardTypes.Card?)
	if not deps.inRound(id) then
		return "NotInRound", nil
	elseif not deps.alive(id) then
		return "NotAlive", nil
	end
	local card = Cards.get(cardId)
	if seat == nil or card == nil or (seat.hand.character ~= cardId and table.find(seat.hand.cards, cardId) == nil) then
		return "NotHeld", nil
	elseif card.type == "Curse" then
		return "NeedsTarget", nil
	elseif Stacking.wouldAddNothing(card, 0, deps.cardWeapon(id) or "") then
		return "WeaponHeld", nil -- only a weapon card can add nothing on its 1st copy
	end
	return nil, card
end

-- Plays a card for a participant (the remote below; bots call it in a later part). A refusal changes nothing.
function HandService.play(id: number, cardId: string, now: number?): (boolean, Reject?)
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
	send(id)
	deps.sendPlayed({ playerId = id, cardId = cardId })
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
	local cardId = DraftSession.parsePick(payload) -- the same strict { cardId } as a draft pick
	local ok: boolean, reason: Reject? = false, "BadPayload"
	if cardId then
		ok, reason = HandService.play(id, cardId, now)
	end
	if not ok then
		rejects[id] = (rejects[id] or 0) + 1
		send(id, reason)
	end
	return ok, reason
end

-- The round is over: the cards played in it are gone from every build. Unplayed cards stay in the hand. Bodies keep
-- their health until the next one, as in the draft.
function HandService.endRound()
	local now = deps.clock()
	for id, seat in seats do
		if #seat.played > 0 then
			table.clear(seat.played)
			seat.levels = nil
			deps.setBuild(id, CardBuild.new({}), now)
		end
	end
end

-- A player left: nothing about them stays. Combat forgets their build itself.
function HandService.forget(id: number)
	if rejects[id] then
		deps.log(`[Hands] rejects id={id} count={rejects[id]}`)
	end
	seats[id], limits[id], rejects[id] = nil, nil, nil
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

-- Connected while hands are off too: Roblox queues events for a remote nobody listens to.
function HandService.start()
	if started then
		return
	end
	started = true
	Remotes.PlayCard.OnServerEvent:Connect(function(player: Player, payload: unknown)
		if player.Parent ~= nil then -- an event can arrive after the player left
			HandService.playCard(player, payload)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		HandService.forget(player.UserId)
	end)
end

return HandService
