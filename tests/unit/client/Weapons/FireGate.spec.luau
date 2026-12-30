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
		FireGate.pickSent(gate, 10, "B")
		expect(FireGate.canFire(gate, 10.5, STATS)).toBe(false)
		expect(FireGate.canFire(gate, 10 + FireGate.PickTimeoutSeconds, STATS)).toBe(true)

		FireGate.pickSent(gate, 20, "B")
		FireGate.pickAnswered(gate, "B")
		expect(FireGate.canFire(gate, 20.1, STATS)).toBe(true)
	end)

	it("follows a reload the server is running", function()
		local gate = FireGate.new()
		FireGate.syncAmmo(gate, 0, 30, 20)
		expect(FireGate.canFire(gate, 29.9, STATS)).toBe(false)
		expect(FireGate.canFire(gate, 30, STATS)).toBe(true)
	end)
end)

-- A pick is asked for only when it isn't the weapon FireGate.wanted names. "A" is held, and B and C are the other weapons.
describe("FireGate: weapons picked faster than the server answers (#416)", function()
	local TIMEOUT = FireGate.PickTimeoutSeconds

	it("wants the weapon asked for last, not the held one, so A, B, A ends on A", function()
		local gate = FireGate.new()
		expect(FireGate.wanted(gate, 10, "A")).toBe("A")
		FireGate.pickSent(gate, 10, "B")
		expect(FireGate.wanted(gate, 10.1, "A")).toBe("B") -- so A is a new pick, and goes to the server
		FireGate.pickSent(gate, 10.1, "A")
		expect(FireGate.wanted(gate, 10.2, "A")).toBe("A")
		FireGate.pickAnswered(gate, "B")
		expect(FireGate.wanted(gate, 10.3, "B")).toBe("A") -- B is only passing by
		FireGate.pickAnswered(gate, "A")
		expect(FireGate.wanted(gate, 10.4, "A")).toBe("A")
	end)

	it("holds fire until the last pick is answered, not the first", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B")
		FireGate.pickSent(gate, 10.1, "A")
		FireGate.pickAnswered(gate, "B")
		expect(FireGate.canFire(gate, 10.3, STATS)).toBe(false)
		FireGate.pickAnswered(gate, "A")
		expect(FireGate.canFire(gate, 10.4, STATS)).toBe(true)
	end)

	it("still waits for the later picks when an earlier one was for the same weapon", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B")
		FireGate.pickSent(gate, 10.1, "A")
		FireGate.pickSent(gate, 10.2, "B")
		FireGate.pickAnswered(gate, "B") -- the first one
		FireGate.pickAnswered(gate, "A")
		expect(FireGate.wanted(gate, 10.4, "A")).toBe("B") -- pressing A now is a new pick
		FireGate.pickAnswered(gate, "B")
		expect(FireGate.wanted(gate, 10.5, "B")).toBe("B")
		expect(FireGate.wanted(gate, 10.5, "C")).toBe("C") -- settled: the server's weapon counts again
	end)

	it("passes over a pick the server refused once a later one is answered", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B") -- refused: no answer
		FireGate.pickSent(gate, 10.1, "C")
		FireGate.pickAnswered(gate, "C")
		expect(FireGate.wanted(gate, 10.3, "A")).toBe("A")
		expect(FireGate.canFire(gate, 10.3, STATS)).toBe(true)
	end)

	it("doesn't hold fire for picks that get no answer once you hold the last one asked for", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B")
		FireGate.pickSent(gate, 10.1, "A")
		FireGate.pickSent(gate, 10.2, "B") -- refused: too many in a second
		FireGate.pickSent(gate, 10.3, "A") -- the server holds A already
		FireGate.pickAnswered(gate, "B")
		expect(FireGate.canFire(gate, 10.4, STATS)).toBe(false)
		FireGate.pickAnswered(gate, "A")
		expect(FireGate.canFire(gate, 10.5, STATS)).toBe(true)
		expect(FireGate.wanted(gate, 10.5, "A")).toBe("A")
	end)

	it("goes back to the server's weapon when the last pick gets no answer in time", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B")
		expect(FireGate.wanted(gate, 10 + TIMEOUT - 0.01, "A")).toBe("B")
		expect(FireGate.wanted(gate, 10 + TIMEOUT, "A")).toBe("A") -- so B can be asked for again
		FireGate.pickSent(gate, 12, "C")
		FireGate.pickAnswered(gate, "C")
		expect(FireGate.wanted(gate, 12.1, "C")).toBe("C")
		expect(FireGate.canFire(gate, 12.1, STATS)).toBe(true)
	end)

	it("forgets its picks when the server changes the weapon by itself, as a new match does", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B")
		FireGate.pickSent(gate, 10.1, "C")
		FireGate.pickAnswered(gate, "A")
		expect(FireGate.wanted(gate, 10.2, "A")).toBe("A") -- so C can be asked for again at once
		expect(FireGate.canFire(gate, 10.2, STATS)).toBe(true)
	end)

	it("keeps wanting the last pick when a reload on the weapon passing by ends the hold", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B")
		FireGate.pickSent(gate, 10.1, "A")
		FireGate.pickAnswered(gate, "B")
		FireGate.syncReload(gate, 11) -- B is reloading
		expect(FireGate.wanted(gate, 10.3, "B")).toBe("A")
	end)
end)

