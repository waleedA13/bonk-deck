--!strict
-- Turning and auto-fire maths for touch and gamepad (#18). No aim assist (the person's call, 2026-12-14): the
-- turn is only sensitivity and the scope's zoom ratio, and auto-fire only fires, it never aims.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local AimRules = require(StarterPlayer.StarterPlayerScripts.Client.Input.AimRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local Touch = Enum.PreferredInput.Touch
local Gamepad = Enum.PreferredInput.Gamepad
local Mouse = Enum.PreferredInput.KeyboardAndMouse

local function yawDegrees(look: Vector3): number
	return math.deg(math.atan2(-look.X, -look.Z))
end

describe("AimRules.pickTarget", function()
	local origin = Vector3.zero
	local look = Vector3.new(0, 0, -1)

	it("picks the target the crosshair is on, not one beside it", function()
		local index, angle = AimRules.pickTarget(origin, look, {
			Vector3.new(1.5, 0, -20), -- nearer, but half a stud past its body's edge
			Vector3.new(0.5, 0, -40), -- about 0.7 degrees off
		}, 200)
		expect(index).toBe(2)
		expect(angle).toBeCloseTo(0.72, 1)
	end)

	it("picks the body in front when the crosshair is on two of them, because it hides the one behind", function()
		local front, behind = Vector3.new(0.7, 0, -20), Vector3.new(0.7, 0, -60) -- 2 and 0.7 degrees off
		expect((AimRules.pickTarget(origin, look, { front, behind }, 200))).toBe(1)
		expect((AimRules.pickTarget(origin, look, { behind, front }, 200))).toBe(2)
	end)

	it("picks a body right in front, though its chest is well below the crosshair", function()
		expect((AimRules.pickTarget(origin, look, { Vector3.new(0, -0.5, -4) }, 200))).toBe(1) -- 7 degrees down
	end)

	it("counts a target as wide as it says it is, and an R15 body across when it doesn't", function()
		local beside = { Vector3.new(1.7, 0, -20) }
		expect((AimRules.pickTarget(origin, look, beside, 200))).toBeNil()
		expect((AimRules.pickTarget(origin, look, beside, 200, { 3.6 }))).toBe(1)
		expect((AimRules.pickTarget(origin, look, beside, 200, { 3 }))).toBeNil()
	end)

	it("ignores targets off the crosshair, behind, too far away or on top of the player", function()
		expect((AimRules.pickTarget(origin, look, { Vector3.new(20, 0, -40) }, 200))).toBeNil()
		expect((AimRules.pickTarget(origin, look, { Vector3.new(0, 0, 40) }, 200))).toBeNil()
		expect((AimRules.pickTarget(origin, look, { Vector3.new(0, 0, -300) }, 200))).toBeNil()
		expect((AimRules.pickTarget(origin, look, { Vector3.zero }, 200))).toBeNil()
		expect((AimRules.pickTarget(origin, look, { Vector3.new(0, 0, -0.3) }, 200))).toBeNil()
	end)
end)

describe("AimRules.turnScale", function()
	it("leaves the mouse alone whatever the settings (MouseDeltaSensitivity covers it)", function()
		expect(AimRules.turnScale(Mouse, 2, 0.3)).toBe(1)
	end)

	it("multiplies sensitivity and the scope's zoom ratio for touch and gamepad, and nothing else", function()
		expect(AimRules.turnScale(Gamepad, 1, 35 / 70)).toBeCloseTo(0.5)
		expect(AimRules.turnScale(Touch, 2, 1)).toBeCloseTo(2)
	end)

	it("has no aim assist: no friction or pull to tune", function()
		expect((AimRules :: any).pull).toBeNil()
		expect((AimRules.Config :: any).MaxSlow).toBeNil()
	end)
end)

describe("AimRules.shouldAutoFire", function()
	it("fires on touch only when the crosshair is on the target's body and the setting is on", function()
		expect(AimRules.shouldAutoFire(Touch, true, 0.5, 40, 2)).toBe(true) -- 2 studs wide at 40 studs: on the body within about 1.4 degrees
		expect(AimRules.shouldAutoFire(Touch, true, 4, 40, 2)).toBe(false)
		expect(AimRules.shouldAutoFire(Touch, false, 0.5, 40, 2)).toBe(false)
		expect(AimRules.shouldAutoFire(Gamepad, true, 0.5, 40, 2)).toBe(false)
		expect(AimRules.shouldAutoFire(Mouse, true, 0, 40, 2)).toBe(false)
		expect(AimRules.shouldAutoFire(Touch, true, nil, 40, 2)).toBe(false)
	end)
end)

describe("AimRules.scaleTurn", function()
	it("scales this frame's turn and keeps the result a unit vector", function()
		local before = Vector3.new(0, 0, -1)
		local after = CFrame.Angles(0, math.rad(10), 0).LookVector
		local scaled = AimRules.scaleTurn(before, after, 0.5)
		expect(yawDegrees(scaled)).toBeCloseTo(5, 3)
		expect(scaled.Magnitude).toBeCloseTo(1, 5)
		expect(AimRules.scaleTurn(before, after, 1)).toBe(after)
	end)

	it("leaves big snaps alone (respawn, teleport) so the camera never fights them", function()
		local before = Vector3.new(0, 0, -1)
		local after = CFrame.Angles(0, math.rad(120), 0).LookVector
		expect(AimRules.scaleTurn(before, after, 0.5)).toBe(after)
	end)

	it("never tips past the camera's 80 degree pitch limit, so a fast turn up can't flip the view", function()
		local before = CFrame.fromOrientation(math.rad(70), 0, 0).LookVector
		local after = CFrame.fromOrientation(math.rad(76), 0, 0).LookVector
		local scaled = AimRules.scaleTurn(before, after, 3) -- would be 88 degrees
		expect(math.deg(math.asin(scaled.Y))).toBeCloseTo(80, 3)
		expect(scaled.Z).toBeLessThan(0) -- still facing forward
		local down = AimRules.scaleTurn(
			CFrame.fromOrientation(math.rad(-70), 0, 0).LookVector,
			CFrame.fromOrientation(math.rad(-76), 0, 0).LookVector,
			3
		)
		expect(math.deg(math.asin(down.Y))).toBeCloseTo(-80, 3)
	end)

	it("turns across the back seam (yaw 180 to -180) the short way", function()
		local before = CFrame.Angles(0, math.rad(178), 0).LookVector
		local after = CFrame.Angles(0, math.rad(-178), 0).LookVector
		local scaled = AimRules.scaleTurn(before, after, 0.5)
		expect(math.abs(yawDegrees(scaled))).toBeCloseTo(180, 3)
	end)
end)
