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
KitchenFxModel.CHARGE = 1.7 -- studs the hoop round the tray rises before the pop, under the eyes of who stands in it

export type Tray = "Ready" | "Wait" | "Off"
export type Counts = { Shards: number, Clouds: number, Chunks: number, Splinters: number }

local PHONE: Counts = table.freeze({ Shards = 12, Clouds = 7, Chunks = 5, Splinters = 3 })
local FULL: Counts = table.freeze({ Shards = 16, Clouds = 10, Chunks = 9, Splinters = 6 })
local RAGGED = 0.1 -- how far the frost's front reaches back and forth, as a share of the zone
local HOOP_STEP = 0.105 -- seconds of the flight between two hoops of the throw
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
-- it was cold and the players frozen in the middle stay in view, and stand for `hold` seconds. Each grows and melts as a
-- whole.
function KitchenFxModel.shard(
	i: number,
	n: number,
	length: number,
	width: number,
	since: number,
	hold: number
): (CFrame, number, number)
	local wide = 2 + 0.9 * vary(i, 3)
	local inset = wide / 2 + 0.25
	local side, across = length * 0.62, width - 2 * inset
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
	local sunk = ease((since - hold) / KitchenFxModel.MELT_SECONDS) -- fast at first: free is something you see at once
	local grown = up * (1 - sunk)
	return CFrame.lookAlong(Vector3.new(x, 0, z), out), (1.8 + 1.4 * vary(i, 2)) * grown, wide * math.min(1, grown)
end

-- How far the blast's frost has gone from the floor, `since` seconds after it: 0 whole, 1 none. Slow, then fast.
function KitchenFxModel.melted(since: number, hold: number): number
	return math.clamp((since - hold) / KitchenFxModel.MELT_SECONDS, 0, 1) ^ 2
end

-- Tooth `i` of `n` of the wall of ice that the frost pushes along `front` studs from the fridge, at `k` of the warning: its
-- foot on the zone's floor, facing out, and how tall and wide it is. A tall one next to a short one, like the ice of the
-- blast to come. The wall shoots up at once and its teeth stand well into each other, so players who see the floor edge-on see a
-- wall come from across the kitchen; it stays under their eyes, so they still see who is behind it.
function KitchenFxModel.tooth(i: number, n: number, width: number, k: number, front: number): (CFrame, number, number)
	local wide = width / n * 1.3
	local half = wide * math.sqrt(0.5) -- they stand corner to corner
	local across = ((i - 0.5) / n - 0.5) * 2 * (width / 2 - half) * n / (n - 1)
	local high = (if i % 2 == 1 then 0.9 else 0.64) + 0.1 * vary(i, 2) -- tall at both ends, where nothing hides them
	local up = 1 - (1 - math.min(k / 0.08, 1)) ^ 3
	local tall = (3 + 0.6 * k) * high * up * (1 + 0.05 * math.sin(k * 40 + i * 2.4)) -- it grinds along
	local out = math.max(front - half - 1.2, half) -- never in the fridge, and clear of its strip's white line after the first half second
	return CFrame.lookAlong(Vector3.new(across, 0, -out), -Vector3.zAxis), tall, wide
end

-- Where the deep blue and the middle blue of strip `i` of the frost end, as shares of the strip: old ice at the fridge,
-- new ice at the front.
function KitchenFxModel.bands(i: number): (number, number)
	return 0.25 + 0.13 * vary(i, 5), 0.62 + 0.17 * vary(i, 6)
end

-- How much ice creeps into the corners of your own screen while you stand in the cold zone, at `k` of the warning and
-- `since` seconds after the blast (below 0: before it): you may be looking the other way. It waits a moment for the server
-- to say that you are frozen, and melts if you aren't.
function KitchenFxModel.chill(k: number, since: number): number
	local level = 0.35 + 0.35 * k
	return if since < 0 then level else level * math.clamp(1 - (since - 0.2) / 0.25, 0, 1)
end

-- Hoop `i` of the toaster's throw: where it is over the tray and how it is turned, its radius as a share of the tray's and
-- its height (0: not there). They leave the tray one after another and stop along the way of the throw, `over` studs from
-- the tray to the landing spot, up to `rise` and `air` seconds long, so they show where the player goes.
function KitchenFxModel.hoop(
	i: number,
	over: Vector3,
	rise: number,
	air: number,
	since: number
): (CFrame, number, number)
	local after = since - (i - 1) * HazardFxModel.HOOP_GAP
	local later = HazardFxModel.HOOPS - i -- 0 for the last one, which stops nearest to the tray and goes first
	local gone = after / (HazardFxModel.HOOP_SECONDS + 0.06 * later)
	if after < 0 or gone >= 1 then
		return CFrame.identity, 1, 0
	end
	local k = ease(after / HazardFxModel.HOOP_SECONDS)
	local share = k * (later + 1) * HOOP_STEP / air -- of the way
	local flat = Vector3.new(over.X, 0, over.Z)
	local at = flat * share + Vector3.yAxis * rise * 4 * share * (1 - share)
	local way = flat + Vector3.yAxis * rise * 4 * (1 - 2 * share)
	local up = (Vector3.yAxis * (1 - k) + way.Unit * k).Unit
	local right = flat:Cross(up)
	local turned = if right.Magnitude > 0.1 then CFrame.fromMatrix(at, right.Unit, up) else CFrame.new(at)
	return turned, 1 - 0.4 * k, 1.1 * (1 - gone ^ 2)
end

-- Cloud `i` of `n` of the ring that rolls out from under a throw or a landing: its middle and turn, and its size (zero: not
-- there). Each is wider than its share of the ring, so they close into one lumpy ring and never read as loose balls.
function KitchenFxModel.ring(i: number, n: number, radius: number, since: number): (CFrame, Vector3)
	local k = (since - 0.02) / HazardFxModel.PUFF_SECONDS
	if k <= 0 or k >= 1 then
		return CFrame.identity, Vector3.zero
	end
	local out = radius * (0.55 + 0.6 * ease(k)) * (0.95 + 0.1 * vary(i, 1))
	local wide = 2 * math.pi * out / n * (1.3 + 0.3 * vary(i, 3))
	local tall = (1.5 + 1.1 * vary(i, 2)) * math.min(1, 0.3 + 4 * k) * (1 - k ^ 3)
	local place = CFrame.Angles(0, i / n * 2 * math.pi, 0) * CFrame.new(0, 0.35 * tall, -out)
	return place, Vector3.new(wide, tall, 1.25 * tall)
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

-- How many splinters the ice of one fighter breaks into while `bodies` of them have ice on. On a phone they share what two
-- of them would have: one blast lets everyone go at once, with its shards still standing.
function KitchenFxModel.splinters(touch: boolean, bodies: number): number
	local most = KitchenFxModel.counts(touch).Splinters
	return if touch then math.clamp(2 * most // bodies, 1, most) else most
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
