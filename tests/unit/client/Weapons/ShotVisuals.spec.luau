--!strict
-- What a shot looks like from the gun to where it landed (#311): the food, its streak, the landing, the pool.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Types = require(ReplicatedStorage.Shared.Types)
local client = StarterPlayer.StarterPlayerScripts.Client
local CombatFx = require(client.vfx.CombatFx)
local ShotLook = require(client.vfx.ShotLook)
local ShotVisuals = require(client.Weapons.ShotVisuals)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local ORIGIN = Vector3.new(0, 500, 0)
local FORWARD = Vector3.xAxis

local cameraHome: CFrame? = nil

-- The food or streak parts of the shots on screen now (free ones wait far above the map).
local function drawn(name: string): { BasePart }
	local parts = {}
	local folder = Workspace:FindFirstChild("ShotVisuals")
	for _, part in if folder then folder:GetChildren() else {} do
		if part:IsA("BasePart") and part.Name == name and part.Position.Y < 5000 then
			table.insert(parts, part)
		end
	end
	return parts
end

local function shoot(hit: ShotLook.Hit?, weaponId: string?, studs: number?, muzzle: Vector3?)
	ShotVisuals.spawn({
		origin = ORIGIN,
		muzzle = muzzle,
		endPosition = ORIGIN + FORWARD * (studs or 60),
		weaponId = weaponId or "ChickenBlaster",
		hit = hit,
		normal = if hit == "Wall" then -FORWARD else nil,
	})
	ShotVisuals.update(0) -- the frame it is first seen in
end

local function look(from: Vector3, to: Vector3): Camera
	local camera = Workspace.CurrentCamera :: Camera
	camera.CFrame = CFrame.lookAt(from, to)
	return camera
end

-- The food's back end.
local function tail(): Vector3
	local food = drawn("Food")[1]
	return (food.CFrame * CFrame.new(0, 0, food.Size.Z / 2)).Position
end

local function nose(): Vector3
	local food = drawn("Food")[1]
	return (food.CFrame * CFrame.new(0, 0, -food.Size.Z / 2)).Position
end

local function near(a: Vector3, b: Vector3): boolean
	return (a - b).Magnitude < 1e-2
end

describe("ShotVisuals", function()
	beforeEach(function()
		if Workspace.CurrentCamera == nil then
			local new = Instance.new("Camera")
			new.Parent = Workspace
			local world: any = Workspace
			world.CurrentCamera = new
		end
		local camera = Workspace.CurrentCamera :: Camera
		cameraHome = camera.CFrame
		camera.CFrame = CFrame.lookAt(ORIGIN + Vector3.new(30, 0, 40), ORIGIN + Vector3.new(30, 0, 0)) -- from the side
	end)

	afterEach(function()
		ShotVisuals.reset()
		CombatFx.reset()
		if cameraHome then
			(Workspace.CurrentCamera :: Camera).CFrame = cameraHome
		end
	end)

	it("flies one food nose first, with its streak behind it", function()
		shoot("Player")
		ShotVisuals.update(ShotLook.FLIGHT / 2)
		local foods, streaks = drawn("Food"), drawn("Streak")
		expect(#foods).toBe(1)
		expect(#streaks).toBe(1)
		expect(foods[1].CFrame.LookVector:Dot(FORWARD) > 0.999).toBe(true)
		expect(near(foods[1].Position, ORIGIN + FORWARD * 30)).toBe(true)
		local back = (streaks[1]:FindFirstChild("Back") :: Attachment).WorldPosition
		expect(back.X < foods[1].Position.X and back.X >= ORIGIN.X - 1e-2).toBe(true)
	end)

	it("reaches the end the server gave in 0.1 s, near or far", function()
		for _, studs in { 5, 200 } do
			ShotVisuals.reset()
			shoot("None", nil, studs)
			ShotVisuals.update(ShotLook.FLIGHT)
			expect(near(drawn("Streak")[1].Position, ORIGIN + FORWARD * studs)).toBe(true)
		end
	end)

	it("stops with its nose at what it hit, not halfway through it", function()
		for _, hit: ShotLook.Hit in { "Player", "Wall", "None" } :: { ShotLook.Hit } do
			ShotVisuals.reset()
			shoot(hit)
			ShotVisuals.update(ShotLook.FLIGHT * 0.99)
			expect(nose().X <= ORIGIN.X + 60 + 1e-2).toBe(true)
			ShotVisuals.update(ShotLook.FLIGHT * 0.01)
			expect(near(nose(), ORIGIN + FORWARD * 60)).toBe(true)
		end
	end)

	it("ends another player's shot on the surface it hit, not where the middle of the projectile stopped", function()
		local surface = ORIGIN + FORWARD * 60
		local slanted = Vector3.new(-1, 1, 0).Unit
		for _, radius in { 0.5, 0.75 } do
			for _, normal in { -FORWARD, slanted, false } :: { any } do -- false: a player, who has no normal
				ShotVisuals.reset()
				ShotVisuals.spawn({
					origin = ORIGIN,
					endPosition = surface + (normal or -FORWARD) * radius, -- as the server sends it
					radius = radius,
					weaponId = "ChickenBlaster",
					hit = if normal then "Wall" else "Player",
					normal = normal or nil,
				})
				ShotVisuals.update(0)
				ShotVisuals.update(ShotLook.FLIGHT)
				expect(near(nose(), surface)).toBe(true)
			end
		end
	end)

	it("keeps the streak joined to the food until it is gone", function()
		shoot("Player")
		for _, dt in { 0, 0.5 * ShotLook.FLIGHT, 0.45 * ShotLook.FLIGHT, 0.05 * ShotLook.FLIGHT, 0.02, 0.02 } do
			ShotVisuals.update(dt)
			local streak = drawn("Streak")[1]
			local front = (streak:FindFirstChild("Front") :: Attachment).WorldPosition
			expect(front.X >= tail().X - 1e-2 and front.X <= nose().X + 1e-2).toBe(true)
		end
		ShotVisuals.update(0.02)
		expect(#drawn("Streak")).toBe(0)
		expect(#drawn("Food")).toBe(1)
	end)

	it("starts your own shot at the drawn gun's muzzle, every weapon", function()
		local muzzle = ORIGIN + Vector3.new(0, -1, 1)
		for _, weaponId in { "StarterPistol", "ChickenBlaster", "NoodleSniper" } do
			ShotVisuals.reset()
			shoot("None", weaponId, 60, muzzle)
			expect(near(tail(), muzzle)).toBe(true) -- all of it: half of a long one would stick out behind the gun
		end
	end)

	it("shows its start on the first frame, however long that frame took", function()
		ShotVisuals.spawn({ origin = ORIGIN, endPosition = ORIGIN + FORWARD * 60, weaponId = "ChickenBlaster" })
		ShotVisuals.update(ShotLook.FLIGHT / 2)
		expect(near(tail(), ORIGIN)).toBe(true)
		ShotVisuals.update(ShotLook.FLIGHT / 2)
		expect(near(drawn("Food")[1].Position, ORIGIN + FORWARD * 30)).toBe(true)
	end)

	it("keeps a shot from your own eyes off the crosshair: through the scope, or watching a player", function()
		local camera = look(ORIGIN - FORWARD * 2, ORIGIN)
		shoot("Player", "NoodleSniper")
		local at = camera.CFrame:PointToObjectSpace(drawn("Food")[1].Position)
		expect(at.X > 0.3 and at.Y < -0.3 and at.Z < 0).toBe(true)
	end)

	it("still draws a shot from right in front of you out of the shooter's gun", function()
		look(ORIGIN + FORWARD * 2, ORIGIN)
		shoot("Player")
		expect(near(drawn("Streak")[1].Position, ORIGIN)).toBe(true)
	end)

	it("draws a shot from right behind you out of the shooter's gun, not out of yours", function()
		look(ORIGIN + FORWARD * 2.5, ORIGIN + FORWARD * 60)
		shoot("None")
		expect(near(drawn("Streak")[1].Position, ORIGIN)).toBe(true)
	end)

	it("draws the streak solid from its first frame", function()
		shoot("None")
		for _, beam in drawn("Streak")[1]:GetChildren() do
			if beam:IsA("Beam") then
				for _, point in beam.Transparency.Keypoints do
					expect(point.Value).toBe(0)
				end
			end
		end
	end)

	it("draws nothing backwards when a wall is nearer than your gun is long", function()
		local eye = ORIGIN - FORWARD * 2
		look(eye, ORIGIN)
		ShotVisuals.spawn({ origin = ORIGIN, muzzle = eye + Vector3.new(1.2, -0.4, 0.5), endPosition = eye + FORWARD })
		expect(#drawn("Food") + #drawn("Streak")).toBe(0)
	end)

	it("never fills the view of the player it flies at", function()
		local camera = look(ORIGIN + FORWARD * 61.8, ORIGIN)
		for _, weaponId in { "StarterPistol", "ChickenBlaster", "NoodleSniper" } do
			ShotVisuals.reset()
			ShotVisuals.spawn({
				origin = ORIGIN,
				endPosition = ORIGIN + FORWARD * 60,
				weaponId = weaponId,
				hit = "Player",
				boosted = weaponId == "NoodleSniper",
			})
			for _ = 1, 12 do
				ShotVisuals.update(0.01)
				for _, food in drawn("Food") do
					local depth = -camera.CFrame:PointToObjectSpace(food.Position).Z - food.Size.Z / 2
					expect(depth > 0).toBe(true)
					local share = food.Size.Y / (2 * depth * math.tan(math.rad(camera.FieldOfView / 2)))
					expect(share < 0.2).toBe(true)
				end
			end
		end
	end)

	it("draws no food behind the camera, where a long one would reach past it", function()
		look(ORIGIN + FORWARD * 30, ORIGIN)
		shoot("Player")
		ShotVisuals.update(ShotLook.FLIGHT * 0.6)
		expect(#drawn("Food")).toBe(0)
	end)

	it("bounces at its own size, not at the size that made it show from afar", function()
		look(ORIGIN + Vector3.new(60, 0, 100), ORIGIN + Vector3.new(60, 0, 0))
		shoot("Player")
		ShotVisuals.update(ShotLook.FLIGHT)
		ShotVisuals.update(0.2)
		expect(drawn("Food")[1].Size.Y < 1.5).toBe(true)
	end)

	it("springs back longer than its own shape with every gun, also far off where a dart is drawn fat", function()
		for _, weaponId in { "StarterPistol", "ChickenBlaster", "NoodleSniper" } do
			ShotVisuals.reset()
			shoot("Player", weaponId)
			ShotVisuals.update(ShotLook.FLIGHT)
			local longest = 0
			for _ = 1, 15 do
				ShotVisuals.update(0.01)
				longest = math.max(longest, drawn("Food")[1].Size.Z)
			end
			expect(longest / drawn("Food")[1].Size.Z > 1.05).toBe(true) -- it has its own shape again by then
		end
	end)

	it("never sinks into a floor", function()
		ShotVisuals.spawn({
			origin = ORIGIN + Vector3.new(0, 10, 0),
			endPosition = ORIGIN + FORWARD * 30,
			weaponId = "ChickenBlaster",
			hit = "Wall",
			normal = Vector3.yAxis,
		})
		ShotVisuals.update(0)
		ShotVisuals.update(ShotLook.FLIGHT)
		ShotVisuals.update(0.3)
		expect(drawn("Food")[1].Position.Y >= ORIGIN.Y).toBe(true)
	end)

	it("bounces off a player and drops off a wall", function()
		shoot("Player")
		shoot("Wall")
		ShotVisuals.update(ShotLook.FLIGHT)
		ShotVisuals.update(0.3)
		local heights = {}
		for _, food in drawn("Food") do
			table.insert(heights, food.Position.Y - ORIGIN.Y)
		end
		table.sort(heights)
		expect(#heights).toBe(2)
		expect(heights[1] < -0.5).toBe(true)
		expect(heights[2] > 0.5).toBe(true)
	end)

	it("puffs once where it hit a wall, and nowhere else", function()
		shoot("Player")
		shoot("None")
		ShotVisuals.update(ShotLook.FLIGHT)
		expect(CombatFx.lastRig("Wall")).toBeNil()
		shoot("Wall")
		ShotVisuals.update(ShotLook.FLIGHT)
		local rig = CombatFx.lastRig("Wall") :: any
		expect((rig.part.Position - (ORIGIN + FORWARD * 60)).Magnitude < 1).toBe(true)
		local started = rig.startedAt
		ShotVisuals.update(0.05)
		expect((CombatFx.lastRig("Wall") :: any).startedAt).toBe(started)
	end)

	it("puffs no bigger than a sixth of the view, also with your nose at the wall", function()
		local camera = Workspace.CurrentCamera :: Camera
		local function share(studs: number): number
			look(ORIGIN + FORWARD * (60 - studs), ORIGIN + FORWARD * 60)
			shoot("Wall")
			ShotVisuals.update(ShotLook.FLIGHT)
			local widest = 0
			for _, point in (CombatFx.lastRig("Wall") :: any).emitters.Puff.Size.Keypoints do
				widest = math.max(widest, 2 * point.Value) -- a particle's Size is half its width
			end
			return widest / (2 * studs * math.tan(math.rad(camera.FieldOfView / 2)))
		end
		expect(share(3.5) < 1 / 6).toBe(true)
		expect(share(12) < 1 / 6).toBe(true)
		expect(share(35) > 0.04).toBe(true) -- full size again: the next one is not left small
	end)

	it("never tumbles in your face when the shot hit you", function()
		shoot("Player", nil, 60)
		local camera = Workspace.CurrentCamera :: Camera
		camera.CFrame = CFrame.lookAt(ORIGIN + FORWARD * 61, ORIGIN)
		ShotVisuals.update(ShotLook.FLIGHT)
		expect(#drawn("Food")).toBe(0)
		expect(#drawn("Streak")).toBe(1) -- it says who shot you
	end)

	it("clears everything within 0.6 s, also at 30 frames a second", function()
		for _, hit: ShotLook.Hit in { "Player", "Wall", "None" } :: { ShotLook.Hit } do
			ShotVisuals.spawn({ origin = ORIGIN, endPosition = ORIGIN + FORWARD * 60, hit = hit })
		end
		for _ = 1, 18 do
			ShotVisuals.update(1 / 30)
		end
		expect(#drawn("Food") + #drawn("Streak")).toBe(0)
	end)

	it("draws at most 24 shots, dropping the oldest", function()
		for i = 1, 30 do
			shoot("None", nil, i)
		end
		ShotVisuals.update(ShotLook.FLIGHT)
		local streaks = drawn("Streak")
		expect(#streaks).toBe(24)
		for _, streak in streaks do
			expect(streak.Position.X > 6.5).toBe(true)
		end
	end)

	it("reuses its parts: a second volley makes no new ones", function()
		local function parts(): number
			return #(Workspace:FindFirstChild("ShotVisuals") :: Instance):GetDescendants()
		end
		for _ = 1, 5 do
			shoot("Player")
		end
		local first = parts()
		ShotVisuals.update(1)
		for _ = 1, 5 do
			shoot("Wall")
		end
		expect(parts()).toBe(first)
	end)

	it("draws the boosted last noodle 1.5 times as big", function()
		local function thick(boosted: boolean): number
			ShotVisuals.reset()
			ShotVisuals.spawn({
				origin = ORIGIN,
				endPosition = ORIGIN + FORWARD * 60,
				weaponId = "NoodleSniper",
				hit = "None",
				boosted = boosted,
			})
			ShotVisuals.update(0)
			ShotVisuals.update(ShotLook.FLIGHT / 2)
			return drawn("Food")[1].Size.Y
		end
		expect(thick(true) / thick(false)).toBeCloseTo(1.5, 2)
	end)

	it("blocks nothing: no collisions, queries or shadows", function()
		shoot("Player")
		for _, part in { drawn("Food")[1], drawn("Streak")[1] } do
			expect(part.Anchored).toBe(true)
			expect(part.CanCollide or part.CanQuery or part.CanTouch or part.CastShadow).toBe(false)
		end
	end)

	it("uses the real model once it is in ReplicatedStorage.Weapons", function()
		shoot("None", "NoodleSniper") -- the stand-in, made before the model came
		ShotVisuals.update(1) -- and free again
		local existing = ReplicatedStorage:FindFirstChild("Weapons")
		local weapons = existing or Instance.new("Folder")
		weapons.Name = "Weapons"
		local model = Instance.new("Model")
		model.Name = "ProjectileNoodle"
		local mesh = Instance.new("Part")
		mesh.Name = "Mesh"
		mesh:SetAttribute("Real", true)
		mesh.Parent = model
		model.Parent = weapons
		weapons.Parent = ReplicatedStorage
		shoot("None", "NoodleSniper")
		expect(drawn("Food")[1]:GetAttribute("Real")).toBe(true)
		model:Destroy()
		if not existing then
			weapons:Destroy()
		end
	end)

	it("draws nothing for a shot that ended where it started", function()
		ShotVisuals.spawn({ origin = ORIGIN, endPosition = ORIGIN })
		expect(#drawn("Food")).toBe(0)
	end)

	-- #206, Bouncy Bullets: along +X to TURN, then along -Z to END (and with two turns, on along +X to LAST).
	describe("a shot that turns off walls", function()
		local AWAY = -Vector3.zAxis
		local TURN = ORIGIN + FORWARD * 60
		local END = TURN + AWAY * 40
		local LAST = END + FORWARD * 30
		local RADIUS = 0.5
		local FIRST: Types.ShotBounce = {
			position = TURN,
			direction = AWAY,
			mark = TURN + Vector3.new(1, 0, 1).Unit * RADIUS,
			normal = Vector3.new(-1, 0, -1).Unit,
		}
		local SECOND: Types.ShotBounce = {
			position = END,
			direction = FORWARD,
			mark = END + Vector3.new(-1, 0, -1).Unit * RADIUS,
			normal = Vector3.new(1, 0, 1).Unit,
		}

		local function bounced(changes: { [string]: any }?): ShotVisuals.Spawn
			local shot: any = {
				origin = ORIGIN,
				endPosition = END,
				weaponId = "ChickenBlaster",
				hit = "None",
				bounces = { FIRST },
			}
			for key, value in changes or {} :: { [string]: any } do
				shot[key] = value
			end
			return shot
		end

		-- How far `point` is from the line between `a` and `b`.
		local function off(point: Vector3, a: Vector3, b: Vector3): number
			local along = math.clamp((point - a):Dot((b - a).Unit), 0, (b - a).Magnitude)
			return (point - a - (b - a).Unit * along).Magnitude
		end

		it("follows the server's path round every corner, food and streak", function()
			ShotVisuals.spawn(bounced({ endPosition = LAST, radius = RADIUS, bounces = { FIRST, SECOND } }))
			ShotVisuals.update(0)
			local legs = { { ORIGIN, TURN }, { TURN, END }, { END, LAST } }
			local visited = {}
			local function check(point: Vector3)
				local best, leg = math.huge, 0
				for i, ends in legs do
					local far = off(point, ends[1], ends[2])
					if far < best then
						best, leg = far, i
					end
				end
				expect(best < 1e-2).toBe(true)
				visited[leg] = true
			end
			for _ = 1, 24 do
				for _, food in drawn("Food") do
					check(food.Position)
				end
				for _, streak in drawn("Streak") do
					check((streak:FindFirstChild("Front") :: Attachment).WorldPosition)
					check((streak:FindFirstChild("Back") :: Attachment).WorldPosition)
				end
				ShotVisuals.update(0.01)
			end
			expect(visited).toEqual({ true, true, true })
		end)

		it("gives each stretch the time of a straight shot, so the turn can be seen", function()
			ShotVisuals.spawn(bounced({ hit = "Player" }))
			ShotVisuals.update(0)
			ShotVisuals.update(ShotLook.FLIGHT * 0.99)
			expect((nose() - TURN).Magnitude < 1).toBe(true)
			ShotVisuals.update(ShotLook.FLIGHT * 0.51)
			expect(near(drawn("Food")[1].Position, TURN + AWAY * 20)).toBe(true)
			ShotVisuals.update(ShotLook.FLIGHT * 0.5)
			expect(near(nose(), END)).toBe(true)
		end)

		it("shows every stretch on a slow device, for a frame at least", function()
			ShotVisuals.spawn(bounced({ endPosition = LAST, bounces = { FIRST, SECOND } }))
			ShotVisuals.update(0)
			for _, ends in { { TURN, END }, { END, LAST } } do
				ShotVisuals.update(0.5)
				local foods = drawn("Food")
				expect(#foods).toBe(1)
				expect(off(foods[1].Position, ends[1], ends[2]) < 1e-2).toBe(true)
			end
			ShotVisuals.update(1)
			expect(#drawn("Food") + #drawn("Streak")).toBe(0)
		end)

		it("leaves no food behind at the wall it turned off", function()
			ShotVisuals.spawn(bounced())
			ShotVisuals.update(0)
			ShotVisuals.update(ShotLook.FLIGHT)
			for _ = 1, 5 do
				ShotVisuals.update(0.01)
				expect(#drawn("Food")).toBe(1)
			end
		end)

		it("puffs where it touched each wall it turned off, and at a wall it ends on", function()
			local wall = LAST + FORWARD * RADIUS
			ShotVisuals.spawn(bounced({
				endPosition = LAST,
				bounces = { FIRST, SECOND },
				hit = "Wall",
				normal = -FORWARD,
				radius = RADIUS,
			}))
			ShotVisuals.update(0)
			local seen = {}
			for _, mark in { FIRST.mark, SECOND.mark, wall } do
				ShotVisuals.update(ShotLook.FLIGHT)
				local rig = CombatFx.lastRig("Wall") :: any
				expect(seen[rig]).toBeNil()
				seen[rig] = true
				expect((rig.part.Position - mark).Magnitude < 0.35).toBe(true)
			end
		end)

		it("puffs once at a wall it turned off, and not at a player it ends on", function()
			ShotVisuals.spawn(bounced({ hit = "Player" }))
			ShotVisuals.update(0)
			expect(CombatFx.lastRig("Wall")).toBeNil()
			ShotVisuals.update(ShotLook.FLIGHT)
			local rig = CombatFx.lastRig("Wall") :: any
			expect((rig.part.Position - FIRST.mark).Magnitude < 0.35).toBe(true)
			local started = rig.startedAt
			ShotVisuals.update(ShotLook.FLIGHT)
			expect((CombatFx.lastRig("Wall") :: any).startedAt).toBe(started)
			expect((CombatFx.lastRig("Wall") :: any).part).toBe(rig.part)
		end)

		it("ends on the surface it hit after the turn", function()
			ShotVisuals.spawn(bounced({ endPosition = END - AWAY * RADIUS, radius = RADIUS, hit = "Player" }))
			ShotVisuals.update(0)
			ShotVisuals.update(ShotLook.FLIGHT)
			ShotVisuals.update(ShotLook.FLIGHT)
			expect(near(nose(), END)).toBe(true)
		end)

		it("flies on from a wall that touches the muzzle", function()
			ShotVisuals.spawn(bounced({ origin = TURN }))
			expect(#drawn("Food")).toBe(1)
			expect(near(tail(), TURN)).toBe(true)
			local rig = CombatFx.lastRig("Wall") :: any
			expect(rig ~= nil and (rig.part.Position - FIRST.mark).Magnitude < 0.35).toBe(true)
		end)

		it("is not taken for your own shot when it turns off the wall next to you", function()
			look(TURN - AWAY * 2, END)
			ShotVisuals.spawn(bounced())
			ShotVisuals.update(0)
			ShotVisuals.update(ShotLook.FLIGHT)
			local foods = drawn("Food")
			expect(#foods).toBe(1)
			expect(off(foods[1].Position, TURN, END) < 1e-2).toBe(true)
		end)

		it("still draws at most 24 shots at once", function()
			for _ = 1, 30 do
				ShotVisuals.spawn(bounced())
			end
			ShotVisuals.update(0)
			ShotVisuals.update(ShotLook.FLIGHT)
			expect(#drawn("Streak") <= 24).toBe(true)
			expect(#drawn("Food")).toBe(24)
			ShotVisuals.update(1)
			ShotVisuals.update(1)
			expect(#drawn("Food") + #drawn("Streak")).toBe(0)
		end)

		-- Yours: its first stretch is drawn as you fire, and the server says where it turned one round trip later.
		describe("your own", function()
			local MUZZLE = ORIGIN + Vector3.new(0, -1, 1)

			local function fire(changes: { [string]: any }?)
				local shot: any = {
					id = 7,
					origin = ORIGIN,
					muzzle = MUZZLE,
					endPosition = TURN,
					weaponId = "ChickenBlaster",
					hit = "Wall",
					normal = FIRST.normal,
				}
				for key, value in changes or {} :: { [string]: any } do
					shot[key] = value
				end
				ShotVisuals.spawn(shot)
				ShotVisuals.update(0)
			end

			it("flies on from the wall when the server's answer comes after it landed", function()
				fire()
				ShotVisuals.update(ShotLook.FLIGHT)
				ShotVisuals.update(0.07)
				expect(#drawn("Food")).toBe(1) -- on the wall, dropping
				ShotVisuals.turned(bounced({ id = 7 }))
				ShotVisuals.update(0)
				expect(#drawn("Food")).toBe(1) -- the same one: none is left on the wall
				expect(near(tail(), TURN)).toBe(true)
				ShotVisuals.update(ShotLook.FLIGHT / 2)
				expect(near(drawn("Food")[1].Position, TURN + AWAY * 20)).toBe(true)
			end)

			it("reaches the wall first when the answer comes sooner", function()
				fire()
				ShotVisuals.update(ShotLook.FLIGHT / 2)
				ShotVisuals.turned(bounced({ id = 7 }))
				expect(#drawn("Food")).toBe(1)
				expect(off(drawn("Food")[1].Position, MUZZLE, TURN) < 1e-2).toBe(true)
				ShotVisuals.update(ShotLook.FLIGHT / 2)
				ShotVisuals.update(ShotLook.FLIGHT / 2)
				expect(#drawn("Food")).toBe(1)
				expect(near(drawn("Food")[1].Position, TURN + AWAY * 20)).toBe(true)
			end)

			it("puffs at its first wall once, not again when the answer comes", function()
				fire()
				ShotVisuals.update(ShotLook.FLIGHT)
				local rig = CombatFx.lastRig("Wall") :: any
				local started = rig.startedAt
				ShotVisuals.turned(bounced({ id = 7 }))
				ShotVisuals.update(0)
				ShotVisuals.update(ShotLook.FLIGHT)
				expect(CombatFx.lastRig("Wall")).toBe(rig)
				expect(rig.startedAt).toBe(started)
			end)

			-- Your own screen follows a thin line and the server the whole projectile, so they can differ at an edge.
			for _, case in
				{
					{ name = "a player far behind that wall", hit = "Player", to = ORIGIN + FORWARD * 100 },
					{ name = "nothing", hit = "None", to = ORIGIN + FORWARD * 100 },
					{ name = "the same wall 3 studs further on", hit = "Wall", to = ORIGIN + FORWARD * 63 },
				}
			do
				it(`turns where the server says when you saw it reach {case.name}`, function()
					fire({ hit = case.hit, endPosition = case.to })
					ShotVisuals.update(ShotLook.FLIGHT / 2)
					ShotVisuals.turned(bounced({ id = 7 }))
					ShotVisuals.update(ShotLook.FLIGHT * 0.49)
					expect(off(nose(), MUZZLE, TURN) < 1e-2).toBe(true)
					ShotVisuals.update(ShotLook.FLIGHT * 0.51)
					local rig = CombatFx.lastRig("Wall") :: any
					expect(rig ~= nil and (rig.part.Position - FIRST.mark).Magnitude < 0.35).toBe(true)
					expect(#drawn("Food")).toBe(1)
					expect(near(drawn("Food")[1].Position, TURN + AWAY * 20)).toBe(true)
				end)
			end

			for _, hit in { "Player", "None" } do
				it(`puffs at the wall when the answer comes after you saw it end on "{hit}"`, function()
					fire({ hit = hit, endPosition = ORIGIN + FORWARD * 100 })
					ShotVisuals.update(ShotLook.FLIGHT)
					ShotVisuals.update(0.05)
					expect(CombatFx.lastRig("Wall")).toBeNil()
					ShotVisuals.turned(bounced({ id = 7 }))
					local rig = CombatFx.lastRig("Wall") :: any
					expect(rig ~= nil and (rig.part.Position - FIRST.mark).Magnitude < 0.35).toBe(true)
					ShotVisuals.update(0)
					expect(#drawn("Food")).toBe(1)
				end)
			end

			it("flies on when its first stretch was too short to draw", function()
				look(ORIGIN, ORIGIN + FORWARD * 60)
				fire({ endPosition = ORIGIN + FORWARD * 0.5, muzzle = ORIGIN + FORWARD * 1.2 })
				expect(#drawn("Food")).toBe(0)
				ShotVisuals.turned(bounced({ id = 7 }))
				expect(#drawn("Food")).toBe(1)
			end)

			it("turns twice when the server says so", function()
				fire()
				ShotVisuals.update(ShotLook.FLIGHT / 2)
				ShotVisuals.turned(bounced({ id = 7, endPosition = LAST, bounces = { FIRST, SECOND } }))
				ShotVisuals.update(ShotLook.FLIGHT / 2)
				for _, middle in { TURN:Lerp(END, 0.5), END:Lerp(LAST, 0.5) } do
					ShotVisuals.update(ShotLook.FLIGHT / 2)
					expect(#drawn("Food")).toBe(1)
					expect(near(drawn("Food")[1].Position, middle)).toBe(true)
					ShotVisuals.update(ShotLook.FLIGHT / 2)
				end
			end)

			it("leaves your other shots alone", function()
				fire()
				ShotVisuals.update(ShotLook.FLIGHT)
				ShotVisuals.update(0.07)
				ShotVisuals.turned(bounced({ id = 6 })) -- an older one, long gone
				ShotVisuals.update(0)
				expect(#drawn("Food")).toBe(2)
			end)

			for _, early in { true, false } do
				local when = if early then "when the answer comes sooner" else "when it comes late"
				it(`never fattens it past one stud after the turn either, so the target shows, {when}`, function()
					look(ORIGIN, ORIGIN + FORWARD * 60)
					local answer = bounced({
						id = 7,
						weaponId = "StarterPistol",
						endPosition = TURN + FORWARD * 90,
					})
					if early then
						fire({ weaponId = "StarterPistol" })
						ShotVisuals.turned(answer)
						ShotVisuals.update(ShotLook.FLIGHT)
					else
						ShotVisuals.turned(answer)
						ShotVisuals.update(0)
					end
					ShotVisuals.update(ShotLook.FLIGHT * 0.9)
					expect(drawn("Food")[1].Size.Y <= ShotLook.OWN_LEAST + 1e-3).toBe(true)
				end)
			end

			it("draws nothing for a shot that flew straight: you saw all of it", function()
				ShotVisuals.turned(bounced({ id = 7, bounces = false }))
				ShotVisuals.turned(bounced({ id = 7, bounces = {} }))
				expect(#drawn("Food") + #drawn("Streak")).toBe(0)
			end)
		end)
	end)
end)
