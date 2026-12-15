--!strict
-- The client's own pacing for the Chicken Blaster (#4): shot ids, fire interval and predicted ammo, so an honest
-- client never sends shots the server would drop. Only for feel: the server checks all of it again.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local FireGate = require(StarterPlayer.StarterPlayerScripts.Client.Weapons.FireGate)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local STATS = { fireInterval = 0.25, magSize = 3, reloadSeconds = 1.5 }
local QUIET = FireGate.SyncQuietSeconds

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

	it("takes the server's ammo once no shot is in flight, so rejected shots don't cost rounds", function()
		local gate = FireGate.new()
		FireGate.take(gate, 10, STATS)
		FireGate.take(gate, 10.25, STATS) -- the server rejected both
		expect(FireGate.ammo(gate, 10.3, STATS)).toBe(1)
		FireGate.syncAmmo(gate, STATS.magSize, 0, 10.25 + QUIET)
		expect(FireGate.ammo(gate, 10.25 + QUIET, STATS)).toBe(STATS.magSize)
	end)

	it("ignores the server's ammo while its own shots may still be in flight", function()
		local gate = FireGate.new()
		FireGate.take(gate, 10, STATS)
		FireGate.syncAmmo(gate, STATS.magSize, 0, 10 + QUIET / 2)
		expect(FireGate.ammo(gate, 10 + QUIET / 2, STATS)).toBe(STATS.magSize - 1)
	end)

	it("cancels a local reload the server never started", function()
		local gate = FireGate.new()
		local t = 10
		for _ = 1, STATS.magSize do
			FireGate.take(gate, t, STATS)
			t += STATS.fireInterval
		end
		expect(FireGate.canFire(gate, t + QUIET, STATS)).toBe(false)
		FireGate.syncAmmo(gate, 2, 0, t + QUIET)
		expect(FireGate.canFire(gate, t + QUIET, STATS)).toBe(true)
		expect(FireGate.ammo(gate, t + QUIET, STATS)).toBe(2)
	end)

	it("holds fire while a weapon pick waits for the server, until it answers or the pick times out", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10)
		expect(FireGate.canFire(gate, 10.5, STATS)).toBe(false)
		expect(FireGate.canFire(gate, 10 + FireGate.PickTimeoutSeconds, STATS)).toBe(true)

		FireGate.pickSent(gate, 20)
		FireGate.pickAnswered(gate)
		expect(FireGate.canFire(gate, 20.1, STATS)).toBe(true)
	end)

	it("a pending pick stops holding fire when picks close", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10)
		FireGate.setPicksOpen(gate, true)
		expect(FireGate.canFire(gate, 10.1, STATS)).toBe(false)
		FireGate.setPicksOpen(gate, false)
		expect(FireGate.canFire(gate, 10.1, STATS)).toBe(true)
	end)

	it("follows a reload the server is running", function()
		local gate = FireGate.new()
		FireGate.syncAmmo(gate, 0, 30, 20)
		expect(FireGate.canFire(gate, 29.9, STATS)).toBe(false)
		expect(FireGate.canFire(gate, 30, STATS)).toBe(true)
	end)
end)

return nil
