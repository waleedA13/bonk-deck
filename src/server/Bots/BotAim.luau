--!strict
-- How a bot aims (#22), pure. A new target costs a reaction delay before the first shot, and the aim error starts
-- wide and narrows while the bot keeps the target, down to a floor; being hit widens it again. Shots are sampled
-- inside the error cone, so bots miss more at range, like players. Numbers in BotConfig.Aim, and the slower and wider
-- ones for a target in their first match in BotConfig.FirstMatchAim (#332).
-- Spec: tests/unit/server/Bots/BotAim.spec.luau
local CombatConfig = require(script.Parent.Parent.Combat.CombatConfig)
local PositionHistory = require(script.Parent.Parent.Combat.PositionHistory)
local BotConfig = require(script.Parent.BotConfig)

local AIM = BotConfig.Aim

export type Aim = {
	target: number?,
	readyAt: number, -- server time the bot may first shoot at `target`
	errorDeg: number,
	firstMatch: boolean, -- `target` is a player in their first match
}

local BotAim = {}

-- The reaction and error numbers against the bot's current target.
local function numbers(aim: Aim)
	return if aim.firstMatch then BotConfig.FirstMatchAim else AIM
end

function BotAim.new(): Aim
	return { target = nil, readyAt = math.huge, errorDeg = AIM.StartErrorDeg, firstMatch = false }
end

-- Looks at `target` at time `now`; `firstMatch` when that is a player in their first match. A new target restarts the
-- reaction delay and the wide error.
function BotAim.acquire(aim: Aim, target: number, now: number, rng: Random, firstMatch: boolean?)
	aim.firstMatch = firstMatch == true -- also for the target it has: their save may load late
	if aim.target == target then
		return
	end
	aim.target = target
	local n = numbers(aim)
	aim.readyAt = now + rng:NextNumber(n.ReactionMin, n.ReactionMax)
	aim.errorDeg = n.StartErrorDeg
end

-- Lost sight of every target.
function BotAim.drop(aim: Aim)
	aim.target = nil
	aim.readyAt = math.huge
end

function BotAim.canFire(aim: Aim, now: number): boolean
	return aim.target ~= nil and now >= aim.readyAt
end

-- `dt` seconds more on the same target: the error halves its distance to the floor every half-life.
function BotAim.settle(aim: Aim, dt: number)
	local floor = numbers(aim).FloorErrorDeg
	aim.errorDeg = floor + (aim.errorDeg - floor) * 0.5 ^ (dt / AIM.HalfLifeSeconds)
end

-- The bot was hit.
function BotAim.disturb(aim: Aim)
	aim.errorDeg = math.max(aim.errorDeg, numbers(aim).HitErrorDeg)
end

-- How old the bot's picture of a target `distance` studs away is, in seconds: it aims where the target was that long ago.
-- The base delay plus the time the gun's shot used to fly (#309, BotConfig.Aim.LostFlightSpeed).
function BotAim.trackingLag(weaponId: string?, distance: number): number
	local speed = if weaponId then AIM.LostFlightSpeed[weaponId] else nil
	return AIM.TrackingLagSeconds + (if speed then distance / speed else 0)
end

-- Where a bot sees a target at time `t` with a delay of `lag` seconds: where the target was then. When its positions
-- (`ring`) don't go back that far, as in the first second of a round, the oldest one kept, so a bot is never quicker than
-- its delay lets it be; `now`, where the target is, only when there are none.
function BotAim.seenAt(ring: PositionHistory.Ring?, t: number, lag: number, now: Vector3): Vector3
	if not ring then
		return now
	end
	return PositionHistory.at(ring, t - lag) or PositionHistory.oldest(ring) or now
end

-- The point a bot standing at `from` aims at on a target (#307), from its root and its head's height above that: just
-- under the neck, so a bot's normal shots are body shots on every skin. 0.9 above the root on the default body.
-- When Low cover in front leaves no room for a shot at the body, the bot aims at OverCover. `isClear` says whether a shot
-- of `radius` gets from `from` to a point. It is asked for a line that ends CoverMargin under the aim point, because a
-- bot's shots spread, and only up to where the shot meets the body, so cover the target leans on, behind or beside it,
-- doesn't count.
function BotAim.aimPoint(
	from: Vector3,
	root: Vector3,
	headOffset: number,
	radius: number,
	isClear: (to: Vector3) -> boolean
): Vector3
	local height = headOffset - CombatConfig.HeadRadius - AIM.UnderNeck
	local body = root + Vector3.new(0, height, 0)
	if height >= AIM.OverCover then
		return body
	end
	local path = body - from
	local flight = path.Magnitude - CombatConfig.HitboxRadius - radius
	local low = path - Vector3.new(0, AIM.CoverMargin, 0)
	if flight <= 0 or isClear(from + low.Unit * flight) then
		return body
	end
	return root + Vector3.new(0, AIM.OverCover, 0)
end

-- A unit direction from `from` toward `at`, off by up to `errorDeg` (uniform over the cone's disk).
function BotAim.direction(from: Vector3, at: Vector3, errorDeg: number, rng: Random): Vector3
	local forward = (at - from).Unit
	if errorDeg <= 0 then
		return forward
	end
	local frame = CFrame.lookAt(Vector3.zero, forward)
	local radius = math.tan(math.rad(errorDeg)) * math.sqrt(rng:NextNumber())
	local theta = rng:NextNumber() * 2 * math.pi
	local offset = frame.RightVector * (math.cos(theta) * radius) + frame.UpVector * (math.sin(theta) * radius)
	return (forward + offset).Unit
end

return table.freeze(BotAim)
