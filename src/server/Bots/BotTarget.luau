--!strict
-- Who a bot shoots at (#22, pure since #168). A target counts when it is within ViewRange and the bot can notice it:
-- in front (ViewDot), close enough to hear (HearRange), or already its target. `canShoot` (BotService's sight cast)
-- is asked only for those, since each ask is a cast. The nearest wins; the current target counts as
-- KeepTargetFactor of its distance, so the bot only switches for someone much closer.
-- Spec: tests/unit/server/Bots/BotTarget.spec.luau
local BotConfig = require(script.Parent.BotConfig)

local AIM = BotConfig.Aim

export type Target = {
	id: number,
	position: Vector3,
	firstMatch: boolean?, -- a player in their first match: bots aim worse at them (#332)
}
export type Viewer = {
	id: number, -- its own combatant id: never its own target
	position: Vector3,
	look: Vector3, -- where it faces (unit)
	current: number?, -- the id it is aiming at now
}

local BotTarget = {}

function BotTarget.pick(viewer: Viewer, targets: { Target }, canShoot: (Target) -> boolean): Target?
	local best: Target? = nil
	local bestScore = math.huge
	for _, target in targets do
		if target.id ~= viewer.id then
			local offset = target.position - viewer.position
			local distance = offset.Magnitude
			local current = viewer.current == target.id
			local inView = current or distance <= AIM.HearRange or viewer.look:Dot(offset.Unit) >= AIM.ViewDot
			if distance <= AIM.ViewRange and inView and canShoot(target) then
				local score = if current then distance * AIM.KeepTargetFactor else distance
				if score < bestScore then
					best, bestScore = target, score
				end
			end
		end
	end
	return best
end

return table.freeze(BotTarget)
