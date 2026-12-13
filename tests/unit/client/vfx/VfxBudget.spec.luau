--!strict
-- The phone budget for every effect (#7): who plays, at what detail (vault Research/VFX/VFX Budget for Mobile).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local VfxBudget = require(StarterPlayer.StarterPlayerScripts.Client.vfx.VfxBudget)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("VfxBudget", function()
	it("starts phones at a lower quality and a lower live-particle cap", function()
		expect(VfxBudget.quality(true) < VfxBudget.quality(false)).toBe(true)
		expect(VfxBudget.maxLive(true) < VfxBudget.maxLive(false)).toBe(true)
		expect(VfxBudget.maxLive(true) <= 360).toBe(true)
	end)

	it("plays a nearby effect at the given quality", function()
		local play, detail = VfxBudget.decide(20, false, 1)
		expect(play).toBe(true)
		expect(detail).toBe(1)
	end)

	it("halves someone else's effect past the low-detail distance and skips it past the cull distance", function()
		local play, detail = VfxBudget.decide(VfxBudget.LOW_DETAIL_DISTANCE + 1, false, 1)
		expect(play).toBe(true)
		expect(detail).toBe(0.5)
		play = VfxBudget.decide(VfxBudget.CULL_DISTANCE + 1, false, 1)
		expect(play).toBe(false)
	end)

	it("never skips or halves an important effect (your own shot, a hit on you)", function()
		local play, detail = VfxBudget.decide(VfxBudget.CULL_DISTANCE * 3, true, 1)
		expect(play).toBe(true)
		expect(detail).toBe(1)
	end)

	it("plays with no camera, and treats a broken distance as far", function()
		expect((VfxBudget.decide(nil, false, 1))).toBe(true)
		expect((VfxBudget.decide(0 / 0, false, 1))).toBe(false)
	end)

	it("scales burst counts by detail but always emits at least one", function()
		expect(VfxBudget.count(10, 1)).toBe(10)
		expect(VfxBudget.count(10, 0.6)).toBe(6)
		expect(VfxBudget.count(1, 0.25)).toBe(1)
		expect(VfxBudget.count(0, 1)).toBe(0)
	end)
end)
