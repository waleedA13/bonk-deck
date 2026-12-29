--!strict
-- The timing and the shapes of the Kitchen's warnings (#102), worked out from the server's times and boxes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect

local Config = require(ReplicatedStorage.Shared.Config)
local HazardFxModel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.HazardFxModel)
local KitchenFxModel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.KitchenFxModel)

local LENGTH, WIDTH = 29, 18 -- the real cold zone (HANDOFF section 6)
local HOLD = Config.Fridge.FreezeSeconds

describe("KitchenFxModel.zone", function()
	it("lies on the floor of the box and looks the way the cold goes, from its back edge", function()
		local frame, length, width =
			KitchenFxModel.zone(CFrame.new(-59.5, 12, 9), Vector3.new(29, 24, 18), Vector3.xAxis)
		expect((frame.Position - Vector3.new(-74, 0, 9)).Magnitude).toBeLessThan(0.001)
		expect(frame.LookVector:Dot(Vector3.xAxis)).toBeCloseTo(1)
		expect(length).toBe(29)
		expect(width).toBe(18)
	end)

	it("follows a box that is turned, and a cold that comes out of its other side", function()
		local box = CFrame.new(5, 12, 5) * CFrame.Angles(0, math.rad(90), 0)
		local frame, length, width = KitchenFxModel.zone(box, Vector3.new(29, 24, 18), Vector3.new(0.1, 0, 1))
		expect(frame.LookVector:Dot(Vector3.zAxis)).toBeCloseTo(1)
		expect((frame.Position - Vector3.new(5, 0, 5 - 14.5)).Magnitude).toBeLessThan(0.001)
		expect(length).toBe(29)
		expect(width).toBe(18)
	end)
end)

describe("KitchenFxModel.frost", function()
	it("starts at the fridge and has every strip at the edge exactly at the blast", function()
		for i = 1, KitchenFxModel.STRIPS do
			expect(KitchenFxModel.frost(i, 0)).toBe(0)
			expect(KitchenFxModel.frost(i, 1)).toBeCloseTo(1)
		end
	end)

	it("only ever creeps forward, and never past the edge", function()
		for i = 1, KitchenFxModel.STRIPS do
			local before = 0
			for step = 1, 50 do
				local now = KitchenFxModel.frost(i, step / 50)
				expect(now).toBeGreaterThan(before)
				expect(now).toBeLessThan(1.0001)
				before = now
			end
		end
	end)

	it("has a ragged front, close enough to one line that everyone reads the same time left", function()
		local least, most = 1, 0
		for i = 1, KitchenFxModel.STRIPS do
			local at = KitchenFxModel.frost(i, 0.5)
			least, most = math.min(least, at), math.max(most, at)
		end
		expect(most - least).toBeGreaterThan(0.04)
		expect(most - least).toBeLessThan(0.12)
	end)
end)

