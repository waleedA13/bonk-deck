--!strict
-- What an accepted shot meets (#4, #309). The server follows the whole line at once: walls by a cast, targets where the
-- shooter saw them (rewound), so no client ever claims a hit. The world cast and the target positions are passed in, so
-- these tests need no map and no players.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CombatConfig = require(ServerScriptService.Server.Combat.CombatConfig)
local ProjectileSim = require(ServerScriptService.Server.Combat.ProjectileSim)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local RANGE = 100

-- A shot from `origin` along `direction`, fired at t = 10, seeing targets `rewind` seconds in the past.
local function shotFrom(origin: Vector3, direction: Vector3, radius: number?, rewind: number?): ProjectileSim.Shot
	return {
		shotId = 1,
		attacker = 1,
		weaponId = "ChickenBlaster",
		origin = origin,
		direction = direction,
		radius = radius or 0.5,
		maxRange = RANGE,
		startedAt = 10,
		rewind = rewind or 0,
	}
end

-- From (0, 0, 0) along -Z.
local function shot(rewind: number?): ProjectileSim.Shot
	return shotFrom(Vector3.zero, Vector3.new(0, 0, -1), 0.5, rewind)
end

local function noWalls(_from: Vector3, _displacement: Vector3, _radius: number): (Vector3?, Vector3?)
	return nil, nil
end

-- A thin wall through `point`, facing `normal`, as CombatService's cast sees it from either side: the shot's centre stops
-- its radius short of the wall, and one that starts nearer than that meets the wall itself. `covers` says where the
-- wall is solid (nil: everywhere).
local function wallAt(
	point: Vector3,
	normal: Vector3,
	covers: ((at: Vector3, radius: number) -> boolean)?
): ProjectileSim.Raycast
	return function(from: Vector3, displacement: Vector3, radius: number): (Vector3?, Vector3?)
		local distance = (from - point):Dot(normal)
		local facing = if distance >= 0 then normal else -normal
		local gap = math.abs(distance)
		local closing = -displacement:Dot(facing)
		local travel = if gap >= radius then gap - radius else gap
		if closing <= 0 or travel > closing then
			return nil, nil
		end
		local at = from + displacement * (travel / closing)
		if covers and not covers(at, radius) then
			return nil, nil
		end
		return at, facing
	end
end

local TOWARDS = Vector3.new(0, 0, 1) -- facing a shooter who fires along -Z

-- A target standing still at `position`.
local function standing(id: number, position: Vector3): ProjectileSim.Target
	return {
		id = id,
		positionAt = function(_t: number): Vector3?
			return position
		end,
	}
end

-- Shots at a target at (0, 0, -30) from 30 studs away, `yaw` degrees round it, passing `beside` studs past its middle.
local TARGET = Vector3.new(0, 0, -30)
local function round(yaw: number, beside: number, radius: number): ProjectileSim.Shot
	local direction = CFrame.Angles(0, math.rad(yaw), 0).LookVector
	local side = Vector3.new(-direction.Z, 0, direction.X)
	return shotFrom(TARGET - direction * 30 + side * beside, direction, radius)
end

-- "Target" or "Wall" for every shot size, angle and offset, as one line of text with only the wrong ones in it.
local function wrong(raycast: ProjectileSim.Raycast, expected: string): string
	local list = {}
	for _, radius in { 0.5, 0.75 } do
		for _, yaw in { 0, 15, 30, 45, 60 } do
			for _, beside in { -0.5, 0, 0.5 } do
				local result = ProjectileSim.trace(round(yaw, beside, radius), raycast, { standing(2, TARGET) })
				if result.kind ~= expected then
					table.insert(list, `{result.kind} at radius {radius}, {yaw} deg, {beside} beside`)
				end
			end
		end
	end
	return table.concat(list, "; ")
end

describe("ProjectileSim.trace: a body and the wall next to it (#309)", function()
	it("hits a target with its back to a wall", function()
		for _, behind in { 0.5, 1 } do
			local wall = wallAt(TARGET - TOWARDS * behind, TOWARDS)
			expect(`{behind} behind: {wrong(wall, "Target")}`).toBe(`{behind} behind: `)
		end
	end)

	it("never hits through a thin wall the target is pressed against", function()
		for _, thick in { 0.2, 0.5, 1 } do
			local wall = wallAt(TARGET + TOWARDS * (0.5 + thick), TOWARDS)
			expect(`{thick} thick: {wrong(wall, "Wall")}`).toBe(`{thick} thick: `)
		end
	end)

	it("never hits through a thin wall the shooter is pressed against too", function()
		-- The muzzle is 0.05 short of the wall, so the shot ends on the wall's face, with the body right behind it.
		local wall = wallAt(Vector3.new(0, 0, -0.05), TOWARDS)
		local result = ProjectileSim.trace(shot(), wall, { standing(2, Vector3.new(0, 0, -0.75)) })
		expect(result.kind).toBe("Wall")
	end)

	it("never hits through a wall beside the shot, however far the hitbox sticks out of it", function()
		local beside = Vector3.new(-1.5, 0, -30) -- its middle 1.5 studs from the line, the wall at 0.7
		local open = ProjectileSim.trace(shot(), noWalls, { standing(2, beside) })
		expect(open.kind).toBe("Target")
		local wall = wallAt(Vector3.new(-0.7, 0, 0), Vector3.new(1, 0, 0))
		expect(ProjectileSim.trace(shot(), wall, { standing(2, beside) }).kind).toBe("Expired")
	end)

	it("hits past a corner when nothing stands between the line and the body's middle", function()
		-- The wall ends 0.6 left of the line, 0.6 in front of a body whose middle is still behind it.
		local corner = wallAt(Vector3.new(0, 0, -29.4), TOWARDS, function(at: Vector3, radius: number): boolean
			return at.X <= -0.6 + radius
		end)
		local result = ProjectileSim.trace(shot(), corner, { standing(2, Vector3.new(-1, 0, -30)) })
		expect(result.kind).toBe("Target")
	end)

	it("hits a target whose middle line goes into a step at its feet", function()
		-- The step's top is at y = -1.5; the body's middle line ends at y = -1.75.
		local step = wallAt(Vector3.new(0, 0, -28.5), TOWARDS, function(at: Vector3, radius: number): boolean
			return at.Y < -1.5 + radius
		end)
		for _, height in { 0, -0.9 } do
			local s = shotFrom(Vector3.new(0, height, 0), -TOWARDS)
			expect(`{height}: {ProjectileSim.trace(s, step, { standing(2, TARGET) }).kind}`).toBe(`{height}: Target`)
		end
	end)
end)

describe("ProjectileSim.trace", function()
	it("reports who it hit and where it first touched them", function()
		local result = ProjectileSim.trace(shot(), noWalls, { standing(2, Vector3.new(0, 0, -20)) })
		expect(result.kind).toBe("Target")
		expect(result.targetId).toBe(2)
		local reach = CombatConfig.HitboxRadius + 0.5
		expect((result.position - Vector3.new(0, 0, -20 + reach)).Magnitude < 1e-3).toBe(true)
	end)

	it("never hits the shooter", function()
		local result = ProjectileSim.trace(shot(), noWalls, { standing(1, Vector3.new(0, 0, -2)) })
		expect(result.kind).toBe("Expired")
	end)

	it("stops at a wall in front of the target and gives the wall's normal", function()
		local wall = wallAt(Vector3.new(0, 0, -10), TOWARDS)
		local result = ProjectileSim.trace(shot(), wall, { standing(2, Vector3.new(0, 0, -20)) })
		expect(result.kind).toBe("Wall")
		expect(result.targetId).toBe(nil)
		expect((result.position - Vector3.new(0, 0, -9.5)).Magnitude < 1e-3).toBe(true)
		expect(result.normal).toBe(TOWARDS)
	end)

	it("casts the whole line once, with the projectile's own radius", function()
		local casts = {}
		local function spy(from: Vector3, displacement: Vector3, radius: number): (Vector3?, Vector3?)
			table.insert(casts, `{from} {displacement} {radius}`)
			return nil, nil
		end
		ProjectileSim.trace(shot(), spy, {})
		expect(casts).toEqual({ `{Vector3.zero} {Vector3.new(0, 0, -RANGE)} 0.5` })
	end)

	it("hits the nearest target in the line, whatever order they come in", function()
		local near, far = standing(2, Vector3.new(0, 0, -20)), standing(3, Vector3.new(0, 0, -40))
		expect(ProjectileSim.trace(shot(), noWalls, { near, far }).targetId).toBe(2)
		expect(ProjectileSim.trace(shot(), noWalls, { far, near }).targetId).toBe(2)
	end)

	it("goes on past a body behind a wall to the next one", function()
		local wall = wallAt(Vector3.new(-0.7, 0, 0), Vector3.new(1, 0, 0))
		local hidden, open = standing(2, Vector3.new(-1.5, 0, -20)), standing(3, Vector3.new(0, 0, -40))
		expect(ProjectileSim.trace(shot(), wall, { hidden, open }).targetId).toBe(3)
	end)

	it("ends at its maximum range when it meets nothing", function()
		local reach = CombatConfig.HitboxRadius + 0.5
		local result = ProjectileSim.trace(shot(), noWalls, { standing(2, Vector3.new(0, 0, -RANGE - reach - 0.1)) })
		expect(result.kind).toBe("Expired")
		expect((result.position - Vector3.new(0, 0, -RANGE)).Magnitude < 1e-3).toBe(true)
	end)

	it("hits a target it starts inside of, where it starts", function()
		local result = ProjectileSim.trace(shot(), noWalls, { standing(2, Vector3.new(0, 0, 1)) })
		expect(result.kind).toBe("Target")
		expect(result.position).toBe(Vector3.zero)
	end)

	it("needs no lead on a runner, at any distance: they are looked up once, when the shooter saw them", function()
		for _, distance in { 30, 60, 95 } do
			local asked = {}
			local runner: ProjectileSim.Target = {
				id = 2,
				-- 16 studs a second across the line; on it at t = 9.85
				positionAt = function(t: number): Vector3?
					table.insert(asked, t)
					return Vector3.new((t - 9.85) * 16, 0, -distance)
				end,
			}
			-- On the shooter's screen the runner, drawn 0.15 s late, stood right under the crosshair.
			local result = ProjectileSim.trace(shot(0.15), noWalls, { runner })
			expect(`{distance}: {result.kind}`).toBe(`{distance}: Target`)
			expect(#asked).toBe(1)
			expect(asked[1]).toBeCloseTo(9.85, 6)
		end
	end)

	it("ignores a target with no history at that time", function()
		local unknown: ProjectileSim.Target = {
			id = 2,
			positionAt = function(_t: number): Vector3?
				return nil
			end,
		}
		expect(ProjectileSim.trace(shot(), noWalls, { unknown }).kind).toBe("Expired")
	end)
end)

-- #114: a head zone, a sphere HeadOffset above the root, judged in the same rewound pose as the body capsule. A shot
-- is a headshot when its centre passes through the zone while it crosses the target (the projectile's own radius
-- doesn't count, or a fat chicken would turn chest shots into headshots). Melon Head grows the zone up from the neck
-- by a scale kept with each pose; the body capsule never changes.
local HEAD = CombatConfig.HeadOffset
local HEAD_R = CombatConfig.HeadRadius

-- A target with a head standing still at `position`; `scaleAt` gives its head scale at a time (1 when nil).
-- `headOffset` is its head's height above the root (nil: the default body's).
local function headed(
	id: number,
	position: Vector3,
	scaleAt: ((t: number) -> number?)?,
	headOffset: number?
): ProjectileSim.Target
	return {
		id = id,
		headOffset = headOffset,
		positionAt = function(_t: number): Vector3?
			return position
		end,
		headScaleAt = scaleAt or function(_t: number): number?
			return 1
		end,
	}
end

local WeaponConfig = require(game:GetService("ReplicatedStorage").Shared.Weapons.WeaponConfig)

-- A shot from `origin` towards `aim`, fired at t = 10 (for shots rising or falling at a target).
local function aimed(origin: Vector3, aim: Vector3): ProjectileSim.Shot
	return shotFrom(origin, (aim - origin).Unit)
end

local function scale(s: number): (t: number) -> number
	return function(_t: number): number
		return s
	end
end

-- The shot flies along y = 0, so a root at y = -h puts the shot h studs above that root.
local function traceAt(height: number, target: (Vector3) -> ProjectileSim.Target, rewind: number?): ProjectileSim.Result
	return ProjectileSim.trace(shot(rewind), noWalls, { target(Vector3.new(0, -height, -20)) })
end

describe("ProjectileSim.trace: headshots (#114)", function()
	it("marks a hit whose centre goes through the head zone as a headshot", function()
		local result = traceAt(HEAD, function(p)
			return headed(2, p)
		end)
		assert(result.kind == "Target", "expected a hit")
		expect(result.headshot).toBe(true)
	end)

	it("doesn't mark a chest hit as a headshot", function()
		local result = traceAt(0, function(p)
			return headed(2, p)
		end)
		assert(result.kind == "Target", "expected a hit")
		expect(result.headshot).toBe(false)
	end)

	it("doesn't count a fat projectile whose edge only grazes the head", function()
		-- The centre passes 0.25 studs outside the head zone, closer than the 0.5-stud projectile radius.
		local result = traceAt(HEAD + HEAD_R + 0.25, function(p)
			return headed(2, p)
		end)
		assert(result.kind == "Target", "expected a body hit")
		expect(result.headshot).toBe(false)
	end)

	it("never gives a headshot on a target with no head", function()
		local result = traceAt(HEAD, function(p)
			return standing(2, p)
		end)
		assert(result.kind == "Target", "expected a hit")
		expect(result.headshot).toBe(false)
	end)

	it("Melon Head: a shot above a normal head but inside the 2x zone is a headshot", function()
		local above = HEAD + 1.5 * HEAD_R -- outside the normal zone (radius 1), inside the 2x one grown from the neck
		local normal = traceAt(above, function(p)
			return headed(2, p, scale(1))
		end)
		assert(normal.kind == "Target", "expected a body hit on a normal head")
		expect(normal.headshot).toBe(false)

		local melon = traceAt(above, function(p)
			return headed(2, p, scale(2))
		end)
		assert(melon.kind == "Target", "expected a hit on a melon head")
		expect(melon.headshot).toBe(true)
	end)

	it("Melon Head doesn't make the body capsule any bigger", function()
		local reach = CombatConfig.HitboxRadius + 0.5
		local beside = headed(2, Vector3.new(reach + 0.1, 0, -20), scale(2))
		expect(ProjectileSim.trace(shot(), noWalls, { beside }).kind).toBe("Expired")
	end)

	it("doesn't count a shot rising through the collarbone into the head (it went through the chest first)", function()
		-- Rises at about 31 degrees to a point just under the head zone; its line passes inside the head radius.
		local root = Vector3.new(0, 0, -20)
		local collarbone = root + Vector3.new(0, HEAD - HEAD_R - 0.05, 0)
		local s = aimed(collarbone + Vector3.new(0, -12, 20), collarbone)
		local result = ProjectileSim.trace(s, noWalls, { headed(2, root) })
		assert(result.kind == "Target", "expected a hit")
		expect(result.headshot).toBe(false)
	end)

	it("counts a shot rising steeply (35 degrees) straight at the head as a headshot", function()
		-- A target jumping just above the shooter: the line clears the chest, which is only about a stud deep.
		local root = Vector3.new(0, 0, -20)
		local head = root + Vector3.new(0, HEAD, 0)
		local s = aimed(head + Vector3.new(0, -20 * math.tan(math.rad(35)), 20), head)
		local result = ProjectileSim.trace(s, noWalls, { headed(2, root) })
		assert(result.kind == "Target", "expected a hit")
		expect(result.headshot).toBe(true)
	end)

	it("doesn't give a headshot through a bar in front of the face, with the chest in the open", function()
		-- Rises at 35 degrees straight at the head. The bar, 0.7 in front of it, starts 1.1 above the root: the fat shot
		-- stops on it just after it met the body.
		local root = Vector3.new(0, 0, -20)
		local head = root + Vector3.new(0, HEAD, 0)
		local bar = wallAt(root + TOWARDS * 0.7, TOWARDS, function(at: Vector3, radius: number): boolean
			return at.Y >= 1.1 - radius
		end)
		local s = aimed(head + Vector3.new(0, -20 * math.tan(math.rad(35)), 20), head)
		local result = ProjectileSim.trace(s, bar, { headed(2, root) })
		assert(result.kind == "Target", "expected the body hit under the bar")
		expect(result.headshot).toBe(false)
	end)

	it("counts a shot falling through the head into the chest as a headshot", function()
		local root = Vector3.new(0, 0, -20)
		local head = root + Vector3.new(0, HEAD, 0)
		local s = aimed(head + Vector3.new(0, 12, 20), head)
		local result = ProjectileSim.trace(s, noWalls, { headed(2, root) })
		assert(result.kind == "Target", "expected a hit")
		expect(result.headshot).toBe(true)
	end)

	it("gives no headshot when the target's head is gone by the time of the hit (headScaleAt says nil)", function()
		local result = traceAt(HEAD, function(p)
			return headed(2, p, function(_t: number): number?
				return nil
			end)
		end)
		assert(result.kind == "Target", "expected a hit")
		expect(result.headshot).toBe(false)
	end)

	it("keeps the biggest Melon Head inside every weapon's body reach, so the head never adds reach", function()
		-- The sim only checks the head of a target the body capsule already met. If a #26 retune breaks this,
		-- the head needs its own reach test again.
		local maxScale = CombatConfig.MaxHeadScale
		local radius = HEAD_R * maxScale
		local centre = HEAD + HEAD_R * (maxScale - 1)
		local overTop = math.max(0, centre - CombatConfig.HitboxAxisTop)
		for id, weapon in WeaponConfig.Weapons do
			local reach = CombatConfig.HitboxRadius + weapon.projectileRadius
			expect(`{id}: {overTop + radius <= reach}`).toBe(`{id}: true`)
		end
	end)

	it("uses the head size from when the shooter saw the target, not when the shot is judged", function()
		local function endsAt995(t: number): number -- Melon Head ends at t = 9.95; the shot is fired at t = 10
			return if t < 9.95 then 2 else 1
		end
		local above = HEAD + 1.5 * HEAD_R
		local function target(p: Vector3): ProjectileSim.Target
			return headed(2, p, endsAt995)
		end

		local seenDuring = traceAt(above, target, 0.1) -- the shooter saw the target at t = 9.9
		assert(seenDuring.kind == "Target", "expected a hit")
		expect(seenDuring.headshot).toBe(true)

		local seenAfter = traceAt(above, target, 0)
		assert(seenAfter.kind == "Target", "expected a hit")
		expect(seenAfter.headshot).toBe(false)
	end)
end)

-- #307: the head zone sits at each body's own head height; its size is the same for all. Heights are studs above the
-- root, measured in Studio on ReplicatedStorage.Skins and the bots' body (2026-12-25): the Head part's bottom, centre
-- and top, and the middle of the UpperTorso.
local BODIES: { [string]: { bottom: number, centre: number, top: number, chest: number } } = {
	SirYapsalot = { bottom = 0.33, centre = 1.04, top = 1.74, chest = -0.70 },
	Iris = { bottom = 0.32, centre = 1.03, top = 1.73, chest = -0.70 },
	Rook = { bottom = 0.32, centre = 1.05, top = 1.77, chest = -0.70 },
	Gilt = { bottom = 0.32, centre = 0.93, top = 1.55, chest = -0.70 },
	Forge = { bottom = 0.32, centre = 0.94, top = 1.56, chest = -0.70 },
	LilRizzler = { bottom = 0.19, centre = 0.92, top = 1.64, chest = -0.19 },
	CapyBaraBa = { bottom = -0.02, centre = 0.75, top = 1.52, chest = -0.18 },
	BlockyRook = { bottom = 1.51, centre = 2.11, top = 2.71, chest = 0.20 }, -- #274, not in the game yet
	Bot = { bottom = 1.09, centre = 1.67, top = 2.25, chest = 0.20 },
}

describe("ProjectileSim.trace: a head zone at each body's own height (#307)", function()
	local function headshotAt(height: number, headOffset: number?, s: number?): string
		local result = traceAt(height, function(p)
			return headed(2, p, scale(s or 1), headOffset)
		end)
		return if result.kind == "Target" then tostring(result.headshot) else "miss"
	end

	it("gives a headshot at the middle of every body's head, and none at the middle of its chest", function()
		for name, body in BODIES do
			expect(`{name} head {headshotAt(body.centre, body.centre)}`).toBe(`{name} head true`)
			expect(`{name} chest {headshotAt(body.chest, body.centre)}`).toBe(`{name} chest false`)
		end
	end)

	it("gives no headshot through the air over a body's head", function()
		for name, body in BODIES do
			expect(`{name} {headshotAt(body.top + 0.05, body.centre)}`).toBe(`{name} false`)
		end
	end)

	it("keeps the zone the same size at every height", function()
		for name, body in BODIES do
			local edges = {}
			for _, off in { -HEAD_R - 0.02, -HEAD_R + 0.02, HEAD_R - 0.02, HEAD_R + 0.02 } do
				table.insert(edges, headshotAt(body.centre + off, body.centre))
			end
			expect(`{name} {table.concat(edges, " ")}`).toBe(`{name} false true true false`)
		end
	end)

	it("puts the neck under the lower head: a shot rising through a skin's collarbone is a body shot", function()
		local root = Vector3.new(0, 0, -20)
		local collarbone = root + Vector3.new(0, BODIES.CapyBaraBa.centre - HEAD_R - 0.05, 0)
		local s = aimed(collarbone + Vector3.new(0, -12, 20), collarbone)
		local target = headed(2, root, nil, BODIES.CapyBaraBa.centre)
		local result = ProjectileSim.trace(s, noWalls, { target })
		assert(result.kind == "Target", "expected a hit")
		expect(result.headshot).toBe(false)
	end)

	it("counts a steep shot (35 degrees) straight at a low head: the torso ends at that head's own neck", function()
		local root = Vector3.new(0, 0, -20)
		local head = root + Vector3.new(0, BODIES.CapyBaraBa.centre, 0)
		local s = aimed(head + Vector3.new(0, -20 * math.tan(math.rad(35)), 20), head)
		local target = headed(2, root, nil, BODIES.CapyBaraBa.centre)
		local result = ProjectileSim.trace(s, noWalls, { target })
		assert(result.kind == "Target", "expected a hit")
		expect(result.headshot).toBe(true)
	end)

	it("Melon Head grows a low head up from its own neck", function()
		local low = BODIES.CapyBaraBa.centre
		expect(headshotAt(low + 1.5 * HEAD_R, low, 1)).toBe("false")
		expect(headshotAt(low + 1.5 * HEAD_R, low, 2)).toBe("true")
		expect(headshotAt(low - HEAD_R - 0.05, low, 2)).toBe("false") -- the neck stays where it was
	end)
end)

describe("ProjectileSim.headOffset (#307)", function()
	it("is the measured height of the skin's head", function()
		expect(ProjectileSim.headOffset(0.75)).toBe(0.75)
		expect(ProjectileSim.headOffset(2.11)).toBe(2.11)
	end)

	it("is the default body's when the head can't be measured", function()
		expect(ProjectileSim.headOffset(nil)).toBe(CombatConfig.HeadOffset)
		expect(ProjectileSim.headOffset(0 / 0)).toBe(CombatConfig.HeadOffset)
		expect(ProjectileSim.headOffset(math.huge)).toBe(CombatConfig.HeadOffset)
	end)

	it("keeps the zone inside the body capsule, above the root's centre", function()
		expect(ProjectileSim.headOffset(-3)).toBe(CombatConfig.MinHeadOffset)
		expect(ProjectileSim.headOffset(9)).toBe(CombatConfig.MaxHeadOffset)
		expect(CombatConfig.MinHeadOffset - CombatConfig.HeadRadius).toBeGreaterThanOrEqual(0)
		expect(CombatConfig.MaxHeadOffset + CombatConfig.HeadRadius).toBeLessThanOrEqual(
			CombatConfig.HitboxAxisTop + CombatConfig.HitboxRadius
		)
	end)
end)

return nil
