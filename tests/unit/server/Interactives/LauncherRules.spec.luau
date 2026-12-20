--!strict
-- The food launcher's rules (#84), pure: when a plate works (arm delay after the round start, cooldown from the
-- launch), who is standing on it, the wind-up and flight timing, who is inside the ring when the jelly lands (floor
-- plane, height ignored), who gets the knockout, and where a stand-in's plate and target go.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local LauncherRules = require(ServerScriptService.Server.Interactives.LauncherRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local C = Config.FoodLauncher
local PLATE = Vector3.new(10, 0, 20)

local function body(id: number, x: number, y: number, z: number): LauncherRules.Body
	return { id = id, position = Vector3.new(x, y, z) }
end

describe("LauncherRules.new and ready", function()
	it("arms the plate ArmDelaySeconds after the round starts, not before", function()
		local state = LauncherRules.new(100)
		expect(state.readyAt).toBe(100 + C.ArmDelaySeconds)
		expect(LauncherRules.ready(state, 100)).toBe(false)
		expect(LauncherRules.ready(state, 100 + C.ArmDelaySeconds - 0.01)).toBe(false)
		expect(LauncherRules.ready(state, 100 + C.ArmDelaySeconds)).toBe(true)
	end)
end)

describe("LauncherRules.trigger", function()
	it("winds up, flies, lands, and is ready again CooldownSeconds after the launch", function()
		local state = LauncherRules.new(0)
		local t = C.ArmDelaySeconds + 1
		local launch = LauncherRules.trigger(state, t, 7)
		expect(launch.stepper).toBe(7)
		expect(launch.steppedAt).toBe(t)
		expect(launch.firesAt).toBe(t + C.WindUpSeconds)
		expect(launch.landsAt).toBe(t + C.WindUpSeconds + C.FlightSeconds)
		expect(launch.readyAt).toBe(t + C.WindUpSeconds + C.CooldownSeconds)
		expect(state.readyAt).toBe(launch.readyAt)
		expect(state.pending).toBe(launch)
	end)

	it("is not ready while a launch is pending or cooling down", function()
		local state = LauncherRules.new(0)
		local t = C.ArmDelaySeconds
		local launch = LauncherRules.trigger(state, t, 1)
		expect(LauncherRules.ready(state, t + 0.5)).toBe(false) -- wind-up
		expect(LauncherRules.ready(state, launch.landsAt - 0.01)).toBe(false) -- flight
		expect(LauncherRules.ready(state, launch.readyAt - 0.01)).toBe(false) -- cooldown
		expect(LauncherRules.ready(state, launch.readyAt)).toBe(false) -- the landing was never collected
		expect(LauncherRules.landing(state, launch.readyAt)).toBe(launch)
		expect(LauncherRules.ready(state, launch.readyAt)).toBe(true)
	end)
end)

describe("LauncherRules.landing", function()
	it("returns the launch once, at its landing time, and never again", function()
		local state = LauncherRules.new(0)
		local launch = LauncherRules.trigger(state, 10, 3)
		expect(LauncherRules.landing(state, launch.landsAt - 0.01)).toBe(nil)
		expect(LauncherRules.landing(state, launch.landsAt)).toBe(launch)
		expect(LauncherRules.landing(state, launch.landsAt + 1)).toBe(nil)
		expect(state.pending).toBe(nil)
	end)

	it("returns nothing after cancel (the round ended mid-flight)", function()
		local state = LauncherRules.new(0)
		local launch = LauncherRules.trigger(state, 10, 3)
		LauncherRules.cancel(state)
		expect(LauncherRules.landing(state, launch.landsAt + 1)).toBe(nil)
	end)
end)