describe("KitchenFxModel.shard", function()
	it("rings the zone with ice right after the blast, inside its edge and leaning out", function()
		for _, touch in { true, false } do
			local n = KitchenFxModel.counts(touch).Shards
			local sides = { left = 0, front = 0, right = 0 }
			for i = 1, n do
				local foot, tall, wide = KitchenFxModel.shard(i, n, LENGTH, WIDTH, 0.16, HOLD)
				local place, out = foot.Position, foot.LookVector
				expect(tall).toBeGreaterThan(1.2)
				expect(math.abs(place.X) + wide / 2).toBeLessThan(WIDTH / 2)
				expect(-place.Z - wide / 2).toBeGreaterThan(0)
				expect(-place.Z + wide / 2).toBeLessThan(LENGTH)
				expect(foot.UpVector:Dot(Vector3.yAxis)).toBeCloseTo(1)
				local side = if math.abs(out.X) < 0.5 then "front" elseif out.X < 0 then "left" else "right"
				expect(if side == "front" then LENGTH + place.Z else WIDTH / 2 - math.abs(place.X)).toBeLessThan(3)
				sides[side] += 1
			end
			for _, count in sides do
				expect(count).toBeGreaterThan(1)
			end
		end
	end)

	it("never reaches the eyes of a player standing in it, who can still shoot", function()
		for i = 1, 18 do
			for step = 0, 40 do
				local _, tall = KitchenFxModel.shard(i, 18, LENGTH, WIDTH, step * 0.03, HOLD)
				expect(tall).toBeLessThan(3.6)
			end
		end
	end)

	it("grows out of the floor as a whole and melts as one: never a wide, flat slab", function()
		for i = 1, 12 do
			local _, tall, wide = KitchenFxModel.shard(i, 12, LENGTH, WIDTH, 0.16, HOLD)
			for _, since in { 0.03, 0.05, HOLD + 0.1, HOLD + 0.2 } do
				local _, low, narrow = KitchenFxModel.shard(i, 12, LENGTH, WIDTH, since, HOLD)
				if low > 0 and low < tall then
					expect(narrow / wide).toBeCloseTo(low / tall, 1)
				end
			end
		end
	end)

	it("isn't there before the blast, stands as long as feet are frozen, then sinks away", function()
		for i = 1, 12 do
			local _, before = KitchenFxModel.shard(i, 12, LENGTH, WIDTH, -0.01, HOLD)
			expect(before).toBe(0)
			local _, held = KitchenFxModel.shard(i, 12, LENGTH, WIDTH, HOLD - 0.01, HOLD)
			expect(held).toBeGreaterThan(1.2)
			local _, sinking = KitchenFxModel.shard(i, 12, LENGTH, WIDTH, HOLD + 0.1, HOLD)
			expect(sinking).toBeLessThan(held * 0.6) -- fast at first: free is something you see at once
			local _, after = KitchenFxModel.shard(i, 12, LENGTH, WIDTH, HOLD + KitchenFxModel.MELT_SECONDS, HOLD)
			expect(after).toBe(0)
		end
	end)
end)

describe("KitchenFxModel.melted", function()
	it("leaves the ice whole while feet are frozen, then clears it from the fridge outwards", function()
		expect(KitchenFxModel.melted(0, HOLD)).toBe(0)
		expect(KitchenFxModel.melted(HOLD, HOLD)).toBe(0)
		local half = KitchenFxModel.melted(HOLD + KitchenFxModel.MELT_SECONDS / 2, HOLD)
		expect(half).toBeGreaterThan(0.1)
		expect(half).toBeLessThan(0.9)
		expect(KitchenFxModel.melted(HOLD + KitchenFxModel.MELT_SECONDS, HOLD)).toBe(1)
	end)
end)

