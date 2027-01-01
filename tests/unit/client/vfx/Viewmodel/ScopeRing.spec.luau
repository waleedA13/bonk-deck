--!strict
-- The sniper scope's ring, lid, cross and darkening (#312): how far each is at every moment of ScopeTiming, and that the
-- middle of the screen stays clear. How it looks can only be seen in Studio.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local ScopeRing = require(Client.vfx.Viewmodel.ScopeRing)
local ScopeTiming = require(Client.Weapons.ScopeTiming)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local FRAME = 1 / 60

-- A scope with aim held, `seconds` after the press.
local function aimed(seconds: number): ScopeTiming.Scope
	local scope = ScopeTiming.new()
	ScopeTiming.press(scope)
	for i = 1, math.round(seconds / FRAME) do
		ScopeTiming.step(scope, i * FRAME, FRAME, 0, 0, false)
	end
	return scope
end

local function at(amount: number): ScopeTiming.Scope
	local scope = ScopeTiming.new()
	scope.amount = amount
	return scope
end

local function look(scope: ScopeTiming.Scope, reducedMotion: boolean?): ScopeRing.Look
	return ScopeRing.look(scope, reducedMotion == true)
end

describe("ScopeRing.look", function()
	it("shows nothing while the gun still slides towards your eye", function()
		expect(look(at(0)).opacity).toBe(0)
		expect(look(at(0.5)).opacity).toBe(0)
		expect(look(at(0.75)).opacity).toBe(1)
	end)

	it("closes in from outside and never opens on the way", function()
		local last = math.huge
		for i = 50, 100 do
			local radius = look(at(i / 100)).radius
			expect(radius).toBeLessThanOrEqual(last)
			last = radius
		end
		expect(look(at(0.5)).radius).toBeGreaterThan(0.55) -- over the top and bottom of the screen
		expect(last).toBeCloseTo(0.45, 5)
	end)

	it("leaves more than eight tenths of the screen's height clear once it is closed", function()
		local closed = look(aimed(1))
		expect(2 * closed.radius * (1 - closed.lid)).toBeGreaterThan(0.8)
	end)

	it("gives a little as it closes, then holds still", function()
		local least = math.huge
		for i = 1, 60 do
			least = math.min(least, look(aimed(i * FRAME)).radius)
		end
		expect(least).toBeLessThan(0.445)
		expect(least).toBeGreaterThan(0.43)
		expect(look(aimed(0.4)).radius).toBeCloseTo(0.45, 5)
	end)

	it("jumps and blinks at a shot you stay zoomed in for, without the lid reaching the middle", function()
		local scope = aimed(1)
		local rest = look(scope)
		scope.blink = 1
		local shot = look(scope)
		expect(shot.radius).toBeGreaterThan(rest.radius)
		expect(shot.up).toBeGreaterThan(0)
		expect(rest.up).toBe(0)
		expect(shot.lid).toBeGreaterThan(rest.lid + 0.15)
		expect(shot.lid).toBeLessThan(0.4)
	end)

	it("covers the top quarter with the lid in a reload you stay zoomed in for, and a blink adds nothing", function()
		local scope = aimed(1)
		scope.lid = 1
		expect(look(scope).lid).toBeCloseTo(0.25, 5)
		scope.blink = 1
		expect(look(scope).lid).toBeCloseTo(0.25, 5)
	end)

	it("darkens the outside by 45% once the ring has been closed a while, and never without the ring", function()
		expect(look(aimed(0.2)).dark).toBe(0)
		expect(look(aimed(1)).dark).toBeCloseTo(0.45, 5)
		local opening = at(0.5)
		opening.dark = 0.45
		expect(look(opening).dark).toBe(0)
	end)

	it("fills the line with the reload, and keeps it full when none is running", function()
		local scope = aimed(1)
		expect(look(scope).line).toBe(1)
		scope.reload = 0.4
		expect(look(scope).line).toBeCloseTo(0.4, 5)
	end)

	it("is just there or gone under Reduced Motion, and still shows the reload", function()
		local scope = ScopeTiming.new()
		ScopeTiming.press(scope)
		for i = 1, 6 do
			ScopeTiming.step(scope, i * FRAME, FRAME, 1.1, 1.1, true)
			local now = look(scope, true)
			expect(now.radius).toBeCloseTo(0.45, 5)
			expect(now.opacity).toBe(1)
			expect(now.line).toBeLessThan(0.2)
		end
		ScopeTiming.release(scope)
		ScopeTiming.step(scope, 7 * FRAME, FRAME, 1.1, 1.1, true)
		expect(look(scope, true).opacity).toBe(0)
	end)
end)

