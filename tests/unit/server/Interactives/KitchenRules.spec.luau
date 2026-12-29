--!strict
-- The Kitchen pieces' rules (#244), pure: who the toaster throws, when and where to, when its tray goes dim or dark,
-- and the fridge's blasts and cold zone.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local KitchenRules = require(ServerScriptService.Server.Interactives.KitchenRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local T, F = Config.Toaster, Config.Fridge
local STAND = Vector3.new(0, Config.Push.StandHeight, 0)
local PLATE = CFrame.new(100, 0, 50)
local SPOTS = {
	Vector3.new(100, 0, 100),
	Vector3.new(106, 0, 100),
	Vector3.new(94, 0, 100),
	Vector3.new(100, 0, 106),
	Vector3.new(100, 0, 94),
}

local function at(id: number, x: number, z: number, y: number?): { id: number, position: Vector3 }
	return { id = id, position = PLATE.Position + STAND + Vector3.new(x, y or 0, z) }
end

local function calm(): boolean
	return false
end
local function anyone(): boolean
	return true
end

-- A tray whose round started long enough ago that it is armed at time 0.
local function armed(): KitchenRules.Tray
	return KitchenRules.newTray(-T.ArmDelaySeconds)
end

local function step(tray: KitchenRules.Tray, t: number, standing: { any }, others: { any }?, storm: any?, may: any?)
	local bodies = table.clone(standing)
	if others then
		table.move(others, 1, #others, #bodies + 1, bodies)
	end
	return KitchenRules.stepTray(tray, t, PLATE, SPOTS, standing, bodies, storm or calm, may or anyone)
end

describe("KitchenRules.stepTray", function()
	it("throws whoever stood on it for StandSeconds, at the middle spot", function()
		local tray = armed()
		expect(step(tray, 0, { at(1, 0, 0) })).toBeNil()
		expect(tray.popsAt).toBe(T.StandSeconds)
		expect(step(tray, T.StandSeconds - 0.01, { at(1, 0, 0) })).toBeNil()
		local throw = step(tray, T.StandSeconds, { at(1, 0, 0) })
		assert(throw, "no throw")
		expect(throw.id).toBe(1)
		expect(throw.target).toEqual(SPOTS[1])
		expect(tray.popsAt).toBeNil()
	end)

	it("forgets a stand when they step off or hop", function()
		local tray = armed()
		local edge = T.TraySize / 2
		step(tray, 0, { at(1, edge - 0.1, 0) })
		expect(tray.popsAt).toBe(T.StandSeconds)
		step(tray, 0.3, { at(1, edge + 0.1, 0) })
		expect(tray.popsAt).toBeNil()
		step(tray, 0.4, { at(1, 0, 0) })
		expect(step(tray, 0.7, { at(1, 0, 0) })).toBeNil()
		expect(tray.popsAt).toBe(0.4 + T.StandSeconds)
		step(tray, 0.8, { at(1, 0, 0, 3) })
		expect(tray.popsAt).toBeNil()
		step(tray, 0.9, { at(1, 0, 0) })
		expect(step(tray, 0.4 + T.StandSeconds, { at(1, 0, 0) })).toBeNil()
		expect(step(tray, 0.9 + T.StandSeconds, { at(1, 0, 0) })).never.toBeNil()
	end)

	it("names the one it throws next: the longest on it, and of two as long the nearest", function()
		local tray = armed()
		expect(tray.popsFor).toBeNil()
		step(tray, 0, { at(1, 3, 0) })
		expect(tray.popsFor).toBe(1)
		step(tray, 0.1, { at(1, 3, 0), at(2, 1, 0) }) -- steps on later, but nearer the middle
		expect(tray.popsFor).toBe(1)
		expect(tray.popsAt).toBe(T.StandSeconds)
		step(tray, 0.2, { at(2, 1, 0), at(3, 0, 0) }) -- the first one is off
		expect(tray.popsFor).toBe(2)
		expect(tray.popsAt).toBe(0.1 + T.StandSeconds)
		step(tray, 0.3, { at(1, 3, 0), at(2, 1, 0), at(3, 0, 0) }) -- and back: their stand starts again
		expect(tray.popsFor).toBe(2)
		expect((step(tray, 0.1 + T.StandSeconds, { at(1, 3, 0), at(2, 1, 0), at(3, 0, 0) }) :: any).id).toBe(2)
		expect(tray.popsFor).toBeNil()

		local tied = armed()
		step(tied, 0, { at(1, 3, 0), at(2, 1, 0) })
		expect(tied.popsFor).toBe(2)
		expect((step(tied, T.StandSeconds, { at(1, 3, 0), at(2, 1, 0) }) :: any).id).toBe(2)
	end)

	it("names nobody once the tray is empty, and the next one when it may not push the first", function()
		local tray = armed()
		step(tray, 0, { at(1, 0, 0) })
		step(tray, 0.1, { at(1, 0, 0), at(2, 1, 0) })
		local function dodging(): boolean
			return false
		end
		expect(step(tray, T.StandSeconds, { at(1, 0, 0), at(2, 1, 0) }, nil, nil, dodging)).toBeNil()
		expect(tray.popsFor).toBe(2)
		step(tray, T.StandSeconds + 0.01, {})
		expect(tray.popsFor).toBeNil()
	end)

	it("is off until it is armed, then still gives the whole warning", function()
		local tray = KitchenRules.newTray(0)
		expect(step(tray, 1, { at(1, 0, 0) })).toBeNil()
		expect(tray.state).toBe("Wait")
		expect(tray.popsAt).toBeNil()
		expect(step(tray, T.ArmDelaySeconds, { at(1, 0, 0) })).toBeNil()
		expect(tray.state).toBe("Ready")
		expect(tray.popsAt).toBe(T.ArmDelaySeconds + T.StandSeconds)
	end)

	it("takes one at a time, the one nearest the middle, then waits CooldownSeconds", function()
		local tray = armed()
		local both = { at(1, 3, 0), at(2, 1, 0) }
		step(tray, 0, both)
		local throw = step(tray, T.StandSeconds, both)
		assert(throw, "no throw")
		expect(throw.id).toBe(2)
		local left = { at(1, 3, 0) }
		expect(step(tray, T.StandSeconds + 1, left)).toBeNil()
		expect(tray.state).toBe("Wait")
		local ready = T.StandSeconds + T.CooldownSeconds
		expect(step(tray, ready, left)).toBeNil()
		expect(tray.popsAt).toBe(ready + T.StandSeconds)
		expect(step(tray, ready + T.StandSeconds, left)).never.toBeNil()
	end)

	it("takes the lowest id on a tie", function()
		local tray = armed()
		local both = { at(7, 1, 0), at(3, -1, 0) }
		step(tray, 0, both)
		expect((step(tray, T.StandSeconds, both) :: any).id).toBe(3)
	end)

	it("never throws someone who only just stepped on, even in the middle", function()
		local tray = armed()
		step(tray, 0, { at(1, 3, 0) })
		local throw = step(tray, T.StandSeconds, { at(1, 3, 0), at(2, 0, 0) })
		expect((throw :: any).id).toBe(1)
	end)

	it("aims at the first spot nobody is near", function()
		local tray = armed()
		local near = { id = 9, position = SPOTS[1] + STAND + Vector3.new(T.SpotClearRadius - 0.5, 0, 0) }
		step(tray, 0, { at(1, 0, 0) }, { near })
		-- that body stands within reach of spots 1 and 2, so the third is the first free one
		expect((step(tray, T.StandSeconds, { at(1, 0, 0) }, { near }) :: any).target).toEqual(SPOTS[3])
	end)

	it("goes dim while all five are taken, and gives the whole warning again after", function()
		local tray = armed()
		local crowd = {}
		for i, spot in SPOTS do
			table.insert(crowd, { id = 10 + i, position = spot + STAND })
		end
		step(tray, 0, { at(1, 0, 0) })
		expect(step(tray, T.StandSeconds, { at(1, 0, 0) }, crowd)).toBeNil()
		expect(tray.state).toBe("Wait")
		expect(tray.popsAt).toBeNil()
		expect(step(tray, 2, { at(1, 0, 0) })).toBeNil()
		expect(tray.state).toBe("Ready")
		expect(step(tray, 2 + T.StandSeconds, { at(1, 0, 0) })).never.toBeNil()
	end)

	it("doesn't throw someone it may not push at the pop, and starts their stand again", function()
		local tray = armed()
		step(tray, 0, { at(1, 0, 0) })
		local function dodging(): boolean
			return false
		end
		expect(step(tray, T.StandSeconds, { at(1, 0, 0) }, nil, nil, dodging)).toBeNil()
		expect(tray.state).toBe("Ready")
		expect(tray.popsAt).toBe(2 * T.StandSeconds)
	end)

	it("throws the next one when the nearest may not be pushed", function()
		local tray = armed()
		local both = { at(1, 3, 0), at(2, 1, 0) }
		step(tray, 0, both)
		local function notTwo(id: number): boolean
			return id ~= 2
		end
		expect((step(tray, T.StandSeconds, both, nil, nil, notTwo) :: any).id).toBe(1)
	end)

	it("goes dark for good once any spot is in the storm within the margin after landing", function()
		local tray = armed()
		local asked: { number } = {}
		local function storm(spot: Vector3, when: number): boolean
			table.insert(asked, when)
			return spot == SPOTS[4]
		end
		step(tray, 0, { at(1, 0, 0) })
		expect(step(tray, T.StandSeconds, { at(1, 0, 0) }, nil, storm)).toBeNil()
		expect(tray.state).toBe("Off")
		expect(tray.popsAt).toBeNil()
		local air = KitchenRules.airSeconds()
		expect(math.abs(asked[1] - (T.StandSeconds + air + T.StormMarginSeconds)) < 1e-6).toBe(true)
		expect(step(tray, 5, { at(1, 0, 0) })).toBeNil()
		expect(step(tray, 5 + T.StandSeconds, { at(1, 0, 0) })).toBeNil()
		expect(tray.state).toBe("Off")
	end)
end)

describe("KitchenRules fridge", function()
	it("blasts at the times counted back from the round's end", function()
		local fridge = KitchenRules.newFridge(0, 60)
		expect(fridge.blasts).toEqual({ 15, 29, 43, 57 })
	end)

	it("skips a blast in the first seconds of a short round", function()
		expect(KitchenRules.newFridge(0, 38).blasts).toEqual({ 21, 35 })
	end)

	it("warns once, blasts once, then moves on to the next", function()
		local fridge = KitchenRules.newFridge(0, 60)
		expect((KitchenRules.tickFridge(fridge, 15 - F.WarnSeconds - 0.01))).toBeNil()
		local due, blastsAt = KitchenRules.tickFridge(fridge, 15 - F.WarnSeconds)
		expect(due).toBe("Warn")
		expect(blastsAt).toBe(15)
		expect((KitchenRules.tickFridge(fridge, 14.9))).toBeNil()
		expect((KitchenRules.tickFridge(fridge, 15))).toBe("Blast")
		expect((KitchenRules.tickFridge(fridge, 15.1))).toBeNil()
		expect((KitchenRules.tickFridge(fridge, 27))).toBe("Warn")
	end)

	it("is done after the last blast", function()
		local fridge = KitchenRules.newFridge(0, 60)
		local blasts = 0
		for t = 0, 200, 0.5 do
			if KitchenRules.tickFridge(fridge, t) == "Blast" then
				blasts += 1
			end
		end
		expect(blasts).toBe(#F.BlastsBeforeEnd)
	end)

	it("reaches bodies inside the box, turned with it, in the air too", function()
		local zone = CFrame.new(-59.5, 12, 9)
		local size = Vector3.new(29, 24, 18)
		expect(KitchenRules.inCold(zone, size, Vector3.new(-46, 3, 1))).toBe(true)
		expect(KitchenRules.inCold(zone, size, Vector3.new(-46, 10, 1))).toBe(true)
		expect(KitchenRules.inCold(zone, size, Vector3.new(-44, 3, 9))).toBe(false)
		expect(KitchenRules.inCold(zone, size, Vector3.new(-50, 3, -1))).toBe(false)
		local turned = zone * CFrame.Angles(0, math.rad(90), 0)
		expect(KitchenRules.inCold(turned, size, Vector3.new(-46, 3, 9))).toBe(false)
	end)
end)

return nil
