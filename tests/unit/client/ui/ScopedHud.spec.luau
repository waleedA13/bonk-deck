--!strict
-- The HUD on touch while you look through the sniper's scope (#312): nothing of it in the glass, measured against the ring
-- the game draws, off the buttons, and as before without the ring. No spec covers `watch` (it reads the Scope
-- action) or that WeaponBar, HudController and KillFeed follow it: aim, shoot and reload on a simulated phone.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local TouchLayout = require(Client.Input.TouchLayout)
local ScopeTiming = require(Client.Weapons.ScopeTiming)
local Hud = require(Client.ui.Hud)
local HudModel = require(Client.ui.HudModel)
local ScopedHud = require(Client.ui.ScopedHud)
local WeaponBarModel = require(Client.ui.WeaponBarModel)
local CurseFx = require(Client.vfx.CurseFx)
local ScopeRing = require(Client.vfx.Viewmodel.ScopeRing)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local TOUCH = Enum.PreferredInput.Touch
local TOP = 58 -- px, Roblox's top bar
local STATUS = 20 -- px on top of it, a status bar: Studio's iPhone 17 Pro and its smallest phone have one

type Screen = { name: string, size: Vector2, side: number, bottom: number, status: number? }
local SCREENS: { Screen } = {
	{ name = "Galaxy A06", size = Vector2.new(800, 360), side = 47.5, bottom = 22 },
	{ name = "iPhone 14", size = Vector2.new(844, 390), side = 48, bottom = 0 },
	{ name = "iPhone 17 Pro", size = Vector2.new(874, 402), side = 60, bottom = 0 },
	{ name = "iPhone 17 Pro in Studio", size = Vector2.new(874, 402), side = 62, bottom = 0, status = STATUS },
	{ name = "iPhone SE", size = Vector2.new(667, 375), side = 0, bottom = 0 },
	{ name = "the smallest", size = Vector2.new(568, 320), side = 0, bottom = 0 },
	{ name = "the smallest in Studio", size = Vector2.new(568, 320), side = 0, bottom = 0, status = STATUS },
	{ name = "iPad", size = Vector2.new(1024, 768), side = 0, bottom = 0 },
	{ name = "iPad Pro", size = Vector2.new(1366, 1024), side = 0, bottom = 0 },
}

local function safeOf(screen: Screen): Vector2
	return screen.size - Vector2.new(2 * screen.side, TOP + (screen.status or 0) + screen.bottom)
end

-- The screen's middle, where the ring is, from the safe area's top left.
local function middleOf(screen: Screen): Vector2
	return screen.size / 2 - Vector2.new(screen.side, TOP + (screen.status or 0))
end

-- The closed glass as the game draws it on touch.
local function drawnGlass(height: number): number
	local view = ScopeRing.build()
	local scope = ScopeTiming.new()
	scope.amount, scope.closedFor = 1, 1
	local draw: any = ScopeRing.draw
	draw(view, scope, height, false, TOUCH)
	local radius = view.eye.Size.X.Scale / 2 * height
	view.gui:Destroy()
	return radius
end

local function nearest(box: Rect, to: Vector2): number
	return (to - to:Max(box.Min):Min(box.Max)).Magnitude
end

-- The ammo box while you aim, and your own Butter Fingers icon with its bar, which hang from the spot's corner.
local function pieces(screen: Screen): (Rect, Rect)
	local safe = safeOf(screen)
	local scale = HudModel.scale(safe)
	local corner = WeaponBarModel.scopedReload(safe)
	local size = WeaponBarModel.RELOAD * scale
	local box = Rect.new(corner.X, corner.Y - size.Y, corner.X + size.X, corner.Y)
	local spot = WeaponBarModel.curseSpot(true, true)
	local at = box.Min
		+ Vector2.new(spot.X.Scale * size.X + spot.X.Offset * scale, spot.Y.Scale * size.Y + spot.Y.Offset * scale)
	local holder = CurseFx.selfIcon(Instance.new("Frame"))
	return box, Rect.new(at - Vector2.new(holder.Size.X.Offset, holder.Size.Y.Offset) * scale, at)
