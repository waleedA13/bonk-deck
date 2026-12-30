--!strict
-- Running in first person: the approved design's stride, leans, push and relaxed carry, a shot that brings the gun up at
-- once, a dash that is no walk, and nothing at all under Reduced Motion.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ViewmodelMath = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelMath)
local ViewmodelRun = require(StarterPlayer.StarterPlayerScripts.Client.vfx.Viewmodel.ViewmodelRun)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

type Pose = ViewmodelMath.Pose
type Run = ViewmodelRun.Run
type Now = ViewmodelRun.Now

local FIELDS = { "x", "y", "z", "pitch", "yaw", "roll" }
local GUNS = { "StarterPistol", "ChickenBlaster", "NoodleSniper" }
local FRAME = 1 / 60

local function still(): Now
	return {
		time = 0,
		dt = FRAME,
		side = 0,
		ahead = 0,
		grounded = true,
		dashing = false,
		busy = false,
		soft = 1,
		calm = false,
	}
end

-- Goes on for `frames` frames with `now` as it is; its clock runs along.
local function go(run: Run, now: Now, frames: number)
	for _ = 1, frames do
		now.time += now.dt
		ViewmodelRun.step(run, now)
	end
end

local function motion(run: Run, weaponId: string?, share: number?): Pose
	return ViewmodelRun.motion(run, weaponId, share or 1, ViewmodelMath.newPose())
end

local function carry(run: Run, weaponId: string?): Pose
	return ViewmodelRun.carry(run, weaponId, ViewmodelMath.newPose())
end

-- How far the gun is lowered, in studs
local function lowered(run: Run, weaponId: string): number
	return -carry(run, weaponId).y
end

local function expectPose(p: Pose, want: { number })
	for i, f in FIELDS do
		expect((p :: any)[f]).toBeCloseTo(want[i], 3)
	end
end

local function expectRest(p: Pose)
	for _, f in FIELDS do
		expect(math.abs((p :: any)[f])).toBeLessThan(1e-6)
	end
end

-- Walking since long enough that only the stride moves the gun
local function running(): (Run, Now)
	local run, now = ViewmodelRun.new(), still()
	now.ahead = 16
	go(run, now, 120)
	return run, now
end

