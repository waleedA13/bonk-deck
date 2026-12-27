--!strict
-- The first-person weapon's motion curves (#82): every curve starts and ends at rest, the Sniper kicks harder and
-- slower than the Blaster, the 2x last noodle kicks hardest, a reload stretches with its duration, a swap changes
-- model at its middle, and the gun only shows when it should.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ViewmodelMath = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelMath)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local FIELDS = { "x", "y", "z", "pitch", "yaw", "roll" }

local function atRest(p: ViewmodelMath.Pose)
	for _, f in FIELDS do
		expect(math.abs((p :: any)[f])).toBeLessThan(1e-6)
	end
end

local function peak(keys: { ViewmodelMath.Key }, field: string): number
	local best = 0
	for _, k in keys do
		best = math.max(best, math.abs((k :: any)[field] or 0))
	end
	return best
end

local function lastT(keys: { ViewmodelMath.Key }): number
	return keys[#keys].t
end

describe("ViewmodelMath.sample", function()
	local keys: { ViewmodelMath.Key } = {
		{ t = 0 },
		{ t = 1, x = 2, pitch = 10, ease = "linear" },
	}
	it("interpolates between keys and holds outside them", function()
		local p = ViewmodelMath.newPose()
		ViewmodelMath.sample(keys, 0.5, p)
		expect(p.x).toBeCloseTo(1)
		expect(p.pitch).toBeCloseTo(5)
		ViewmodelMath.sample(keys, -1, p)
		atRest(p)
		ViewmodelMath.sample(keys, 3, p)
		expect(p.x).toBe(2)
	end)

	it("eases every kind from 0 to 1", function()
		for _, kind in { "linear", "outQuad", "outCubic", "inQuad", "inOutQuad", "outBack" } do
			expect(ViewmodelMath.ease(kind :: any, 0)).toBeCloseTo(0)
			expect(ViewmodelMath.ease(kind :: any, 1)).toBeCloseTo(1)
		end
	end)
end)

describe("ViewmodelMath tuning", function()
	it("has motion for every weapon, the starter pistol included (#177)", function()
		for _, id in WeaponConfig.Order do
			expect(ViewmodelMath.tuning(id)).toBeDefined()
		end
		-- An unknown id falls back to the default weapon instead of erroring mid-frame.
		expect(ViewmodelMath.tuning("Nope")).toBe(ViewmodelMath.tuning(WeaponConfig.DefaultWeaponId))
	end)

	it("starts and ends every one-shot motion at rest", function()
		for _, id in WeaponConfig.Order do
			local tune = ViewmodelMath.tuning(id)
			local p = ViewmodelMath.newPose()
			for _, keys in { tune.kick, tune.kickBoosted, tune.reload, tune.landing, tune.dodge } do
				atRest(ViewmodelMath.sample(keys, 0, p))
				atRest(ViewmodelMath.sample(keys, lastT(keys), p))
			end
			atRest(ViewmodelMath.sample(tune.swapOut, 0, p))
			atRest(ViewmodelMath.sample(tune.swapIn, lastT(tune.swapIn), p))
		end
	end)

	it("kicks the Sniper harder and slower than the Blaster, and the 2x last noodle hardest", function()
		local blaster = ViewmodelMath.tuning("ChickenBlaster")
		local sniper = ViewmodelMath.tuning("NoodleSniper")
		expect(peak(sniper.kick, "z")).toBeGreaterThan(peak(blaster.kick, "z"))
		expect(peak(sniper.kick, "pitch")).toBeGreaterThan(peak(blaster.kick, "pitch"))
		expect(lastT(sniper.kick)).toBeGreaterThan(lastT(blaster.kick))
		expect(peak(sniper.kickBoosted, "z")).toBeGreaterThan(peak(sniper.kick, "z"))
		expect(lastT(sniper.kickBoosted)).toBeGreaterThan(lastT(sniper.kick))
	end)

	it("gives the starter pistol its own snappy pop: less push back and shorter than the Blaster's (#177)", function()
		local pistol = ViewmodelMath.tuning("StarterPistol")
		local blaster = ViewmodelMath.tuning("ChickenBlaster")
		expect(pistol).never.toBe(blaster)
		expect(peak(pistol.kick, "z")).toBeLessThan(peak(blaster.kick, "z"))
		expect(lastT(pistol.kick)).toBeLessThan(lastT(blaster.kick))
		expect(peak(pistol.kick, "pitch")).toBeGreaterThan(0) -- the muzzle flips up
	end)

	it("settles each kick before the next shot can fire", function()
		for _, id in WeaponConfig.Order do
			local interval = 1 / WeaponConfig.Weapons[id].FireRate
			expect(lastT(ViewmodelMath.tuning(id).kick)).toBeLessThanOrEqual(interval)
		end
	end)

	it("drops the old weapon out of view by the middle of the swap", function()
		for _, id in WeaponConfig.Order do
			local tune = ViewmodelMath.tuning(id)
			expect(lastT(tune.swapOut)).toBeCloseTo(ViewmodelMath.SWAP_CHANGE)
			expect(tune.swapOut[#tune.swapOut].y or 0).toBeLessThan(-0.8)
			expect(lastT(tune.swapIn)).toBeCloseTo(WeaponConfig.SwapSeconds)
		end
	end)
end)

describe("ViewmodelMath motions", function()
	it("breathes in a loop that returns to the same pose each period", function()
		local tune = ViewmodelMath.tuning("ChickenBlaster")
		local a = ViewmodelMath.idle(tune, 0.7, ViewmodelMath.newPose())
		local b = ViewmodelMath.idle(tune, 0.7 + tune.idle.period, ViewmodelMath.newPose())
		for _, f in FIELDS do
			expect((a :: any)[f]).toBeCloseTo((b :: any)[f], 5)
		end
	end)

	it("bobs only while walking", function()
		local tune = ViewmodelMath.tuning("NoodleSniper")
		atRest(ViewmodelMath.bob(tune, 1.3, 0, ViewmodelMath.newPose()))
		local p = ViewmodelMath.bob(tune, math.pi / 2, 1, ViewmodelMath.newPose())
		expect(p.x).toBeCloseTo(tune.bob.amp.x)
		expect(p.y).toBeCloseTo(tune.bob.amp.y) -- the bounce peaks at the stride's middle
	end)

	it("sways against a turn and caps it", function()
		local tune = ViewmodelMath.tuning("ChickenBlaster")
		local p = ViewmodelMath.swayTarget(tune, 10, 0, ViewmodelMath.newPose())
		expect(p.x).toBeLessThan(0) -- turning right leaves the gun behind, to the left
		local big = ViewmodelMath.swayTarget(tune, 1000, 1000, ViewmodelMath.newPose())
		expect(math.abs(big.x)).toBeCloseTo(tune.sway.cap.x)
		expect(math.abs(big.yaw)).toBeCloseTo(tune.sway.cap.yaw)
		expect(math.abs(big.pitch)).toBeCloseTo(tune.sway.cap.pitch)
	end)

	it("mirrors the dodge lean with the dash side and keeps the dip on a straight dodge", function()
		local tune = ViewmodelMath.tuning("ChickenBlaster")
		local right = ViewmodelMath.dodge(tune, 0.1, 1, ViewmodelMath.newPose())
		local left = ViewmodelMath.dodge(tune, 0.1, -1, ViewmodelMath.newPose())
		local straight = ViewmodelMath.dodge(tune, 0.1, 0, ViewmodelMath.newPose())
		expect(right.x).toBeCloseTo(-left.x)
		expect(right.roll).toBeCloseTo(-left.roll)
		expect(right.y).toBeCloseTo(left.y)
		expect(straight.y).toBeLessThan(0)
		expect(straight.roll).toBeCloseTo(0)
	end)

	it("stretches the reload to its real length (Butter Fingers)", function()
		expect(ViewmodelMath.reloadAlpha(10, 10, 11.6)).toBeCloseTo(0)
		expect(ViewmodelMath.reloadAlpha(10.8, 10, 11.6)).toBeCloseTo(0.5)
		expect(ViewmodelMath.reloadAlpha(11.2, 10, 12.4)).toBeCloseTo(0.5)
		expect(ViewmodelMath.reloadAlpha(20, 10, 11.6)).toBeNil()
		expect(ViewmodelMath.reloadAlpha(10, 10, 10)).toBeNil()
	end)

	it("resumes a reload when its weapon is drawn again, instead of replaying it", function()
		local starts = {}
		-- Blaster empties at 10 and reloads until 12.4.
		expect(ViewmodelMath.reloadStart(starts, 12.4, 10)).toBe(10)
		-- Swapped away and back at 11.2: the server sends the same end again.
		local start = ViewmodelMath.reloadStart(starts, 12.4, 11.2)
		expect(start).toBe(10)
		expect(ViewmodelMath.reloadAlpha(11.2, start, 12.4)).toBeCloseTo(0.5)
		-- A new reload (a new end) starts fresh, and finished ones are forgotten.
		expect(ViewmodelMath.reloadStart(starts, 15, 13)).toBe(13)
		expect(starts[12.4]).toBeNil()
	end)

	it("pulses the 2x glow inside its range", function()
		for t = 0, 1, 0.05 do
			local b = ViewmodelMath.glow(t)
			expect(b).toBeGreaterThanOrEqual(ViewmodelMath.GLOW_MIN - 1e-6)
			expect(b).toBeLessThanOrEqual(ViewmodelMath.GLOW_MAX + 1e-6)
		end
		expect(ViewmodelMath.glow(0)).toBeCloseTo(ViewmodelMath.GLOW_MIN)
		expect(ViewmodelMath.glow(0.25)).toBeCloseTo(ViewmodelMath.GLOW_MAX)
	end)

	it("tucks the gun away while scoped: fully hidden at 1, at rest at 0", function()
		local p = ViewmodelMath.newPose()
		expect(ViewmodelMath.scope(0, p)).toBe(0)
		atRest(p)
		expect(ViewmodelMath.scope(1, p)).toBe(1)
		expect(p.y).toBeLessThan(-0.4)
	end)

	it("keeps ordinary motion inside the phone-safe limits", function()
		local tune = ViewmodelMath.tuning("NoodleSniper")
		local p = { x = 1, y = 1, z = 1, pitch = 50, yaw = -50, roll = 50 }
		ViewmodelMath.limit(tune, p)
		expect(p.x).toBeCloseTo(tune.limit.x)
		expect(p.y).toBeCloseTo(tune.limit.up)
		expect(p.z).toBeCloseTo(tune.limit.back)
		expect(p.pitch).toBeCloseTo(tune.limit.pitch)
		expect(p.yaw).toBeCloseTo(-tune.limit.yaw)
		expect(p.roll).toBeCloseTo(tune.limit.roll)
	end)

	it("settles a spring on its target without overshooting wildly, even on a long frame", function()
		local x, v = 0, 0
		for _ = 1, 120 do
			x, v = ViewmodelMath.spring(x, v, 1, 6.5, 0.82, 1 / 60)
		end
		expect(x).toBeCloseTo(1, 2)
		x, v = ViewmodelMath.spring(0, 0, 1, 6.5, 0.82, 5)
		expect(x).toBeLessThan(1.5)
	end)

	it("builds a CFrame from a pose", function()
		local cf = ViewmodelMath.toCFrame({ x = 1, y = 2, z = 3, pitch = 0, yaw = 0, roll = 0 })
		expect(cf.Position.X).toBeCloseTo(1)
		expect(cf.Position.Z).toBeCloseTo(3)
		local tipped = ViewmodelMath.toCFrame({ x = 0, y = 0, z = 0, pitch = 10, yaw = 0, roll = 0 })
		expect(tipped.LookVector.Y).toBeGreaterThan(0) -- positive pitch tips the barrel up
	end)
end)

describe("ViewmodelMath.boosted", function()
	it("is only the last shot of a weapon that does more with it (Vee)", function()
		expect(ViewmodelMath.boosted(1, 2, 0)).toBe(true)
		expect(ViewmodelMath.boosted(1, 1, 0)).toBe(false)
		expect(ViewmodelMath.boosted(2, 2, 0)).toBe(false)
		expect(ViewmodelMath.boosted(nil, 2, 0)).toBe(false)
		expect(ViewmodelMath.boosted("1", 2, 0)).toBe(false)
		expect(ViewmodelMath.boosted(1, 2, nil)).toBe(true)
		expect(ViewmodelMath.boosted(1, 2, 1700000000)).toBe(false) -- #351: a reload started with one shot left
	end)
end)

describe("ViewmodelMath.visible", function()
	local base: ViewmodelMath.Visibility = {
		alive = true,
		ragdolled = false,
		ownCamera = true,
		firstPerson = true,
		phase = "Round",
		inRound = true,
	}
	local function with(patch: { [string]: any }): ViewmodelMath.Visibility
		local s = table.clone(base) :: any
		for k, v in patch do
			s[k] = v
		end
		return s
	end

	it("shows while playing in first person, also in the lobby", function()
		expect(ViewmodelMath.visible(base)).toBe(true)
		expect(ViewmodelMath.visible(with({ phase = "Intermission", inRound = false }))).toBe(true)
		expect(ViewmodelMath.visible(with({ phase = nil, inRound = nil }))).toBe(true)
	end)

	it("hides while knocked out, spectating, in the draft or at match end, or out of first person", function()
		expect(ViewmodelMath.visible(with({ alive = false }))).toBe(false)
		expect(ViewmodelMath.visible(with({ ragdolled = true }))).toBe(false)
		expect(ViewmodelMath.visible(with({ ownCamera = false }))).toBe(false)
		expect(ViewmodelMath.visible(with({ inRound = false }))).toBe(false)
		expect(ViewmodelMath.visible(with({ phase = "Draft" }))).toBe(false)
		expect(ViewmodelMath.visible(with({ phase = "MatchEnd" }))).toBe(false)
		expect(ViewmodelMath.visible(with({ firstPerson = false }))).toBe(false)
	end)
end)
