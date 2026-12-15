--!strict
-- Pure checks on a Fire request (#4). No services, no clocks: callers pass the time and the ping, so every
-- rejection path is unit tested. Every field of a Fire payload is a client claim (Types.FirePayload).
-- Spec: tests/unit/server/Combat/ShotRules.spec.luau

local CombatConfig = require(script.Parent.CombatConfig)

local ShotRules = {}

export type Reject =
	"RateLimited"
	| "BadPayload"
	| "BadShotId"
	| "BadOrigin"
	| "BadDirection"
	| "BadTime"
	| "ShotIdNotNewer"
	| "NotAlive"
	| "TooFast"
	| "Reloading"
	| "TooManyLive"
	| "OriginFar"
	| "OriginBlocked"

-- A Fire payload after its shape and values were checked.
export type Fire = { shotId: number, origin: Vector3, direction: Vector3, firedAt: number }

export type FireGate = { nextShotAt: number }
export type Limit = { windowStart: number, count: number }

local FIRE_KEYS = { shotId = true, origin = true, direction = true, firedAt = true }
local FIRE_KEY_COUNT = 4

local function isFinite(n: number): boolean
	return n == n and n ~= math.huge and n ~= -math.huge
end

local function isFiniteVector(v: Vector3): boolean
	return isFinite(v.X) and isFinite(v.Y) and isFinite(v.Z)
end

-- True when `value` is a table with exactly the Fire keys. Stops counting past the expected number, so a huge
-- table costs no more than a small one.
local function hasFireKeys(value: { [any]: any }): boolean
	local count = 0
	for key in value do
		count += 1
		if count > FIRE_KEY_COUNT or not FIRE_KEYS[key] then
			return false
		end
	end
	return count == FIRE_KEY_COUNT
end

-- Checks the type, size and finiteness of every field. Returns a clean copy (never the client's table) or a reason.
function ShotRules.parseFire(value: unknown): (Fire?, Reject?)
	if typeof(value) ~= "table" or not hasFireKeys(value :: any) then
		return nil, "BadPayload"
	end
	local t = value :: { [string]: unknown }

	local shotId = t.shotId
	if
		typeof(shotId) ~= "number"
		or not isFinite(shotId)
		or shotId ~= math.floor(shotId)
		or shotId < 1
		or shotId > CombatConfig.MaxShotId
	then
		return nil, "BadShotId"
	end

	local origin = t.origin
	if typeof(origin) ~= "Vector3" or not isFiniteVector(origin) then
		return nil, "BadOrigin"
	end
	local limit = CombatConfig.MaxCoordinate
	if math.abs(origin.X) > limit or math.abs(origin.Y) > limit or math.abs(origin.Z) > limit then
		return nil, "BadOrigin"
	end

	local direction = t.direction
	if typeof(direction) ~= "Vector3" or not isFiniteVector(direction) then
		return nil, "BadDirection"
	end
	local length = direction.Magnitude
	if not (length > 0.99 and length < 1.01) then
		return nil, "BadDirection"
	end

	local firedAt = t.firedAt
	if typeof(firedAt) ~= "number" or not isFinite(firedAt) then
		return nil, "BadTime"
	end

	return { shotId = shotId, origin = origin, direction = direction.Unit, firedAt = firedAt }, nil
end

-- A shot id must be newer than the player's last accepted one, by at most MaxShotIdGap.
function ShotRules.checkShotId(lastShotId: number, shotId: number): boolean
	return shotId > lastShotId and shotId - lastShotId <= CombatConfig.MaxShotIdGap
end

local function cleanPing(ping: number): number
	return if isFinite(ping) and ping > 0 then ping else 0
end

-- How far back the shooter saw other players when it fired: half its round-trip ping (the server to client
-- leg) plus the client's interpolation delay, capped at MaxRewindSeconds.
function ShotRules.rewindSeconds(ping: number): number
	return math.min(cleanPing(ping) / 2 + CombatConfig.InterpDelaySeconds, CombatConfig.MaxRewindSeconds)
end

-- The target rewind for a shot fired at `startedAt` (the clamped fire time) and received at `receivedAt`, so the
-- TOTAL look-back (the fire time backdate plus the target rewind) stays within MaxRewindSeconds.
function ShotRules.targetRewind(ping: number, receivedAt: number, startedAt: number): number
	local backdate = math.max(receivedAt - startedAt, 0)
	return math.max(math.min(ShotRules.rewindSeconds(ping), CombatConfig.MaxRewindSeconds - backdate), 0)
end

-- The time the server simulates the shot from. The client's claim is kept only inside
-- [receivedAt - window, receivedAt], where the window is half its round-trip ping plus a small slack, capped.
function ShotRules.clampFiredAt(firedAt: number, receivedAt: number, ping: number): number
	local window = math.min(cleanPing(ping) / 2 + CombatConfig.FiredAtSlackSeconds, CombatConfig.MaxRewindSeconds)
	return math.clamp(firedAt, receivedAt - window, receivedAt)
end

function ShotRules.newFireGate(): FireGate
	return { nextShotAt = -math.huge }
end

-- The fire-rate bank: a shot is allowed if it arrives no more than FireRateGraceSeconds before the player's next
-- slot. Each accepted shot books the next slot one interval later, counted from the later of the slot and now,
-- so bunched shots get through but the sustained rate never beats `interval`. A rejected shot books nothing.
function ShotRules.allowShot(gate: FireGate, now: number, interval: number): boolean
	if now < gate.nextShotAt - CombatConfig.FireRateGraceSeconds then
		return false
	end
	gate.nextShotAt = math.max(gate.nextShotAt, now) + interval
	return true
end

function ShotRules.newLimit(): Limit
	return { windowStart = -math.huge, count = 0 }
end

-- Counts one request against a player's limit: a fixed one-second window, the rest of the window is dropped
-- unread. Runs before any other check.
function ShotRules.allowRequest(limit: Limit, now: number): boolean
	if now - limit.windowStart >= 1 then
		limit.windowStart = now
		limit.count = 0
	end
	if limit.count >= CombatConfig.MaxRequestsPerSecond then
		return false
	end
	limit.count += 1
	return true
end

-- `distance` is from the claimed origin to the nearest position the server had for the shooter around the
-- time of the shot (math.huge when it had none). NaN fails the comparison, so it is rejected too.
function ShotRules.originOk(distance: number): boolean
	return distance <= CombatConfig.MaxOriginOffset
end

return ShotRules