describe("KitchenFxModel.tooth", function()
	local n = KitchenFxModel.STRIPS

	it("closes into one wall of ice across the zone, with no gap to run through unwarned", function()
		local edge = -WIDTH / 2
		for i = 1, n do
			local foot, _, wide = KitchenFxModel.tooth(i, n, WIDTH, 0.8, 20)
			local half = wide * math.sqrt(0.5) -- they stand corner to corner
			expect(foot.X - half).toBeLessThan(edge + 0.3)
			expect(math.abs(foot.X) + half).toBeLessThan(WIDTH / 2 + 0.01)
			edge = foot.X + half
		end
		expect(edge).toBeGreaterThan(WIDTH / 2 - 0.3)
	end)

	it("stands behind the frost's white line, facing out, and still grows on the way", function()
		for i = 1, n do
			local early, small = KitchenFxModel.tooth(i, n, WIDTH, 0.1, 6)
			local late, big, wide = KitchenFxModel.tooth(i, n, WIDTH, 0.9, 20)
			expect(big).toBeGreaterThan(small)
			expect(-late.Z + wide * math.sqrt(0.5)).toBeLessThan(20 - 1) -- the white line lies clear of it
			expect(-late.Z).toBeGreaterThan(16.5)
			expect(late.LookVector:Dot(-Vector3.zAxis)).toBeCloseTo(1)
			expect(early.X).toBeCloseTo(late.X, 1)
		end
	end)

	it("shoots up at the start and stays tall from then on, to be seen from across the kitchen", function()
		for i = 1, n, 2 do
			local _, first = KitchenFxModel.tooth(i, n, WIDTH, 0, 2)
			expect(first).toBeLessThan(0.05)
			for k = 0.1, 1, 0.05 do
				local _, tall = KitchenFxModel.tooth(i, n, WIDTH, k, 20)
				expect(tall).toBeGreaterThan(2.5)
			end
		end
	end)

	it("never stands in the fridge, and leaves its strip's white line free after the first half second", function()
		for k = 0, 1, 0.01 do
			for i = 1, n do
				local front = LENGTH * KitchenFxModel.frost(i, k)
				local foot, _, wide = KitchenFxModel.tooth(i, n, WIDTH, k, front)
				local half = wide * math.sqrt(0.5) -- they stand corner to corner
				expect(-foot.Z).toBeGreaterThan(half - 0.001)
				if k > 0.2 then
					expect(-foot.Z + half).toBeLessThan(front - 1)
				end
			end
		end
	end)

	it("never gets as high as the eyes of who runs from it", function()
		for i = 1, n do
			for k = 0, 1, 0.01 do
				local _, tall = KitchenFxModel.tooth(i, n, WIDTH, k, 20)
				expect(tall).toBeLessThan(3.9)
			end
		end
	end)

	it("is one wall and not a row of small peaks: where two teeth meet it is still about half as high", function()
		for i = 2, n do
			local foot, tall, wide = KitchenFxModel.tooth(i, n, WIDTH, 0.8, 20)
			local before, other = KitchenFxModel.tooth(i - 1, n, WIDTH, 0.8, 20)
			local half = wide * math.sqrt(0.5)
			local apart = foot.X - before.X
			local meet = tall * other * (2 - apart / half) / (tall + other) -- where the slopes of the two cross
			expect(meet).toBeGreaterThan(math.min(tall, other) * 0.55)
		end
	end)

	it("starts and ends with a tall tooth: from outside, players and props hide the middle", function()
		local _, first = KitchenFxModel.tooth(1, n, WIDTH, 0.8, 20)
		local _, second = KitchenFxModel.tooth(2, n, WIDTH, 0.8, 20)
		local _, last = KitchenFxModel.tooth(n, n, WIDTH, 0.8, 20)
		expect(first).toBeGreaterThan(second)
		expect(last).toBeGreaterThan(second)
	end)

	it("is jagged: a tall one next to a short one", function()
		for i = 2, n do
			local _, before = KitchenFxModel.tooth(i - 1, n, WIDTH, 0.8, 20)
			local _, this = KitchenFxModel.tooth(i, n, WIDTH, 0.8, 20)
			expect(math.abs(this - before)).toBeGreaterThan(0.2)
		end
	end)
end)

describe("KitchenFxModel.bands", function()
	it("gives every strip three blues that each show, with a ragged step between them", function()
		local seen = {}
		for i = 1, KitchenFxModel.STRIPS do
			local deep, mid = KitchenFxModel.bands(i)
			expect(deep).toBeGreaterThan(0.2)
			expect(mid - deep).toBeGreaterThan(0.2)
			expect(1 - mid).toBeGreaterThan(0.15)
			seen[string.format("%.2f %.2f", deep, mid)] = true
		end
		local kinds = 0
		for _ in seen do
			kinds += 1
		end
		expect(kinds).toBeGreaterThan(4)
	end)
end)

describe("KitchenFxModel.chill", function()
	it("creeps into the corners of your screen up to the blast, and never looks like being frozen", function()
		local first, half, last =
			KitchenFxModel.chill(0, -2.5), KitchenFxModel.chill(0.5, -1.25), KitchenFxModel.chill(1, -0.01)
		expect(first).toBeGreaterThan(0.3) -- less than that is a few slivers on a phone
		expect(half).toBeGreaterThan(first)
		expect(last).toBeGreaterThan(half)
		expect(last).toBeLessThan(0.75)
	end)

	it("stays for the moment until the server's freeze is here, and melts if there is none", function()
		expect(KitchenFxModel.chill(1, 0.19)).toBeGreaterThan(KitchenFxModel.chill(1, -0.01) * 0.95) -- with some lag
		expect(KitchenFxModel.chill(1, 0.46)).toBe(0)
	end)
end)

