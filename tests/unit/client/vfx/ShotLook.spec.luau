--!strict
-- How a drawn shot looks at each moment (#311): how long it lasts, how thick it is on screen, and how it lands.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local ShotLook = require(StarterPlayer.StarterPlayerScripts.Client.vfx.ShotLook)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local CHICKEN = ShotLook.of("ChickenBlaster")
local HITS: { ShotLook.Hit } = { "Player", "Wall", "None" }

-- px a stud covers on a Galaxy A06 (338 px high view, field of view 70)
local VIEW = 338
local function perStud(depth: number): number
	return VIEW / (2 * depth * math.tan(math.rad(35)))
end

describe("ShotLook.of", function()
	it("gives every gun its own food and colour", function()
		local seen: { [any]: boolean } = {}
		for _, id in WeaponConfig.Order do
			local look = ShotLook.of(id)
			expect(seen[look.model]).toBeNil()
			expect(seen[look.color:ToHex()]).toBeNil()
			seen[look.model], seen[look.color:ToHex()] = true, true
		end
	end)

	it("draws the starter's dart for a gun it does not know", function()
		expect(ShotLook.of("Nope")).toBe(ShotLook.of(WeaponConfig.DefaultWeaponId))
		expect(ShotLook.of(nil)).toBe(ShotLook.of(WeaponConfig.DefaultWeaponId))
	end)
end)

describe("ShotLook.fat", function()
	it("keeps a far shot thick enough to see on the smallest phone, the chicken thicker than the rest", function()
		local least: { [string]: number } = { ChickenBlaster = 0.05, StarterPistol = 0.025, NoodleSniper = 0.025 }
		for id, share in least do
			local look = ShotLook.of(id)
			local px = look.size.Y * ShotLook.fat(look, look.size.Y, perStud(35), VIEW, false) * perStud(35)
			expect(px >= share * VIEW - 0.01).toBe(true)
		end
	end)

	it("never makes your own far shot so fat that it hides the target", function()
		local px = 1.443 * ShotLook.fat(CHICKEN, 1.443, perStud(35), VIEW, true) * perStud(35)
		expect(px < 2 * perStud(35)).toBe(true) -- a body is 2 studs wide
	end)

	it("never fills the screen, however close it is", function()
		for _, own in { true, false } do
			for _, depth in { 0.2, 1, 3, 8 } do
				local px = 1.443 * ShotLook.fat(CHICKEN, 1.443, perStud(depth), VIEW, own) * perStud(depth)
				expect(px <= ShotLook.MOST * VIEW + 0.01).toBe(true)
			end
		end
	end)

	it("holds that limit for the boosted noodle too, also while it is squashed", function()
		local look = ShotLook.of("NoodleSniper")
		for _, depth in { 1, 3, 5 } do
			local grow = ShotLook.BOOST * 1.55
			local px = look.size.Y * ShotLook.fat(look, look.size.Y, perStud(depth), VIEW, false, grow) * perStud(depth)
			expect(px <= ShotLook.MOST * VIEW + 0.01).toBe(true)
		end
		local far = ShotLook.fat(look, look.size.Y, perStud(35), VIEW, false, ShotLook.BOOST)
		expect(far / ShotLook.fat(look, look.size.Y, perStud(35), VIEW, false)).toBeCloseTo(ShotLook.BOOST)
	end)

	it("is its true size in between", function()
		expect(ShotLook.fat(CHICKEN, 1.443, 30, VIEW, false)).toBe(1)
	end)
end)

describe("ShotLook.short", function()
	it("keeps the near end of a shot at you well in front of your eyes, and leaves a far one alone", function()
		for _, depth in { 0.5, 1.75, 5 } do
			local long = ShotLook.short(6, perStud(depth), VIEW)
			expect(depth - long / 2 > 0.7 * depth).toBe(true)
		end
		expect(ShotLook.short(6, perStud(35), VIEW)).toBe(6)
	end)
end)

describe("ShotLook.food", function()
	it("is stretched on the way", function()
		local pose = ShotLook.food(CHICKEN, ShotLook.FLIGHT / 2, "Player", false) :: ShotLook.Pose
		expect(pose.long).toBe(CHICKEN.stretch)
		expect(pose.long > 1.5).toBe(true)
		expect(pose.move).toEqual(Vector3.zero)
	end)

	it("lands in 0.1 s or less and is gone within 0.6 s, whatever it hits", function()
		expect(ShotLook.FLIGHT <= 0.1).toBe(true)
		for _, hit: ShotLook.Hit in HITS do
			expect(ShotLook.food(CHICKEN, 0.55, hit, false)).toBeNil() -- two frames at 30 a second before that
			expect(ShotLook.streak(0.55)).toBe(0)
		end
	end)

	it("is slapped flat against what it hit for a moment, then springs back a little too long", function()
		for _, hit: ShotLook.Hit in { "Player", "Wall" } :: { ShotLook.Hit } do
			for _, u in { 0, 0.04 } do
				local flat = ShotLook.food(CHICKEN, ShotLook.FLIGHT + u, hit, false) :: ShotLook.Pose
				expect(flat.long).toBeCloseTo(0.4)
				expect(flat.wide).toBeCloseTo(1.55)
				expect(flat.move).toEqual(Vector3.zero)
			end
			local springing = ShotLook.food(CHICKEN, ShotLook.FLIGHT + 0.12, hit, false) :: ShotLook.Pose
			expect(springing.long > 1.05 and springing.long < 1.15).toBe(true)
			expect(springing.wide < 1).toBe(true)
		end
	end)

	it("bounces up and back off a player, in its own shape again", function()
		local up = ShotLook.food(CHICKEN, ShotLook.FLIGHT + 0.2, "Player", false) :: ShotLook.Pose
		expect(up.long).toBeCloseTo(1)
		expect(up.wide).toBeCloseTo(1)
		expect(up.move.Y > 0.5 and up.move.Z > 0.5).toBe(true)
		expect(up.turn > 1).toBe(true)
	end)

	it("is off the body it hit within a quarter of a second, so the next shot has a clear view", function()
		local pose = ShotLook.food(CHICKEN, ShotLook.FLIGHT + 0.25, "Player", false) :: ShotLook.Pose
		expect(pose.move.X >= 1 + CHICKEN.size.X / 2).toBe(true) -- half a body and half a chicken
	end)

	it("drops down a wall", function()
		local pose = ShotLook.food(CHICKEN, ShotLook.FLIGHT + 0.3, "Wall", false) :: ShotLook.Pose
		expect(pose.move.Y < -0.5 and pose.move.Z > 0).toBe(true)
	end)

	it("just ends when it hit nothing", function()
		local ending = ShotLook.food(CHICKEN, ShotLook.FLIGHT + ShotLook.FADE / 2, "None", false) :: ShotLook.Pose
		expect(ending.move).toEqual(Vector3.zero)
		expect(ending.size < 1).toBe(true)
		expect(ShotLook.food(CHICKEN, ShotLook.FLIGHT + ShotLook.FADE, "None", false)).toBeNil()
	end)

	it("shrinks the streak into the hit in 0.05 s, so it never hangs in the air on its own", function()
		expect(ShotLook.streak(ShotLook.FLIGHT)).toBe(1)
		expect(ShotLook.streak(ShotLook.FLIGHT + 0.025)).toBeCloseTo(0.5)
		expect(ShotLook.streak(ShotLook.FLIGHT + 0.05)).toBeCloseTo(0)
	end)

	it("never bounces under Reduced Motion, and keeps the streak", function()
		for _, hit: ShotLook.Hit in HITS do
			expect(ShotLook.food(CHICKEN, ShotLook.FLIGHT / 2, hit, true)).never.toBeNil()
			expect(ShotLook.food(CHICKEN, ShotLook.FLIGHT, hit, true)).toBeNil()
		end
		expect(ShotLook.streak(ShotLook.FLIGHT)).toBe(1)
	end)
end)
