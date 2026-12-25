--!strict
-- Food launcher drawing (#157): the ring is the server's ring, it fills on the server's times, and nothing is left
-- running or on screen after the splat. Looks, particles and sound are checked in Studio.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local CollectionService = game:GetService("CollectionService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect
local beforeEach, afterEach = JestGlobals.beforeEach, JestGlobals.afterEach

local Config = require(ReplicatedStorage.Shared.Config)
local Sfx = require(StarterPlayer.StarterPlayerScripts.Client.sfx.Sfx)
local LauncherFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.LauncherFx)
local LauncherFxModel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.LauncherFxModel)
local LauncherGoo = require(StarterPlayer.StarterPlayerScripts.Client.vfx.LauncherGoo)
local LauncherGooModel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.LauncherGooModel)

-- A launch stepped on at server time `at` (100 unless given).
local function launch(at: number?): any
	local start = at or 100
	return {
		launcherId = "SpecLauncher",
		origin = Vector3.new(0, 6, 0),
		landing = Vector3.new(0, 0, 40),
		radius = Config.FoodLauncher.HitRadius,
		steppedAt = start,
		firesAt = start + 1,
		landsAt = start + 2.5,
		readyAt = start + 13,
	}
end

local function roundState(phase: any): any
	return { phase = phase, round = 1, endsAt = 0 }
end

local PAINTED = Color3.new(1, 1, 1) -- the art's parts are white: a tint would show through their picture

-- Puts stand-ins for the art's meshes in ReplicatedStorage.Weapons, runs `body`, then takes them out again.
local function withMeshes(sizes: { [string]: Vector3 }, body: () -> ())
	local weapons = ReplicatedStorage:FindFirstChild("Weapons")
	local made: { Instance } = {}
	if weapons == nil then
		local folder = Instance.new("Folder")
		folder.Name = "Weapons"
		folder.Parent = ReplicatedStorage
		table.insert(made, folder)
		weapons = folder
	end
	for name, size in sizes do
		local model = Instance.new("Model")
		model.Name = name
		local mesh = Instance.new("Part")
		mesh.Name = "Mesh"
		mesh.Size = size
		mesh.Color = PAINTED
		mesh.Parent = model
		model.Parent = weapons
		table.insert(made, model)
	end
	local ok, problem = pcall(function(): any
		body()
		return nil
	end)
	for _, instance in made do
		instance:Destroy()
	end
	if not ok then
		error(problem, 0)
	end
end

local SHAPES = {
	[LauncherGoo.SHEET_PREFAB] = Vector3.new(8.4, 9.4, 4.8),
	[LauncherGoo.PUDDLE_PREFAB] = Vector3.new(13.8, 0.3, 13.8),
	[LauncherGoo.DROP_PREFAB] = Vector3.one,
}

local function shown(parts: { BasePart }): number
	local count = 0
	for _, part in parts do
		count += if part.Transparency < 1 then 1 else 0
	end
	return count
end

