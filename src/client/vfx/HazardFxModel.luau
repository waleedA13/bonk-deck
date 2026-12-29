--!strict
-- When and how big the shapes are that the effects of the maps draw (#102): BackyardFx and KitchenFx. The Kitchen has a
-- `hoop` and a `ring` of its own, on the times that stand here.
-- Pure. Spec: tests/unit/client/vfx/HazardFxModel.spec.luau

local HazardFxModel = {}

HazardFxModel.FLASH_SECONDS = 0.06 -- white, the moment a piece acts
HazardFxModel.HOOPS = 3 -- rings a throw shoots up
HazardFxModel.HOOP_SECONDS = 0.3
HazardFxModel.HOOP_GAP = 0.045 -- seconds between two hoops
HazardFxModel.PUFF_SECONDS = 0.42 -- the clouds a throw rolls out from under it
HazardFxModel.EDGE = 0.13 -- studs of ink round a solid lump; a thin one gets less
HazardFxModel.SHARD_BEHIND = 1 -- studs a shard's dark copy stands behind it

-- Fast, then slow: 0 at 0, 1 at 1.
local function ease(k: number): number
	return 1 - (1 - math.clamp(k, 0, 1)) ^ 2.5
end
HazardFxModel.ease = ease

-- A fixed, uneven number in 0..1 for lump `i`, so no two fly alike and every client draws the same splash.
local function vary(i: number, salt: number): number
	return (i * 0.618034 + salt * 0.37) % 1
end
HazardFxModel.vary = vary

-- 0 at `from`, 1 at `at`: full exactly when the server acts.
function HazardFxModel.progress(from: number, at: number, now: number): number
	if at <= from then
		return 1
	end
	return math.clamp((now - from) / (at - from), 0, 1)
end

-- Hoop `i` of a throw straight up (trampoline): studs over the pad, radius as a share of the pad's, studs tall (0: not
-- there). Each shoots up as high as the throw goes, closing in on the way, and thins away at the top.
function HazardFxModel.hoop(i: number, rise: number, since: number): (number, number, number)
	local k = (since - (i - 1) * HazardFxModel.HOOP_GAP) / HazardFxModel.HOOP_SECONDS
	if k < 0 or k >= 1 then
		return 0, 1, 0
	end
	local up = ease(k)
	return rise * up, 1 - 0.4 * up, 1.1 * (1 - k ^ 2)
end

-- Cloud `i` of `n` of a throw: its offset from the middle of the pad's top and its size (0: not there). They roll out
-- low in a ring, from inside the pad to past its edge, and start late so the flash and the hoops come first.
function HazardFxModel.puff(i: number, n: number, radius: number, since: number): (Vector3, number)
	local k = (since - 0.02 - 0.02 * vary(i, 3)) / HazardFxModel.PUFF_SECONDS
	if k <= 0 or k >= 1 then
		return Vector3.zero, 0
	end
	local size = (1.4 + 0.9 * vary(i, 2)) * math.min(1, 0.3 + 4 * k) * (1 - k ^ 3)
	local out = radius * (0.55 + (0.75 + 0.2 * vary(i, 1)) * ease(k))
	local angle = (i + 0.4 * vary(i, 4)) / n * 2 * math.pi
	return Vector3.new(math.cos(angle) * out, size / 2 + 0.6 * k, math.sin(angle) * out), size
end

-- Lump `i` of `n` thrown out of a burst (water, crumbs) at `k` (0 the burst, 1 landed): its offset from the middle and
-- its size. The first third goes nearly straight up; the rest fly out, the biggest ones to `radius`.
function HazardFxModel.drop(i: number, n: number, radius: number, k: number): (Vector3, number)
	k = math.min(k, 1) -- the drawing looks a little ahead for the way a lump flies
	local up = i <= n / 3
	local reach = if up then 0.1 + 0.2 * vary(i, 1) else 0.5 + 0.35 * vary(i, 1)
	local angle = (i + 0.7 * vary(i, 2)) * 2.4 -- the golden angle: spread evenly, never in a ring
	local size = (if up then 1 + 0.6 * vary(i, 3) else 0.5 + 0.9 * reach) * (1 - k ^ 3)
	local out = radius * reach * (1 - (1 - k) ^ 3)
	local height = (if up then 20 + 8 * vary(i, 4) else 7 + 6 * vary(i, 4)) * k * (1 - k) + 1 - k
	return Vector3.new(math.cos(angle) * out, height, math.sin(angle) * out), size
end

-- The ink edge of a lump: a bigger dark egg, pushed away from `eye` until it meets the lump's outline from behind, so
-- only its rim shows. Size zero when the eye is almost on the lump, where the rim would fill the screen.
function HazardFxModel.outline(cframe: CFrame, size: Vector3, eye: Vector3): (CFrame, Vector3)
	local half = size / 2
	local away = cframe.Position - eye
	local distance = away.Magnitude
	local thinnest = math.min(half.X, half.Y, half.Z)
	if distance < 0.01 or thinnest < 0.025 then
		return cframe, Vector3.zero
	end
	-- Worked out where the lump is a ball of radius 1: the eye is `1 / near` away, the dark ball `grow` as big (squared).
	local perStud = (cframe:VectorToObjectSpace(away / distance) / half).Magnitude
	local near = 1 / (distance * perStud)
	local edge = HazardFxModel.EDGE * math.min(1, thinnest / 0.3)
	local grow = (1 + edge / thinnest) ^ 2
	local room = 1 - grow * near ^ 2
	if room < 0.4 then
		return cframe, Vector3.zero
	end
	local more = grow - 1
	local behind = (near * more + math.sqrt((near * more) ^ 2 + room * more)) / room / perStud
	local bigger = (size + Vector3.one * 2 * edge) * (1 + behind / distance)
	return cframe + away / distance * behind, bigger
end

-- The ink edge of a shard (a corner wedge, as wide as deep): the same shape with every face `EDGE` further out, pushed
-- away from `eye`, so only its rim shows. Size zero when the eye is almost on the shard. A small or flat shard gets less
-- of both, or its dark copy is far bigger than itself.
function HazardFxModel.shardOutline(cframe: CFrame, size: Vector3, eye: Vector3): (CFrame, Vector3)
	local away = cframe.Position - eye
	local wide, tall = size.X, size.Y
	if away.Magnitude < tall or math.min(wide, tall) < 0.05 then
		return cframe, Vector3.zero
	end
	-- `middle` is as far from all five faces, so growing the shape from there moves each face out as much.
	local room = (wide + tall - math.sqrt(wide ^ 2 + tall ^ 2)) / 2
	local middle = Vector3.new(wide / 2 - room, room - tall / 2, room - wide / 2)
	local share = math.min(1, room / 0.5)
	local grow = 1 + HazardFxModel.EDGE * share / room
	return cframe * CFrame.new(middle * (1 - grow)) + away.Unit * HazardFxModel.SHARD_BEHIND * share, size * grow
end

-- Volume of a piece heard `distance` studs away (the sounds are 2D): full close by, silent across the map.
function HazardFxModel.loudness(distance: number): number
	return math.clamp(1 - (distance - 20) / 50, 0, 1)
end

return table.freeze(HazardFxModel)