end

describe("ScopedHud.on", function()
	local playerGui: Folder
	local ring: ScreenGui

	beforeEach(function()
		playerGui = Instance.new("Folder")
		ring = ScopeRing.build().gui
	end)

	afterEach(function()
		playerGui:Destroy()
		ring:Destroy()
	end)

	it("starts with the ring, not with the aim button: another gun has no scope", function()
		expect(ScopedHud.on(playerGui, TOUCH, false, true)).toBe(false) -- no scope in the game yet
		ring.Parent = playerGui
		expect(ScopedHud.on(playerGui, TOUCH, false, true)).toBe(false)
		ring.Enabled = true
		expect(ScopedHud.on(playerGui, TOUCH, false, true)).toBe(true)
	end)

	it(
		"stays while the view is out for a shot or a reload, and ends once you stop aiming and the ring is gone",
		function()
			ring.Parent = playerGui
			expect(ScopedHud.on(playerGui, TOUCH, true, true)).toBe(true)
			expect(ScopedHud.on(playerGui, TOUCH, true, false)).toBe(false)
			ring.Enabled = true
			expect(ScopedHud.on(playerGui, TOUCH, true, false)).toBe(true) -- it is still on its way out
		end
	)

	it("leaves the HUD alone on a computer and a gamepad", function()
		ring.Parent = playerGui
		ring.Enabled = true
		expect(ScopedHud.on(playerGui, Enum.PreferredInput.KeyboardAndMouse, true, true)).toBe(false)
		expect(ScopedHud.on(playerGui, Enum.PreferredInput.Gamepad, true, true)).toBe(false)
	end)
end)

describe("ScopedHud.glass", function()
	it("is the closed glass the game draws on touch", function()
		for _, height in { 320, 360, 1024 } do
			expect(ScopedHud.glass(height)).toBeCloseTo(drawnGlass(height), 3)
		end
	end)
end)

describe("the ammo box while you look through the scope", function()
	it("lies outside the glass, with your Butter Fingers icon", function()
		for _, screen in SCREENS do
			local glass = drawnGlass(screen.size.Y)
			local box, icon = pieces(screen)
			expect(`{screen.name} {nearest(box, middleOf(screen)) > glass}`).toBe(`{screen.name} true`)
			expect(`{screen.name} {nearest(icon, middleOf(screen)) > glass}`).toBe(`{screen.name} true`)
		end
	end)

	it("keeps 8 px from every button, its icon covers none, and both stay on the screen", function()
		for _, screen in SCREENS do
			local safe = safeOf(screen)
			local box, icon = pieces(screen)
			for name, button in TouchLayout.compute(safe, { left = 0, top = 0, right = 0, bottom = 0 }) do
				if name == "Settings" and safe.Y <= 262 then
					continue -- no room for all three; the gear shows in the Practice Range only, over the box
				end
				expect(`{screen.name} {name} {nearest(box, button.center) - button.size / 2 >= 7.9}`).toBe(
					`{screen.name} {name} true`
				)
				expect(`{screen.name} {name} {nearest(icon, button.center) - button.size / 2 >= 0}`).toBe(
					`{screen.name} {name} true`
				)
			end
			expect(box.Min.Y).toBeGreaterThanOrEqual(0)
			expect(icon.Min.Y).toBeGreaterThanOrEqual(-STATUS)
			expect(box.Max.X).toBeLessThanOrEqual(safe.X)
		end
	end)

	it("sits over the buttons, where the right thumb doesn't lie", function()
		for _, screen in SCREENS do
			local box = pieces(screen)
			local buttons = TouchLayout.compute(safeOf(screen), { left = 0, top = 0, right = 0, bottom = 0 })
			local highest = TouchLayout.highest(buttons)
			expect(box.Max.Y).toBeLessThanOrEqual(highest.center.Y - highest.size / 2)
		end
	end)

	it("keeps its icon where it was without the scope", function()
		expect(WeaponBarModel.curseSpot(true, false)).toEqual(WeaponBarModel.curseSpot(true))
		expect(WeaponBarModel.curseSpot(false, false)).toEqual(WeaponBarModel.curseSpot(false))
	end)
end)