describe("LauncherFx", function()
	local camera = Workspace.CurrentCamera
	local cameraWas = if camera then camera.CFrame else CFrame.identity

	beforeEach(function()
		if camera then
			camera.CFrame = CFrame.new(0, 10, 0) -- by the launcher, 40 studs from the landing
		end
	end)

	afterEach(function()
		LauncherFx.stop()
		if camera then
			camera.CFrame = cameraWas
		end
	end)

	it("ignores a payload that isn't a launch, and one whose splat is already over", function()
		expect(LauncherFx.onFired({ launcherId = "x" }, 100)).toBe(false)
		expect(LauncherFx.onFired(launch(), 200)).toBe(false)
		expect(Workspace:FindFirstChild(LauncherFx.FOLDER_NAME)).toBeNil()
	end)

	it("draws the ring at the server's radius on the landing, empty at first", function()
		expect(LauncherFx.onFired(launch(), 100)).toBe(true)
		local rig = LauncherFx.rigOf("SpecLauncher") :: any
		expect(rig.ring.Size.Y).toBeCloseTo(Config.FoodLauncher.HitRadius * 2, 5)
		expect(rig.ring.Size.Z).toBeCloseTo(Config.FoodLauncher.HitRadius * 2, 5)
		expect(rig.ring.Position.X).toBeCloseTo(0, 5)
		expect(rig.ring.Position.Z).toBeCloseTo(40, 5)
		expect(rig.ring.CFrame.RightVector.Y).toBeCloseTo(1, 5) -- the picture lies flat, facing up
		expect(rig.ring:FindFirstChildOfClass("SurfaceGui").Face).toBe(Enum.NormalId.Right)
		expect(rig.hole.Size.X.Scale).toBeCloseTo(1 - LauncherFx.EDGE, 5)
		expect(rig.jelly.Parent).toBeNil() -- not in the air yet
	end)

	it("fills the ring and flies the jelly with its shadow on the server's times", function()
		LauncherFx.onFired(launch(), 100)
		local rig = LauncherFx.rigOf("SpecLauncher") :: any
		LauncherFx.step(101.75) -- half way through the flight, 0.7 of the way to the landing
		expect(rig.hole.Size.X.Scale).toBeCloseTo((1 - LauncherFx.EDGE) * 0.3, 5)
		expect(rig.jelly.Parent).never.toBeNil()
		expect(rig.jelly.Position.Z).toBeCloseTo(20, 4)
		local base = rig.jelly.Position.Y - rig.jelly.Size.Y / 2
		expect(base).toBeCloseTo(3 + Config.FoodLauncher.ArcApexStuds, 4)
		expect(rig.shadow.Size.X.Scale).toBeCloseTo(LauncherFxModel.shadow(0.7), 5)
	end)

	it(
		"keeps the warning see-through and over tables, with a solid rim and closing line, also after a splat",
		function()
			for _, at in { 100, 200 } do
				local payload = launch(at)
				LauncherFx.onFired(payload, at)
				local rig = LauncherFx.rigOf("SpecLauncher") :: any
				local surface = rig.ring:FindFirstChildOfClass("SurfaceGui")
				expect(rig.ring.Parent).never.toBeNil()
				expect(rig.goo.folder.Parent).toBeNil()
				expect(surface.AlwaysOnTop).toBe(true)
				expect(surface.Fill.BackgroundTransparency).toBeCloseTo(LauncherFx.FILL_TRANSPARENCY, 5)
				expect(surface.Fill.Edge.Transparency).toBe(0)
				expect(rig.hole.BackgroundTransparency).toBeGreaterThan(surface.Fill.BackgroundTransparency)
				expect(rig.hole.Line.Transparency).toBe(0)
				expect(rig.shadow.BackgroundTransparency).toBeCloseTo(LauncherFx.SHADOW_TRANSPARENCY, 5)
				LauncherFx.step(payload.landsAt + 0.1)
				LauncherFx.step(payload.landsAt + Config.FoodLauncher.SplatSeconds)
			end
		end
	)

	it("flies the jelly mesh from ReplicatedStorage.Weapons when the place has it, in its own paint", function()
		withMeshes({ [LauncherFx.JELLY_PREFAB] = Vector3.new(3.1, 2.2, 3.1) }, function()
			LauncherFx.onFired(launch(), 100)
		end)
		local jelly = (LauncherFx.rigOf("SpecLauncher") :: any).jelly
		expect(jelly:FindFirstChildOfClass("SpecialMesh")).toBeNil()
		expect(jelly.Color).toEqual(PAINTED)
		-- Its base meets the floor, whatever size the art made it, and the blast takes over at the same size.
		LauncherFx.step(102.4999)
		expect(jelly.Position.Y - jelly.Size.Y / 2).toBeCloseTo(0, 1)
		expect(jelly.Size.Y).toBeCloseTo(2, 1)
	end)

	it("draws every piece as the art painted it, outline and all: no tint, no shine, nothing see-through", function()
		withMeshes(SHAPES, function()
			LauncherFx.onFired(launch(), 100)
		end)
		local goo = (LauncherFx.rigOf("SpecLauncher") :: any).goo
		LauncherFx.step(102.62)
		expect(goo.sheets[1].Transparency).toBe(0)
		expect(goo.puddle.Transparency).toBe(0)
		for _, part in goo.folder:GetChildren() do
			expect(part.Color).toEqual(PAINTED)
			expect(part.Reflectance).toBe(0)
			expect(part:FindFirstChildOfClass("SpecialMesh")).toBeNil()
		end
	end)

	it("swaps the ring for the blast, then a thick splat, then clears everything", function()
		withMeshes(SHAPES, function()
			LauncherFx.onFired(launch(), 100)
		end)
		local rig = LauncherFx.rigOf("SpecLauncher") :: any
		local goo = rig.goo
		LauncherFx.step(101.3)
		expect(shown(goo.drops)).toBeGreaterThan(2) -- spat out and trailing behind it
		LauncherFx.step(102.533)
		expect(rig.ring.Parent).toBeNil()
		expect(goo.folder.Parent).never.toBeNil()
		expect(rig.jelly.Parent).never.toBeNil() -- the same jelly, squashed on the floor
		expect(rig.jelly.Size.Y).toBeLessThan(0.7)
		expect(rig.jelly.Position.Z).toBeCloseTo(40, 4)
		LauncherFx.step(102.66)
		expect(shown(goo.sheets)).toBe(#goo.sheets)
		expect(shown(goo.drops)).toBeGreaterThan(1)
		expect(shown(goo.bridges)).toBeGreaterThan(0)
		LauncherFx.step(104)
		expect(shown(goo.sheets) + shown(goo.bridges)).toBe(0)
		expect(shown(goo.drops)).toBe(5)
		expect(goo.puddle.Transparency).toBe(0)
		local puddle = goo.puddle
		expect(puddle.Size.X).toBeGreaterThan(12)
		expect(rig.jelly.Position.Y + rig.jelly.Size.Y / 2).toBeGreaterThan(puddle.Position.Y + puddle.Size.Y / 2)
		puddle.Transparency = 0.5
		LauncherFx.step(104.5)
		expect(puddle.Transparency).toBeCloseTo(0.5, 5) -- settled: not touched again until it shrinks
		LauncherFx.step(105.3)
		expect(puddle.Size.X).toBeLessThan(12)
		LauncherFx.step(105.4999)
		expect(rig.jelly.Transparency).toBe(1) -- too small to draw
		LauncherFx.step(102.5 + Config.FoodLauncher.SplatSeconds)
		expect(goo.folder.Parent).toBeNil()
		expect(rig.jelly.Parent).toBeNil()
		expect(LauncherFx.rigOf("SpecLauncher")).toBeNil()
		LauncherFx.onFired(launch(200), 201.2) -- the same parts again: the jelly is back, nothing of the splat is
		expect(rig.jelly.Parent).never.toBeNil()
		expect(rig.jelly.Transparency).toBe(0)
		expect(shown(goo.sheets)).toBe(0)
		expect(goo.puddle.Transparency).toBe(1)
	end)

	it("throws no sheets while the place has no mesh for them, rather than a stand-in", function()
		LauncherFx.onFired(launch(), 100)
		local goo = (LauncherFx.rigOf("SpecLauncher") :: any).goo
		LauncherFx.step(102.62)
		expect(#goo.sheets).toBe(0)
		expect(shown(goo.bridges)).toBe(0)
		expect(goo.puddle.Transparency).toBe(0)
	end)

	it("keeps the blast low for a player standing in the ring, but gives them the whole splat", function()
		local goo: any
		withMeshes(SHAPES, function()
			goo = LauncherGoo.new("SpecGoo", LauncherGoo.piece("SpecJelly"), LauncherFxModel.counts(false))
		end)
		LauncherGoo.land(goo, CFrame.new(0, 0, 40), Vector3.new(1, 5, 41))
		LauncherGoo.splat(goo, 0.12, 1, 8, false)
		expect(shown(goo.sheets) + shown(goo.drops)).toBe(0)
		expect(goo.jelly.Size.Y).toBeLessThan(1)
		LauncherGoo.splat(goo, 1.5, 1, 8, false)
		expect(shown(goo.drops)).toBe(5)
		expect(goo.puddle.Transparency).toBe(0)
		-- From across the hall the same moment stands tall.
		LauncherGoo.land(goo, CFrame.new(0, 0, 40), Vector3.new(0, 5, 0))
		LauncherGoo.splat(goo, 0.12, 1, 8, false)
		expect(shown(goo.sheets)).toBe(4)
		-- Reduced Motion: the splat, and nothing in the air.
		LauncherGoo.splat(goo, 0.12, 1, 8, true)
		expect(shown(goo.sheets) + shown(goo.bridges) + shown(goo.drops)).toBe(0)
		expect(goo.puddle.Transparency).toBe(0)
		LauncherGoo.flight(goo, launch(), 0.3, 0.2, 18, false)
		expect(shown(goo.drops)).toBeGreaterThan(2)
		LauncherGoo.flight(goo, launch(), 0.3, 0.2, 18, true) -- also when it is switched on in mid-flight
		expect(shown(goo.drops)).toBe(0)
		-- A splat is turned by its landing time: what gives way is still what stands on the camera's own side.
		local at = CFrame.new(0, 0, 40) * CFrame.Angles(0, 2, 0)
		local sheet = (LauncherGooModel.sheet(1, 0.12, 1) :: any).offset
		local out = at:VectorToWorldSpace(Vector3.new(sheet.X, 0, sheet.Z).Unit)
		LauncherGoo.land(goo, at, at.Position + out * 10)
		LauncherGoo.splat(goo, 0.12, 1, 8, false)
		expect(goo.sheets[1].Transparency).toBe(1)
		LauncherGoo.land(goo, at, at.Position - out * 10)
		LauncherGoo.splat(goo, 0.12, 1, 8, false)
		expect(goo.sheets[1].Transparency).toBeLessThan(0.05)
		goo.folder:Destroy()
		goo.jelly:Destroy()
	end)

	it("gives the blast the player's own camera, so someone in the ring gets the low one", function()
		if camera then
			camera.CFrame = CFrame.new(1, 5, 41)
		end
		withMeshes(SHAPES, function()
			LauncherFx.onFired(launch(), 100)
		end)
		local rig = LauncherFx.rigOf("SpecLauncher") :: any
		LauncherFx.step(102.62)
		expect(shown(rig.goo.sheets)).toBe(0)
		expect(rig.jelly.Size.Y).toBeLessThan(1)
	end)

	it("draws the whole blast in the size of the server's ring", function()
		local payload = launch()
		payload.radius = Config.FoodLauncher.HitRadius / 2
		LauncherFx.onFired(payload, 100)
		local rig = LauncherFx.rigOf("SpecLauncher") :: any
		LauncherFx.step(104)
		expect(rig.goo.puddle.Size.X).toBeLessThan(payload.radius * 2)
	end)

	it("shows the settled splat, not the blast, to a client that joins it late", function()
		LauncherFx.onFired(launch(), 104)
		local rig = LauncherFx.rigOf("SpecLauncher") :: any
		expect(rig.goo.puddle.Transparency).toBe(0)
		expect(rig.jelly.Parent).never.toBeNil()
		expect(rig.jelly.Size.Y).toBeLessThan(1.5)
	end)

	it("rebuilds the goo when the device's drop count changed, so the phone cap holds", function()
		LauncherFx.onFired(launch(), 100)
		local before = LauncherFx.rigOf("SpecLauncher") :: any
		local count = #before.goo.drops
		table.insert(before.goo.drops, Instance.new("Part")) -- as if made for the other input
		LauncherFx.onFired(launch(), 100)
		local after = LauncherFx.rigOf("SpecLauncher") :: any
		expect(#after.goo.drops).toBe(count)
		expect(before.ring.Parent).toBeNil()
		expect(after.ring.Parent).never.toBeNil()
	end)

	it("drops a launch when the round ends, also when its launcher isn't on this client", function()
		local now = Workspace:GetServerTimeNow()
		LauncherFx.onFired(launch(now - 1.5), now)
		local rig = LauncherFx.rigOf("SpecLauncher") :: any
		LauncherFx.onRoundState(roundState("Round"))
		expect(LauncherFx.rigOf("SpecLauncher")).never.toBeNil()
		LauncherFx.onRoundState(roundState("Draft"))
		expect(LauncherFx.rigOf("SpecLauncher")).toBeNil()
		expect(rig.ring.Parent).toBeNil()
		expect(rig.jelly.Parent).toBeNil()
	end)

	it("shows a part-filled ring when the event is handled mid-flight", function()
		expect(LauncherFx.onFired(launch(), 101.75)).toBe(true)
		local rig = LauncherFx.rigOf("SpecLauncher") :: any
		expect(rig.hole.Size.X.Scale).toBeCloseTo((1 - LauncherFx.EDGE) * 0.3, 5)
		expect(rig.jelly.Parent).never.toBeNil()
	end)

	describe("the launcher itself", function()
		local block: Part

		local function part(name: string): BasePart
			return (Workspace:FindFirstChild(LauncherFx.FOLDER_NAME) :: any)[name .. "SpecLauncher"]
		end

		beforeEach(function()
			block = Instance.new("Part")
			block.Name = "SpecLauncher"
			block.Anchored = true
			block:SetAttribute("Kind", "FoodLauncher")
			block.Parent = Workspace
			CollectionService:AddTag(block, LauncherFx.TAG)
		end)

		afterEach(function()
			LauncherFx.stop()
			Sfx.stop()
			block:Destroy()
		end)

		it("hides the stand-in plate until the server says where it is", function()
			LauncherFx.start()
			expect(part("Plate").Transparency).toBe(1)
			block:SetAttribute("PlatePosition", Vector3.new(9, 0, 9))
			task.wait()
			expect(part("Plate").Transparency).toBe(0)
			expect(part("Plate").Position.X).toBeCloseTo(9, 3)
		end)

		it("drops a launch in the air when the round ends, so no hit is shown", function()
			block:SetAttribute("ReadyAt", 113)
			LauncherFx.start()
			local now = Workspace:GetServerTimeNow()
			LauncherFx.onFired(launch(now - 1.5), now)
			local rig = LauncherFx.rigOf("SpecLauncher") :: any
			block:SetAttribute("ReadyAt", 0)
			LauncherFx.onRoundState(roundState("Draft"))
			task.wait()
			expect(LauncherFx.rigOf("SpecLauncher")).toBeNil()
			expect(rig.ring.Parent).toBeNil()
			expect(rig.jelly.Parent).toBeNil()
			expect(rig.goo.folder.Parent).toBeNil()
			expect(part("Jelly").Transparency).toBe(1)
		end)

		it("stops the whistle and the crank turns still to come when the round ends mid-launch", function()
			block:SetAttribute("ReadyAt", 113)
			LauncherFx.start()
			local now = Workspace:GetServerTimeNow()
			LauncherFx.onFired(launch(now), now)
			-- LauncherFx plays nothing on a server, where the specs run, so the two start here. At 0: a player that
			-- started has volume 0, one that never did still has the engine's 1.
			Sfx.play("LauncherCrank", 0)
			Sfx.play("LauncherWhistle", 0)
			block:SetAttribute("ReadyAt", 0)
			LauncherFx.onRoundState(roundState("Draft"))
			task.wait(0.7) -- past the crank's last turn, inside the whistle
			local started, playing = 0, 0
			for _, child in (SoundService:FindFirstChild(Sfx.FOLDER_NAME) :: Instance):GetChildren() do
				if child:IsA("AudioPlayer") then
					started += if child.Volume == 0 then 1 else 0
					playing += if child.IsPlaying then 1 else 0
				end
			end
			expect(started).toBe(2)
			expect(playing).toBe(0)
		end)

		it("still draws the splat of the hit that ended the round", function()
			block:SetAttribute("ReadyAt", 113)
			LauncherFx.start()
			local payload = launch(Workspace:GetServerTimeNow() - 2.6) -- landed on the server, not yet drawn here
			LauncherFx.onFired(payload, payload.landsAt - 0.1)
			block:SetAttribute("ReadyAt", 0)
			LauncherFx.onRoundState(roundState("Draft"))
			task.wait()
			local rig = LauncherFx.rigOf("SpecLauncher") :: any
			expect(rig).never.toBeNil()
			LauncherFx.step(payload.landsAt + 0.1)
			expect(rig.goo.folder.Parent).never.toBeNil()
		end)

		it("keeps a splat that already landed when the round ends", function()
			block:SetAttribute("ReadyAt", 113)
			LauncherFx.start()
			local now = Workspace:GetServerTimeNow()
			LauncherFx.onFired(launch(now - 2.6), now)
			block:SetAttribute("ReadyAt", 0)
			LauncherFx.onRoundState(roundState("Draft"))
			task.wait()
			expect(LauncherFx.rigOf("SpecLauncher")).never.toBeNil()
		end)

		it("puts the jelly back when the client froze from the wind-up past the splat", function()
			block:SetAttribute("ReadyAt", 113) -- long past on the real clock: the launcher is ready again
			LauncherFx.start()
			local rest = part("Jelly").Position
			LauncherFx.onFired(launch(), 100)
			LauncherFx.step(100.9)
			expect((part("Jelly").Position - rest).Magnitude > 0.1).toBe(true)
			LauncherFx.step(200)
			expect((part("Jelly").Position - rest).Magnitude).toBeCloseTo(0, 4)
		end)

		it("gives the art's jelly back where it was, also when it sits on the arm", function()
			local arm = Instance.new("Model")
			arm.Name = "Arm"
			local jelly = Instance.new("Part")
			jelly.Name = "Jelly"
			jelly.Anchored = true
			jelly.Position = Vector3.new(0, 6, 4)
			jelly.Parent = arm
			local beam = Instance.new("Part")
			beam.Anchored = true
			beam.Position = Vector3.new(0, 5, 0)
			beam.Parent = arm
			arm.Parent = block
			LauncherFx.start()
			LauncherFx.onFired(launch(), 100)
			LauncherFx.step(100.9)
			expect((beam.Position - Vector3.new(0, 5, 0)).Magnitude).toBeGreaterThan(0.1)
			LauncherFx.stop()
			expect((jelly.Position - Vector3.new(0, 6, 4)).Magnitude).toBeCloseTo(0, 3)
			expect((beam.Position - Vector3.new(0, 5, 0)).Magnitude).toBeCloseTo(0, 3)
		end)

		it("gives the art's own plate back and leaves nothing behind when stopped mid-flight", function()
			local plate = Instance.new("Part")
			plate.Name = "Plate"
			plate.Anchored = true
			plate.Position = Vector3.new(5, 1, 5)
			plate.Parent = block
			block:SetAttribute("ReadyAt", 1)
			LauncherFx.start()
			LauncherFx.onFired(launch(), 101.5)
			plate.Position = Vector3.new(5, 3, 5)
			LauncherFx.stop()
			expect(plate.Position.Y).toBeCloseTo(1, 4)
			expect(Workspace:FindFirstChild(LauncherFx.FOLDER_NAME)).toBeNil()
		end)
	end)
end)
