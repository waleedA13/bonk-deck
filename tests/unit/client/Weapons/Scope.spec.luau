--!strict
-- The Noodle Sniper's scope in the game (#312): aiming shows the ring, zooms the camera and slows the mouse, and
-- whatever ends it puts all three back. The timing itself is in ScopeTiming.spec.luau, the picture in ScopeRing.spec.luau.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect
local beforeEach, afterEach = JestGlobals.beforeEach, JestGlobals.afterEach

local Scope = require(StarterPlayer.StarterPlayerScripts.Client.Weapons.Scope)

local FRAME = 1 / 60
local ZOOMED = 35
local WAIT = 1.25 -- seconds between two sniper shots without cards

describe("Scope", function()
	local camera: Camera
	local mouse: { MouseDeltaSensitivity: number, MouseIcon: string }
	local settings: { [string]: number }
	local rig: Scope.Rig
	local now: number
	local reloadEndsAt: number
	local shown: boolean
	local calm: boolean

	beforeEach(function()
		camera = Instance.new("Camera")
		settings = { FieldOfView = 80, Sensitivity = 1.5, ScopeSensitivity = 0.5 }
		camera.FieldOfView = settings.FieldOfView
		mouse = { MouseDeltaSensitivity = settings.Sensitivity, MouseIcon = "" }
		now, reloadEndsAt, shown, calm = 1.8e9, 0, true, false
		rig = Scope.rig(mouse, function(id: string): number
			return settings[id]
		end)
	end)
	afterEach(function()
		Scope.stop()
		Scope.step(rig, camera, now, FRAME, { shown = true, reloadEndsAt = 0, reloadSeconds = 2.2 }, false)
		rig.ring.gui:Destroy()
		camera:Destroy()
	end)

	local function run(seconds: number, watch: (() -> ())?)
		for _ = 1, math.max(1, math.round(seconds / FRAME)) do
			now += FRAME
			local held = { shown = shown, reloadEndsAt = reloadEndsAt, reloadSeconds = 2.2 }
			Scope.step(rig, camera, now, FRAME, held, calm)
			if watch then
				watch()
			end
		end
	end

	local function expectNormalView()
		expect(rig.ring.gui.Enabled).toBe(false)
		expect(camera.FieldOfView).toBeCloseTo(settings.FieldOfView, 4)
		expect(mouse.MouseDeltaSensitivity).toBe(settings.Sensitivity)
		expect(mouse.MouseIcon).toBe("")
		expect(Scope.amount()).toBe(0)
		expect(Scope.turnRatio()).toBe(1)
	end

	it("shows the ring, zooms in and slows the mouse while you aim", function()
		run(0.1)
		expectNormalView()
		Scope.press(ZOOMED)
		run(0.3)
		expect(rig.ring.gui.Enabled).toBe(true)
		expect(camera.FieldOfView).toBeCloseTo(ZOOMED, 4)
		expect(Scope.isUp()).toBe(true)
		expect(Scope.turnRatio()).toBeCloseTo(ZOOMED / 80 * 0.5, 5) -- the zoom, times the Scope sensitivity setting
		expect(mouse.MouseDeltaSensitivity).toBeCloseTo(1.5 * ZOOMED / 80 * 0.5, 5)
	end)

	it("puts everything back when you let go", function()
		Scope.press(ZOOMED)
		run(0.3)
		Scope.release()
		run(0.3)
		expectNormalView()
		expect(Scope.isUp()).toBe(false)
	end)

	it("never turns faster on the way in than without the scope or at its end, whatever the settings", function()
		for _, choice in { { 70, 2 }, { 110, 3 }, { 60, 1 } } do
			settings.FieldOfView, settings.ScopeSensitivity = choice[1], choice[2]
			local most = math.max(1, ZOOMED / choice[1] * choice[2])
			Scope.press(ZOOMED)
			run(0.2, function()
				expect(Scope.turnRatio()).toBeLessThanOrEqual(most + 1e-6)
			end)
			Scope.release()
			run(0.3)
		end
	end)

	it("eases the turning speed with the zoom, and never the wrong way", function()
		local last = 1
		Scope.press(ZOOMED)
		run(0.2, function()
			expect(Scope.turnRatio()).toBeLessThanOrEqual(last)
			last = Scope.turnRatio()
		end)
		Scope.release()
		run(0.2, function()
			expect(Scope.turnRatio()).toBeGreaterThanOrEqual(last)
			last = Scope.turnRatio()
		end)
		expect(last).toBe(1)
	end)

	it("hides the mouse cursor only while the ring's own cross shows", function()
		Scope.press(ZOOMED)
		run(0.3)
		expect(mouse.MouseIcon).never.toBe("")
		Scope.release()
		run(0.3)
		expect(mouse.MouseIcon).toBe("")
	end)

	it("follows the settings: a changed field of view and sensitivity are what you come back to", function()
		Scope.press(ZOOMED)
		run(0.3)
		Scope.release()
		run(FRAME)
		settings.FieldOfView, settings.Sensitivity = 100, 0.4
		run(0.3)
		expectNormalView()
	end)

	it("still ends when the Scope sensitivity makes up for the zoom exactly", function()
		settings.FieldOfView, settings.ScopeSensitivity, calm = 70, 2, true
		Scope.press(ZOOMED)
		run(FRAME)
		expect(Scope.turnRatio()).toBe(1)
		expect(Scope.isZoomed()).toBe(true)
		Scope.release()
		run(FRAME)
		expectNormalView()
		expect(Scope.isZoomed()).toBe(false)
	end)

	it("leaves the camera and the mouse alone while you don't aim", function()
		camera.FieldOfView, mouse.MouseDeltaSensitivity, mouse.MouseIcon = 61, 0.7, "mine"
		run(0.1)
		expect(camera.FieldOfView).toBeCloseTo(61, 4)
		expect(mouse.MouseDeltaSensitivity).toBe(0.7)
		expect(mouse.MouseIcon).toBe("mine")
	end)

	it("ends on the next frame when you are knocked out, and needs a new press", function()
		Scope.press(ZOOMED)
		run(0.3)
		Scope.stop()
		run(FRAME)
		expectNormalView()
		run(0.3)
		expectNormalView()
	end)

	it(
		"is gone while the gun is hidden, and there again with it if you still aim, as the phone's button says",
		function()
			shown = false
			Scope.press(ZOOMED)
			run(0.3, expectNormalView)
			expect(Scope.isUp()).toBe(false)
			shown = true
			run(0.3)
			expect(rig.ring.gui.Enabled).toBe(true)
			shown = false
			run(FRAME)
			expectNormalView()
			Scope.release()
			shown = true
			run(0.3)
			expectNormalView()
		end
	)

	it("eases out at a weapon swap and needs a new press", function()
		Scope.press(ZOOMED)
		run(0.3)
		Scope.swapped()
		run(0.3)
		expectNormalView()
	end)

	it("drops out after a shot with aim held, and is back before the next one is ready", function()
		Scope.press(ZOOMED)
		run(0.3)
		local shotAt = now
		Scope.shot(now, WAIT)
		run(0.3)
		expect(rig.ring.gui.Enabled).toBe(false)
		expect(Scope.isUp()).toBe(false)
		run(shotAt + WAIT - 0.1 - now)
		expect(rig.ring.gui.Enabled).toBe(true)
		expect(camera.FieldOfView).toBeCloseTo(ZOOMED, 4)
	end)

	it("drops out for a reload with aim held, and comes back by itself", function()
		Scope.press(ZOOMED)
		run(0.3)
		reloadEndsAt = now + 2.2
		run(0.5)
		expect(rig.ring.gui.Enabled).toBe(false)
		run(1.7)
		expect(rig.ring.gui.Enabled).toBe(true)
	end)

	it("is there at once and stays up between shots under Reduced Motion", function()
		calm = true
		Scope.press(ZOOMED)
		run(FRAME)
		expect(rig.ring.gui.Enabled).toBe(true)
		expect(camera.FieldOfView).toBeCloseTo(ZOOMED, 4)
		Scope.shot(now, WAIT)
		run(0.3)
		expect(rig.ring.gui.Enabled).toBe(true)
		expect(Scope.isUp()).toBe(true)
	end)
end)
