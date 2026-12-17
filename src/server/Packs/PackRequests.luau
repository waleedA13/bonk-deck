--!strict
-- OpenPack requests (#107): a rate limit per player, then the payload check, then the open, in that order, with no
-- yield in between. The request carries nothing: anything sent with it is BadPayload, so a client can't pick a pack,
-- a card or a count. Every request the limit lets through gets one answer (Types.PackResultPayload); one over the
-- limit gets none, so a flood can't turn into a flood of replies. The roll and the save are DataService.openPack's.
-- Spec: tests/unit/server/Packs/PackRequests.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local ShotRules = require(script.Parent.Parent.Combat.ShotRules)
local Types = require(ReplicatedStorage.Shared.Types)

-- DataService.openPack, injected so specs can pass a fake: ok, the refusal, the cards and the packs left.
export type Open = (player: Player) -> (boolean, Types.PackRefusal?, { Types.PackCard }?, number?)

local PackRequests = {}
PackRequests.__index = PackRequests

export type PackRequests = typeof(setmetatable({} :: { _limits: { [number]: ShotRules.Limit } }, PackRequests))

function PackRequests.new(): PackRequests
	return setmetatable({ _limits = {} }, PackRequests)
end

-- The OpenPack handler. `now` is in seconds (os.clock on the server). Returns the answer to send, or nil when the
-- request is over the rate limit (then nothing is sent and nothing opens).
function PackRequests.handle(
	self: PackRequests,
	player: Player,
	payload: unknown,
	now: number,
	open: Open
): Types.PackResultPayload?
	local limit = self._limits[player.UserId] or ShotRules.newLimit()
	self._limits[player.UserId] = limit
	if not ShotRules.allowRequest(limit, now, Config.Packs.OpenRequestsPerSecond) then
		return nil
	end
	if payload ~= nil then
		return { ok = false, reason = "BadPayload" }
	end
	local ok: boolean, reason: Types.PackRefusal?, cards: { Types.PackCard }?, packs: number? = open(player)
	return { ok = ok, reason = reason, cards = cards, packs = packs }
end

-- Players.PlayerRemoving: drop the player's rate limit.
function PackRequests.forget(self: PackRequests, player: Player)
	self._limits[player.UserId] = nil
end

-- How many players have a rate limit kept, for specs to catch leaks.
function PackRequests.trackedCount(self: PackRequests): number
	local n = 0
	for _ in self._limits do
		n += 1
	end
	return n
end

return PackRequests
