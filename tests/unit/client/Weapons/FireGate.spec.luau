--!strict
-- The client's own pacing for the Chicken Blaster (#4): shot ids, fire interval and predicted ammo, so an honest
-- client never sends shots the server would drop. Only for feel: the server checks all of it again.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local FireGate = require((StarterPlayer :: any).StarterPlayerScripts.Client.Weapons.FireGate)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local STATS = { fireInterval = 0.25, magSize = 3, reloadSeconds = 1.5 }

describe("FireGate", function()
	it("numbers shots 1, 2, 3 and spaces them by the fire interval", function()
		local gate = FireGate.new()
		expect(FireGate.canFire(gate, 10, STATS)).toBe(true)
		expect(FireGate.take(gate, 10, STATS)).toBe(1)
		expect(FireGate.canFire(gate, 10.1, STATS)).toBe(false)
		expect(FireGate.canFire(gate, 10.25, STATS)).toBe(true)
		expect(FireGate.take(gate, 10.25, STATS)).toBe(2)
	end)

	it("stops at an empty magazine until the reload is over, then has a full one", function()
		local gate = FireGate.new()
		local t = 10
		for _ = 1, STATS.magSize do
			FireGate.take(gate, t, STATS)
			t += STATS.fireInterval
		end
		expect(FireGate.canFire(gate, t, STATS)).toBe(false)
		local reloadDone = 10 + STATS.fireInterval * (STATS.magSize - 1) + STATS.reloadSeconds
		expect(FireGate.canFire(gate, reloadDone, STATS)).toBe(true)
		expect(FireGate.ammo(gate, reloadDone, STATS)).toBe(STATS.magSize)
	end)

	it("follows the server's reload end when it says the reload runs longer", function()
		local gate = FireGate.new()
		local t = 10
		for _ = 1, STATS.magSize do
			FireGate.take(gate, t, STATS)
			t += STATS.fireInterval
		end
		FireGate.syncReload(gate, 20)
		expect(FireGate.canFire(gate, 19.9, STATS)).toBe(false)
		expect(FireGate.canFire(gate, 20, STATS)).toBe(true)
	end)
end)

return nil
