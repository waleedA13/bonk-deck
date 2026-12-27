--!strict
-- What a shot looks like from the gun to where it landed (#311): the food, its streak, the landing, the pool.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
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

	it("starts your own shot at the drawn gun's muzzle, every weapon", function()
		local muzzle = ORIGIN + Vector3.new(0, -1, 1)
		for _, weaponId in { "StarterPistol", "ChickenBlaster", "NoodleSniper" } do
			ShotVisuals.reset()
			shoot("None", weaponId, 60, muzzle)
			expect(near(drawn("Food")[1].Position, muzzle)).toBe(true)
		end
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

	it("never tumbles in your face when the shot hit you", function()
		shoot("Player", nil, 60)
		local camera = Workspace.CurrentCamera :: Camera
		camera.CFrame = CFrame.lookAt(ORIGIN + FORWARD * 61, ORIGIN)
		ShotVisuals.update(ShotLook.FLIGHT)
		ShotVisuals.update(ShotLook.FADE)
		expect(#drawn("Food")).toBe(0)
	end)

	it("clears everything within 0.6 s", function()
		for _, hit: ShotLook.Hit in { "Player", "Wall", "None" } :: { ShotLook.Hit } do
			shoot(hit)
		end
		for _ = 1, 20 do
			ShotVisuals.update(0.03)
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
		shoot("None") -- the stand-in, made before the model came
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
		ShotVisuals.reset()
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
end)
