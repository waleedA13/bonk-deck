--!strict
-- The reloads in first person: the popper's flip, the chicken's chomp and the noodle's pop. The off hand fetches the ammo
-- and lands back on the gun, the ammo starts in the hand and ends at its seat, a shorter reload loses its pauses first,
-- and Reduced Motion keeps the hand and the ammo without the toss. The golden numbers come from the design's preview.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ViewmodelArms = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelArms)
local ViewmodelMath = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelMath)
local ViewmodelReload = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelReload)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

type Pose = ViewmodelMath.Pose

local WEAPONS = { "StarterPistol", "ChickenBlaster", "NoodleSniper" }
local FIELDS = { "x", "y", "z", "pitch", "yaw", "roll" }
local SCALE, VIEW_SCALE = 0.17, 0.5
local FRAME = 1 / 60

local function deg(pitch: number, yaw: number, roll: number): CFrame
	return CFrame.Angles(math.rad(pitch), math.rad(yaw), math.rad(roll))
end

-- The view the golden numbers were made with: the guns' rest poses and holds on the day the design was approved.
local REST = {
	StarterPistol = Vector3.new(0.7, -0.76, -1.5),
	ChickenBlaster = Vector3.new(0.74, -0.8, -1.6),
	NoodleSniper = Vector3.new(0.72, -0.76, -1.6),
} :: { [string]: Vector3 }
local REST_ROTATION = deg(0, 0, -4) * deg(0, 13, 0) * deg(7, 0, 0)
local HOLDS = {
	StarterPistol = Vector3.new(0, 0.3, -0.75),
	ChickenBlaster = Vector3.new(0, 0.68, -1.95),
	NoodleSniper = Vector3.new(0, -0.35, -1.75),
} :: { [string]: Vector3 }
local GRIP = CFrame.new(0, -0.12 * SCALE, 0) * deg(-90, 0, 0)

local function pivotOf(weapon: string): (Pose) -> CFrame
	return function(p: Pose): CFrame
		return CFrame.new((REST[weapon] + Vector3.new(p.x, p.y, p.z)) * VIEW_SCALE)
			* deg(p.pitch, p.yaw, p.roll)
			* REST_ROTATION
	end
end

local function lookAt(weapon: string): ViewmodelReload.Look
	return {
		pivot = pivotOf(weapon)(ViewmodelMath.newPose()),
		scale = SCALE,
		viewScale = VIEW_SCALE,
		hold = CFrame.new(HOLDS[weapon] * SCALE) * deg(0, 0, -60) * GRIP:Inverse(),
		wrist = deg(20, 0, 20),
		grip = GRIP,
		halfHand = 0.55,
		fieldOfView = 70,
		aspect = 16 / 9,
		touch = false,
	}
end

-- Position, right and up of `at` against x, y, z, right x, y, z, up x, y, z.
local function near(at: CFrame?, golden: { number })
	assert(at, "nothing there")
	local r, u = at.RightVector, at.UpVector
	local values = { at.X, at.Y, at.Z, r.X, r.Y, r.Z, u.X, u.Y, u.Z }
	for i, v in golden do
		expect(values[i]).toBeCloseTo(v, 3)
	end
end

local function same(a: CFrame, b: CFrame)
	near(
		a,
		{ b.X, b.Y, b.Z, b.RightVector.X, b.RightVector.Y, b.RightVector.Z, b.UpVector.X, b.UpVector.Y, b.UpVector.Z }
	)
end

-- How far `b` is turned from `a`, in degrees.
local function turned(a: CFrame, b: CFrame): number
	local _, angle = a:ToObjectSpace(b):ToAxisAngle()
	return math.deg(math.abs(angle))
end

local function atRest(p: Pose)
	for _, f in FIELDS do
		expect(math.abs((p :: any)[f])).toBeLessThan(1e-6)
	end
end

local function ammoAt(
	weapon: string,
	t: number,
	calm: boolean?,
	weight: number?,
	low: number?,
	letGo: number?
): (CFrame?, number)
	local reload, look = ViewmodelReload.of(weapon), lookAt(weapon)
	local hand = ViewmodelReload.handAt(reload, t, look, weight or 1, calm == true)
	return ViewmodelReload.ammoAt(reload, t, look, hand, weight or 1, calm == true, low or 0, pivotOf(weapon), letGo)
end

