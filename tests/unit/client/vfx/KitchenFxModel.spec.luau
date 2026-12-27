--!strict
-- The timing and the shapes of the Kitchen's warnings (#102), worked out from the server's times and boxes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect

local Config = require(ReplicatedStorage.Shared.Config)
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

describe("KitchenFxModel.spike", function()
	it("stands all over the zone right after the blast, because the server freezes everyone in it at once", function()
		for _, touch in { true, false } do
			local n = KitchenFxModel.counts(touch).Spikes
			local corners = { 0, 0, 0, 0 }
			for i = 1, n do
				local place, height, wide = KitchenFxModel.spike(i, n, LENGTH, WIDTH, 0.16, HOLD)
				expect(height).toBeGreaterThan(0.9)
				expect(math.abs(place.X) + wide / 2).toBeLessThan(WIDTH / 2)
				expect(-place.Z - wide / 2).toBeGreaterThan(0)
				expect(-place.Z + wide / 2).toBeLessThan(LENGTH)
				local corner = (if place.X > 0 then 1 else 3) + (if -place.Z > LENGTH / 2 then 1 else 0)
				corners[corner] += 1
			end
			for _, count in corners do
				expect(count).toBeGreaterThan(1)
			end
		end
	end)

	it("never reaches the eyes of a player standing in it, who can still shoot", function()
		for i = 1, 18 do
			for step = 0, 40 do
				local _, height = KitchenFxModel.spike(i, 18, LENGTH, WIDTH, step * 0.03, HOLD)
				expect(height).toBeLessThan(3.6)
			end
		end
	end)

	it("isn't there before the blast, stands as long as feet are frozen, then sinks away", function()
		for i = 1, 12 do
			local _, before = KitchenFxModel.spike(i, 12, LENGTH, WIDTH, -0.01, HOLD)
			expect(before).toBe(0)
			local _, held = KitchenFxModel.spike(i, 12, LENGTH, WIDTH, HOLD - 0.01, HOLD)
			expect(held).toBeGreaterThan(0.9)
			local _, after = KitchenFxModel.spike(i, 12, LENGTH, WIDTH, HOLD + KitchenFxModel.MELT_SECONDS, HOLD)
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

describe("KitchenFxModel.cloud", function()
	it("rolls along the frost's front, inside the zone, and grows on the way", function()
		local n = KitchenFxModel.counts(false).Clouds
		for i = 1, n do
			local early, small = KitchenFxModel.cloud(i, n, WIDTH, 0.1, 5)
			local late, big = KitchenFxModel.cloud(i, n, WIDTH, 0.9, 5)
			expect(big).toBeGreaterThan(small)
			expect(big).toBeLessThan(2.6) -- under the eyes of who runs from it
			expect(math.abs(late.X) + big / 2).toBeLessThan(WIDTH / 2 + 0.01)
			expect(early.X).toBeCloseTo(late.X, 1)
		end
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

describe("KitchenFxModel.shard", function()
	it("flies off the feet in all directions and is gone when the break is over", function()
		local sum = Vector3.zero
		for i = 1, 5 do
			local near = KitchenFxModel.shard(i, 5, 0.05)
			local far, size = KitchenFxModel.shard(i, 5, 0.2)
			expect(Vector3.new(far.X, 0, far.Z).Magnitude).toBeGreaterThan(Vector3.new(near.X, 0, near.Z).Magnitude)
			expect(size).toBeGreaterThan(0)
			sum += Vector3.new(far.X, 0, far.Z)
			local _, over = KitchenFxModel.shard(i, 5, KitchenFxModel.BREAK_SECONDS)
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
		expect(phone.Spikes * 2 + ice).toBeLessThan(31)
		expect(phone.Clouds * 2).toBeLessThan(31)
		expect(phone.Crumbs * 2 + KitchenFxModel.TOAST_PARTS).toBeLessThan(31)
	end)
end)
