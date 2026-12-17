--!strict
-- Who is in the match (#135), pure. A player who joins sits in the main menu and is NOT in the match: no spawn, no
-- draft offers, not counted for the Intermission, bot fill, round wins or rewards. Their client sends the SetReady
-- remote with { ready = true } when they press PLAY, and { ready = false } when they open the menu again; leaving
-- through the menu counts like leaving the server (out for the round, a bot may take the slot).
-- The request: rate limit first (per player, RequestsPerSecond in a one-second window, a NaN clock refused), then a
-- strict parse, then the rule: a change of state is acted on, a repeat is ignored. Over the limit nothing happens now,
-- but the latest wish is kept and applied when the window reopens (MatchEntryService), so the client's menu and the
-- server agree in the end.
-- Spec: tests/unit/server/Rounds/MatchEntry.spec.luau

export type Action = "Join" | "Leave" | "Ignore"
export type Reject = "RateLimited" | "BadPayload" | "Repeat"
export type Limit = { windowStart: number, count: number }

local MatchEntry = {}

-- An honest client sends one request per menu open and one per PLAY, and both take a tap or more each.
MatchEntry.RequestsPerSecond = 2

-- The ready flag from a SetReady payload: exactly `{ ready = <boolean> }`. nil: refuse. Never throws: a table with a
-- metatable is refused before it is read, and the keys are read raw with `next`.
function MatchEntry.parse(payload: unknown): boolean?
	if typeof(payload) ~= "table" or getmetatable(payload :: any) ~= nil then
		return nil
	end
	local key, ready = next(payload :: any)
	if key ~= "ready" or next(payload :: any, key) ~= nil or typeof(ready) ~= "boolean" then
		return nil
	end
	return ready
end

-- What a valid request does: PLAY from the menu joins, the menu from the match leaves, the same state again does
-- nothing.
function MatchEntry.decide(inMatch: boolean, ready: boolean): Action
	if ready and not inMatch then
		return "Join"
	elseif inMatch and not ready then
		return "Leave"
	end
	return "Ignore"
end

function MatchEntry.newLimit(): Limit
	return { windowStart = -math.huge, count = 0 }
end

-- Counts one request against a player's limit; false when over it. A NaN clock is refused.
local function allow(limit: Limit, now: number): boolean
	if now ~= now then
		return false
	end
	if now - limit.windowStart >= 1 then
		limit.windowStart = now
		limit.count = 0
	end
	if limit.count >= MatchEntry.RequestsPerSecond then
		return false
	end
	limit.count += 1
	return true
end

-- When a rate-limited player's window opens again.
function MatchEntry.reopensAt(limit: Limit): number
	return limit.windowStart + 1
end

-- One SetReady request from a player who is (`inMatch`) or isn't in the match. Returns the action and, when it is
-- "Ignore", why. A rate-limited request also returns what it asked for (nil if the payload is bad), so the caller
-- can apply the latest wish once the window reopens instead of leaving the client's menu out of step.
function MatchEntry.request(limit: Limit, inMatch: boolean, payload: unknown, now: number): (Action, Reject?, boolean?)
	if not allow(limit, now) then
		return "Ignore", "RateLimited", MatchEntry.parse(payload)
	end
	local ready = MatchEntry.parse(payload)
	if ready == nil then
		return "Ignore", "BadPayload"
	end
	local action: Action = MatchEntry.decide(inMatch, ready)
	local reason: Reject? = if action == "Ignore" then "Repeat" else nil
	return action, reason
end

return table.freeze(MatchEntry)
