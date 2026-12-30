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
		FireGate.pickAnswered(gate, 20.1, "B")
		expect(FireGate.canFire(gate, 20.1, STATS)).toBe(true)
	end)

	it("follows a reload the server is running", function()
		local gate = FireGate.new()
		FireGate.syncAmmo(gate, 0, 30, 20)
		expect(FireGate.canFire(gate, 29.9, STATS)).toBe(false)
		expect(FireGate.canFire(gate, 30, STATS)).toBe(true)
	end)
end)

-- "A" is held at the start, B and C are the other weapons. The server answers a pick by changing the held weapon, and
-- gives no answer to one it refuses or that changes nothing.
describe("FireGate: weapons picked faster than the server answers (#416)", function()
	local TIMEOUT = FireGate.PickTimeoutSeconds

	it("wants the held weapon again when it was asked for last, so A, B, A ends on A", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B")
		expect(FireGate.wanted(gate, 10.1, "A")).toBe("B") -- so A is worth a pick, and a second B isn't
		FireGate.pickSent(gate, 10.1, "A")
		expect(FireGate.wanted(gate, 10.2, "A")).toBe("A")
		expect(FireGate.wanted(gate, 10.3, "B")).toBe("A") -- B's answer came: passing by
	end)

	it("counts from the weapon asked for last until the server has answered that one", function()
		local gate = FireGate.new()
		expect(FireGate.wanted(gate, 10, "A")).toBe("A")
		FireGate.pickSent(gate, 10, "B")
		expect(FireGate.wanted(gate, 10.1, "A")).toBe("B")
		FireGate.pickSent(gate, 10.1, "C")
		FireGate.pickAnswered(gate, 10.3, "B") -- only passing by
		expect(FireGate.wanted(gate, 10.3, "B")).toBe("C")
		FireGate.pickAnswered(gate, 10.4, "C")
		expect(FireGate.wanted(gate, 10.4, "A")).toBe("A") -- settled: the server's weapon counts again
	end)

	it("holds fire until the last pick is answered, not the first", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B")
		FireGate.pickSent(gate, 10.1, "A")
		FireGate.pickAnswered(gate, 10.3, "B")
		expect(FireGate.canFire(gate, 10.3, STATS)).toBe(false)
		FireGate.pickAnswered(gate, 10.4, "A")
		expect(FireGate.canFire(gate, 10.4, STATS)).toBe(true)
	end)

	it("still waits for the later picks when an earlier one was for the same weapon", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B")
		FireGate.pickSent(gate, 10.1, "A")
		FireGate.pickSent(gate, 10.2, "B")
		FireGate.pickAnswered(gate, 10.3, "B") -- the first one
		FireGate.pickAnswered(gate, 10.4, "A")
		expect(FireGate.wanted(gate, 10.4, "A")).toBe("B")
		FireGate.pickAnswered(gate, 10.5, "B")
		expect(FireGate.wanted(gate, 10.5, "C")).toBe("C")
	end)

	it("keeps the picks on their way when another one is made between the answers", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B")
		FireGate.pickSent(gate, 10.1, "A")
		FireGate.pickSent(gate, 10.2, "B")
		FireGate.pickAnswered(gate, 10.3, "B")
		FireGate.pickSent(gate, 10.35, "A")
		FireGate.pickAnswered(gate, 10.4, "A") -- the second one
		FireGate.pickAnswered(gate, 10.5, "B")
		expect(FireGate.wanted(gate, 10.5, "B")).toBe("A")
		expect(FireGate.canFire(gate, 10.5, STATS)).toBe(false)
	end)

	it("waits from the last pick, not the first", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B")
		FireGate.pickSent(gate, 10.8, "A")
		expect(FireGate.wanted(gate, 11.2, "B")).toBe("A")
		expect(FireGate.canFire(gate, 11.2, STATS)).toBe(false)
	end)

	it("passes over a pick the server refused once a later one is answered", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B") -- refused
		FireGate.pickSent(gate, 10.1, "C")
		FireGate.pickAnswered(gate, 10.3, "C")
		expect(FireGate.wanted(gate, 10.3, "A")).toBe("A")
		expect(FireGate.canFire(gate, 10.3, STATS)).toBe(true)
	end)

	it("doesn't hold fire for picks that get no answer once you hold the last one asked for", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B")
		FireGate.pickSent(gate, 10.1, "A")
		FireGate.pickSent(gate, 10.2, "B") -- refused
		FireGate.pickSent(gate, 10.3, "A") -- the server holds A already
		FireGate.pickAnswered(gate, 10.4, "B")
		expect(FireGate.canFire(gate, 10.4, STATS)).toBe(false)
		FireGate.pickAnswered(gate, 10.5, "A")
		expect(FireGate.canFire(gate, 10.5, STATS)).toBe(true)
		expect(FireGate.wanted(gate, 10.5, "A")).toBe("A")
	end)

	it("goes back to the server's weapon when the first pick gets no answer in time", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B") -- refused
		expect(FireGate.wanted(gate, 10 + TIMEOUT - 0.01, "A")).toBe("B")
		expect(FireGate.wanted(gate, 10 + TIMEOUT, "A")).toBe("A")
		FireGate.pickSent(gate, 12, "B") -- asked for again
		FireGate.pickAnswered(gate, 12.1, "B")
		expect(FireGate.wanted(gate, 12.1, "C")).toBe("C") -- the old one is not still waiting
		expect(FireGate.canFire(gate, 12.1, STATS)).toBe(true)
	end)

	it("gives up on a pick sooner once it knows how fast the server answers", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B")
		FireGate.pickAnswered(gate, 10.05, "B") -- 0.05 s
		FireGate.pickSent(gate, 10.6, "A") -- refused: too many in a second
		local over = 10.6 + 0.05 + FireGate.PickSlackSeconds
		expect(FireGate.wanted(gate, over - 0.01, "B")).toBe("A")
		expect(FireGate.wanted(gate, over + 0.01, "B")).toBe("B") -- the swap button counts from the gun you see
		expect(FireGate.canFire(gate, over + 0.01, STATS)).toBe(false) -- the hold on fire is as long as before
		expect(FireGate.canFire(gate, 10.6 + TIMEOUT, STATS)).toBe(true)
	end)

	it("measures the answer time from the pick that was answered", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B") -- refused
		FireGate.pickSent(gate, 10.4, "C")
		FireGate.pickSent(gate, 10.45, "B")
		FireGate.pickAnswered(gate, 10.5, "C") -- 0.1 s
		FireGate.pickAnswered(gate, 10.55, "B") -- 0.1 s
		FireGate.pickSent(gate, 20, "A")
		local over = 20 + 0.1 + FireGate.PickSlackSeconds
		expect(FireGate.wanted(gate, over - 0.01, "B")).toBe("A")
		expect(FireGate.wanted(gate, over + 0.01, "B")).toBe("B")
	end)

	it("holds fire on a weapon passing by only as long as the last pick's answer can take", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B")
		FireGate.pickAnswered(gate, 10.3, "B") -- 0.3 s
		FireGate.pickSent(gate, 20, "A")
		FireGate.pickSent(gate, 20.1, "B") -- refused
		FireGate.pickAnswered(gate, 20.3, "A")
		local over = 20.1 + 0.3 + FireGate.PickSlackSeconds
		expect(FireGate.canFire(gate, over - 0.01, STATS)).toBe(false)
		expect(FireGate.canFire(gate, over + 0.01, STATS)).toBe(true)
	end)

	it("never waits longer than the timeout, however slow the last answer was", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B")
		FireGate.pickAnswered(gate, 13, "B")
		FireGate.pickSent(gate, 20, "A")
		expect(FireGate.wanted(gate, 20 + TIMEOUT, "B")).toBe("B")
	end)

	it("forgets its picks when the server changes the weapon by itself, as a weapon card does", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "A")
		FireGate.pickSent(gate, 10.1, "B")
		FireGate.pickAnswered(gate, 10.2, "C")
		expect(FireGate.wanted(gate, 10.2, "C")).toBe("C")
		expect(FireGate.canFire(gate, 10.2, STATS)).toBe(true)
	end)

	it("forgets its picks when the server goes back to the weapon it answered with before", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B")
		FireGate.pickAnswered(gate, 10.1, "B")
		FireGate.pickAnswered(gate, 11, "C") -- by itself
		FireGate.pickSent(gate, 12, "A")
		FireGate.pickAnswered(gate, 12.05, "B") -- by itself again
		expect(FireGate.wanted(gate, 12.05, "B")).toBe("B")
		expect(FireGate.canFire(gate, 12.05, STATS)).toBe(true)
	end)

	it("keeps the picks on their way when two answers come in one frame", function()
		-- with deferred signals both runs read the last value
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B")
		FireGate.pickSent(gate, 10.1, "A")
		FireGate.pickSent(gate, 10.2, "B")
		FireGate.pickAnswered(gate, 10.4, "A")
		FireGate.pickAnswered(gate, 10.4, "A")
		expect(FireGate.wanted(gate, 10.4, "A")).toBe("B")
		expect(FireGate.canFire(gate, 10.4, STATS)).toBe(false)
	end)

	it("keeps wanting the last pick when a reload on the weapon passing by ends the hold", function()
		local gate = FireGate.new()
		FireGate.pickSent(gate, 10, "B")
		FireGate.pickSent(gate, 10.1, "A")
		FireGate.pickAnswered(gate, 10.3, "B")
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
