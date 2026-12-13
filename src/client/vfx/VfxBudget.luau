--!strict
-- The phone budget for every effect (#7). Numbers from vault Research/VFX/VFX Budget for Mobile and the
-- ragdoll-meme-party VFX kit (vault Design/VFX Kit.md): phones start at quality 0.6 with a 360 live-particle
-- cap, others' effects lose detail past 160 studs and are skipped past 220. Your own effects never are.
-- Pure. Spec: tests/unit/client/vfx/VfxBudget.spec.luau

local VfxBudget = {}

VfxBudget.QUALITY = 1
VfxBudget.TOUCH_QUALITY = 0.6
-- Live-particle caps. Not counted at run time: the effects stay under them by construction (pool sizes x burst
-- counts, checked by the CombatFx spec; worst case 236 at full quality, about 154 at touch quality).
VfxBudget.MAX_LIVE = 900
VfxBudget.TOUCH_MAX_LIVE = 360
VfxBudget.CULL_DISTANCE = 220 -- studs from the camera
VfxBudget.LOW_DETAIL_DISTANCE = 160

function VfxBudget.quality(touch: boolean): number
	return if touch then VfxBudget.TOUCH_QUALITY else VfxBudget.QUALITY
end

-- Whether an effect plays, and the detail factor for its burst counts. `distance` is studs from the camera
-- (nil with no camera). `important`: the local player's own shot or a hit they landed or took.
function VfxBudget.decide(distance: number?, important: boolean, quality: number): (boolean, number)
	local detail = math.clamp(quality, 0.25, 1)
	if important or distance == nil then
		return true, detail
	end
	if distance ~= distance or distance > VfxBudget.CULL_DISTANCE then
		return false, 0
	end
	if distance > VfxBudget.LOW_DETAIL_DISTANCE then
		detail *= 0.5
	end
	return true, detail
end

-- A burst's particle count at this detail; at least one, so a played effect is never empty.
function VfxBudget.count(n: number, detail: number): number
	if n <= 0 then
		return 0
	end
	return math.max(1, math.floor(n * detail + 0.5))
end

return VfxBudget
