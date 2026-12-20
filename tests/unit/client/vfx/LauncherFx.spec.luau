--!strict
-- Food launcher drawing (#157): the ring is the server's ring, it fills on the server's times, and nothing is left
-- running or on screen after the splat. Looks, particles and sound are checked in Studio.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect, afterEach = JestGlobals.describe, JestGlobals.it, JestGlobals.expect, JestGlobals.afterEach

local Config = require(ReplicatedStorage.Shared.Config)
local LauncherFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.LauncherFx)

local function launch(): any
	return {
		launcherId = "SpecLauncher",
		origin = Vector3.new(0, 6, 0),
		landing = Vector3.new(0, 0, 40),
		radius = Config.FoodLauncher.HitRadius,
		steppedAt = 100,
		firesAt = 101,
		landsAt = 102.5,
		readyAt = 113,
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

	it("leaves the full ring as the splat, then clears everything", function()
		LauncherFx.onFired(launch(), 100)
		local rig = LauncherFx.rigOf("SpecLauncher") :: any
		LauncherFx.step(102.6)
		expect(rig.jelly.Parent).toBeNil()
		expect(rig.hole.Visible).toBe(false)
		expect(rig.ring.Parent).never.toBeNil()
		LauncherFx.step(102.5 + Config.FoodLauncher.SplatSeconds)
		expect(rig.ring.Parent).toBeNil()
		expect(LauncherFx.rigOf("SpecLauncher")).toBeNil()
	end)

	it("shows a client that joined mid-flight a part-filled ring", function()
		expect(LauncherFx.onFired(launch(), 101.75)).toBe(true)
		local rig = LauncherFx.rigOf("SpecLauncher") :: any
		expect(rig.hole.Size.X.Scale).toBeCloseTo((1 - LauncherFx.EDGE) * 0.3, 5)
		expect(rig.jelly.Parent).never.toBeNil()
	end)
end)