describe("KitchenFxModel.hoop", function()
	local OVER, RISE, AIR = Vector3.new(-10, 0, 34), 14, 0.76

	it("leaves the tray flat, then flies along the throw and leans into it", function()
		for i = 1, HazardFxModel.HOOPS do
			local start = (i - 1) * HazardFxModel.HOOP_GAP
			local first = KitchenFxModel.hoop(i, OVER, RISE, AIR, start)
			expect(first.Position.Magnitude).toBeLessThan(0.1)
			expect(first.UpVector.Y).toBeGreaterThan(0.99)
			local late = KitchenFxModel.hoop(i, OVER, RISE, AIR, start + 0.2)
			local flat = Vector3.new(late.X, 0, late.Z)
			expect(flat.Unit:Dot(OVER.Unit)).toBeCloseTo(1, 3) -- over the line from the tray to the landing spot
			-- On the way a body flies: up to the rise halfway, and down again.
			local share = flat.Magnitude / OVER.Magnitude
			expect(late.Y).toBeCloseTo(RISE * 4 * share * (1 - share), 2)
			expect(late.UpVector:Dot(OVER.Unit)).toBeGreaterThan(0.2) -- its open side faces the way
		end
	end)

	it("spreads them evenly along the way up, the first one highest, and thins them out from the tray", function()
		local heights, last = {}, {}
		for i = 1, HazardFxModel.HOOPS do
			heights[i] = KitchenFxModel.hoop(i, OVER, RISE, AIR, 0.28).Y
			for step = 0, 60 do
				local _, _, tall = KitchenFxModel.hoop(i, OVER, RISE, AIR, step * 0.01)
				if tall > 0.05 then
					last[i] = step
				end
			end
		end
		expect(heights[1]).toBeGreaterThan(heights[2] + 2)
		expect(heights[2]).toBeGreaterThan(heights[3] + 2)
		expect(heights[1]).toBeLessThan(RISE + 0.01)
		expect(last[1]).toBeGreaterThan(last[3] - 1)
		expect(last[1]).toBeLessThan(50)
	end)
end)

describe("KitchenFxModel.ring", function()
	it("rolls one closed ring of cloud out from under a throw, never loose balls", function()
		for _, touch in { true, false } do
			local n = KitchenFxModel.counts(touch).Clouds
			for _, since in { 0.1, 0.2, 0.3 } do
				for i = 1, n do
					local here, size = KitchenFxModel.ring(i, n, 4, since)
					local there, other = KitchenFxModel.ring(i % n + 1, n, 4, since)
					expect((here.Position - there.Position).Magnitude).toBeLessThan((size.X + other.X) / 2 * 0.95)
					expect(here.Y - size.Y / 2).toBeLessThan(0.3) -- on the floor
				end
			end
		end
	end)

	it("starts inside the pad, passes its edge a little and is gone in time", function()
		local early = KitchenFxModel.ring(1, 7, 4, 0.05)
		local late, size = KitchenFxModel.ring(1, 7, 4, 0.35)
		expect(early.Position.Magnitude).toBeLessThan(3)
		expect(late.Position.Magnitude).toBeGreaterThan(3.4)
		expect(late.Position.Magnitude + size.Z / 2).toBeLessThan(6)
		local _, before = KitchenFxModel.ring(1, 7, 4, 0)
		local _, after = KitchenFxModel.ring(1, 7, 4, HazardFxModel.PUFF_SECONDS + 0.05)
		expect(before).toEqual(Vector3.zero)
		expect(after).toEqual(Vector3.zero)
	end)
end)