describe("ViewmodelRun", function()
	it("rests while you stand still, for every weapon", function()
		for _, id in WeaponConfig.Order do
			local run = ViewmodelRun.new()
			expectRest(motion(run, id))
			go(run, still(), 30)
			expectRest(motion(run, id))
			expectRest(carry(run, id))
			expect(ViewmodelRun.weight(run)).toBe(0)
		end
	end)

	it("moves like the approved design", function()
		-- The preview's own numbers after `frames` frames of 1/60 s.
		-- side and ahead in studs/s; motion and carry are x, y, z, pitch, yaw, roll.
		type Row = { gun: string, frames: number, side: number, ahead: number, motion: { number }, carry: { number } }
		local golden: { Row } = {
			{
				gun = "StarterPistol",
				frames = 45,
				side = 0,
				ahead = 16,
				motion = { 0.01986, 0.00286, -0.00777, 0.08562, 0.39721, -1.19162 },
				carry = { 0, -0.075, 0.03, -4.9999, 2.49995, -5.99989 },
			},
			{
				gun = "StarterPistol",
				frames = 33,
				side = 5,
				ahead = -12,
				motion = { -0.00459, -0.01945, -0.01875, 0.61848, 0.03345, -0.28725 },
				carry = { 0, 0, 0, 0, 0, 0 },
			},
			{
				gun = "ChickenBlaster",
				frames = 40,
				side = 6,
				ahead = 14,
				motion = { 0.00947, -0.01047, 0.0075, -0.17456, 0.33582, -0.78247 },
				carry = { -0.00952, -0.0809, 0.02855, -4.75882, 2.85529, -6.66235 },
			},
			{
				gun = "ChickenBlaster",
				frames = 12,
				side = -16,
				ahead = 0,
				motion = { 0.00334, -0.02175, -0.00647, -0.27844, -0.43305, 1.74503 },
				carry = { -0.00394, -0.0335, 0.01182, -1.97068, 1.18241, -2.75896 },
			},
			{
				gun = "NoodleSniper",
				frames = 50,
				side = -8,
				ahead = 12,
				motion = { 0.00707, -0.00996, 0, 0, -0.06035, 0.49135 },
				carry = { 0, -0.08113, 0, 0, 3.60561, -6.30982 },
			},
			{
				gun = "NoodleSniper",
				frames = 9,
				side = 0,
				ahead = 16,
				motion = { 0.00836, -0.03284, 0, 0, 0.26114, -1.01936 },
				carry = { 0, -0.07815, 0, 0, 3.47328, -6.07824 },
			},
		}
		for _, row in golden do
			local run, now = ViewmodelRun.new(), still()
			now.side, now.ahead = row.side, row.ahead
			go(run, now, row.frames)
			expectPose(motion(run, row.gun), row.motion)
			expectPose(carry(run, row.gun), row.carry)
		end
	end)

	it("gives an unknown weapon the starter pistol's motion", function()
		local run = running()
		expect(motion(run, "Nope")).toEqual(motion(run, "StarterPistol"))
		expect(carry(run, "Nope")).toEqual(carry(run, "StarterPistol"))
		expect(motion(run, nil)).toEqual(motion(run, "StarterPistol"))
	end)

	it("is lowest just after a foot lands", function()
		for _, id in GUNS do
			local run, now = running()
			local lowest, since = math.huge, 0
			for _ = 1, 64 do -- two strides
				go(run, now, 1)
				local y = motion(run, id).y
				if y < lowest then
					-- A foot lands at 0 and at half a stride
					lowest, since = y, (run.phase % math.pi) / (2 * math.pi) * ViewmodelRun.STRIDE / 16
				end
			end
			expect(since).toBeGreaterThan(0.03)
			expect(since).toBeLessThan(0.12)
		end
	end)

	it("bounces a few pixels only, and less while firing", function()
		-- Big bobbing makes players feel sick. The guns hang about 1.55 studs in front of you at 70 degrees, so a stud is
		-- about 332 pixels of a screen 720 high.
		for _, id in GUNS do
			local run, now = running()
			local low, high = math.huge, -math.huge
			for _ = 1, 64 do
				go(run, now, 1)
				local p, firing = motion(run, id), motion(run, id, 0.4)
				expect(math.abs(p.roll)).toBeLessThan(1.5)
				expect(math.abs(p.yaw)).toBeLessThan(0.6)
				expect(math.abs(p.pitch)).toBeLessThan(0.8)
				expect(firing.y).toBeCloseTo(p.y * 0.4, 4)
				low, high = math.min(low, p.y), math.max(high, p.y)
			end
			expect((high - low) * 332).toBeGreaterThan(8)
			expect((high - low) * 332).toBeLessThan(18)
		end
	end)

	it("leans into a strafe, mirrored left and right", function()
		for _, id in GUNS do
			local right, left = ViewmodelRun.new(), ViewmodelRun.new()
			local toRight, toLeft = still(), still()
			toRight.side, toLeft.side = 16, -16
			for _ = 1, 40 do
				go(right, toRight, 1)
				go(left, toLeft, 1)
				local r, l = motion(right, id, 0), motion(left, id, 0) -- share 0: without the stride
				expectPose(l, { -r.x, r.y, r.z, r.pitch, -r.yaw, -r.roll })
			end
			local r = motion(right, id, 0)
			expect(r.x).toBeGreaterThan(0.01)
			expect(r.roll).toBeLessThan(-2)
			expect(r.y).toBeLessThan(0)
		end
	end)

	it("lowers the gun on the way ahead only", function()
		for _, id in GUNS do
			local ahead, now = running()
			expect(lowered(ahead, id)).toBeGreaterThan(0.07)
			local back = ViewmodelRun.new()
			now = still()
			now.ahead = -16
			go(back, now, 60)
			expect(lowered(back, id)).toBeCloseTo(0, 5)
		end
	end)

	it("doesn't twitch in a strafe, where the way ahead is a tiny number of either sign", function()
		for _, id in GUNS do
			local run, now = ViewmodelRun.new(), still()
			now.side, now.ahead = 16, 0.05
			go(run, now, 120)
			local low = lowered(run, id)
			expect(low).toBeGreaterThan(0.02)
			for i = 1, 120 do
				-- The same frame with the other sign
				local other = table.clone(run)
				other.side, other.ahead = table.clone(run.side), table.clone(run.ahead)
				local turnedNow = table.clone(now)
				turnedNow.ahead = -now.ahead
				go(other, turnedNow, 1)
				go(run, now, 1)
				local a, b = motion(run, id), motion(other, id)
				expect(math.abs(a.y - b.y)).toBeLessThan(0.0005)
				expect(math.abs(a.roll - b.roll)).toBeLessThan(0.05)
				if i % 10 == 0 then
					now.ahead = -now.ahead
				end
			end
			expect(math.abs(lowered(run, id) - low)).toBeLessThan(0.002)
		end
	end)

	it("fades the stride out when you stop backing up, without a bigger step first", function()
		for _, id in GUNS do
			for phase = 0, 5 do
				local run, now = ViewmodelRun.new(), still()
				now.ahead = -16
				go(run, now, 90 + phase)
				now.ahead = 0
				local other = table.clone(run)
				other.side, other.ahead = table.clone(run.side), table.clone(run.ahead)
				local moving = table.clone(now)
				moving.ahead = -16
				go(run, now, 1)
				go(other, moving, 1)
				-- share 0 takes the stride out: what is left of it here is only the stride
				local size = math.abs(motion(run, id).roll - motion(run, id, 0).roll)
				local full = math.abs(motion(other, id).roll - motion(other, id, 0).roll)
				expect(size).toBeLessThan(full + 0.05)
			end
		end
	end)

	it("comes up in 0.05 s for a shot, stays up, then lowers again", function()
		for i, id in GUNS do
			local up = ({ 0.6, 0.6, 1.5 })[i]
			local run, now = running()
			local before = lowered(run, id)
			ViewmodelRun.shot(run, id, now.time)
			expect(lowered(run, id)).toBeLessThan(before / 2)
			go(run, now, 3)
			expect(lowered(run, id)).toBeCloseTo(0, 6)
			for _ = 1, math.floor((up - 0.05) / FRAME) - 1 do
				go(run, now, 1)
				expect(math.abs(lowered(run, id))).toBeLessThan(1e-6)
			end
			go(run, now, 40)
			expect(lowered(run, id)).toBeGreaterThan(before * 0.9)
		end
	end)

	it("comes up at once for a shot even when its first frame is late", function()
		for _, id in GUNS do
			local run, now = running()
			ViewmodelRun.shot(run, id, now.time)
			now.dt = 0.4 -- a hitch right after the shot
			go(run, now, 1)
			expect(lowered(run, id)).toBeCloseTo(0, 6)
		end
	end)

	it("stays up until the later of two times", function()
		local id = "ChickenBlaster"
		local run, now = running()
		ViewmodelRun.up(run, now.time + 1)
		ViewmodelRun.up(run, now.time + 0.2) -- an earlier end never shortens it
		go(run, now, 55)
		expect(math.abs(lowered(run, id))).toBeLessThan(0.002)
		go(run, now, 45)
		expect(lowered(run, id)).toBeGreaterThan(0.07)
	end)

	it("comes up while something else has the gun or you are in the air", function()
		for _, air in { false, true } do
			local run, now = running()
			now.busy, now.grounded = not air, not air
			go(run, now, 40)
			expect(math.abs(lowered(run, "StarterPistol"))).toBeLessThan(0.002)
		end
		-- No steps in the air, and the bounce comes back with the ground
		local run, now = running()
		now.grounded = false
		go(run, now, 12)
		expect(ViewmodelRun.weight(run)).toBe(0)
		now.grounded = true
		go(run, now, 12)
		expect(ViewmodelRun.weight(run)).toBe(1)
	end)

	it("shows only as much as `soft` lets it", function()
		local run, now = running()
		now.soft = 0.3
		go(run, now, 6)
		expect(ViewmodelRun.weight(run)).toBeCloseTo(0.3, 5)
		now.soft = 0
		go(run, now, 6)
		expectRest(motion(run, "ChickenBlaster"))
	end)

	it("keeps the walk from before a dash until its slide is over", function()
		expect(ViewmodelRun.DASH_SETTLE).toBeCloseTo(0.35, 6)
		local id = "StarterPistol"
		local plain, now = running()
		local dashed, dash = running()
		dash.side, dash.ahead, dash.dashing = 60, -40, true
		for _ = 1, 21 do
			go(plain, now, 1)
			go(dashed, dash, 1)
			expect(motion(dashed, id)).toEqual(motion(plain, id))
			expect(carry(dashed, id)).toEqual(carry(plain, id))
		end
		-- Standing still before it: a dash alone is no run
		local run = ViewmodelRun.new()
		go(run, dash, 21)
		expectRest(motion(run, id))
	end)

	it("treats any speed above 1.25 times a run as that", function()
		local fast, faster = ViewmodelRun.new(), ViewmodelRun.new()
		local now, wild = still(), still()
		now.ahead, wild.ahead = 20, 300
		go(fast, now, 30)
		go(faster, wild, 30)
		local want = motion(fast, "StarterPistol")
		expectPose(motion(faster, "StarterPistol"), { want.x, want.y, want.z, want.pitch, want.yaw, want.roll })
	end)

	it("moves nothing under Reduced Motion, from the first frame it is on", function()
		for _, id in GUNS do
			local run, now = running()
			now.calm = true
			for i = 1, 60 do
				now.side, now.ahead = if i < 30 then 16 else -16, if i < 45 then 10 else 0
				if i == 20 then
					ViewmodelRun.shot(run, id, now.time)
				end
				go(run, now, 1)
				expectRest(motion(run, id))
				expectRest(carry(run, id))
				expect(ViewmodelRun.weight(run)).toBe(0)
			end
		end
	end)

	it("stays small through long frames and wild steering", function()
		for _, id in GUNS do
			local run, now = ViewmodelRun.new(), still()
			for i = 1, 200 do
				now.dt = if i % 3 == 0 then FRAME else 0.1
				now.side = if i % 4 < 2 then 16 else -16
				now.ahead = if i % 6 < 3 then 16 else -16
				go(run, now, 1)
				local p, c = motion(run, id), carry(run, id)
				for _, f in { "x", "y", "z" } do
					expect(math.abs((p :: any)[f])).toBeLessThan(0.15)
					expect(math.abs((c :: any)[f])).toBeLessThan(0.15)
				end
				for _, f in { "pitch", "yaw", "roll" } do
					expect(math.abs((p :: any)[f])).toBeLessThan(10)
					expect(math.abs((c :: any)[f])).toBeLessThan(10)
				end
			end
		end
	end)

	it("never nods the sniper and never slides it in and out", function()
		local id = "NoodleSniper"
		local run, now = ViewmodelRun.new(), still()
		for i = 1, 240 do
			now.side = if i % 80 < 40 then 12 else -12
			now.ahead = if i % 60 < 30 then 12 else -12
			go(run, now, 1)
			for _, p in { motion(run, id), carry(run, id) } do
				expect(math.abs(p.pitch)).toBe(0)
				expect(math.abs(p.z)).toBe(0)
			end
		end
	end)

	it("goes back to standing still in place", function()
		local run, now = running()
		ViewmodelRun.shot(run, "NoodleSniper", now.time)
		ViewmodelRun.rest(run)
		expect(run).toEqual(ViewmodelRun.new())
		expectRest(motion(run, "NoodleSniper"))
		expectRest(carry(run, "NoodleSniper"))
	end)
end)
