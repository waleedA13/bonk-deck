--!strict
-- The mark on the side a hit came from (#23): which way it points, where it sits, and that it comes and goes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CalloutRules = require(StarterPlayer.StarterPlayerScripts.Client.ui.Callouts.CalloutRules)
local HitSheet = require(StarterPlayer.StarterPlayerScripts.Client.vfx.HitSheet)
local HitSide = require(StarterPlayer.StarterPlayerScripts.Client.vfx.HitSide)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach
local beforeEach = JestGlobals.beforeEach

local ME = 1
local CAMERA = CFrame.new(10, 5, 10) -- looks along -Z

-- Halves of its width and height: the point, the two ends, then the wing tips and shoulders of the drawing (hit_art.py).
local POINTS = {
	Vector3.new(0, -1),
	Vector3.new(-1, 1),
	Vector3.new(1, 1),
	Vector3.new(-0.9, 0.16),
	Vector3.new(0.9, 0.16),
	Vector3.new(-0.7, -0.24),
	Vector3.new(0.7, -0.24),
}

local function hit(extra: { [string]: any }): any
	local payload: { [string]: any } = { attacker = 2, victim = ME, from = Vector3.new(0, 5, 0) }
	for key, value in extra do
		payload[key] = value
	end
	return payload
end

describe("HitSide.source", function()
	it("is where the shot came from, for a hit on you only", function()
		expect(HitSide.source(hit({}), ME)).toEqual(Vector3.new(0, 5, 0))
		expect(HitSide.source(hit({ victim = 3 }), ME)).toBeNil()
	end)

	it("is nothing when the server did not say, or said nonsense", function()
		local payload = hit({ position = Vector3.one })
		payload.from = nil
		expect(HitSide.source(payload, ME)).toBeNil()
		expect(HitSide.source(hit({ from = Vector3.new(0 / 0, 0, 0) }), ME)).toBeNil()
	end)
end)

describe("HitSide.look", function()
	it("is a shield while yours holds, cracked by the hit that uses it up, red once it hurts", function()
		expect(HitSide.look(hit({ shieldLeft = 15, damage = 15 }), 30)).toBe(HitSheet.Shield)
		expect(HitSide.look(hit({ shieldLeft = 0, damage = 15 }), 15)).toBe(HitSheet.Broken)
		expect(HitSide.look(hit({ shieldLeft = 0, damage = 22.5 }), 15)).toBe(HitSheet.Hurt) -- 7.5 got through
		expect(HitSide.look(hit({ shieldLeft = 0 }), 15)).toBe(HitSheet.Hurt) -- a map piece sends no damage
		expect(HitSide.look(hit({ damage = 15 }), 0)).toBe(HitSheet.Hurt)
	end)
end)

describe("HitSide.key", function()
	it("keeps a player's shots apart from the launcher they set off", function()
		expect(HitSide.key(hit({ shotId = 7, weaponId = "StarterPistol" }))).toBe(2)
		expect(HitSide.key(hit({ shotId = 0, weaponId = "FoodLauncher" }))).toBe("FoodLauncher")
	end)
end)

describe("HitSide.angle", function()
	local function degrees(camera: CFrame, source: Vector3): number
		return math.deg(HitSide.angle(camera, source) :: number)
	end

	it("points up for in front, and turns clockwise: right, behind, left", function()
		expect(degrees(CAMERA, Vector3.new(10, 5, 0))).toBeCloseTo(0, 3)
		expect(degrees(CAMERA, Vector3.new(20, 5, 10))).toBeCloseTo(90, 3)
		expect(math.abs(degrees(CAMERA, Vector3.new(10, 5, 20)))).toBeCloseTo(180, 3)
		expect(degrees(CAMERA, Vector3.new(0, 5, 10))).toBeCloseTo(-90, 3)
	end)

	it("follows the way you look, not how far up or down", function()
		local right = CAMERA * CFrame.Angles(0, math.rad(-90), 0) -- you turned to the right
		expect(degrees(right, Vector3.new(20, 5, 10))).toBeCloseTo(0, 3)
		local down = CAMERA * CFrame.Angles(math.rad(-80), 0, 0)
		expect(degrees(down, Vector3.new(20, 40, 10))).toBeCloseTo(90, 3)
	end)

	it("has no side for a hit from right above", function()
		expect(HitSide.angle(CAMERA, Vector3.new(10, 60, 10))).toBeNil()
	end)
end)

describe("HitSide.place", function()
	it("keeps off the crosshair and on the screen, whatever the side and the screen", function()
		for _, screen in
			{ Vector2.new(799, 359), Vector2.new(568, 320), Vector2.new(1180, 820), Vector2.new(1920, 1080) }
		do
			for turn = -180, 175, 5 do
				for i = 0, 3 do
					local pop = if i % 2 == 0 then 1 else 1.4
					local at, size = HitSide.place(math.rad(turn), screen, pop, i > 1)
					local out = at - screen / 2
					if out.Magnitude - HitSide.INNER * size.X * pop < CalloutRules.CROSSHAIR_CLEAR then
						error(`{turn} degrees on {screen}: on the crosshair`)
					end
					for _, point in POINTS do
						local corner = point * Vector3.new(size.X, size.Y, 0) * pop / 2
						local turned = CFrame.Angles(0, 0, math.rad(turn)) * corner
						local px, py = at.X + turned.X, at.Y + turned.Y
						if px < 3 or py < 3 or px > screen.X - 3 or py > screen.Y - 3 then
							error(`{turn} degrees on {screen}: off the screen at {px}, {py}`)
						end
					end
				end
			end
		end
	end)

	it("sits at the glass on a phone, where the hand and the health bar leave no room by the crosshair", function()
		local screen = Vector2.new(799, 359)
		local right, size = HitSide.place(math.rad(90), screen, 1, false)
		expect(right.X + size.Y / 2 > screen.X - 12).toBe(true)
		expect(right.Y).toBeCloseTo(screen.Y / 2, 3)
		local behind = HitSide.place(math.rad(180), screen, 1, false)
		expect(behind.Y + size.Y / 2 <= screen.Y - HitSide.STRIP + 1).toBe(true) -- or the weapon strip covers it
	end)

	it("keeps a hit from the side out of a phone's cutout, which sits in the middle of that glass", function()
		for _, screen in { Vector2.new(799, 359), Vector2.new(844, 390), Vector2.new(874, 402) } do
			for _, turn in { -90, -75, 75, 90 } do
				local at, size = HitSide.place(math.rad(turn), screen, 1, true)
				-- An iPhone 16 Pro's island reaches 63 px from the middle.
				expect(at.Y + size.X / 2 < screen.Y / 2 - 63).toBe(true)
				expect(math.abs(at.X - screen.X / 2) > 0.4 * screen.X).toBe(true)
			end
		end
	end)

	it("keeps a hit from the left under the health bar on a phone without a cutout", function()
		for _, screen in { Vector2.new(568, 320), Vector2.new(667, 375) } do
			local at, size = HitSide.place(math.rad(-90), screen, 1, false)
			expect(at.Y - size.X / 2 >= 208).toBe(true) -- the shield number ends at 209 px (Studio, 568 x 320)
			expect(at.X < 0.1 * screen.X).toBe(true)
		end
	end)

	it("does not flicker between two places while you turn a little", function()
		for _, screen in { Vector2.new(799, 359), Vector2.new(568, 320) } do
			local cutout = screen.X == 799
			local turn, side = -90, true
			while side do
				turn -= 0.5
				side = select(3, HitSide.place(math.rad(turn), screen, 1, cutout)) :: any
			end
			local before = HitSide.place(math.rad(turn + 0.5), screen, 1, cutout, true)
			local after = HitSide.place(math.rad(turn), screen, 1, cutout, true)
			expect((after - before).Magnitude < 10).toBe(true) -- it was at the side, so it stays there
			expect(select(3, HitSide.place(math.rad(turn - 20), screen, 1, cutout, true))).toBe(false)
		end
	end)

	it("slides from the side to the front on a phone with a cutout as you turn to the shooter", function()
		for _, screen in { Vector2.new(799, 359), Vector2.new(874, 402) } do
			for _, way in { -1, 1 } do
				local at, _, side = HitSide.place(math.rad(90 * way), screen, 1, true)
				for turn = 89.5, 0, -0.5 do
					local to, _, still = HitSide.place(math.rad(turn * way), screen, 1, true, side)
					expect((to - at).Magnitude < 12).toBe(true)
					at, side = to, still
				end
			end
		end
	end)

	it("knows a cutout by the camera's view, which leaves it out of the glass", function()
		expect(HitSide.hasCutout(Vector2.new(705, 338), Vector2.new(799, 359))).toBe(true) -- Galaxy A06
		expect(HitSide.hasCutout(Vector2.new(568, 298), Vector2.new(568, 320))).toBe(false)
	end)
end)

describe("HitSide on screen", function()
	local folder: Folder
	local hold, fade = HitSide.HOLD, HitSide.FADE
	beforeEach(function()
		folder = Instance.new("Folder")
	end)
	afterEach(function()
		HitSide.HOLD, HitSide.FADE = hold, fade
		HitSide.clear()
		folder:Destroy()
	end)

	local FROM = Vector3.new(500, 0, 500)

	it("shows one mark for each shooter, under the HUD, and takes no taps", function()
		HitSide.show(folder, 2, FROM, HitSheet.Hurt, false)
		HitSide.show(folder, 2, FROM, HitSheet.Shield, false) -- the same one again
		HitSide.show(folder, 3, -FROM, HitSheet.Hurt, false)
		local screen = folder:FindFirstChildOfClass("ScreenGui") :: ScreenGui
		expect(screen.DisplayOrder < 4).toBe(true) -- the kill feed is 4, the card row and buffs 5, the HUD 10
		expect(screen.ScreenInsets).toBe(Enum.ScreenInsets.None)
		local marks = screen:GetChildren()
		expect(#marks).toBe(2)
		for _, mark in marks do
			expect((mark :: ImageLabel).Active).toBe(false)
			expect((mark :: ImageLabel).Interactable).toBe(false)
		end
	end)

	it("is blue for a hit your shield took, red for one that hurt", function()
		HitSide.show(folder, 2, FROM, HitSheet.Shield, false)
		local mark = folder:FindFirstChildWhichIsA("ImageLabel", true) :: ImageLabel
		expect(mark.ImageRectOffset).toEqual(HitSheet.Shield.offset)
		HitSide.show(folder, 2, FROM, HitSheet.Hurt, false)
		expect(mark.ImageRectOffset).toEqual(HitSheet.Hurt.offset)
	end)

	it("is gone after its time, and at once when told to", function()
		expect(hold + fade).toBeLessThan(4.8) -- at half the wait, one far too long would still fit into Jest's 5 s
		HitSide.HOLD, HitSide.FADE = hold / 2, fade / 2
		HitSide.show(folder, 2, FROM, HitSheet.Hurt, false)
		expect(HitSide.count()).toBe(1)
		task.wait((HitSide.HOLD + HitSide.FADE) * 1.2)
		task.wait() -- on a slow server the last frame can be longer than that
		expect(HitSide.count()).toBe(0)
		HitSide.show(folder, 2, FROM, HitSheet.Hurt, false)
		HitSide.clear()
		expect(HitSide.count()).toBe(0)
	end)
end)