describe("LauncherRules.onPlate and stepperOn", function()
	it("counts a body whose root is within PlateRadius of the plate centre on the floor plane", function()
		expect(LauncherRules.onPlate(PLATE, PLATE + Vector3.new(C.PlateRadius, 3, 0))).toBe(true)
		expect(LauncherRules.onPlate(PLATE, PLATE + Vector3.new(C.PlateRadius + 0.01, 3, 0))).toBe(false)
		expect(LauncherRules.onPlate(PLATE, PLATE + Vector3.new(2, 3, 2))).toBe(true) -- 2.83 away
	end)

	it("ignores a body high above the plate (on a counter or a perch), and one below the floor", function()
		expect(LauncherRules.onPlate(PLATE, PLATE + Vector3.new(0, C.PlateMaxHeight, 0))).toBe(true)
		expect(LauncherRules.onPlate(PLATE, PLATE + Vector3.new(0, C.PlateMaxHeight + 0.01, 0))).toBe(false)
		expect(LauncherRules.onPlate(PLATE, PLATE + Vector3.new(0, -1.01, 0))).toBe(false)
	end)

	it("picks the body nearest the plate centre, the lowest id on a tie, nil when nobody is on it", function()
		local bodies = { body(5, 12, 3, 20), body(4, 11, 3, 20), body(2, 30, 3, 20) }
		expect(LauncherRules.stepperOn(PLATE, bodies)).toBe(4)
		expect(LauncherRules.stepperOn(PLATE, { body(9, 11, 3, 20), body(8, 9, 3, 20) })).toBe(8)
		expect(LauncherRules.stepperOn(PLATE, { body(2, 30, 3, 20) })).toBe(nil)
		expect(LauncherRules.stepperOn(PLATE, {})).toBe(nil)
	end)
end)

describe("LauncherRules.victims", function()
	it("hits everyone within HitRadius on the floor plane, whatever their height, sorted by id", function()
		local centre = Vector3.new(0, 0, 0)
		local bodies = {
			body(3, C.HitRadius, 3, 0), -- on the edge
			body(1, 0, 40, 0), -- jumping or on a table: height is ignored
			body(2, C.HitRadius + 0.01, 3, 0), -- just outside
			body(6, -5, 3, 5), -- 7.07 away
		}
		local hit = LauncherRules.victims(centre, bodies)
		expect(#hit).toBe(3)
		expect(hit[1]).toBe(1)
		expect(hit[2]).toBe(3)
		expect(hit[3]).toBe(6)
	end)

	it("hits nobody when the ring is empty", function()
		expect(#LauncherRules.victims(Vector3.zero, { body(1, 50, 3, 0) })).toBe(0)
	end)
end)

describe("LauncherRules.credit", function()
	it("gives the knockout to whoever stepped on the plate", function()
		expect(LauncherRules.credit(7, 3, true)).toBe(7)
	end)

	it("credits nobody for hitting yourself, or when credit is off", function()
		expect(LauncherRules.credit(7, 7, true)).toBe(nil)
		expect(LauncherRules.credit(7, 3, false)).toBe(nil)
	end)
end)

describe("LauncherRules stand-in placement", function()
	it("puts a missing target at the fallback offset from the launcher, on the launcher's floor", function()
		local target = LauncherRules.fallbackTarget(Vector3.new(28, 1.5, -30), 0)
		expect(target).toEqual(Vector3.new(28, 0, -30) + C.FallbackTargetOffset)
	end)

	it("puts a missing plate FallbackPlateDistance in front of the launcher, toward its target", function()
		local plate = LauncherRules.fallbackPlate(Vector3.new(28, 1.5, -30), Vector3.new(28, 0, 15), 0)
		expect(plate).toEqual(Vector3.new(28, 0, -30 + C.FallbackPlateDistance))
	end)

	it("puts the plate in a fixed direction when the target is straight above or below the launcher", function()
		local plate = LauncherRules.fallbackPlate(Vector3.new(0, 1, 0), Vector3.new(0, 0, 0), 0)
		expect((plate - Vector3.new(0, 0, 0)).Magnitude).toBeCloseTo(C.FallbackPlateDistance, 6)
		expect(plate.Y).toBe(0)
	end)
end)

describe("LauncherRules.checkTarget", function()
	local launcher = Vector3.new(28, 0, -30)

	it("allows a target at least MinTargetToSpawn from every spawn pad on the floor plane", function()
		local ok, problem = LauncherRules.checkTarget(launcher, Vector3.new(28, 0, 15), { Vector3.new(63.5, 0, 30) })
		expect(ok).toBe(true)
		expect(problem).toBe(nil)
	end)

	it("refuses a target closer than MinTargetToSpawn to a spawn pad", function()
		local pad = Vector3.new(28, 0, 15 + C.MinTargetToSpawn - 0.5)
		local ok, problem = LauncherRules.checkTarget(launcher, Vector3.new(28, 0, 15), { pad })
		expect(ok).toBe(false)
		expect(problem).toBe("NearSpawn")
	end)

	it("allows but flags a target outside the TargetDistance guide", function()
		local ok, problem = LauncherRules.checkTarget(launcher, Vector3.new(28, 0, -10), {})
		expect(ok).toBe(true)
		expect(problem).toBe("OffGuide")
	end)
end)
