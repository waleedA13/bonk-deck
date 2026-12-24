--!strict
-- Storm wall and off-screen warning math (#7): pure, so the wall and the arrow only draw what these return.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local HudModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.HudModel)
local StormMath = require(StarterPlayer.StarterPlayerScripts.Client.vfx.StormMath)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

describe("StormMath.valid", function()
	it("accepts a finite centre and a positive finite radius only", function()
		expect(StormMath.valid(Vector3.zero, 50)).toBe(true)
		expect(StormMath.valid(Vector3.zero, 0)).toBe(false)
		expect(StormMath.valid(Vector3.zero, -1)).toBe(false)
		expect(StormMath.valid(Vector3.zero, 0 / 0)).toBe(false)
		expect(StormMath.valid(Vector3.new(0 / 0, 0, 0), 10)).toBe(false)
		expect(StormMath.valid(Vector3.zero, math.huge)).toBe(false)
	end)
end)

describe("StormMath.warns", function()
	local inside, outside = Vector3.new(5, 0, 0), Vector3.new(50, 0, 0)

	it("warns only while your own body stands outside the circle", function()
		expect(StormMath.warns(Vector3.zero, 10, outside, false)).toBe(true)
		expect(StormMath.warns(Vector3.zero, 10, inside, false)).toBe(false)
	end)

	it("stays quiet while you watch someone else, wherever your knocked out body lies (#19)", function()
		expect(StormMath.warns(Vector3.zero, 10, outside, true)).toBe(false)
	end)
end)

describe("StormMath.segments", function()
	it("rings the circle with panels at the radius, standing on the centre's height", function()
		local centre = Vector3.new(10, 2, -5)
		local panels = StormMath.segments(centre, 40, 16, StormMath.WALL_HEIGHT)
		expect(#panels).toBe(16)
		for _, panel in panels do
			local p = panel.cframe.Position
			expect(math.abs((flat(p) - flat(centre)).Magnitude - 40) < 0.01).toBe(true)
			expect(math.abs(p.Y - (centre.Y + StormMath.WALL_HEIGHT / 2)) < 0.01).toBe(true)
			expect(panel.size.Y).toBe(StormMath.WALL_HEIGHT)
			-- each panel faces the centre (its look vector points in or out along the radius)
			local radial = (flat(p) - flat(centre)).Unit
			expect(math.abs(panel.cframe.LookVector:Dot(radial)) > 0.999).toBe(true)
		end
	end)

	it("makes panels wide enough to close the ring with no gaps", function()
		local radius, count = 60, 24
		local panels = StormMath.segments(Vector3.zero, radius, count, StormMath.WALL_HEIGHT)
		local chord = 2 * radius * math.sin(math.pi / count)
		expect(panels[1].size.X >= chord).toBe(true)
	end)

	it("stands at least 1.5x player height (style sheet: hazards and the storm wall)", function()
		expect(StormMath.WALL_HEIGHT >= 1.5 * 5).toBe(true)
	end)
end)

describe("StormMath.outside", function()
	it("checks the flat distance from the centre, ignoring height", function()
		local centre = Vector3.new(0, 0, 0)
		expect(StormMath.outside(centre, 10, Vector3.new(5, 50, 0))).toBe(false)
		expect(StormMath.outside(centre, 10, Vector3.new(10.5, 0, 0))).toBe(true)
	end)
end)

describe("StormMath.approach", function()
	it("moves toward the target and snaps when close", function()
		local r = StormMath.approach(100, 50, 0.1)
		expect(r < 100 and r > 50).toBe(true)
		expect(StormMath.approach(50.01, 50, 0.016)).toBe(50)
	end)

	it("never overshoots, even after a long frame", function()
		expect(StormMath.approach(100, 50, 10)).toBe(50)
	end)
end)

describe("StormMath.edgeArrow", function()
	local viewport = Vector2.new(1000, 600)

	it("hides the arrow when the point is on screen and in front", function()
		local _, _, onScreen = StormMath.edgeArrow(Vector3.new(500, 300, 10), viewport, 40)
		expect(onScreen).toBe(true)
	end)

	it("pins an off-screen point to the screen edge, pointing toward it", function()
		local pos, angle, onScreen = StormMath.edgeArrow(Vector3.new(2000, 300, 10), viewport, 40)
		expect(onScreen).toBe(false)
		expect(math.abs(pos.X - (1000 - 40)) < 0.01).toBe(true)
		expect(math.abs(pos.Y - 300) < 0.01).toBe(true)
		expect(math.abs(angle) < 0.01).toBe(true) -- 0 degrees = pointing right
	end)

	it("mirrors a point behind the camera, so the arrow points the right way", function()
		-- Behind the camera and projected to the right: the real point is to the left.
		local pos, angle, onScreen = StormMath.edgeArrow(Vector3.new(700, 300, -10), viewport, 40)
		expect(onScreen).toBe(false)
		expect(math.abs(pos.X - 40) < 0.01).toBe(true)
		expect(math.abs(math.abs(angle) - 180) < 0.01).toBe(true)
	end)

	it("keeps the arrow inside the margin on every edge", function()
		for _, point in { Vector3.new(500, -900, 5), Vector3.new(-50, 2000, 5), Vector3.new(500, 300, -1) } do
			local pos = StormMath.edgeArrow(point, viewport, 40)
			expect(pos.X >= 40 - 0.01 and pos.X <= 960 + 0.01).toBe(true)
			expect(pos.Y >= 40 - 0.01 and pos.Y <= 560 + 0.01).toBe(true)
		end
	end)
end)

-- A camera on a `screen` whose `safe` area (inside the notch and system bars) starts at `corner`. Like the engine, it
-- draws on the whole screen, while ViewportSize and WorldToViewportPoint count from the safe area's corner.
local function cameraOn(screen: Vector2, safe: Vector2, corner: Vector2, yaw: number, pitch: number?): any
	local cframe = CFrame.new(0, 4.5, 0)
		* CFrame.Angles(0, math.rad(yaw), 0)
		* CFrame.Angles(math.rad(pitch or 0), 0, 0)
	local focal = screen.Y / 2 / math.tan(math.rad(70 / 2))
	return {
		CFrame = cframe,
		ViewportSize = safe,
		WorldToViewportPoint = function(_self, world: Vector3): Vector3
			local p = cframe:PointToObjectSpace(world)
			local at = screen / 2 + Vector2.new(p.X, -p.Y) * (focal / -p.Z) - corner
			return Vector3.new(at.X, at.Y, -p.Z)
		end,
	}
end

describe("StormMath.screenArrow", function()
	-- The safe zone is 60 studs ahead of yaw 0 and 1.5 studs under the camera. `screen`, `safe` and `corner` were read in
	-- Studio's device emulator. The points are worked out by hand: from the middle of the whole screen (where the camera
	-- looks) toward the safe zone, until 56 px inside the safe area.
	local SAFE_ZONE = Vector3.new(0, 3, -60)
	local SCREENS = {
		{
			name = "a PC window",
			screen = Vector2.new(1041, 679),
			safe = Vector2.new(1041, 679),
			corner = Vector2.zero,
			left = Vector2.new(56, 362.7),
			right = Vector2.new(985, 362.7),
			behind = Vector2.new(718.4, 623),
		},
		{
			name = "a Galaxy A06",
			screen = Vector2.new(799, 359),
			safe = Vector2.new(705, 338),
			corner = Vector2.new(47, 0),
			left = Vector2.new(103, 194.3),
			right = Vector2.new(696, 194.3),
			behind = Vector2.new(471.1, 282),
		},
		{
			name = "an iPhone 17 Pro",
			screen = Vector2.new(874, 401),
			safe = Vector2.new(750, 381),
			corner = Vector2.new(62, 20),
			left = Vector2.new(118, 216.4),
			right = Vector2.new(756, 216.4),
			behind = Vector2.new(537.9, 345),
		},
	}

	for _, s in SCREENS do
		local function arrow(yaw: number): (Vector2, number, boolean)
			return StormMath.screenArrow(cameraOn(s.screen, s.safe, s.corner, yaw), SAFE_ZONE, s.screen, 56)
		end

		for _, case in
			{
				-- Behind and 30 degrees to a side: 1.5 down for every 30 across, so 2.9 degrees below level.
				{ side = "left", yaw = -150, at = s.left, angle = 177.1 },
				{ side = "right", yaw = 150, at = s.right, angle = 2.9 },
				-- 1 degree off straight behind: 1.5 down for every 1.05 across, so at the bottom edge.
				{ side = "bottom", yaw = 179, at = s.behind, angle = 55.1 },
			}
		do
			it(`points from the {case.side} edge of the safe area on {s.name}`, function()
				local at, angle, onScreen = arrow(case.yaw)
				expect(onScreen).toBe(false)
				expect((at - case.at).Magnitude).toBeLessThan(0.2)
				expect(math.abs(angle - case.angle)).toBeLessThan(0.1)
			end)
		end

		it(`needs no arrow when the safe zone is in view on {s.name}`, function()
			local _, _, onScreen = arrow(10)
			expect(onScreen).toBe(true)
		end)
	end
end)

describe("StormMath.screenArrow with HUD parts to stay clear of", function()
	local SAFE_ZONE = Vector3.new(0, 3, -60)
	-- `hud` is the HUD's own safe area (it also leaves out the top bar), read in Studio's device emulator. `strip` is
	-- the top of the weapon strip there, read off the running game.
	local SCREENS = {
		{
			name = "a PC window",
			touch = false,
			screen = Vector2.new(1041, 679),
			safe = Vector2.new(1041, 679),
			corner = Vector2.zero,
			hud = Rect.new(0, 58, 1041, 679),
			strip = 592.75,
			behind = Vector2.new(673.7, 558.8),
		},
		{
			name = "an iPhone 7",
			touch = true,
			screen = Vector2.new(666, 374),
			safe = Vector2.new(666, 374),
			corner = Vector2.zero,
			hud = Rect.new(0, 58, 666, 374),
			strip = 299,
			behind = Vector2.new(387.5, 265),
		},
		{
			name = "a Galaxy A06",
			touch = true,
			screen = Vector2.new(799, 359),
			safe = Vector2.new(705, 338),
			corner = Vector2.new(47, 0),
			hud = Rect.new(47, 58, 752, 338),
			strip = 263,
			behind = Vector2.new(434.1, 229),
		},
		{
			name = "an iPhone 17 Pro",
			touch = true,
			screen = Vector2.new(874, 401),
			safe = Vector2.new(750, 381),
			corner = Vector2.new(62, 20),
			hud = Rect.new(62, 78, 812, 401),
			strip = 326,
			behind = Vector2.new(500.9, 292),
		},
	}
	local BARS = { ["the HUD's"] = HudModel.Sizes.Vitals, ["a wide"] = Vector2.new(300, 42) }

	-- Where Hud.setTouch puts a bar of that design size: under the owned cards on touch, else bottom left.
	local function barOn(s: any, size: Vector2): Rect
		local scale = HudModel.scale(Vector2.new(s.hud.Width, s.hud.Height))
		local m = HudModel.Sizes.Margin
		local top = if s.touch
			then s.hud.Min.Y + (2 * m + HudModel.Sizes.Fan.Y) * scale
			else s.hud.Max.Y - (m + size.Y) * scale
		local corner = Vector2.new(s.hud.Min.X + m * scale, top)
		return Rect.new(corner, corner + size * scale)
	end

	for _, s in SCREENS do
		local function arrow(room: any, yaw: number, pitch: number?): (Vector2, number, boolean)
			local camera = cameraOn(s.screen, s.safe, s.corner, yaw, pitch)
			return StormMath.screenArrow(camera, SAFE_ZONE, s.screen, 56, room)
		end

		it(`sits just above the weapon strip when the safe zone is behind you on {s.name}`, function()
			local at, angle = arrow(HudModel.arrowRoom(s.hud, barOn(s, BARS["the HUD's"]), 92), 179)
			expect((at - s.behind).Magnitude).toBeLessThan(0.2)
			expect(math.abs(angle - 55.1)).toBeLessThan(0.1)
		end)

		for barName, size: Vector2 in pairs(BARS) do
			it(`never touches the weapon strip or {barName} health bar on {s.name}, wherever you look`, function()
				local bar = barOn(s, size)
				local room = HudModel.arrowRoom(s.hud, bar, 92)
				-- The worst of every direction, checked once: an expect per direction takes minutes.
				local shown, wrongWhen, turned = 0, 0, 0
				local fromBar, lowest, highest = math.huge, -math.huge, math.huge
				local left, right = math.huge, -math.huge
				for pitch = -60, 60, 5 do
					for yaw = 0, 357, 3 do
						local at, angle, onScreen = arrow(room, yaw, pitch)
						local _, trueAngle, inView = arrow(nil, yaw, pitch)
						if onScreen ~= inView then
							wrongWhen += 1
						end
						if not onScreen then
							shown += 1
							local nearest = Vector2.new(
								math.clamp(at.X, bar.Min.X, bar.Max.X),
								math.clamp(at.Y, bar.Min.Y, bar.Max.Y)
							)
							fromBar = math.min(fromBar, (at - nearest).Magnitude)
							lowest, highest = math.max(lowest, at.Y), math.min(highest, at.Y)
							left, right = math.min(left, at.X), math.max(right, at.X)
							turned = math.max(turned, math.abs(angle - trueAngle))
						end
					end
				end
				expect(wrongWhen).toBe(0) -- the HUD never decides whether an arrow is needed
				expect(turned).toBeLessThan(0.01) -- it still points at the safe zone
				expect(fromBar).toBeGreaterThanOrEqual(StormMath.ARROW_REACH - 0.01)
				expect(lowest + StormMath.ARROW_REACH).toBeLessThanOrEqual(s.strip + 0.01)
				expect(highest).toBeGreaterThanOrEqual(s.corner.Y + 55.9)
				expect(left).toBeGreaterThanOrEqual(s.corner.X + 55.9)
				expect(right).toBeLessThanOrEqual(s.corner.X + s.safe.X - 55.9)
				expect(shown).toBeGreaterThan(1000)
			end)
		end
	end

	it("goes just under the health bar where it would cover it", function()
		-- An iPhone 7, the safe zone to the left and you look 6 degrees up: the plain arrow is on the bar's left end.
		local s = SCREENS[2]
		local bar = barOn(s, BARS["a wide"])
		local camera = cameraOn(s.screen, s.safe, s.corner, -150, 6)
		local plain = StormMath.screenArrow(camera, SAFE_ZONE, s.screen, 56)
		expect(plain.Y > bar.Min.Y and plain.Y < bar.Max.Y).toBe(true)
		local at = StormMath.screenArrow(camera, SAFE_ZONE, s.screen, 56, HudModel.arrowRoom(s.hud, bar, 92))
		expect((at - Vector2.new(56, bar.Max.Y + StormMath.ARROW_REACH)).Magnitude).toBeLessThan(0.01)
	end)
end)