describe("ViewmodelReload tables", function()
	it("has a reload for every gun, and the starter pistol's for one it doesn't know", function()
		for _, weapon in WEAPONS do
			expect(ViewmodelReload.of(weapon).base).toBeGreaterThan(0)
		end
		expect(ViewmodelReload.of("ANewGun")).toBe(ViewmodelReload.of("StarterPistol"))
		expect(ViewmodelReload.of(nil)).toBe(ViewmodelReload.of("StarterPistol"))
	end)

	it("runs in order from rest to rest, and the hand from its hold to its hold", function()
		for _, weapon in WEAPONS do
			local reload = ViewmodelReload.of(weapon)
			for _, keys in { reload.gun, reload.calmGun or reload.gun, reload.ready } do
				expect(keys[1].t).toBe(0)
				for i = 2, #keys do
					expect(keys[i].t).toBeGreaterThan(keys[i - 1].t)
				end
				atRest(ViewmodelMath.sample(keys, 0, ViewmodelMath.newPose()))
				atRest(ViewmodelMath.sample(keys, keys[#keys].t, ViewmodelMath.newPose()))
			end
			expect(reload.gun[#reload.gun].t).toBe(1)
			for _, keys in { reload.hand :: any, reload.calmHand :: any } :: { { ViewmodelReload.HandKey } } do
				for i = 2, #keys do
					expect(keys[i].t).toBeGreaterThan(keys[i - 1].t)
				end
				expect(keys[1].t).toBe(0)
				expect(keys[1].space).toBe("hold")
				expect(keys[#keys].t).toBe(1)
				expect(keys[#keys].space).toBe("hold")
			end
			local last = 0
			for _, hold in reload.holds do
				expect(hold[1]).toBeGreaterThan(last)
				expect(hold[2]).toBeGreaterThan(hold[1])
				last = hold[2]
			end
			expect(last).toBeLessThan(1)
		end
	end)

	it("has every gun home at 0.985, so back at rest means ready", function()
		for _, weapon in WEAPONS do
			local reload = ViewmodelReload.of(weapon)
			atRest(ViewmodelReload.gun(reload, 0.985, false, ViewmodelMath.newPose()))
			atRest(ViewmodelReload.gun(reload, 0.985, true, ViewmodelMath.newPose()))
			expect(math.abs(ViewmodelReload.gun(reload, 0.93, false, ViewmodelMath.newPose()).y)).toBeGreaterThan(0.001)
		end
	end)
end)

describe("ViewmodelReload.keyTime", function()
	it("runs from 0 to 1 and never backwards, however long the reload is", function()
		for _, weapon in WEAPONS do
			local reload = ViewmodelReload.of(weapon)
			for _, times in { 0.25, 0.5, 1, 2, 4 } do
				local seconds = reload.base * times
				expect(ViewmodelReload.keyTime(reload, 0, seconds)).toBeCloseTo(0, 5)
				expect(ViewmodelReload.keyTime(reload, 1, seconds)).toBeCloseTo(1, 5)
				local last = 0
				for i = 0, 200 do
					local t = ViewmodelReload.keyTime(reload, i / 200, seconds)
					expect(t).toBeGreaterThanOrEqual(last - 1e-9)
					expect(t).toBeLessThanOrEqual(1)
					last = t
				end
			end
		end
	end)

	it("is the plain share of the time at its own length, and without pauses at any length", function()
		for _, weapon in WEAPONS do
			local reload = ViewmodelReload.of(weapon)
			expect(ViewmodelReload.keyTime(reload, 0.37, reload.base)).toBeCloseTo(0.37, 5)
		end
		local plain = table.clone(ViewmodelReload.of("StarterPistol"))
		plain.holds = {}
		expect(ViewmodelReload.keyTime(plain, 0.3, 0.6)).toBeCloseTo(0.3, 5)
		expect(ViewmodelReload.keyTime(plain, 0.3, 5)).toBeCloseTo(0.3, 5)
		expect(ViewmodelReload.keyTime(plain, 0.3, 0)).toBe(1) -- no time at all: done
	end)

	it("takes the pauses out first in a short reload, and stretches them first in a long one", function()
		local reload = ViewmodelReload.of("ChickenBlaster")
		local held = 0
		for _, hold in reload.holds do
			held += hold[2] - hold[1]
		end
		-- Exactly without the pauses: everything else plays at its own speed
		local seconds = reload.base * (1 - held)
		expect(ViewmodelReload.keyTime(reload, 0.2 * reload.base / seconds, seconds)).toBeCloseTo(0.2, 5)
		for i = 0, 200 do -- and no frame stands in a pause
			local t = ViewmodelReload.keyTime(reload, i / 200, seconds)
			for _, hold in reload.holds do
				expect(t > hold[1] + 1e-6 and t < hold[2] - 1e-6).toBe(false)
			end
		end
		-- A little longer: only the pauses grow
		local longer = reload.base * (1 + held)
		expect(ViewmodelReload.keyTime(reload, 0.2 * reload.base / longer, longer)).toBeCloseTo(0.2, 5)
	end)

	it("matches the preview", function()
		local at = { 0.1, 0.25, 0.5, 0.75, 0.9 }
		local golden = {
			{ "StarterPistol", 0.5, { 0.088, 0.29, 0.53, 0.78, 0.912 } },
			{ "StarterPistol", 2, { 0.1073, 0.2462, 0.4817, 0.7443, 0.8927 } },
			{ "ChickenBlaster", 0.5, { 0.0845, 0.2113, 0.5325, 0.7888, 0.9155 } },
			{ "ChickenBlaster", 4, { 0.0956, 0.239, 0.5092, 0.761, 0.9044 } },
			{ "NoodleSniper", 0.5, { 0.088, 0.22, 0.48, 0.78, 0.912 } },
			{ "NoodleSniper", 2, { 0.1073, 0.2557, 0.5019, 0.7317, 0.8927 } },
		} :: { { any } }
		for _, row in golden do
			local reload = ViewmodelReload.of(row[1])
			for i, alpha in at do
				expect(ViewmodelReload.keyTime(reload, alpha, reload.base * row[2])).toBeCloseTo(row[3][i], 3)
			end
		end
	end)
end)

describe("ViewmodelReload.realTime", function()
	it("says when a key comes: keyTime the other way round, at any length", function()
		for _, weapon in WEAPONS do
			local reload = ViewmodelReload.of(weapon)
			for _, times in { 0.25, 0.5, 1, 2, 4 } do
				local seconds = reload.base * times
				expect(ViewmodelReload.realTime(reload, 0, seconds)).toBeCloseTo(0, 5)
				expect(ViewmodelReload.realTime(reload, 1, seconds)).toBeCloseTo(seconds, 5)
				for _, key in { 0.1, 0.31, 0.43, 0.55, 0.65, 0.935 } do
					local real = ViewmodelReload.realTime(reload, key, seconds)
					local inPause = false
					for _, hold in reload.holds do
						inPause = inPause or (key >= hold[1] and key <= hold[2])
					end
					if not inPause then -- a short reload has no time at all for a pause
						expect(ViewmodelReload.keyTime(reload, real / seconds, seconds)).toBeCloseTo(key, 5)
					end
				end
			end
			expect(ViewmodelReload.realTime(reload, 0.5, 0)).toBe(0)
		end
	end)
end)

describe("ViewmodelReload.gun", function()
	it("matches the preview, at half size with Reduced Motion", function()
		local golden = {
			{ "StarterPistol", 0.15, false, { -0.125, -0.0556, -0.0156, 4.75, 23.375, -21.625 } },
			{ "StarterPistol", 0.45, false, { -0.0573, -0.0674, 0.0073, 0.449, 3.0933, -3.0933 } },
			{ "StarterPistol", 0.6, true, { -0.02, -0.04, 0, 1, 1.75, -2.8 } },
			{ "ChickenBlaster", 0.3, false, { 0.101, -0.171, 0.0525, 2.75, 53.75, 4.25 } },
			{ "ChickenBlaster", 0.53, false, { 0.0721, -0.2216, 0.063, 7.8272, 51.0864, 4.9136 } },
			{ "ChickenBlaster", 0.7, true, { 0.0467, -0.1015, 0.0334, 5.2153, 17.0431, 3.9424 } },
			{ "NoodleSniper", 0.32, false, { 0.0492, -0.044, 0.0036, 1.28, 0.72, 11.76 } },
			{ "NoodleSniper", 0.66, false, { 0.0619, -0.1672, 0.0243, -1.432, 4.296, -7.456 } },
			{ "NoodleSniper", 0.32, true, { 0.0246, -0.022, 0.0018, 0.64, 0.252, 4.116 } },
		} :: { { any } }
		local p = ViewmodelMath.newPose()
		for _, row in golden do
			expect(ViewmodelReload.gun(ViewmodelReload.of(row[1]), row[2], row[3], p)).toBe(p)
			for i, f in FIELDS do
				expect((p :: any)[f]).toBeCloseTo(row[4][i], 3)
			end
		end
	end)

	it("plays lower in a wide view only, and from rest to rest", function()
		expect(ViewmodelReload.low("StarterPistol", 0.5, 70)).toBe(0)
		expect(ViewmodelReload.low("StarterPistol", 0.5, 50)).toBe(0)
		expect(ViewmodelReload.low("StarterPistol", 0.5, 90)).toBeCloseTo(0.4281 * 0.31, 3)
		expect(ViewmodelReload.low("ChickenBlaster", 0.5, 110)).toBeCloseTo(1.0396 * 0.2, 3)
		expect(ViewmodelReload.low("ANewGun", 0.5, 90)).toBe(ViewmodelReload.low("StarterPistol", 0.5, 90))
		expect(ViewmodelReload.low("StarterPistol", 0, 110)).toBeCloseTo(0, 6)
		expect(ViewmodelReload.low("StarterPistol", 1, 110)).toBeCloseTo(0, 6)
	end)
end)

describe("ViewmodelReload.tossAt", function()
	local pistol = ViewmodelReload.of("StarterPistol")
	local toss = pistol.toss :: any

	it("is off outside the toss, for the other guns and with Reduced Motion", function()
		expect(ViewmodelReload.tossAt(pistol, toss.from, 1, false)).toBeNil()
		expect(ViewmodelReload.tossAt(pistol, toss.to, 1, false)).toBeNil()
		for i = 0, 100 do
			expect(ViewmodelReload.tossAt(pistol, i / 100, 1, true)).toBeNil()
			expect(ViewmodelReload.tossAt(ViewmodelReload.of("ChickenBlaster"), i / 100, 1, false)).toBeNil()
		end
	end)

	it("throws the gun up with one roll and has it back exactly where it was", function()
		near(ViewmodelReload.tossAt(pistol, 0.5, 1, false), { -0.4085, 0.9607, -0.0193, 0.5767, -0.8153, -0.0524 })
		near(ViewmodelReload.tossAt(pistol, 0.58, 1, false), { 0, 2.4395, 0.0657, -1, 0, 0, 0, -0.9903, -0.1392 })
		near(ViewmodelReload.tossAt(pistol, 0.65, 1, false), { 0.4711, 1.2452, -0.0148, 0.3349, 0.9392, 0.0758 })
		for _, weight in { 1, 0.5 } do
			for _, t in { toss.from + 1e-5, toss.to - 1e-5 } do
				local at = ViewmodelReload.tossAt(pistol, t, weight, false, if weight < 1 then t else nil) :: CFrame
				expect(at.Position.Magnitude).toBeLessThan(0.001)
				expect(turned(CFrame.identity, at)).toBeLessThan(0.1)
			end
		end
	end)

	it("lets go of a toss the short way round", function()
		near(ViewmodelReload.tossAt(pistol, 0.5, 0.5, false, 0.5), { -0.23, 0.4305, -0.0145, 0.8879, -0.4598, -0.0148 })
		near(ViewmodelReload.tossAt(pistol, 0.65, 0.5, false, 0.65), { 0.2883, 0.5479, -0.0168, 0.817, 0.5762, 0.0232 })
		same(ViewmodelReload.tossAt(pistol, 0.6, 0, false, 0.6) :: CFrame, CFrame.identity)
	end)

	it("keeps turning the way it let go, also past the middle of the roll", function()
		local middle = (toss.from + toss.to) / 2
		local last: CFrame? = nil
		for i = 0, 8 do -- a card takes the hand just before the middle, and the reload's clock runs on
			local t, weight = middle - 0.01 + i * 0.006, 1 - i / 8
			local at = ViewmodelReload.tossAt(pistol, t, weight, false, middle - 0.01) or CFrame.identity
			if last then
				expect(turned(last, at)).toBeLessThan(35)
			end
			last = at
		end
	end)

	it("is back in the hand when the toss ends, also if the hand hasn't quite let go by then", function()
		local at = ViewmodelReload.tossAt(pistol, toss.to - 1e-5, 0.4, false, 0.57) :: CFrame
		expect(turned(CFrame.identity, at)).toBeLessThan(0.1)
	end)

	it("plays the version without the toss just the same until they part", function()
		local plain = ViewmodelReload.of("StarterPistol", true)
		local look = lookAt("StarterPistol")
		for i = 0, 20 do
			local t = toss.apart * i / 20
			local a = ViewmodelReload.gun(pistol, t, false, ViewmodelMath.newPose())
			local b = ViewmodelReload.gun(plain, t, false, ViewmodelMath.newPose())
			for _, f in FIELDS do
				expect((a :: any)[f]).toBeCloseTo((b :: any)[f], 6)
			end
			same(
				(ViewmodelReload.handAt(pistol, t, look, 1, false)),
				(ViewmodelReload.handAt(plain, t, look, 1, false))
			)
		end
	end)

	it("has a version without the toss for a gun a card has changed", function()
		local plain = ViewmodelReload.of("StarterPistol", true)
		expect(plain.toss).toBeNil()
		expect(plain.gun).toBe(pistol.calmGun)
		expect(plain.hand).toBe(pistol.calmHand)
		expect(plain.ammo).toBe(pistol.ammo)
		expect(plain.base).toBe(pistol.base)
		expect(ViewmodelReload.of("Banana", true)).toBe(plain)
		for _, weapon in { "ChickenBlaster", "NoodleSniper" } do -- no toss, so no other version
			expect(ViewmodelReload.of(weapon, true)).toBe(ViewmodelReload.of(weapon))
		end
	end)

	it("covers the empty window until the new dart is in", function()
		expect(ViewmodelReload.cover(pistol, 0)).toBe(0)
		expect(ViewmodelReload.cover(pistol, 0.02)).toBeCloseTo(0.5, 5)
		expect(ViewmodelReload.cover(pistol, 0.2)).toBe(1)
		expect(ViewmodelReload.cover(pistol, pistol.cover :: number)).toBe(0)
		expect(ViewmodelReload.cover(ViewmodelReload.of("ChickenBlaster"), 0.2)).toBe(0)
	end)
end)

describe("ViewmodelReload.handAt", function()
	it("is exactly on its hold at the start, at the end, and whenever it has let go", function()
		for _, weapon in WEAPONS do
			local reload, look = ViewmodelReload.of(weapon), lookAt(weapon)
			local onGun = look.pivot * look.hold
			for _, calm in { false, true } do
				for _, t in { 0, 1 } do
					local hand, wrist, off = ViewmodelReload.handAt(reload, t, look, 1, calm)
					same(hand, onGun)
					same(wrist, look.wrist)
					expect(off).toBeCloseTo(0, 6)
				end
				for i = 0, 20 do
					local hand, wrist, off = ViewmodelReload.handAt(reload, i / 20, look, 0, calm)
					same(hand, onGun)
					same(wrist, look.wrist)
					expect(off).toBeCloseTo(0, 6)
				end
			end
		end
	end)

	it("matches the preview", function()
		local golden = {
			{ "StarterPistol", 0.07, { 0.107, -0.4565, -0.7873, 0.9219, -0.3835, 0.0553, -0.1469, -0.2137, 0.9658 } },
			{ "StarterPistol", 0.115, { -0.357, -0.7486, -0.663, 0.1473, 0.5682, 0.8096, -0.2032, -0.7837, 0.587 } },
			{ "StarterPistol", 0.25, { -0.1724, -0.3615, -0.7932, 0.933, 0.2711, 0.2367, -0.0453, -0.564, 0.8246 } },
			{ "StarterPistol", 0.345, { 0.2199, -0.2343, -0.8176, 0.6802, -0.6597, 0.3195, -0.6992, -0.4532, 0.553 } },
			{ "StarterPistol", 0.53, { -0.1412, -0.5029, -0.7211, 0.8325, 0.269, 0.4843, -0.3083, -0.5014, 0.8085 } },
			{ "ChickenBlaster", 0.3, { -0.1735, -0.4204, -0.759, 0.0542, 0.7965, 0.6022, -0.2365, -0.5757, 0.7827 } },
			{ "ChickenBlaster", 0.47, { -0.2175, -0.4952, -0.7174, 0.3802, 0.7322, 0.5651, -0.2012, -0.5308, 0.8232 } },
			{ "ChickenBlaster", 0.87, { 0.0031, -0.4775, -0.8905, 0.9657, -0.1071, 0.2367, -0.2588, -0.3139, 0.9135 } },
			{ "NoodleSniper", 0.09, { 0.0602, -0.526, -0.9267, 0.9435, -0.3168, 0.0976, -0.1778, -0.2352, 0.9556 } },
			{ "NoodleSniper", 0.52, { -0.1638, -0.4013, -0.7841, 0.8195, 0.3123, 0.4806, -0.239, -0.576, 0.7818 } },
			{ "NoodleSniper", 0.67, { 0.2188, -0.2673, -0.8163, 0.721, -0.6235, 0.3023, -0.6577, -0.4786, 0.5817 } },
			{ "NoodleSniper", 0.8, { 0.255, -0.3273, -0.9329, 0.6689, -0.7432, 0.0175, -0.3459, -0.2903, 0.8922 } },
		} :: { { any } }
		for _, row in golden do
			local hand = ViewmodelReload.handAt(ViewmodelReload.of(row[1]), row[2], lookAt(row[1]), 1, false)
			near(hand, row[3])
		end
		local pistol, look = ViewmodelReload.of("StarterPistol"), lookAt("StarterPistol")
		local _, wrist = ViewmodelReload.handAt(pistol, 0.345, look, 1, false)
		near(wrist, { 0, 0, 0, 0.9781, -0.2079, 0, 0.2079, 0.9781, 0 })
		near(
			(ViewmodelReload.handAt(pistol, 0.45, look, 1, true)),
			{ 0.3012, -0.2928, -0.8393, 0.5492, -0.8278, -0.1146 }
		)
		near((ViewmodelReload.handAt(pistol, 0.25, look, 0.5, false)), { 0.0798, -0.3382, -0.8204, 0.9197, -0.3744 })
	end)

	it("says when the arm has left the gun, and moves it there and back without a jump", function()
		for _, weapon in WEAPONS do
			local reload, look = ViewmodelReload.of(weapon), lookAt(weapon)
			local ammo = reload.ammo :: ViewmodelReload.Ammo
			local function offAt(t: number): number
				local _, _wrist, off = ViewmodelReload.handAt(reload, t, look, 1, false)
				return off
			end
			expect(offAt((ammo.from + (ammo.toss or ammo.on)) / 2)).toBeCloseTo(1, 6)
			local last, frames = 0, math.round(reload.base / FRAME)
			for i = 0, frames do
				local off = offAt(i / frames)
				expect(math.abs(off - last)).toBeLessThan(0.45)
				last = off
			end
		end
	end)

	it("shows the ammo further to the left on a phone, and hides below the edge of any view", function()
		local pistol, look = ViewmodelReload.of("StarterPistol"), lookAt("StarterPistol")
		look.touch = true
		near((ViewmodelReload.handAt(pistol, 0.25, look, 1, false)), { -0.2504, -0.3418, -0.7934, 0.9228, 0.3393 })
		look.touch = false
		for _, fieldOfView in { 50, 70, 90, 110 } do
			look.fieldOfView = fieldOfView
			local hand = ViewmodelReload.handAt(pistol, 0.115, look, 1, false)
			local edge = hand.Z * math.tan(math.rad(fieldOfView) / 2)
			expect(hand.Y).toBeLessThan(edge)
		end
	end)
end)

describe("ViewmodelReload.ammoAt", function()
	it("matches the preview", function()
		local golden = {
			{
				"StarterPistol",
				0.13,
				{ -0.3427, -0.6932, -0.6352, 0.972, -0.068, -0.225, 0.0966, 0.9882, 0.1187 },
				1.5,
			},
			{
				"StarterPistol",
				0.25,
				{ -0.1187, -0.3294, -0.8046, 0.972, -0.068, -0.225, 0.0966, 0.9882, 0.1187 },
				1.5,
			},
			{ "StarterPistol", 0.355, { 0.279, -0.22, -0.8786, 0.972, -0.068, -0.225 }, 0.7929 },
			{ "ChickenBlaster", 0.3, { -0.1592, -0.2976, -0.7027, 0.972, -0.068, -0.225 }, 0.75 },
			{
				"ChickenBlaster",
				0.46,
				{ -0.0902, -0.2353, -0.7641, -0.2142, 0.1371, -0.9671, 0.0966, 0.9882, 0.1187 },
				0.75,
			},
			{
				"ChickenBlaster",
				0.5,
				{ -0.0329, -0.2393, -0.8515, -0.7347, -0.0097, 0.6784, 0.0966, 0.9882, 0.1187 },
				0.75,
			},
			{ "ChickenBlaster", 0.545, { 0.0316, -0.2969, -0.9499, 0.9943, -0.1011, 0.033 }, 0.6797 },
			{ "ChickenBlaster", 0.57, { 0.3142, -0.159, -1.1138, 0.972, -0.068, -0.225 }, 0.3281 },
			{ "NoodleSniper", 0.52, { -0.073, -0.3522, -0.7585, 0.972, -0.068, -0.225 }, 0.72 },
			{ "NoodleSniper", 0.67, { 0.3121, -0.3165, -0.8029, 0.972, -0.068, -0.225 }, 0.504 },
		} :: { { any } }
		for _, row in golden do
			local at, size = ammoAt(row[1], row[2])
			near(at, row[3])
			expect(size).toBeCloseTo(row[4], 3)
		end
		near((ammoAt("ChickenBlaster", 0.5, false, 1, 0.1)), { -0.0329, -0.2684, -0.8515 }) -- a wide view
	end)

	it("is out only between the pocket and the gun, and goes away with a hand that lets go", function()
		for _, weapon in WEAPONS do
			local ammo = ViewmodelReload.of(weapon).ammo :: ViewmodelReload.Ammo
			expect((ammoAt(weapon, ammo.from - 1e-4))).toBeNil()
			expect((ammoAt(weapon, ammo.from))).never.toBeNil()
			expect((ammoAt(weapon, ammo.to - 1e-4))).never.toBeNil()
			expect((ammoAt(weapon, ammo.to))).toBeNil()
			local held = (ammo.from + (ammo.toss or ammo.on)) / 2
			local _, size = ammoAt(weapon, held, false, 0.5)
			expect(size).toBeCloseTo(ammo.scale / 2, 5)
			expect((ammoAt(weapon, held, false, 0.02))).toBeNil()
		end
	end)

	it("starts in the hand and ends at its seat", function()
		for _, weapon in WEAPONS do
			local reload, look = ViewmodelReload.of(weapon), lookAt(weapon)
			local ammo = reload.ammo :: ViewmodelReload.Ammo
			for _, t in { ammo.from, (ammo.toss or ammo.on) - 1e-4 } do
				local hand = ViewmodelReload.handAt(reload, t, look, 1, false)
				local at = ammoAt(weapon, t) :: CFrame
				expect((at.Position - hand.Position).Magnitude).toBeLessThan(0.2)
			end
			-- The noodle is gone while the hand still shoves it into the gun's side: never let go of
			local pushed = ammo.on == ammo.to
			local t = if pushed then ammo.to - 1e-4 else ammo.on
			look.pivot = pivotOf(weapon)(ViewmodelReload.gun(reload, t, false, ViewmodelMath.newPose()))
			local hand = ViewmodelReload.handAt(reload, t, look, 1, false)
			local at, size = ViewmodelReload.ammoAt(reload, t, look, hand, 1, false, 0, pivotOf(weapon))
			local off = ((at :: CFrame).Position - look.pivot * (ammo.seat * SCALE)).Magnitude
			expect(off).toBeLessThan(if pushed then 0.08 else 1e-4)
			if pushed then
				expect(size).toBeLessThan(ammo.scale / 2)
			end
		end
	end)

	it("throws the corn straight, without a spin, with Reduced Motion", function()
		near((ammoAt("ChickenBlaster", 0.5, true)), { 0.0563, -0.2493, -0.9288, 0.972, -0.068, -0.225, 0.0966, 0.9882 })
	end)
end)

describe("ViewmodelReload from frame to frame", function()
	it("never jumps: not the hand, not its turn, not the ammo, at any length and with today's holds", function()
		for _, weapon in WEAPONS do
			local reload, look, place = ViewmodelReload.of(weapon), lookAt(weapon), pivotOf(weapon)
			local side = ViewmodelArms.POSES[weapon].Left
			look.hold = CFrame.new(side.grip.Position * SCALE) * side.grip.Rotation * GRIP:Inverse()
			look.wrist = side.wrist
			for _, times in { 0.5, 1, 2 } do
				local faster = 1 / math.min(times, 1) -- half the time, twice as far each frame
				for _, calm in { false, true } do
					local lastHand: CFrame?, lastAmmo: CFrame? = nil, nil
					local seconds = reload.base * times
					local frames = math.round(seconds / FRAME)
					for i = 0, frames do
						local t = ViewmodelReload.keyTime(reload, i / frames, seconds)
						look.pivot = place(ViewmodelReload.gun(reload, t, calm, ViewmodelMath.newPose()))
						local hand = ViewmodelReload.handAt(reload, t, look, 1, calm)
						local ammo = ViewmodelReload.ammoAt(reload, t, look, hand, 1, calm, 0, place)
						if lastHand then
							expect((hand.Position - lastHand.Position).Magnitude).toBeLessThan(0.25 * faster)
							expect(turned(lastHand, hand)).toBeLessThan(50 * faster)
						end
						if ammo and lastAmmo then
							expect((ammo.Position - lastAmmo.Position).Magnitude).toBeLessThan(0.2 * faster)
						end
						lastHand, lastAmmo = hand, ammo
					end
				end
			end
		end
	end)

	it("throws the corn from the hand also while a card is taking it", function()
		local chicken, toss = ViewmodelReload.of("ChickenBlaster"), 0.43
		local before = ammoAt("ChickenBlaster", toss - 1e-4, false, 0.5, 0, 0.42)
		local after = ammoAt("ChickenBlaster", toss + 1e-4, false, 0.5, 0, 0.42)
		expect((chicken.ammo :: any).toss).toBe(toss)
		expect(((after :: CFrame).Position - (before :: CFrame).Position).Magnitude).toBeLessThan(0.01)
	end)

	it("lets the corn fly on where it was thrown when a card takes the hand after the throw", function()
		local held = ammoAt("ChickenBlaster", 0.48)
		local taken = ammoAt("ChickenBlaster", 0.48, false, 0.5, 0, 0.47)
		expect(((held :: CFrame).Position - (taken :: CFrame).Position).Magnitude).toBeLessThan(1e-5)
	end)
end)

describe("ViewmodelReload.oldAt", function()
	local sniper = ViewmodelReload.of("NoodleSniper")
	local old = sniper.old :: ViewmodelReload.Old
	local function pivotAt(_t: number): CFrame
		return lookAt("NoodleSniper").pivot
	end

	it("flies out of the sniper only, for its short life", function()
		local gone = old.t + old.life / sniper.base
		expect((ViewmodelReload.oldAt(sniper, old.t - 1e-4, sniper.base, SCALE, pivotAt))).toBeNil()
		expect((ViewmodelReload.oldAt(sniper, old.t + 1e-4, sniper.base, SCALE, pivotAt))).never.toBeNil()
		expect((ViewmodelReload.oldAt(sniper, gone - 1e-4, sniper.base, SCALE, pivotAt))).never.toBeNil()
		expect((ViewmodelReload.oldAt(sniper, gone + 1e-4, sniper.base, SCALE, pivotAt))).toBeNil()
		for i = 0, 50 do
			expect((ViewmodelReload.oldAt(ViewmodelReload.of("StarterPistol"), i / 50, 1.3, SCALE, pivotAt))).toBeNil()
			expect((ViewmodelReload.oldAt(ViewmodelReload.of("ChickenBlaster"), i / 50, 1.6, SCALE, pivotAt))).toBeNil()
		end
	end)

	it("matches the preview", function()
		local golden = {
			{ 0.306, { 0.384, -0.2098, -0.8427, 0.9723, -0.0602, -0.2257, 0.0845, 0.9914, 0.0997 }, 0.3504 },
			{ 0.33, { 0.4168, -0.1268, -0.8364, 0.9395, 0.0941, -0.3293, -0.2099, 0.918, -0.3366 }, 0.72 },
			{ 0.45, { 0.5805, 0.0292, -0.8047, 0.348, -0.9284, -0.13, -0.9375, -0.3434, -0.0567 }, 0.72 },
			{ 0.57, { 0.7441, -0.247, -0.773, -0.1997, 0.5799, 0.7898, -0.8428, -0.5128, 0.1634 }, 0.3714 },
		} :: { { any } }
		for _, row in golden do
			local at, size = ViewmodelReload.oldAt(sniper, row[1], sniper.base, SCALE, pivotAt)
			near(at, row[2])
			expect(size).toBeCloseTo(row[3], 3)
		end
	end)

	it("starts where the gun was, and the gun doesn't pull it along", function()
		local asked = {}
		local function moving(t: number): CFrame
			table.insert(asked, t)
			return pivotOf("NoodleSniper")(ViewmodelReload.gun(sniper, t, false, ViewmodelMath.newPose()))
		end
		near((ViewmodelReload.oldAt(sniper, 0.45, sniper.base, SCALE, moving)), { 0.5912, -0.0122, -0.7995 })
		expect(asked).toEqual({ old.t })
	end)

	it("never jumps in the air, and flies at its own speed through a pause, at any length", function()
		for _, times in { 0.5, 1, 1.2, 2 } do -- Fast Hands, plain, longer pauses, Butter Fingers
			local seconds = sniper.base * times
			local last: CFrame? = nil
			local shown, frames = 0, math.round(seconds / FRAME)
			for i = 0, frames do
				local at = ViewmodelReload.oldAt(sniper, i / frames, seconds, SCALE, pivotAt)
				if at and last then
					-- its own speed is at most 2.3 studs a second; half a reload throws nearly twice as fast
					expect((at.Position - last.Position).Magnitude).toBeLessThan(if times < 1 then 0.09 else 0.045)
				end
				shown += if at then 1 else 0
				last = at
			end
			if times == 1 or times == 1.2 then -- longer still, and everything slows down
				expect(math.abs(shown * FRAME - old.life)).toBeLessThan(0.04)
			end
		end
	end)
end)

describe("ViewmodelReload.bitAt", function()
	local chicken = ViewmodelReload.of("ChickenBlaster")
	local function pivotAt(_t: number): CFrame
		return lookAt("ChickenBlaster").pivot
	end

	it("flies seven crumbs off the chomp, four off the pop, and none off the popper", function()
		expect(ViewmodelReload.bitCount(chicken)).toBe(7)
		expect(ViewmodelReload.bitCount(ViewmodelReload.of("NoodleSniper"))).toBe(4)
		expect(ViewmodelReload.bitCount(ViewmodelReload.of("StarterPistol"))).toBe(0)
		expect((ViewmodelReload.bitAt(chicken, 1, 0.55, chicken.base, SCALE, pivotAt))).toBeNil() -- not bitten yet
		expect((ViewmodelReload.bitAt(chicken, 5, 0.56, chicken.base, SCALE, pivotAt))).toBeNil() -- the cream comes a little later
		expect((ViewmodelReload.bitAt(chicken, 1, 0.555 + 0.43 / 1.6, chicken.base, SCALE, pivotAt))).toBeNil() -- fallen
		expect((ViewmodelReload.bitAt(chicken, 8, 0.6, chicken.base, SCALE, pivotAt))).toBeNil()
	end)

	it("matches the preview", function()
		local golden = {
			{ 1, 0.6, { 0.3129, -0.1585, -1.2001, 0.809, 0.4529, -0.3747, 0, 0.6374, 0.7705 }, 0.04, "corn" },
			{ 3, 0.6, { 0.2881, -0.1441, -1.2134, 0.809, 0.2903, 0.5111, 0, -0.8695, 0.4939 }, 0.04, "corn" },
			{ 6, 0.6, { 0.2773, -0.1577, -1.1887, 0.8829, 0.4694, -0.0066, 0, 0.014, 0.9999 }, 0.034, "cream" },
			{ 2, 0.79, { 0.2133, -0.1975, -1.1529, -0.9903, 0.1015, 0.0953, 0, 0.6845, -0.729 }, 0.0222, "corn" },
			{ 7, 0.79, { 0.3986, -0.1533, -1.2352, -1, 0, 0, 0, 0.9903, -0.1392 }, 0.0208, "cream" },
		} :: { { any } }
		for _, row in golden do
			local at, size, color = ViewmodelReload.bitAt(chicken, row[1], row[2], chicken.base, SCALE, pivotAt)
			near(at, row[3])
			expect(size).toBeCloseTo(row[4], 3)
			expect(color).toBe(row[5])
		end
		local noodles = {
			{ 1, 0.35, { 0.408, -0.1588, -0.8388, 0.6921, 0.6524, -0.3087, 0, 0.4277, 0.9039 }, 0.034 },
			{ 4, 0.45, { 0.4642, -0.2, -0.8148, -0.915, 0.0609, -0.3989, 0, 0.9885, 0.1509 }, 0.0267 },
		} :: { { any } }
		for _, row in noodles do
			local at, size, color = ViewmodelReload.bitAt(
				ViewmodelReload.of("NoodleSniper"),
				row[1],
				row[2],
				2.2,
				SCALE,
				function(): CFrame
					return lookAt("NoodleSniper").pivot
				end
			)
			near(at, row[3])
			expect(size).toBeCloseTo(row[4], 3)
			expect(color).toBe("noodle")
		end
	end)
end)
