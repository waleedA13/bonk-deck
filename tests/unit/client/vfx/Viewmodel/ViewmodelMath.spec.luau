--!strict
-- The first-person weapon's motion curves (#82): every curve starts and ends at rest, the Sniper kicks harder and
-- slower than the Blaster, the 2x last noodle kicks hardest, a reload stretches with its duration, a swap changes
-- model at its middle, a dodge moves the gun its own way in each direction, and the gun only shows when it should.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local DodgeRules = require(ReplicatedStorage.Shared.Weapons.DodgeRules)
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
			for _, keys in { tune.kick, tune.kickBoosted, tune.reload, tune.landing } do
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

	it("moves every field of swapOut one way, to an end that isn't 0 (putAway measures by it)", function()
		for _, id in WeaponConfig.Order do
			local keys = ViewmodelMath.tuning(id).swapOut
			for _, f in FIELDS do
				local last: number = (keys[#keys] :: any)[f] or 0
				expect(last).never.toBe(0)
				for i = 2, #keys do
					local moved: number = ((keys[i] :: any)[f] or 0) - ((keys[i - 1] :: any)[f] or 0)
					expect(moved * math.sign(last)).toBeGreaterThanOrEqual(0)
				end
			end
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

	it("puts a gun at rest away exactly as swapOut does", function()
		for _, id in WeaponConfig.Order do
			local tune = ViewmodelMath.tuning(id)
			for t = 0, ViewmodelMath.SWAP_CHANGE, 0.005 do
				local p = ViewmodelMath.putAway(tune, t, ViewmodelMath.ZERO, ViewmodelMath.newPose())
				local plain = ViewmodelMath.sample(tune.swapOut, t, ViewmodelMath.newPose())
				for _, f in FIELDS do
					expect((p :: any)[f]).toBe((plain :: any)[f])
				end
			end
		end
	end)

	it("puts a gun away from any pose a reload or another swap left it in: no jump, and no field turns back", function()
		for _, id in WeaponConfig.Order do
			local tune = ViewmodelMath.tuning(id)
			-- Where the next gun comes up from
			local low = ViewmodelMath.sample(tune.swapIn, ViewmodelMath.SWAP_CHANGE, ViewmodelMath.newPose())
			local froms: { ViewmodelMath.Pose } = {}
			for i = 0, 1, 0.05 do -- through a reload, 0 at rest
				for j = 0, 1, 0.1 do -- while the gun comes up, 1 once it is up
					local from = ViewmodelMath.sample(tune.reload, i, ViewmodelMath.newPose())
					local t = math.lerp(ViewmodelMath.SWAP_CHANGE, WeaponConfig.SwapSeconds, j)
					table.insert(
						froms,
						ViewmodelMath.add(from, ViewmodelMath.sample(tune.swapIn, t, ViewmodelMath.newPose()))
					)
				end
			end
			local jumps, turns, leaps, misses = 0, 0, 0, 0
			local p, last = ViewmodelMath.newPose(), ViewmodelMath.newPose()
			for _, from in froms do
				for step = 0, 50 do
					ViewmodelMath.putAway(tune, step / 50 * ViewmodelMath.SWAP_CHANGE, from, p)
					for _, f in FIELDS do
						local at: number, start: number, goal: number = (p :: any)[f], (from :: any)[f], (low :: any)[f]
						-- `not (a < b)`: a NaN counts too
						if step == 0 then
							jumps += if not (math.abs(at - start) < 1e-9) then 1 else 0
						else
							local way = (at - (last :: any)[f]) * math.sign(goal - start)
							turns += if not (way > -1e-9) then 1 else 0
							leaps += if not (way < 0.2 * math.abs(goal - start) + 1e-9) then 1 else 0
						end
						if step == 50 then
							misses += if not (math.abs(at - goal) < 1e-9) then 1 else 0
						end
					end
					ViewmodelMath.add(ViewmodelMath.clear(last), p)
				end
			end
			expect(jumps).toBe(0) -- it starts where the gun was
			expect(turns).toBe(0) -- every field only ever moves toward its end,
			expect(leaps).toBe(0) -- less than a fifth of its way in 5 ms,
			expect(misses).toBe(0) -- and is there by the time a gun comes up
		end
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

describe("ViewmodelMath.walk", function()
	it("is how fast you walk, up to the full bob at a full walk", function()
		expect(ViewmodelMath.walk(true, true, 0)).toBe(0)
		expect(ViewmodelMath.walk(true, true, 8)).toBeCloseTo(0.5)
		expect(ViewmodelMath.walk(true, true, 16)).toBe(1)
		expect(ViewmodelMath.walk(true, true, 60)).toBe(1)
	end)

	it("is nothing in the air", function()
		expect(ViewmodelMath.walk(false, true, 16)).toBe(0)
	end)

	it("is nothing while you slide without walking, so a dodge ends still (#296)", function()
		expect(ViewmodelMath.walk(true, false, 40)).toBe(0)
	end)
end)

-- #296: a dodge starts on the press and moves the gun its own way in each direction.
describe("ViewmodelMath.dodge", function()
	-- The four plain ways to dash, as `dashParts` gives them: how far to the right and how far ahead.
	local WAYS = {
		{ side = 1, ahead = 0 },
		{ side = -1, ahead = 0 },
		{ side = 0, ahead = 1 },
		{ side = 0, ahead = -1 },
	}
	local function at(id: string, t: number, side: number, ahead: number): ViewmodelMath.Pose
		return ViewmodelMath.dodge(ViewmodelMath.tuning(id), t, side, ahead, ViewmodelMath.newPose())
	end

	it("starts and ends at rest, whichever way the dash goes", function()
		for _, id in WeaponConfig.Order do
			for _, way in WAYS do
				atRest(at(id, 0, way.side, way.ahead))
				atRest(at(id, ViewmodelMath.DODGE_SECONDS, way.side, way.ahead))
			end
		end
	end)

	it("is at rest before the first dodge, which has no direction yet", function()
		for _, id in WeaponConfig.Order do
			atRest(at(id, math.huge, 0, 0))
		end
	end)

	it("leaves the gun behind its own way: right, left, forward and back", function()
		for _, id in WeaponConfig.Order do
			local right, left = at(id, 0.05, 1, 0), at(id, 0.05, -1, 0)
			local forward, back = at(id, 0.05, 0, 1), at(id, 0.05, 0, -1)
			expect(right.x).toBeLessThan(-0.02)
			expect(right.roll).toBeLessThan(-5)
			expect(left.x).toBeGreaterThan(0.02)
			expect(left.roll).toBeGreaterThan(5)
			expect(forward.z).toBeGreaterThan(0.02) -- toward you
			expect(back.z).toBeLessThan(-0.02) -- away from you
			for _, p in { right, left, forward, back } do
				expect(p.y).toBeLessThan(-0.02) -- down, never up into the crosshair
			end
		end
	end)

	it("swings through to the other side on its way home", function()
		-- Forward and back do it in depth: the next spec.
		for _, id in WeaponConfig.Order do
			expect(at(id, 0.18, 1, 0).x).toBeGreaterThan(0.01)
			expect(at(id, 0.18, -1, 0).x).toBeLessThan(-0.01)
		end
	end)

	it("goes a little over before it settles, whichever way the dash goes", function()
		for _, id in WeaponConfig.Order do
			for _, way in WAYS do
				expect(at(id, 0.295, way.side, way.ahead).y).toBeGreaterThan(0.004)
			end
		end
	end)

	it("tells forward from back by size: the gun grows on one and shrinks on the other", function()
		-- Less depth than this and both look like the same dip (seen on the Sniper with 0.03 studs and no pitch).
		for _, id in WeaponConfig.Order do
			local forward, back = at(id, 0.05, 0, 1), at(id, 0.05, 0, -1)
			expect(forward.z - back.z).toBeGreaterThan(0.15)
			expect(forward.pitch).toBeGreaterThan(2)
			expect(back.pitch).toBeLessThan(-2)
			forward, back = at(id, 0.18, 0, 1), at(id, 0.18, 0, -1) -- and the other way round as it swings through
			expect(back.z - forward.z).toBeGreaterThan(0.07)
		end
	end)

	it("never moves the arms away without dropping them, which would show where they are cut off", function()
		for _, id in WeaponConfig.Order do
			for _, way in WAYS do
				for t = 0, ViewmodelMath.DODGE_SECONDS, 0.005 do
					local p = at(id, t, way.side, way.ahead)
					expect(-p.z + p.y).toBeLessThan(0.025) -- studs away, less studs down
				end
			end
		end
	end)

	it("never holds still before it is home", function()
		for _, id in WeaponConfig.Order do
			for _, way in WAYS do
				local before = at(id, 0, way.side, way.ahead)
				for frame = 1, 16 do -- 60 a second, home at 0.27
					local p = at(id, frame / 60, way.side, way.ahead)
					local most = 0
					for _, f in FIELDS do
						most = math.max(most, math.abs((p :: any)[f] - (before :: any)[f]))
					end
					expect(most).toBeGreaterThan(0.01) -- studs or degrees
					before = p
				end
			end
		end
	end)

	it("mixes two ways by how far the dash goes each way", function()
		for _, id in WeaponConfig.Order do
			local p = at(id, 0.05, 0.6, -0.8)
			local right, back = at(id, 0.05, 1, 0), at(id, 0.05, 0, -1)
			for _, f in FIELDS do
				expect((p :: any)[f]).toBeCloseTo(((right :: any)[f] * 3 + (back :: any)[f] * 4) / 7, 6)
			end
		end
	end)

	it("is over before the next dodge can start", function()
		expect(ViewmodelMath.DODGE_SECONDS).toBeLessThan(DodgeRules.Config.GapSeconds)
	end)

	it("fits the phone-safe box, so no part of it is cut off", function()
		for _, id in WeaponConfig.Order do
			local tune = ViewmodelMath.tuning(id)
			for _, way in WAYS do
				for t = 0, ViewmodelMath.DODGE_SECONDS, 0.005 do
					local p = at(id, t, way.side, way.ahead)
					local limited = ViewmodelMath.limit(tune, table.clone(p))
					for _, f in FIELDS do
						expect((limited :: any)[f]).toBe((p :: any)[f])
					end
				end
			end
		end
	end)

	it("shows less of itself after a shot and in a reload, so you still see those", function()
		expect(ViewmodelMath.dodgeKeep(false, false)).toBe(1)
		expect(ViewmodelMath.dodgeKeep(true, false)).toBeCloseTo(0.35)
		expect(ViewmodelMath.dodgeKeep(false, true)).toBeCloseTo(0.5)
		expect(ViewmodelMath.dodgeKeep(true, true)).toBeCloseTo(0.175)
	end)
end)

describe("ViewmodelMath.dashParts", function()
	local function parts(camera: CFrame, direction: Vector3): (number, number)
		return ViewmodelMath.dashParts(camera.RightVector, direction)
	end

	it("says how far a dash goes to the right and ahead of the way you face", function()
		-- An unturned camera looks along -Z with +X on its right.
		local side, ahead = parts(CFrame.identity, Vector3.xAxis)
		expect(side).toBeCloseTo(1, 6)
		expect(ahead).toBeCloseTo(0, 6)
		side, ahead = parts(CFrame.identity, -Vector3.zAxis)
		expect(side).toBeCloseTo(0, 6)
		expect(ahead).toBeCloseTo(1, 6)
		-- Turned a quarter to the left it looks along -X, so the same dash along -Z now goes to the right.
		side, ahead = parts(CFrame.Angles(0, math.rad(90), 0), -Vector3.zAxis)
		expect(side).toBeCloseTo(1, 6)
		expect(ahead).toBeCloseTo(0, 6)
	end)

	it("gives the same answer while you look far down or up", function()
		for _, pitch in { -80, 80 } do
			local camera = CFrame.Angles(0, math.rad(30), 0) * CFrame.Angles(math.rad(pitch), 0, 0)
			local side, ahead = parts(camera, CFrame.Angles(0, math.rad(30), 0) * Vector3.new(-0.6, 0, -0.8))
			expect(side).toBeCloseTo(-0.6, 5)
			expect(ahead).toBeCloseTo(0.8, 5)
		end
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

-- The rule Viewmodel.luau draws by: which gun shows during a swap, and from where it goes down.
describe("ViewmodelMath swap", function()
	local A, B = "ChickenBlaster", "NoodleSniper"

	-- What Viewmodel does, without a camera: `pick` is the server's answer, `frame` draws one frame and returns the gun
	-- on screen and what reload and swap do to it.
	local function newView(held: string)
		local swap = ViewmodelMath.newSwap()
		local scratch = ViewmodelMath.newPose() -- one for every frame, as Viewmodel has
		local shown: string? = held
		local view = {}
		function view.pick(id: string, now: number)
			held = id
			ViewmodelMath.swapStart(swap, now)
		end
		function view.hide()
			shown = nil
		end
		function view.frame(now: number, reloadAlpha: number?): (string, ViewmodelMath.Pose)
			local id = ViewmodelMath.swapGun(swap, now, held, shown)
			shown = id
			local p = ViewmodelMath.swapPose(swap, ViewmodelMath.tuning(id), now, reloadAlpha, scratch)
			return id, ViewmodelMath.add(ViewmodelMath.newPose(), p)
		end
		return view
	end

	local function apart(a: ViewmodelMath.Pose, b: ViewmodelMath.Pose): number
		local sum = 0
		for _, f in FIELDS do
			sum += math.abs((a :: any)[f] - (b :: any)[f])
		end
		return sum
	end

	-- What a gun that wasn't on screen does, `t` after it was picked: swapIn, with its whole reload on top.
	local function comingUp(id: string, t: number, reloadAlpha: number): ViewmodelMath.Pose
		local tune = ViewmodelMath.tuning(id)
		local pose = ViewmodelMath.sample(tune.swapIn, t, ViewmodelMath.newPose())
		return ViewmodelMath.add(pose, ViewmodelMath.sample(tune.reload, reloadAlpha, ViewmodelMath.newPose()))
	end

	it("plays a plain swap exactly as swapOut, then swapIn with the new gun's reload on top", function()
		for _, guns in { { A, B }, { B, A } } do
			local view = newView(guns[1])
			view.frame(9.98)
			view.pick(guns[2], 10)
			for step = 0, 60 do
				local t = step / 120
				local down = t < ViewmodelMath.SWAP_CHANGE
				local gun, p = view.frame(10 + t, 0.4) -- the held gun's reload: it doesn't move the old one
				expect(gun).toBe(guns[if down then 1 else 2])
				local own = if down
					then ViewmodelMath.sample(ViewmodelMath.tuning(gun).swapOut, t, ViewmodelMath.newPose())
					else comingUp(gun, t, 0.4)
				expect(apart(p, own)).toBeLessThan(1e-9)
			end
		end
	end)

	it("puts the gun down from its reload's dip, then brings the held one up", function()
		local view = newView(A)
		local _, dip = view.frame(9.98, 0.4)
		expect(dip.y).toBeLessThan(-0.1)
		view.pick(B, 10)
		local gun, first = view.frame(10, 0.2) -- the held one may be reloading too: that is not this gun's dip
		expect(gun).toBe(A)
		expect(apart(first, dip)).toBeLessThan(1e-9)
		local _, later = view.frame(10.1)
		expect(later.y).toBeLessThan(first.y)
		gun, later = view.frame(10.25)
		expect(gun).toBe(B)
		expect(later.y).toBeLessThan(-0.8)
		gun, later = view.frame(10.5)
		expect(gun).toBe(B)
		atRest(later)
	end)

	it("keeps a gun going down when you swap back, and never shows the other one", function()
		local view = newView(A)
		view.frame(9.98, 0.4) -- in its reload's dip
		view.pick(B, 10)
		view.frame(10)
		local _, before = view.frame(10.125)
		view.pick(A, 10.125)
		local gun, first = view.frame(10.125, 0.45) -- held again, so its reload counts again: the pose has it already
		expect(gun).toBe(A)
		expect(apart(first, before)).toBeLessThan(1e-9)
		-- Down after 0.25 s. It waits there, a little lower still, until 0.25 s after the last pick, and comes up from
		-- there: at a wide field of view you see all of it.
		local _, down = view.frame(10.25)
		local _, waiting = view.frame(10.37)
		expect(down.y).toBeLessThan(-0.8)
		expect(waiting.y).toBeLessThan(down.y)
		local up
		gun, up = view.frame(10.375)
		expect(gun).toBe(A)
		expect(apart(up, waiting)).toBeLessThan(0.11)
		gun, up = view.frame(10.475)
		expect(gun).toBe(A)
		expect(up.y).toBeGreaterThan(-0.8)
	end)

	it("keeps a gun down when you pick once more while it waits there", function()
		local view = newView(A)
		view.pick(B, 10)
		view.frame(10)
		view.pick(A, 10.2)
		view.frame(10.25)
		view.pick(B, 10.4)
		local gun, low = view.frame(10.4)
		expect(gun).toBe(A)
		expect(low.y).toBeLessThan(-0.8)
		local _, still = view.frame(10.64)
		expect(still.y).toBeGreaterThan(low.y - 0.11) -- however long it waits, it doesn't sink on
		local up
		gun, up = view.frame(10.7, 0.4)
		expect(gun).toBe(B)
		expect(apart(up, comingUp(B, 0.3, 0.4))).toBeLessThan(1e-9)
	end)

	it("brings a gun back up into its reload, not into the whole dip in one frame", function()
		local view = newView(A)
		local _, dip = view.frame(9.98, 0.4)
		view.pick(B, 10)
		view.frame(10)
		view.pick(A, 10.125)
		view.frame(10.37, 0.4)
		-- How much of its dip it has, on top of coming up: none where it waited, all of it once it is up
		local had, leaps = 0, 0
		for step = 0, 15 do
			local now = 10.375 + step / 60
			local _, p = view.frame(now, 0.4)
			local own = ViewmodelMath.sample(ViewmodelMath.tuning(A).swapIn, now - 10.125, ViewmodelMath.newPose())
			local has = 0
			for _, f in FIELDS do
				has = ((p :: any)[f] - (own :: any)[f]) / (dip :: any)[f]
				leaps += if not (math.abs(has - had) < 0.6) then 1 else 0 -- a NaN counts too
			end
			had = has
		end
		expect(leaps).toBe(0)
		expect(had).toBeCloseTo(1)
		-- The next gun wasn't on screen: it has its whole dip from the first frame
		view.pick(B, 11)
		view.frame(11)
		local gun, first = view.frame(11.25, 0.4)
		expect(gun).toBe(B)
		expect(apart(first, comingUp(B, 0.25, 0.4))).toBeLessThan(1e-9)
	end)

	it("puts a gun down that is still coming up", function()
		local view = newView(A)
		view.pick(B, 10)
		view.frame(10)
		-- A reload goes on while its gun is away, so a gun can come up in the middle of one
		local gun, rising = view.frame(10.33, 0.4)
		local up = ViewmodelMath.sample(ViewmodelMath.tuning(B).swapIn, 0.33, ViewmodelMath.newPose())
		expect(gun).toBe(B)
		expect(up.y).toBeLessThan(-0.1)
		expect(rising.y).toBeLessThan(up.y - 0.1)
		view.pick(A, 10.33)
		local _, first = view.frame(10.33)
		expect(apart(first, rising)).toBeLessThan(1e-9)
		local _, later = view.frame(10.43)
		expect(later.y).toBeLessThan(first.y)
		gun = view.frame(10.57)
		expect(gun).toBe(B)
		gun = view.frame(10.59)
		expect(gun).toBe(A)
	end)

	it("starts the next swap from rest, and shows the held gun at once when none was on screen", function()
		local view = newView(A)
		view.pick(B, 10)
		view.frame(10)
		view.frame(10.3, 0.4) -- it comes up in the middle of a reload, so there is a pose to forget
		view.frame(11)
		view.pick(A, 12)
		local gun, first = view.frame(12)
		expect(gun).toBe(B)
		atRest(first)
		view.hide() -- knocked out half way down
		local waiting
		gun, waiting = view.frame(12.1)
		expect(gun).toBe(A)
		expect(waiting.y).toBeLessThan(-0.8)
		local _, up = view.frame(12.5) -- 0.5 s after the pick, not after it showed again
		atRest(up)
	end)
end)
