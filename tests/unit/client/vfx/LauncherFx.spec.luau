--!strict
-- Food launcher drawing (#157): the ring is the server's ring, it fills on the server's times, and nothing is left
-- running or on screen after the splat. Looks, particles and sound are checked in Studio.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect
local beforeEach, afterEach = JestGlobals.beforeEach, JestGlobals.afterEach

local Config = require(ReplicatedStorage.Shared.Config)
local LauncherFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.LauncherFx)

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

describe("LauncherFx", function()
	afterEach(function()
		LauncherFx.stop()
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
		expect(rig.jelly.Position.Y).toBeCloseTo(3 + Config.FoodLauncher.ArcApexStuds, 4)
		expect(rig.shadow.Size.X.Scale).toBeCloseTo((1 - LauncherFx.EDGE) * LauncherFx.SHADOW * 0.5, 5)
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

	it("flies the jelly mesh from ReplicatedStorage.Weapons when the place has it", function()
		local weapons = ReplicatedStorage:FindFirstChild("Weapons")
		local made = if weapons then nil else Instance.new("Folder")
		if made then
			made.Name = "Weapons"
			made.Parent = ReplicatedStorage
		end
		local model = Instance.new("Model")
		model.Name = LauncherFx.JELLY_PREFAB
		local mesh = Instance.new("Part")
		mesh.Name = "Mesh"
		mesh.Size = Vector3.new(3, 2, 1)
		mesh.Parent = model
		model.Parent = weapons or made
		LauncherFx.onFired(launch(), 100)
		local jelly = (LauncherFx.rigOf("SpecLauncher") :: any).jelly
		model:Destroy()
		if made then
			made:Destroy()
		end
		expect(jelly.Size.X).toBeCloseTo(3, 5)
		expect(jelly.Size.Z).toBeCloseTo(1, 5)
	end)

	it("swaps the ring for the blast, then a thick splat, then clears everything", function()
		LauncherFx.onFired(launch(), 100)
		local rig = LauncherFx.rigOf("SpecLauncher") :: any
		LauncherFx.step(102.55)
		expect(rig.jelly.Parent).toBeNil()
		expect(rig.ring.Parent).toBeNil()
		expect(rig.goo.folder.Parent).never.toBeNil()
		expect(rig.goo.core.Transparency).toBeLessThan(1)
		LauncherFx.step(104)
		expect(rig.goo.core.Transparency).toBe(1)
		local puddle = rig.goo.bodies[2]
		expect(puddle.Transparency).toBe(0)
		expect(puddle.Size.Y).toBeGreaterThan(0.5)
		expect((puddle.Position - Vector3.new(0, 0, 40)).Magnitude).toBeLessThan(2)
		LauncherFx.step(105.3) -- sinking
		expect(puddle.Size.Y).toBeLessThan(0.7)
		LauncherFx.step(102.5 + Config.FoodLauncher.SplatSeconds)
		expect(rig.goo.folder.Parent).toBeNil()
		expect(LauncherFx.rigOf("SpecLauncher")).toBeNil()
	end)

	it("shows the settled splat, not the blast, to a client that joins it late", function()
		LauncherFx.onFired(launch(), 104)
		local rig = LauncherFx.rigOf("SpecLauncher") :: any
		expect(rig.goo.core.Transparency).toBe(1)
		expect(rig.goo.bodies[2].Transparency).toBe(0)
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
			task.wait()
			expect(LauncherFx.rigOf("SpecLauncher")).toBeNil()
			expect(rig.ring.Parent).toBeNil()
			expect(rig.jelly.Parent).toBeNil()
			expect(rig.goo.folder.Parent).toBeNil()
			expect(part("Jelly").Transparency).toBe(1)
		end)

		it("still draws the splat of the hit that ended the round", function()
			block:SetAttribute("ReadyAt", 113)
			LauncherFx.start()
			local payload = launch(Workspace:GetServerTimeNow() - 2.6) -- landed on the server, not yet drawn here
			LauncherFx.onFired(payload, payload.landsAt - 0.1)
			block:SetAttribute("ReadyAt", 0)
			task.wait()
			local rig = LauncherFx.rigOf("SpecLauncher") :: any
			expect(rig).never.toBeNil()
			LauncherFx.step(payload.landsAt + 0.1)
			expect(rig.goo.folder.Parent).never.toBeNil()
		end)

		it("keeps a splat that already landed when the round ends", function()
			block:SetAttribute("ReadyAt", 113)
			LauncherFx.start()
			LauncherFx.onFired(launch(), 102.6)
			block:SetAttribute("ReadyAt", 0)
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