describe("KitchenFxModel.toast", function()
	it("pops up out of the slot, turns over once and drops back in", function()
		local before = KitchenFxModel.toast(-0.01)
		expect(before).toBe(nil)
		local start = KitchenFxModel.toast(0) :: number
		expect(start).toBeCloseTo(0)
		local top = KitchenFxModel.toast(KitchenFxModel.TOAST_SECONDS / 2) :: number
		expect(top).toBeCloseTo(KitchenFxModel.TOAST_RISE)
		expect((KitchenFxModel.toast(KitchenFxModel.TOAST_SECONDS))).toBe(nil)
		local _, turned = KitchenFxModel.toast(KitchenFxModel.TOAST_SECONDS - 0.001)
		expect(turned).toBeCloseTo(2 * math.pi, 1)
	end)

	it("only turns while it is clear of the toaster", function()
		for step = 0, 100 do
			local up, turned = KitchenFxModel.toast(KitchenFxModel.TOAST_SECONDS * step / 100)
			if up and up < KitchenFxModel.TOAST_CLEAR then
				expect(math.min(turned, 2 * math.pi - turned)).toBeLessThan(0.05)
			end
		end
	end)
end)

describe("KitchenFxModel.tray", function()
	it("is dark until the server says otherwise", function()
		expect(KitchenFxModel.tray(nil)).toBe("Off")
		expect(KitchenFxModel.tray("Off")).toBe("Off")
		expect(KitchenFxModel.tray(5)).toBe("Off")
		expect(KitchenFxModel.tray("Ready")).toBe("Ready")
		expect(KitchenFxModel.tray("Wait")).toBe("Wait")
	end)
end)

describe("KitchenFxModel.splinter", function()
	it("flies off the feet in all directions and is gone when the break is over", function()
		local sum = Vector3.zero
		for i = 1, 5 do
			local near = KitchenFxModel.splinter(i, 5, 0.05)
			local far, size = KitchenFxModel.splinter(i, 5, 0.2)
			expect(Vector3.new(far.X, 0, far.Z).Magnitude).toBeGreaterThan(Vector3.new(near.X, 0, near.Z).Magnitude)
			expect(size).toBeGreaterThan(0)
			sum += Vector3.new(far.X, 0, far.Z)
			local _, over = KitchenFxModel.splinter(i, 5, KitchenFxModel.BREAK_SECONDS)
			expect(over).toBe(0)
		end
		expect(sum.Magnitude).toBeLessThan(2) -- not all to one side
	end)
end)

describe("KitchenFxModel.edge", function()
	it("frosts your screen the moment you freeze and clears it soon after you thaw", function()
		expect(KitchenFxModel.edge(0, nil)).toBe(0)
		expect(KitchenFxModel.edge(0.1, nil)).toBe(1)
		expect(KitchenFxModel.edge(0.7, nil)).toBe(1)
		expect(KitchenFxModel.edge(0.7, 0)).toBe(1)
		expect(KitchenFxModel.edge(0.8, 0.1)).toBeLessThan(1)
		expect(KitchenFxModel.edge(1.2, KitchenFxModel.CLEAR_SECONDS)).toBe(0)
	end)
end)

describe("KitchenFxModel.counts", function()
	it("keeps every act at 30 solid parts or fewer on a phone, ink edges included", function()
		local phone = KitchenFxModel.counts(true)
		local ice = 6 * KitchenFxModel.FEET_PARTS -- everyone in the match frozen at once
		expect(phone.Shards * 2 + ice).toBeLessThan(31)
		expect(phone.Clouds * 2).toBeLessThan(31)
		expect(KitchenFxModel.STRIPS * 2).toBeLessThan(31) -- the wall of ice on the frost's front
		expect(phone.Clouds * 2 + phone.Chunks + KitchenFxModel.TOAST_PARTS).toBeLessThan(31)
		for bodies = 1, 6 do -- one blast lets everyone go in the same moment
			expect(phone.Shards * 2 + bodies * KitchenFxModel.splinters(true, bodies)).toBeLessThan(31)
		end
	end)

	it("breaks everyone's ice into something, and yours alone into the most", function()
		for _, phone in { true, false } do
			expect(KitchenFxModel.splinters(phone, 1)).toBe(KitchenFxModel.counts(phone).Splinters)
			expect(KitchenFxModel.splinters(phone, 6)).toBeGreaterThan(0)
		end
	end)
end)
