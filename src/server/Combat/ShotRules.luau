--!strict
-- Pure checks on a Fire request (#4), and on the Dodge and PickWeapon requests (#12). No services, no clocks:
-- callers pass the time and the ping, so every rejection path is unit tested. Every field of a payload is a client
-- claim (Types.FirePayload, DodgePayload, PickWeaponPayload).
-- Spec: tests/unit/server/Combat/ShotRules.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(script.Parent.CombatConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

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
	| "BadWeapon"
	| "NoCharges"
	| "TooSoon"
	| "NotHeld" -- #177: a PickWeapon for a weapon the player holds no weapon card for

-- A Fire payload after its shape and values were checked.
export type Fire = { shotId: number, origin: Vector3, direction: Vector3, aim: Vector3?, firedAt: number }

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

	return { shotId = shotId, origin = origin, direction = direction.Unit, aim = nil, firedAt = firedAt }, nil
end

function ShotRules.aimDirection(_chest: Vector3, direction: Vector3, _aim: Vector3?): Vector3
	return direction
end

-- A shot id must be newer than the player's last accepted one, by at most MaxShotIdGap. With none accepted yet (nil:
-- a fresh state, also after MENU forgot the old one while the client's ids kept counting, #162) any valid id is the
-- first; parseFire already bounds it to 1..MaxShotId.
function ShotRules.checkShotId(lastShotId: number?, shotId: number): boolean
	if lastShotId == nil then
		return true
	end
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
-- unread. Runs before any other check. `max` is the remote's own limit (default: the Fire limit).
function ShotRules.allowRequest(limit: Limit, now: number, max: number?): boolean
	if now - limit.windowStart >= 1 then
		limit.windowStart = now
		limit.count = 0
	end
	if limit.count >= (max or CombatConfig.MaxRequestsPerSecond) then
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

-- A weapon's own damage multiplier on one hit (#114): its last-shot boost when the shot emptied the magazine, times
-- its headshot multiplier on a headshot. The cap (CombatConfig.MaxHitMultiplier) is for the two stacking, so it only
-- applies to a headshot: a body hit keeps its full last-shot boost.
function ShotRules.hitMultiplier(
	weapon: { lastShotMultiplier: number, headshotMultiplier: number },
	boosted: boolean,
	headshot: boolean
): number
	local boost = if boosted then weapon.lastShotMultiplier else 1
	if not headshot then
		return boost
	end
	return math.min(boost * weapon.headshotMultiplier, CombatConfig.MaxHitMultiplier)
end

-- A Dodge payload (#12): exactly `{ direction }`, a finite Vector3 with some sideways length. Returns it flattened to
-- a sideways unit vector (the server only echoes it in Dodged for the animation; it never moves anyone).
function ShotRules.parseDodge(value: unknown): ({ direction: Vector3 }?, Reject?)
	if typeof(value) ~= "table" then
		return nil, "BadPayload"
	end
	local count = 0
	for key in value :: any do
		count += 1
		if count > 1 or key ~= "direction" then
			return nil, "BadPayload"
		end
	end
	if count ~= 1 then
		return nil, "BadPayload"
	end
	local direction = (value :: any).direction
	if typeof(direction) ~= "Vector3" or not isFiniteVector(direction) then
		return nil, "BadDirection"
	end
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 0.1 or flat.Magnitude > CombatConfig.MaxCoordinate then
		return nil, "BadDirection"
	end
	return { direction = flat.Unit }, nil
end

-- A PickWeapon payload (#12): exactly `{ weaponId }`, a short string that is a key of the weapon config. Returns
-- the id.
function ShotRules.parsePickWeapon(value: unknown): (string?, Reject?)
	if typeof(value) ~= "table" then
		return nil, "BadPayload"
	end
	local count = 0
	for key in value :: any do
		count += 1
		if count > 1 or key ~= "weaponId" then
			return nil, "BadPayload"
		end
	end
	if count ~= 1 then
		return nil, "BadPayload"
	end
	local weaponId = (value :: any).weaponId
	if typeof(weaponId) ~= "string" or #weaponId > 64 or rawget(WeaponConfig.Weapons :: any, weaponId) == nil then
		return nil, "BadWeapon"
	end
	return weaponId, nil
end

return ShotRules
