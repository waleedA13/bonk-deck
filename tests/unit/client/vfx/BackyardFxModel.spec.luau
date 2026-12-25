--!strict
-- When and how big each Backyard warning is (#102), from the server's times alone.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect

local BackyardFxModel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.BackyardFxModel)

describe("BackyardFxModel.progress", function()
	it("runs 0 to 1 and is full exactly when the server acts", function()
		expect(BackyardFxModel.progress(10, 12, 9)).toBe(0)
		expect(BackyardFxModel.progress(10, 12, 11)).toBeCloseTo(0.5)
		expect(BackyardFxModel.progress(10, 12, 12)).toBe(1)
		expect(BackyardFxModel.progress(10, 12, 15)).toBe(1)
	end)

	it("is full, not NaN, when both times are the same", function()
		expect(BackyardFxModel.progress(10, 10, 10)).toBe(1)
	end)
end)

describe("BackyardFxModel.pop", function()
	it("is nothing before the act, whole at it, and gone after POP_SECONDS", function()
		expect(BackyardFxModel.pop(10, 9.99)).toBe(0)
		expect(BackyardFxModel.pop(10, 10)).toBe(1)
		expect(BackyardFxModel.pop(10, 10 + BackyardFxModel.POP_SECONDS / 2)).toBeCloseTo(0.5)
		expect(BackyardFxModel.pop(10, 10 + BackyardFxModel.POP_SECONDS)).toBe(0)
	end)
end)

describe("BackyardFxModel.matOffset", function()
	local STEPPED, LAUNCH = 10, 10.25

	it("sinks to the full dip at the throw", function()
		expect(BackyardFxModel.matOffset(STEPPED, LAUNCH, STEPPED)).toBeCloseTo(0)
		expect(BackyardFxModel.matOffset(STEPPED, LAUNCH, LAUNCH)).toBeCloseTo(-BackyardFxModel.DIP_STUDS)
		local half = BackyardFxModel.matOffset(STEPPED, LAUNCH, 10.12)
		expect(half).toBeLessThan(0)
		expect(half).toBeGreaterThan(-BackyardFxModel.DIP_STUDS)
	end)

	it("springs past its rest height after the throw, then lies still", function()
		local highest = -math.huge
		for i = 0, 100 do
			highest = math.max(
				highest,
				BackyardFxModel.matOffset(STEPPED, LAUNCH, LAUNCH + i / 100 * BackyardFxModel.SPRING_SECONDS)
			)
		end
		expect(highest).toBeGreaterThan(0)
		expect(highest).toBeLessThan(BackyardFxModel.DIP_STUDS)
		expect(BackyardFxModel.matOffset(STEPPED, LAUNCH, LAUNCH + BackyardFxModel.SPRING_SECONDS)).toBeCloseTo(0, 6)
	end)
end)

describe("BackyardFxModel.slices", function()
	it("covers the whole wedge, edge to edge, with no gap", function()
		local slices = BackyardFxModel.slices(36, 20, function()
			return 36
		end)
		expect(slices[1].from).toBeCloseTo(-10)
		expect(slices[#slices].to).toBeCloseTo(10)
		for i = 2, #slices do
			expect(slices[i].from).toBeCloseTo(slices[i - 1].to)
		end
		for _, slice in slices do
			expect(slice.length).toBe(36)
		end
	end)

	it("stops where tall cover stops the spray", function()
		local slices = BackyardFxModel.slices(36, 20, function(degrees)
			return if degrees < 0 then 12 else 36
		end)
		expect(slices[1].length).toBe(12)
		expect(slices[#slices].length).toBe(36)
	end)

	it("never shows a spot as safe when part of its slice gets through", function()
		-- Only the very first ray passes: the slice it borders still shows its full length.
		local slices = BackyardFxModel.slices(36, 20, function(degrees)
			return if degrees < -9.9 then 36 else 5
		end)
		expect(slices[1].length).toBe(36)
		expect(slices[2].length).toBe(5)
	end)
end)

describe("BackyardFxModel.plate", function()
	it("is off outside a round, cooling until ReadyAt, then ready", function()
		expect(BackyardFxModel.plate(nil, 5)).toBe("Off")
		expect(BackyardFxModel.plate(0, 5)).toBe("Off")
		expect(BackyardFxModel.plate(6, 5)).toBe("Cooling")
		expect(BackyardFxModel.plate(6, 6)).toBe("Ready")
	end)
end)

describe("BackyardFxModel.drop", function()
	it("throws the water out of the middle and never past the ring that pushes", function()
		for _, n in { BackyardFxModel.counts(true).Drops, BackyardFxModel.counts(false).Drops } do
			for i = 1, n do
				for step = 0, 20 do
					local offset, size = BackyardFxModel.drop(i, n, 8, step / 20)
					local out = Vector3.new(offset.X, 0, offset.Z).Magnitude
					expect(out + size * 0.75).toBeLessThanOrEqual(8) -- 0.75: half a lump, stretched
					expect(offset.Y).toBeGreaterThanOrEqual(0)
				end
				local start = BackyardFxModel.drop(i, n, 8, 0)
				expect(Vector3.new(start.X, 0, start.Z).Magnitude).toBeCloseTo(0)
				local _, last = BackyardFxModel.drop(i, n, 8, 1)
				expect(last).toBeCloseTo(0)
			end
		end
	end)

	it("stays landed after the end, where the drawing looks for the way a lump is flying", function()
		local landed = BackyardFxModel.drop(5, 12, 8, 1)
		local past = BackyardFxModel.drop(5, 12, 8, 1.02)
		expect((past - landed).Magnitude).toBeCloseTo(0)
	end)
end)

describe("BackyardFxModel.foam", function()
	it("flies from the nozzle to the end of its slice and no further, so none comes out behind a hedge", function()
		for _, length in { 5, 36 } do
			for i = 1, 3 do
				local farthest = 0
				for step = 0, 40 do
					local distance, _, size = BackyardFxModel.foam(i, 3, length, step / 40)
					expect(distance).toBeGreaterThanOrEqual(0)
					expect(distance + size / 2).toBeLessThanOrEqual(length + 0.001)
					farthest = math.max(farthest, distance)
				end
				expect(farthest).toBeGreaterThan(length * 0.7)
				local _, _, last = BackyardFxModel.foam(i, 3, length, 1)
				expect(last).toBeCloseTo(0)
			end
		end
	end)
end)

describe("BackyardFxModel.loudness", function()
	it("is full close by, fades across the garden and ends in silence", function()
		expect(BackyardFxModel.loudness(0)).toBe(1)
		expect(BackyardFxModel.loudness(20)).toBe(1)
		expect(BackyardFxModel.loudness(45)).toBeCloseTo(0.5)
		expect(BackyardFxModel.loudness(70)).toBe(0)
		expect(BackyardFxModel.loudness(500)).toBe(0)
	end)
end)

describe("BackyardFxModel.counts", function()
	it("keeps every piece inside the 30 particles a phone gets for one effect, solid lumps included", function()
		local phone = BackyardFxModel.counts(true)
		expect(phone.Puff).toBeLessThanOrEqual(30)
		expect(phone.Drops + phone.Spray).toBeLessThanOrEqual(30)
		expect(phone.FoamPerSlice * BackyardFxModel.SLICES + 1).toBeLessThanOrEqual(30) -- 1: the bubble
	end)
end)
