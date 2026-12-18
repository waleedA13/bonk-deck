--!strict
-- SaveDeck requests (#104): a rate limit per player, then a strict parse of the payload, then the save, in that order.
-- Every request the limit lets through gets one answer (Types.DeckSaveResultPayload); one over the limit gets none,
-- so a flood can't turn into a flood of replies. The deck rules themselves run in DataService.saveDeck.
-- Spec: tests/unit/server/Data/DeckRequests.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local ShotRules = require(script.Parent.Parent.Combat.ShotRules)
local Types = require(ReplicatedStorage.Shared.Types)

local MAX_CARD_ID_LENGTH = 64 -- bytes; card ids are short PascalCase names

-- DataService.saveDeck, injected so specs can pass a fake.
export type Save = (player: Player, slot: number, cards: { string }) -> (boolean, Types.DeckRefusal?, string?)

local DeckRequests = {}
DeckRequests.__index = DeckRequests

export type DeckRequests = typeof(setmetatable({} :: { _limits: { [number]: ShotRules.Limit } }, DeckRequests))

-- Exactly `{ slot, cards }`: no metatables, no other keys; `slot` a whole number from 1 to MaxSavedDecks; `cards` a
-- list (keys 1 to n, n at most MaxCards) of valid UTF-8 strings of at most 64 bytes. Repeated ids are copies, so
-- they stay: the copy limit is DeckRules' job. Returns the slot and a fresh list, or nil when anything is off.
-- Never throws and never runs a metamethod.
function DeckRequests.parse(payload: unknown): (number?, { string }?)
	if type(payload) ~= "table" or getmetatable(payload :: any) ~= nil then
		return nil, nil
	end
	local keys = 0
	for key in payload :: any do
		keys += 1
		if (key ~= "slot" and key ~= "cards") or keys > 2 then
			return nil, nil
		end
	end
	local slot = rawget(payload :: any, "slot")
	local list = rawget(payload :: any, "cards")
	if type(slot) ~= "number" or slot ~= math.floor(slot) or slot < 1 or slot > Config.Deck.MaxSavedDecks then
		return nil, nil -- NaN fails the floor check, infinities the range
	end
	if type(list) ~= "table" or getmetatable(list) ~= nil then
		return nil, nil
	end
	local count = 0
	for key in list do
		count += 1
		if count > Config.Deck.MaxCards or type(key) ~= "number" then
			return nil, nil
		end
	end
	local cards: { string } = table.create(count)
	for i = 1, count do
		local id = rawget(list, i)
		if type(id) ~= "string" or #id > MAX_CARD_ID_LENGTH or utf8.len(id) == nil then
			return nil, nil -- also catches a hole or a key outside 1 to count
		end
		cards[i] = id
	end
	return slot, cards
end

function DeckRequests.new(): DeckRequests
	return setmetatable({ _limits = {} }, DeckRequests)
end

-- The SaveDeck handler. `now` is in seconds (os.clock on the server). Returns the answer to send, or nil when the
-- request is over the rate limit (then nothing is sent and nothing is saved).
function DeckRequests.handle(
	self: DeckRequests,
	player: Player,
	payload: unknown,
	now: number,
	save: Save
): Types.DeckSaveResultPayload?
	local limit = self._limits[player.UserId] or ShotRules.newLimit()
	self._limits[player.UserId] = limit
	if not ShotRules.allowRequest(limit, now, Config.Deck.SaveRequestsPerSecond) then
		return nil
	end
	local slot, cards = DeckRequests.parse(payload)
	if slot == nil or cards == nil then
		return { ok = false, reason = "BadPayload" }
	end
	local ok: boolean, reason: Types.DeckRefusal?, cardId: string? = save(player, slot, cards)
	return { ok = ok, reason = reason, cardId = cardId }
end

-- Players.PlayerRemoving: drop the player's rate limit.
function DeckRequests.forget(self: DeckRequests, player: Player)
	self._limits[player.UserId] = nil
end

-- How many players have a rate limit kept, for specs to catch leaks.
function DeckRequests.trackedCount(self: DeckRequests): number
	local n = 0
	for _ in self._limits do
		n += 1
	end
	return n
end

return DeckRequests
