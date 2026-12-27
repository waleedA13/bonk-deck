--!strict
-- Food launcher picture math (#157): pure, so LauncherFx only draws what these return, all from server times.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local LauncherFxModel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.LauncherFxModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- Stepped at 100, fires at 101, lands at 102.5, ready again at 113 (Config.FoodLauncher's numbers).
local function launch(): any
	return {
		launcherId = "FoodLauncher1",
		origin = Vector3.new(0, 6, 0),
		landing = Vector3.new(0, 0, 40),
		radius = 8,
		steppedAt = 100,
		firesAt = 101,
		landsAt = 102.5,
		readyAt = 113,
	}
end

describe("LauncherFxModel.valid", function()
	it("accepts the server's payload", function()
		expect(LauncherFxModel.valid(launch())).toBe(true)
	end)

	it("refuses anything that isn't one", function()
		expect(LauncherFxModel.valid(nil)).toBe(false)
		expect(LauncherFxModel.valid("launch")).toBe(false)
		local noId = launch()
		noId.launcherId = 5
		expect(LauncherFxModel.valid(noId)).toBe(false)
		local noOrigin = launch()
		noOrigin.origin = nil
		expect(LauncherFxModel.valid(noOrigin)).toBe(false)
		local nanLanding = launch()
		nanLanding.landing = Vector3.new(0 / 0, 0, 0)
		expect(LauncherFxModel.valid(nanLanding)).toBe(false)
		local flatRing = launch()
		flatRing.radius = 0
		expect(LauncherFxModel.valid(flatRing)).toBe(false)
		local hugeTime = launch()
		hugeTime.landsAt = math.huge
		expect(LauncherFxModel.valid(hugeTime)).toBe(false)
	end)

	it("refuses times out of order", function()
		local backwards = launch()
		backwards.firesAt = 99
		expect(LauncherFxModel.valid(backwards)).toBe(false)
		local noFlight = launch()
		noFlight.landsAt = noFlight.firesAt
		expect(LauncherFxModel.valid(noFlight)).toBe(false)
	end)
end)

describe("LauncherFxModel.plate", function()
	it("is off at ReadyAt 0 or a missing attribute", function()
		expect(LauncherFxModel.plate(0, 50)).toBe("Off")
		expect(LauncherFxModel.plate(nil, 50)).toBe("Off")
		expect(LauncherFxModel.plate("soon", 50)).toBe("Off")
	end)

	it("is ready from ReadyAt on and cooling before it", function()
		expect(LauncherFxModel.plate(113, 112.9)).toBe("Cooling")
		expect(LauncherFxModel.plate(113, 113)).toBe("Ready")
		expect(LauncherFxModel.plate(113, 500)).toBe("Ready")
	end)
end)

describe("LauncherFxModel.meter", function()
	it("rises from 0 at the launch to 1 at ReadyAt", function()
		expect(LauncherFxModel.meter(113, 101, 12)).toBeCloseTo(0, 5)
		expect(LauncherFxModel.meter(113, 107, 12)).toBeCloseTo(0.5, 5)
		expect(LauncherFxModel.meter(113, 113, 12)).toBe(1)
		expect(LauncherFxModel.meter(113, 200, 12)).toBe(1)
	end)

	it("stays in 0..1 for a wait longer than the cooldown (the arm delay) and a bad cooldown", function()
		expect(LauncherFxModel.meter(113, 90, 12)).toBe(0)
		expect(LauncherFxModel.meter(113, 107, 0)).toBe(0)
	end)
end)

describe("LauncherFxModel.phase", function()
	it("follows the server's times", function()
		local p = launch()
		expect(LauncherFxModel.phase(p, 99, 3)).toBe("WindUp") -- a client clock a little behind still winds up
		expect(LauncherFxModel.phase(p, 100.5, 3)).toBe("WindUp")
		expect(LauncherFxModel.phase(p, 101, 3)).toBe("Flight")
		expect(LauncherFxModel.phase(p, 102.4, 3)).toBe("Flight")
		expect(LauncherFxModel.phase(p, 102.5, 3)).toBe("Splat")
		expect(LauncherFxModel.phase(p, 105.4, 3)).toBe("Splat")
		expect(LauncherFxModel.phase(p, 105.5, 3)).toBe("Done")
	end)
end)

describe("LauncherFxModel.windUp", function()
	it("cranks from 0 at steppedAt to 1 at firesAt", function()
		local p = launch()
		expect(LauncherFxModel.windUp(p, 99)).toBe(0)
		expect(LauncherFxModel.windUp(p, 100.25)).toBeCloseTo(0.25, 5)
		expect(LauncherFxModel.windUp(p, 101)).toBe(1)
		expect(LauncherFxModel.windUp(p, 104)).toBe(1)
	end)
end)

describe("LauncherFxModel.ringFill", function()
	it("fills from steppedAt until the jelly lands", function()
		local p = launch()
		expect(LauncherFxModel.ringFill(p, 100)).toBe(0)
		expect(LauncherFxModel.ringFill(p, 101.25)).toBeCloseTo(0.5, 5)
		expect(LauncherFxModel.ringFill(p, 102.5)).toBe(1)
	end)

	it("clamps outside the launch, so a late client joins a part-filled ring", function()
		local p = launch()
		expect(LauncherFxModel.ringFill(p, 90)).toBe(0)
		expect(LauncherFxModel.ringFill(p, 110)).toBe(1)
	end)
end)

describe("LauncherFxModel.flight", function()
	it("runs 0 to 1 from firesAt to landsAt", function()
		local p = launch()
		expect(LauncherFxModel.flight(p, 100.5)).toBe(0)
		expect(LauncherFxModel.flight(p, 101.75)).toBeCloseTo(0.5, 5)
		expect(LauncherFxModel.flight(p, 103)).toBe(1)
	end)
end)

describe("LauncherFxModel.arc", function()
	local apex = Config.FoodLauncher.ArcApexStuds

	it("starts at the origin and ends on the landing", function()
		local p = launch()
		expect(LauncherFxModel.arc(p, 0, apex)).toEqual(p.origin)
		expect(LauncherFxModel.arc(p, 1, apex)).toEqual(p.landing)
	end)

	it("peaks the apex above the straight line at half way", function()
		local p = launch()
		local mid = LauncherFxModel.arc(p, 0.5, apex)
		expect(mid.X).toBeCloseTo(0, 5)
		expect(mid.Z).toBeCloseTo(20, 5)
		expect(mid.Y).toBeCloseTo(3 + apex, 5)
	end)

	it("never dips under the straight line", function()
		local p = launch()
		for i = 0, 10 do
			local t = i / 10
			expect(LauncherFxModel.arc(p, t, apex).Y >= p.origin.Y + (p.landing.Y - p.origin.Y) * t - 1e-4).toBe(true)
		end
	end)
end)

describe("LauncherFxModel.splatAlpha", function()
	it("is solid from the landing and gone after the splat's seconds", function()
		local p = launch()
		expect(LauncherFxModel.splatAlpha(p, 102.4, 3)).toBe(0)
		expect(LauncherFxModel.splatAlpha(p, 102.5, 3)).toBe(1)
		expect(LauncherFxModel.splatAlpha(p, 104, 3)).toBe(1)
		expect(LauncherFxModel.splatAlpha(p, 105.5, 3)).toBe(0)
	end)

	it("fades over the last FADE_SECONDS", function()
		local p = launch()
		local half = 105.5 - LauncherFxModel.FADE_SECONDS / 2
		expect(LauncherFxModel.splatAlpha(p, half, 3)).toBeCloseTo(0.5, 5)
	end)
end)

describe("LauncherFxModel.motion", function()
	it("is full normally and turned down under Reduced Motion", function()
		expect(LauncherFxModel.motion(false)).toBe(1)
		expect(LauncherFxModel.motion(true)).toBe(LauncherFxModel.REDUCED_MOTION)
		expect(LauncherFxModel.REDUCED_MOTION < 0.5).toBe(true)
	end)
end)

describe("LauncherFxModel.loudness", function()
	it("is full close by and quiet, never silent, far away", function()
		expect(LauncherFxModel.loudness(0)).toBe(1)
		expect(LauncherFxModel.loudness(30)).toBe(1)
		expect(LauncherFxModel.loudness(75)).toBeCloseTo(0.65, 5)
		expect(LauncherFxModel.loudness(500)).toBeCloseTo(0.3, 5)
	end)
end)

describe("LauncherFxModel.counts", function()
	it("stays under the phone cap per launch on touch, solid pieces included", function()
		local counts = LauncherFxModel.counts(true)
		local all = 4 -- the jelly itself, the puddle, the wave and the flash
		for _, count in counts :: any do
			expect(count >= 1).toBe(true)
			all += count
		end
		expect(all <= Config.FoodLauncher.MaxPhoneParticles).toBe(true)
	end)

	it("gives other devices more of everything", function()
		local phone, full = LauncherFxModel.counts(true) :: any, LauncherFxModel.counts(false) :: any
		for name, count in phone do
			expect(full[name] > count).toBe(true)
		end
	end)
end)

describe("LauncherFxModel.keyed", function()
	local keys = { { 1, 10, 0 }, { 2, 20, 4 }, { 4, 0, 4 } }

	it("runs between the rows and holds the ends", function()
		expect(LauncherFxModel.keyed(keys, 0, 2)).toBe(10)
		expect(LauncherFxModel.keyed(keys, 1, 2)).toBe(10)
		expect(LauncherFxModel.keyed(keys, 1.25, 2)).toBeCloseTo(12.5, 5)
		expect(LauncherFxModel.keyed(keys, 3, 2)).toBeCloseTo(10, 5)
		expect(LauncherFxModel.keyed(keys, 9, 2)).toBe(0)
		expect(LauncherFxModel.keyed(keys, 1.5, 3)).toBeCloseTo(2, 5)
	end)

	it("eases out of and into each row when asked", function()
		expect(LauncherFxModel.keyed(keys, 1.1, 2, true)).toBeLessThan(11)
		expect(LauncherFxModel.keyed(keys, 1.5, 2, true)).toBeCloseTo(15, 5)
		expect(LauncherFxModel.keyed(keys, 1.9, 2, true)).toBeGreaterThan(19)
	end)
end)

describe("LauncherFxModel.shadow", function()
	it("starts as a dot and grows faster and faster, well inside the ring", function()
		expect(LauncherFxModel.shadow(0)).toBeLessThan(0.05)
		local before, step = LauncherFxModel.shadow(0), 0
		for i = 1, 5 do
			local now = LauncherFxModel.shadow(i / 5)
			expect(now - before).toBeGreaterThan(step)
			before, step = now, now - before
		end
		expect(LauncherFxModel.shadow(1)).toBeLessThan(0.35)
	end)
end)