describe("FireGate: a reload you start yourself (#351)", function()
	it("asks only with shots missing, no reload running and no answer on its way", function()
		local gate = FireGate.new()
		expect(FireGate.canReload(gate, 10, STATS)).toBe(false) -- full
		FireGate.take(gate, 10, STATS)
		expect(FireGate.canReload(gate, 10, STATS)).toBe(true)
		FireGate.reloadSent(gate, 10)
		expect(FireGate.canReload(gate, 10.1, STATS)).toBe(false) -- pressed twice
		FireGate.syncReload(gate, 12)
		expect(FireGate.canReload(gate, 11.9, STATS)).toBe(false)
		expect(FireGate.canReload(gate, 12, STATS)).toBe(false) -- full again
	end)

	it("doesn't ask while an empty magazine reloads by itself, or while a weapon pick waits for the server", function()
		local empty = FireGate.new()
		for i = 1, STATS.magSize do
			FireGate.take(empty, 10 + i, STATS)
		end
		expect(FireGate.canReload(empty, 10 + STATS.magSize, STATS)).toBe(false)

		local swapping = FireGate.new()
		FireGate.take(swapping, 10, STATS)
		FireGate.pickSent(swapping, 10, "B")
		expect(FireGate.canReload(swapping, 10.1, STATS)).toBe(false)
	end)

	it("holds fire from the press until the server's reload ends, though shots are left", function()
		local gate = FireGate.new()
		FireGate.take(gate, 10, STATS)
		FireGate.reloadSent(gate, 10.3)
		expect(FireGate.canFire(gate, 10.4, STATS)).toBe(false) -- the answer is on its way
		FireGate.syncReload(gate, 10.6) -- a short reload: over before the press would have been given up
		expect(FireGate.canFire(gate, 10.59, STATS)).toBe(false)
		expect(FireGate.canFire(gate, 10.6, STATS)).toBe(true)
		expect(FireGate.ammo(gate, 10.6, STATS)).toBe(STATS.magSize)
	end)

	it("keeps holding fire when the server's shots left arrive during the reload", function()
		local gate = FireGate.new()
		FireGate.take(gate, 10, STATS)
		FireGate.syncReload(gate, 12)
		expect(FireGate.ammo(gate, 10.1, STATS)).toBe(STATS.magSize - 1)
		FireGate.syncAmmo(gate, STATS.magSize - 1, 12, 10 + QUIET)
		expect(FireGate.canFire(gate, 11.9, STATS)).toBe(false)
		expect(FireGate.ammo(gate, 11.9, STATS)).toBe(STATS.magSize - 1)
		expect(FireGate.ammo(gate, 12, STATS)).toBe(STATS.magSize)
	end)

	it("fires on when the server doesn't start one", function()
		local gate = FireGate.new()
		FireGate.take(gate, 10, STATS)
		FireGate.reloadSent(gate, 11)
		expect(FireGate.canFire(gate, 11 + QUIET, STATS)).toBe(true)
	end)
end)

describe("FireGate semi-automatic fire (#177)", function()
	it("repeats while held for an automatic weapon on every input", function()
		local gate = FireGate.new()
		expect(FireGate.wantsShot(gate, 10, true, false, false)).toBe(true)
		expect(FireGate.wantsShot(gate, 10, true, false, true)).toBe(true)
		expect(FireGate.wantsShot(gate, 10, false, false, false)).toBe(false)
	end)

	it("fires a semi-automatic weapon once per press on keyboard, mouse and gamepad, not while held", function()
		local gate = FireGate.new()
		expect(FireGate.wantsShot(gate, 10, true, true, false)).toBe(false) -- held with no press
		FireGate.pressed(gate, 10)
		expect(FireGate.wantsShot(gate, 10, true, true, false)).toBe(true)
		FireGate.take(gate, 10, STATS)
		expect(FireGate.wantsShot(gate, 10.01, true, true, false)).toBe(false) -- the press is spent
	end)

	it("repeats a semi-automatic weapon while held on touch, so phone players don't tap-spam", function()
		local gate = FireGate.new()
		expect(FireGate.wantsShot(gate, 10, true, true, true)).toBe(true)
		expect(FireGate.wantsShot(gate, 10, false, true, true)).toBe(false)
	end)

	it("keeps a press made just before the weapon is ready, and drops one that is too old", function()
		local gate = FireGate.new()
		FireGate.pressed(gate, 10)
		expect(FireGate.wantsShot(gate, 10 + FireGate.PressBufferSeconds, false, true, false)).toBe(true)
		expect(FireGate.wantsShot(gate, 10 + FireGate.PressBufferSeconds + 0.01, false, true, false)).toBe(false)
	end)
end)

return nil
