--!strict
-- Pure checks on a Fire request (#4), and on the Dodge, PickWeapon (#12) and InputDevice (#309) requests. No services,
-- no clocks: callers pass the time and the ping, so every rejection path is unit tested. Every field of a payload is a
-- client claim (Types.FirePayload, DodgePayload, PickWeaponPayload, InputDevicePayload).
-- Spec: tests/unit/server/Combat/ShotRules.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(script.Parent.CombatConfig)
local Types = require(ReplicatedStorage.Shared.Types)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local ShotRules = {}

export type Reject =
	"RateLimited"
	| "BadPayload"
	| "BadShotId"
	| "BadOrigin"
	| "BadDirection"
	| "BadAim"
	| "BadTime"
	| "ShotIdNotNewer"
	| "NotAlive"
	| "TooFast"
	| "Reloading"
	| "Full" -- #351: a Reload with no shot missing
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
local FIRE_KEY_COUNT = 4 -- `aim` (#221) comes on top and may be left out: bots aim from their real position

local function isFinite(n: number): boolean
	return n == n and n ~= math.huge and n ~= -math.huge
end

local function isFiniteVector(v: Vector3): boolean
	return isFinite(v.X) and isFinite(v.Y) and isFinite(v.Z)
end

local function insideWorld(v: Vector3): boolean
	local limit = CombatConfig.MaxCoordinate
	return math.abs(v.X) <= limit and math.abs(v.Y) <= limit and math.abs(v.Z) <= limit
end

-- True when `value` is a table with exactly the Fire keys, `aim` or not. Stops counting past the expected number, so
-- a huge table costs no more than a small one.
local function hasFireKeys(value: { [any]: any }): boolean
	local count = 0
	for key in value do
		if key ~= "aim" then
			count += 1
			if count > FIRE_KEY_COUNT or not FIRE_KEYS[key] then
				return false
			end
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
	if typeof(origin) ~= "Vector3" or not isFiniteVector(origin) or not insideWorld(origin) then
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

	local aim = t.aim
	if aim ~= nil and (typeof(aim) ~= "Vector3" or not isFiniteVector(aim) or not insideWorld(aim)) then
		return nil, "BadAim"
	end

	local firedAt = t.firedAt
	if typeof(firedAt) ~= "number" or not isFinite(firedAt) then
		return nil, "BadTime"
	end

	return { shotId = shotId, origin = origin, direction = direction.Unit, aim = aim :: Vector3?, firedAt = firedAt },
		nil
end

-- The direction the server fires in (#221): from its own `chest` of the shooter to the point the client aimed at. Its
-- copy of a moving player trails their screen by a few studs, so the client's `direction` from there would pass beside
-- the target by that gap. A client may already pick any direction, so picking a point gives it nothing new. The
-- client's `direction` stays when there is no point, or when it is within MinAimDistance of the chest.
function ShotRules.aimDirection(chest: Vector3, direction: Vector3, aim: Vector3?): Vector3
	if not aim or (aim - chest).Magnitude < CombatConfig.MinAimDistance then
		return direction
	end
	return (aim - chest).Unit
end

-- How much of the way to `aim` a shot from `from` still had left when it ended at `stop`.
local function shortOf(from: Vector3, stop: Vector3, aim: Vector3): number
	return math.max((aim - from).Magnitude - (stop - from).Magnitude, 0)
end

-- #309: whether the server's shot hit cover its shooter had already left on their own screen: the line from the muzzle
-- they claimed (`claimed`, ends at `claimedStop`) gets more than LeavingCoverGap closer to the point they aimed at than the
-- line from the server's muzzle (`muzzle`, ends at `stop`). Both are lines with no thickness: a shot's own size stops it
-- early at a floor or along a wall, by more the lower its muzzle, and that is no cover. The claim is the client's, so this
-- is only for counting, never for the hit.
function ShotRules.leftCover(
	muzzle: Vector3,
	stop: Vector3,
	claimed: Vector3,
	claimedStop: Vector3,
	aim: Vector3
): boolean
	return shortOf(muzzle, stop, aim) - shortOf(claimed, claimedStop, aim) > CombatConfig.LeavingCoverGap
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

-- When the server says the shot was fired. The client's claim is kept only inside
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

-- An InputDevice payload (#309): exactly `{ device }`, one of the three names. nil for anything else.
function ShotRules.parseInputDevice(value: unknown): Types.InputDevice?
	if typeof(value) ~= "table" then
		return nil
	end
	for key in value :: any do
		if key ~= "device" then
			return nil
		end
	end
	local device = (value :: any).device
	return if device == "Touch" or device == "Gamepad" or device == "Mouse" then device else nil
end

return ShotRules