describe("the health bar, played cards and round timer while you look through the scope", function()
	local holder: Folder

	beforeEach(function()
		holder = Instance.new("Folder")
	end)

	afterEach(function()
		holder:Destroy()
	end)

	local function build(hands: boolean): Hud.Hud
		local hud = Hud.new(holder, { memeMode = true, reducedMotion = true, hands = hands })
		for i = 1, if hands then HudModel.PLAYED_MAX else HudModel.FAN_MAX_CARDS do
			Hud.addCard(hud, { name = `C{i}`, tier = "Common" })
		end
		return hud
	end

	-- What sits left of the glass, in px: the health bar and the last card, which leans over to it in the old fan.
	local function left(hud: Hud.Hud): { Rect }
		local function boxed(at: UDim2, size: UDim2, tilt: number): Rect
			local half = Vector2.new(size.X.Offset, size.Y.Offset) / 2
			local middle = Vector2.new(at.X.Offset, at.Y.Offset) + half
			local cos, sin = math.abs(math.cos(math.rad(tilt))), math.abs(math.sin(math.rad(tilt)))
			local reach = Vector2.new(half.X * cos + half.Y * sin, half.Y * cos + half.X * sin)
			return Rect.new((middle - reach) * hud.scale.Scale, (middle + reach) * hud.scale.Scale)
		end
		local last = hud.fanCards[#hud.fanCards]
		return {
			boxed(hud.vitals.Position, hud.vitals.Size, 0),
			boxed(hud.fan.Position + last.Position, last.Size, last.Rotation),
		}
	end

	it("stay out of the glass, however many cards, and the timer is gone", function()
		for _, hands in { true, false } do
			local hud = build(hands)
			for _, screen in SCREENS do
				local glass = drawnGlass(screen.size.Y)
				Hud.applyScale(hud, safeOf(screen), middleOf(screen).Y, middleOf(screen).X - glass)
				Hud.setTouch(hud, true)
				for i, box in left(hud) do
					local clear = nearest(box, middleOf(screen)) > glass
					expect(`{screen.name} {hands} {i} {clear}`).toBe(`{screen.name} {hands} {i} true`)
				end
				expect(hud.pill.Visible).toBe(false)
			end
			Hud.destroy(hud)
		end
	end)

	it("keep the heart and the number inside the bar at every health", function()
		local split: Screen = { name = "an iPad's split view", size = Vector2.new(507, 768), side = 0, bottom = 0 }
		for _, screen in { split, table.unpack(SCREENS) } do -- in split view the glass covers the left edge
			local glass = middleOf(screen).X - drawnGlass(screen.size.Y)
			local track = HudModel.trackSize(HudModel.vitalsWidth(safeOf(screen), true, glass)).X
			local out = 0
			for hp = 1, 100 do
				out = math.max(out, HudModel.hpRight(hp / 100, track) - track)
			end
			expect(`{screen.name} {out}`).toBe(`{screen.name} 0`)
		end
	end)

	it("keep the played cards apart in a window taller than wide", function()
		local hud = build(true)
		Hud.applyScale(hud, Vector2.new(507, 710), 326, -107)
		expect(hud.fanCards[2].Position.X.Offset).toBeGreaterThan(0)
		Hud.destroy(hud)
	end)

	it("are as before once the ring is gone", function()
		for _, hands in { true, false } do
			local hud, never = build(hands), build(hands)
			for _, screen in SCREENS do
				Hud.applyScale(hud, safeOf(screen), middleOf(screen).Y, 100)
				Hud.applyScale(hud, safeOf(screen), middleOf(screen).Y)
				Hud.applyScale(never, safeOf(screen), middleOf(screen).Y)
				expect(hud.pill.Visible).toBe(true)
				expect(hud.vitals.Size).toEqual(never.vitals.Size)
				for i, card in hud.fanCards do
					expect(card.Position).toEqual(never.fanCards[i].Position)
				end
			end
			Hud.destroy(hud)
			Hud.destroy(never)
		end
	end)
end)
