--!strict
-- How a bot aims (#22), pure. A new target costs a reaction delay before the first shot, and the aim error starts
-- wide and narrows while the bot keeps the target, down to a floor; being hit widens it again. Shots are sampled
-- inside the error cone, so bots miss more at range, like players. Numbers in BotConfig.Aim.
-- Spec: tests/unit/server/Bots/BotAim.spec.luau
local BotConfig = require(script.Parent.BotConfig)

local AIM = BotConfig.Aim

export type Aim = {
	target: number?,
	readyAt: number, -- server time the bot may first shoot at `target`
	errorDeg: number,
}

local BotAim = {}

function BotAim.new(): Aim
	return { target = nil, readyAt = math.huge, errorDeg = AIM.StartErrorDeg }
end

-- Looks at `target` at time `now`. A new target restarts the reaction delay and the wide error.
function BotAim.acquire(aim: Aim, target: number, now: number, rng: Random)
	if aim.target == target then
		return
	end
	aim.target = target
	aim.readyAt = now + rng:NextNumber(AIM.ReactionMin, AIM.ReactionMax)
	aim.errorDeg = AIM.StartErrorDeg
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
	local floor = AIM.FloorErrorDeg
	aim.errorDeg = floor + (aim.errorDeg - floor) * 0.5 ^ (dt / AIM.HalfLifeSeconds)
end

-- The bot was hit.
function BotAim.disturb(aim: Aim)
	aim.errorDeg = math.max(aim.errorDeg, AIM.HitErrorDeg)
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
