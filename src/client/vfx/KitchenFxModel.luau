--!strict
-- When and how big each Kitchen warning is (#102), worked out from the server's times and boxes. KitchenFx draws what
-- this returns. Pure. Spec: tests/unit/client/vfx/KitchenFxModel.spec.luau

local HazardFxModel = require(script.Parent.HazardFxModel)

local ease, vary = HazardFxModel.ease, HazardFxModel.vary

local KitchenFxModel = {}

KitchenFxModel.STRIPS = 9 -- of frost side by side, so its front is ragged
KitchenFxModel.MELT_SECONDS = 0.3 -- the blast's ice, once feet are free
KitchenFxModel.BREAK_SECONDS = 0.35 -- the ice round someone's feet
KitchenFxModel.CLEAR_SECONDS = 0.35 -- the frost on your own screen
KitchenFxModel.TOAST_SECONDS = 0.95 -- out of the slot and back in
KitchenFxModel.TOAST_RISE = 11 -- studs
KitchenFxModel.TOAST_CLEAR = 7.6 -- studs up at which the slice can turn without cutting into the toaster
KitchenFxModel.TOAST_PARTS = 9 -- three layers of three
KitchenFxModel.FEET_PARTS = 1 -- the block of ice round someone's feet (its ink edge is lines, not a part)
KitchenFxModel.BANK = 1.9 -- times as wide as high: the clouds on the frost's front close into one bank
KitchenFxModel.CHARGE = 2.2 -- studs the hoop round the tray rises before the pop, under the eyes of who stands in it

export type Tray = "Ready" | "Wait" | "Off"
export type Counts = { Shards: number, Clouds: number, Crumbs: number, Splinters: number }

local PHONE: Counts = table.freeze({ Shards = 12, Clouds = 6, Crumbs = 10, Splinters = 3 })
local FULL: Counts = table.freeze({ Shards = 16, Clouds = 9, Crumbs = 16, Splinters = 5 })
local RAGGED = 0.1 -- how far the frost's front reaches back and forth, as a share of the zone
local EVEN = 0.05 -- seconds the far shards come after the near ones

-- The toaster's `Tray` attribute; it is missing until the map's first round.
function KitchenFxModel.tray(state: any): Tray
	return if state == "Ready" or state == "Wait" then state else "Off"
end

-- The cold zone from its upright box and the way the cold goes: the middle of its back edge on the floor, looking that
-- way, with how long and how wide it is from there.
function KitchenFxModel.zone(box: CFrame, size: Vector3, way: Vector3): (CFrame, number, number)
	local along, length, width = box.RightVector, size.X, size.Z
	if math.abs(box.LookVector:Dot(way)) > math.abs(along:Dot(way)) then
		along, length, width = box.LookVector, size.Z, size.X
	end
	if along:Dot(way) < 0 then
		along = -along
	end
	local floor = box.Position - box.UpVector * size.Y / 2
	return CFrame.lookAlong(floor - along * length / 2, along), length, width
end

-- How far strip `i` of the frost has crept at `k` of the warning: 0 the fridge, 1 the edge. Ragged on the way, and at the
-- edge all along it when the blast comes.
function KitchenFxModel.frost(i: number, k: number): number
	return k + RAGGED * (vary(i, 0) - 0.5) * 4 * k * (1 - k)
end

-- Shard `i` of `n` of the blast's ice, `since` seconds after it, in a zone `length` out and `width` across: its foot on the
-- zone's floor, facing out over the nearest edge, and how tall and wide it is. They ring the zone, so everyone sees where
-- it was cold and the players frozen in the middle stay in view, and stand for `hold` seconds.
function KitchenFxModel.shard(
	i: number,
	n: number,
	length: number,
	width: number,
	since: number,
	hold: number
): (CFrame, number, number)
	local wide = 1.7 + 0.8 * vary(i, 3)
	local inset = wide / 2 + 0.25
	local side, across = length * 0.86, width - 2 * inset
	local along = (i - 0.5) / n * (2 * side + across) -- out along the left edge, over the front, back along the right
	local x, z, out
	if along < side then
		x, z, out = inset - width / 2, side - along - length, -Vector3.xAxis
	elseif along < side + across then
		x, z, out = inset - width / 2 + along - side, inset - length, -Vector3.zAxis
	else
		x, z, out = width / 2 - inset, along - side - across - length, Vector3.xAxis
	end
	z = math.clamp(z, inset - length, -inset)
	local k = math.clamp((since + EVEN * z / length) / 0.09, 0, 1) -- from the fridge out
	local up = if k > 0 then 1 + 2.7 * (k - 1) ^ 3 + 1.7 * (k - 1) ^ 2 else 0 -- goes past 1 and comes back
	local tall = (1.7 + 1.5 * vary(i, 2)) * up * (1 - KitchenFxModel.melted(since, hold))
	return CFrame.lookAlong(Vector3.new(x, 0, z), out), tall, wide
end

-- How far the blast's ice has gone from the floor, `since` seconds after it: 0 whole, 1 none. Slow, then fast.
function KitchenFxModel.melted(since: number, hold: number): number
	return math.clamp((since - hold) / KitchenFxModel.MELT_SECONDS, 0, 1) ^ 2
end

-- Cloud `i` of `n` that rolls along the frost's front, `front` studs from the fridge, at `k` of the warning: its middle and
-- its size. They swell on the way, so the front grows for players who see the floor edge-on.
function KitchenFxModel.cloud(i: number, n: number, width: number, k: number, front: number): (Vector3, number)
	local size = (0.9 + 1.1 * k) * (0.75 + 0.4 * vary(i, 2))
	local across = ((i - 0.5) / n - 0.5) * (width - 4.6)
	local high = size * (0.34 + 0.12 * math.sin(k * 30 + i * 2.4))
	return Vector3.new(across, high, -math.max(front - 0.45 * size - 0.8 * vary(i, 1), 0.5 * size)), size
end

-- The slice of toast `since` seconds after the pop: studs up from where it hides in the slot, and how far it has turned
-- over (radians). nil: it is in the toaster.
function KitchenFxModel.toast(since: number): (number?, number)
	local k = since / KitchenFxModel.TOAST_SECONDS
	if k < 0 or k >= 1 then
		return nil, 0
	end
	local free = (1 - math.sqrt(1 - KitchenFxModel.TOAST_CLEAR / KitchenFxModel.TOAST_RISE)) / 2
	local turn = HazardFxModel.progress(free, 1 - free, k)
	return KitchenFxModel.TOAST_RISE * 4 * k * (1 - k), turn * turn * (3 - 2 * turn) * 2 * math.pi
end

-- Splinter `i` of `n` of the ice round someone's feet, `since` seconds after it broke: its offset from the feet and its
-- size (0: gone).
function KitchenFxModel.splinter(i: number, n: number, since: number): (Vector3, number)
	local k = since / KitchenFxModel.BREAK_SECONDS
	if k < 0 or k >= 1 then
		return Vector3.zero, 0
	end
	local out = 1 + (1.6 + 0.8 * vary(i, 1)) * ease(k)
	local angle = i / n * 2 * math.pi + 0.5 * vary(i, 2)
	local high = 0.8 + (4 + 3 * vary(i, 3)) * k * (1 - k) - 0.5 * k
	return Vector3.new(math.cos(angle) * out, high, math.sin(angle) * out), (0.7 + 0.4 * vary(i, 4)) * (1 - k ^ 2)
end

-- How much frost lies on the edge of your own screen, `since` seconds after you froze and `thawed` seconds after you
-- thawed (nil: still frozen).
function KitchenFxModel.edge(since: number, thawed: number?): number
	local left = if thawed then 1 - thawed / KitchenFxModel.CLEAR_SECONDS else 1
	return math.clamp(since / 0.08, 0, 1) * math.clamp(left, 0, 1)
end

function KitchenFxModel.counts(touch: boolean): Counts
	return if touch then PHONE else FULL
end

return table.freeze(KitchenFxModel)