describe("ScopeRing.crosses", function()
	it("leaves the cross to the phone's own crosshair on touch (#254), so there is never a second one", function()
		expect(ScopeRing.crosses(Enum.PreferredInput.KeyboardAndMouse)).toBe(true)
		expect(ScopeRing.crosses(Enum.PreferredInput.Gamepad)).toBe(true)
		expect(ScopeRing.crosses(Enum.PreferredInput.Touch)).toBe(false)
	end)
end)

describe("ScopeRing.draw", function()
	local HEIGHT = 720
	local PC, TOUCH = Enum.PreferredInput.KeyboardAndMouse, Enum.PreferredInput.Touch
	local view: ScopeRing.View

	beforeEach(function()
		view = ScopeRing.build()
	end)
	afterEach(function()
		view.gui:Destroy()
	end)

	local function draw(scope: ScopeTiming.Scope, input: Enum.PreferredInput?)
		ScopeRing.draw(view, scope, HEIGHT, false, input or PC)
	end

	-- What a gradient has at `along`, 0 to 1 of its way.
	local function value(sequence: NumberSequence, along: number): number
		local keys = sequence.Keypoints
		for i = 2, #keys do
			local a, b = keys[i - 1], keys[i]
			if along <= b.Time then
				return a.Value + (b.Value - a.Value) * (along - a.Time) / (b.Time - a.Time)
			end
		end
		return keys[#keys].Value
	end

	local function part(name: string): Frame
		return view.gui:FindFirstChild(name, true) :: Frame
	end

	local function gradient(name: string): UIGradient
		return part(name):FindFirstChildWhichIsA("UIGradient", true) :: UIGradient
	end

	it("covers the whole glass under the HUD, and takes no taps", function()
		expect(view.gui.ScreenInsets).toBe(Enum.ScreenInsets.None)
		expect(view.gui.DisplayOrder).toBeLessThan(2) -- a phone's weapon strip, the lowest part of the HUD
		expect(view.gui.ResetOnSpawn).toBe(false)
		for _, d in view.gui:GetDescendants() do
			if d:IsA("GuiObject") then
				expect(d.Active).toBe(false)
				expect(d.Interactable).toBe(false)
			end
		end
	end)

	it("is off until the ring shows, and off again when you let go", function()
		expect(view.gui.Enabled).toBe(false)
		draw(at(0.4))
		expect(view.gui.Enabled).toBe(false)
		local scope = aimed(1)
		draw(scope)
		expect(view.gui.Enabled).toBe(true)
		ScopeTiming.stop(scope)
		draw(scope)
		expect(view.gui.Enabled).toBe(false)
	end)

	it("makes nothing new per frame", function()
		local before = #view.gui:GetDescendants()
		for i = 1, 30 do
			draw(aimed(i * FRAME))
		end
		expect(#view.gui:GetDescendants()).toBe(before)
	end)

	it("darkens up to the ring's edge, out to the corners of the widest screen", function()
		for _, seconds in { 0.1, 0.15, 1 } do
			draw(aimed(seconds))
			local eye, shade = view.eye.Size.Y.Scale, view.shade.Size.Y.Scale
			expect(shade * ScopeRing.HOLE).toBeCloseTo(eye, 5)
			local across = math.sqrt((32 / 9) ^ 2 + 1) -- 32:9, corner to corner in screen heights
			expect(shade).toBeGreaterThan(across + 0.05)
			expect(view.shade.Position).toEqual(view.eye.Position)
		end
	end)

	it("keeps the ring round, whatever the screen's shape", function()
		draw(aimed(1))
		for _, frame in { view.eye, view.shade } do
			expect(frame.SizeConstraint).toBe(Enum.SizeConstraint.RelativeYY)
			expect(frame.Size.X).toEqual(frame.Size.Y)
		end
	end)

	it("darkens only outside the ring, and only once it has been closed a while", function()
		local hole = gradient("Shade")
		expect(hole.Type).toBe(Enum.GradientType.Radial)
		expect(value(hole.Transparency, 0)).toBe(1)
		expect(value(hole.Transparency, ScopeRing.HOLE - 0.002)).toBe(1)
		expect(value(hole.Transparency, ScopeRing.HOLE + 0.002)).toBe(0)
		expect(value(hole.Transparency, 1)).toBe(0)
		draw(aimed(0.15))
		expect(view.shade.BackgroundTransparency).toBe(1)
		draw(aimed(1))
		expect(view.shade.BackgroundTransparency).toBeCloseTo(0.55, 5)
	end)

	it("puts the lid's edge where the look says, with ink under it and nothing below", function()
		for _, name in { "Lid", "LidInk" } do
			expect(value(gradient(name).Transparency, 0.498)).toBe(0)
			expect(value(gradient(name).Transparency, 0.502)).toBe(1)
			expect(gradient(name).Rotation).toBe(90) -- from the top down
			expect(part(name).Rotation).toBeCloseTo(-math.deg(math.atan(0.16)), 3) -- the edge climbs to the right
		end
		local scope = aimed(1)
		for _, moment in { { 0, 0 }, { 0, 1 }, { 1, 0 } } do
			scope.lid, scope.blink = moment[1], moment[2]
			draw(scope)
			local blue, ink = view.lid.Offset.Y, view.lidInk.Offset.Y
			-- Straight down through the middle of a slanted edge is longer than square across it.
			local covered = 0.5 + (blue + ink) / 2 / math.cos(math.atan(0.16))
			expect(covered).toBeCloseTo(look(scope).lid, 5)
			expect((ink - blue) * view.eye.Size.Y.Scale * 360).toBeCloseTo(5, 3)
		end
	end)

	it("hops up on a blink, while the cross stays where the shots go", function()
		local scope = aimed(1)
		draw(scope)
		expect(view.eye.Position).toEqual(UDim2.fromScale(0.5, 0.5))
		scope.blink = 1
		draw(scope)
		expect(view.eye.Position.Y.Scale).toBeLessThan(0.49)
		expect(view.cross.Position).toEqual(UDim2.fromScale(0.5, 0.5))
	end)

	it("fades everything in with the ring", function()
		for _, amount in { 0.55, 1 } do
			local scope = at(amount)
			draw(scope)
			local clear, strokes = 1 - look(scope).opacity, 0
			for _, d in view.gui:GetDescendants() do
				if d:IsA("UIStroke") then
					strokes += 1
					expect(d.Transparency).toBeCloseTo(clear, 5)
				end
			end
			expect(strokes).toBe(10) -- six bands, four ticks
			for _, face in { part("Lid"), part("LidInk"), part("Tick"), part("Across"), part("Down") } do
				expect(face.BackgroundTransparency).toBeCloseTo(clear, 5)
			end
		end
	end)

	it("lays the ink, the blue and the line round the eye, in step with the screen's height", function()
		-- From the eye's edge outwards, in 360ths of the screen's height: on PC and gamepad, and on touch.
		local bands = {
			Rim = { -2, 44, -2, 28 },
			Ring = { 0.5, 41, 0.5, 26 },
			Under = { 28, 41, 18, 26 },
			Shine = { 13, 18, 9, 12 },
			Track = { 0, 5, 0, 5 },
			Line = { 1, 5, 1, 5 },
		}
		for _, input in { PC, TOUCH, Enum.PreferredInput.Gamepad } do -- one after the other: a hand can change over
			local first = if input == TOUCH then 3 else 1
			for _, height in { 360, 1080 } do
				ScopeRing.draw(view, aimed(1), height, false, input)
				for name, band in bands :: { [string]: { number } } do
					local from, to = band[first], band[first + 1]
					local round = part(name)
					local stroke = round:FindFirstChildOfClass("UIStroke") :: UIStroke
					expect(round.Size.X.Scale).toBe(1)
					expect(round.Size.X.Offset / 2).toBeCloseTo(math.round(2 * from * height / 360) / 2, 5)
					expect(stroke.Thickness).toBeCloseTo((to - from) * height / 360, 3)
				end
			end
		end
	end)

	it("shows more through the glass on a phone, and the ring still runs off the top and bottom", function()
		draw(aimed(1), PC)
		expect(view.eye.Size.Y.Scale / 2).toBeCloseTo(0.45, 5)
		draw(aimed(1), TOUCH)
		local radius = view.eye.Size.Y.Scale / 2
		expect(radius).toBeCloseTo(0.47, 5)
		expect(radius + 28 / 360).toBeGreaterThan(0.53)
		expect(view.shade.Size.Y.Scale * ScopeRing.HOLE).toBeCloseTo(2 * radius, 5) -- dark up to the wider glass
	end)

	it("puts the blue over its ink, and the line on top", function()
		local below = 0
		for _, name in { "LidInk", "Lid", "Rim", "Ring", "Under", "Shine", "Track", "Line" } do
			expect(part(name).ZIndex).toBeGreaterThan(below)
			below = part(name).ZIndex
		end
		expect(part("Lid").BackgroundColor3).never.toEqual(part("LidInk").BackgroundColor3)
		local function color(name: string): Color3
			return (part(name):FindFirstChildOfClass("UIStroke") :: UIStroke).Color
		end
		expect(color("Ring")).never.toEqual(color("Rim"))
		expect(color("Line")).never.toEqual(color("Track"))
		expect(color("Line"):ToHex():upper()).toBe("FF7EB6") -- the gun's own pink (hatimthegoat-ui, 2026-12-31)
	end)

	it("fills the screen's height with a thick tube, and leaves the sides of a phone free", function()
		draw(aimed(1))
		local outer = view.eye.Size.Y.Scale / 2 + 44 / 360
		expect(outer).toBeGreaterThan(0.55) -- off the top and bottom
		expect(outer).toBeLessThan(0.6) -- a 4:3 screen, the narrowest, is 0.67 to each side
	end)

	it("draws two thin lines through the middle, from ring to ring, that never hop", function()
		local scope = aimed(1)
		for _, blink in { 0, 1 } do
			for input, tube in { [PC] = 44, [TOUCH] = 28 } do
				scope.blink = blink
				draw(scope, input)
				local radius, hop = view.eye.Size.Y.Scale / 2, 0.5 - view.eye.Position.Y.Scale
				expect(view.hairs.Position).toEqual(UDim2.fromScale(0.5, 0.5))
				expect(view.hairs.SizeConstraint).toBe(Enum.SizeConstraint.RelativeYY)
				local reach = view.hairs.Size.Y.Scale / 2
				expect(reach).toBeGreaterThan(radius + hop) -- no gap to the ring
				expect(reach).toBeLessThan(radius - hop + tube / 360) -- and no end sticks out of it
			end
		end
		for _, name in { "Across", "Down" } do
			local line = part(name)
			expect(line.Position).toEqual(UDim2.fromScale(0.5, 0.5))
			local long, thin =
				math.max(line.Size.X.Scale, line.Size.Y.Scale), math.min(line.Size.X.Scale, line.Size.Y.Scale)
			expect(long).toBe(1)
			expect(thin * 360).toBeLessThan(1.6) -- a far target still shows round it
		end
		expect(view.hairs.ZIndex).toBeGreaterThan(view.shade.ZIndex)
		expect(view.eye.ZIndex).toBeGreaterThan(view.hairs.ZIndex) -- under the lid and the ring
		expect(view.cross.ZIndex).toBeGreaterThan(view.eye.ZIndex)
	end)

	it("shows its cross only where nothing else marks the middle", function()
		draw(aimed(1), TOUCH)
		expect(view.cross.Visible).toBe(false)
		draw(aimed(1), PC)
		expect(view.cross.Visible).toBe(true)
	end)

	it("draws the reload line from the top, clockwise", function()
		local line = view.line
		expect(line.Type).toBe(Enum.GradientType.Conical)
		expect(line.Rotation).toBe(-90)
		local scope = aimed(1)
		for _, share in { 0, 0.0005, 0.4, 0.9995, 1 } do
			scope.reload = share
			draw(scope)
			for i = 0, 100 do
				if math.abs(i / 100 - share) > 0.005 then
					expect(value(line.Transparency, i / 100)).toBe(if i / 100 < share then 0 else 1)
				end
			end
		end
	end)
end)
