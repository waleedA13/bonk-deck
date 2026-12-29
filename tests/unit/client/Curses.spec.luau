--!strict
-- Who a thrown Curse is on and who is immune, from the server's AimedCurse (#109).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Curses = require(StarterPlayer.StarterPlayerScripts.Client.Curses)

local describe, it, expect, afterEach = JestGlobals.describe, JestGlobals.it, JestGlobals.expect, JestGlobals.afterEach

afterEach(function()
	Curses.reset()
end)

local function butter(target: number, more: { [string]: any }): any
	local payload: { [string]: any } =
		{ target = target, cardId = "ButterFingers", endsAt = 50, usesLeft = 2, immune = false }
	for key, value in more do
		payload[key] = value
	end
	return payload
end

describe("Curses", function()
	it("keeps the last word on each player, until nothing is left on them", function()
		Curses.receive(butter(-4, {}))
		Curses.receive(butter(7, { immune = true }))
		expect(Curses.running(-4, 10)).toBe("ButterFingers")
		expect(Curses.running(-4, 50)).toBeNil() -- the server doesn't say when it runs out
		expect(Curses.immune(-4)).toBe(false)
		expect(Curses.immune(7)).toBe(true)
		Curses.receive({ target = 7, immune = true })
		expect(Curses.running(7, 10)).toBeNil()
		expect(Curses.immune(7)).toBe(true)
		Curses.receive({ target = 7, immune = false }) -- the round is over
		expect(Curses.immune(7)).toBe(false)
		expect(Curses.running(-4, 10)).toBe("ButterFingers")
	end)

	it("knows who the last throw of a card landed on, also after a reload used it", function()
		Curses.receive(butter(-4, { by = 7 }))
		Curses.receive(butter(-4, { usesLeft = 1 }))
		Curses.receive(butter(-5, { by = 8 }))
		expect(Curses.thrownAt(7, "ButterFingers")).toBe(-4)
		expect(Curses.thrownAt(8, "ButterFingers")).toBe(-5)
		expect(Curses.thrownAt(7, "SauceTrail")).toBeNil()
		expect(Curses.thrownAt(9, "ButterFingers")).toBeNil()
	end)

	it("tells everyone who listens, and a late one what holds now, not as a new throw", function()
		local early, late = {}, {}
		Curses.listen(function(on)
			table.insert(early, on)
		end)
		Curses.receive(butter(-4, { by = 7 }))
		Curses.listen(function(on)
			table.insert(late, on)
		end)
		expect(#early).toBe(1)
		expect(early[1].by).toBe(7)
		expect(#late).toBe(1)
		expect(late[1].target).toBe(-4)
		expect(late[1].by).toBeNil()
	end)

	it("waits for the thrown card to hit, also when it first waits its turn in the thrower's hand", function()
		local done = {}
		local function hit(target: number)
			Curses.whenHit(target, function()
				done[target] = true
			end)
		end
		Curses.receive(butter(-4, { by = 7 }))
		Curses.receive(butter(-5, {})) -- a use, not a throw
		hit(-4)
		hit(-5)
		expect(done).toEqual({ [-5] = true })
		Curses.receive(butter(-6, { by = 7 }))
		Curses.arrives(-6, 0.1)
		hit(-6)
		Curses.arrives(-6, 0.4) -- the server's CardPlayed comes just after, and says it has to wait
		task.wait(0.25)
		expect(done[-6]).toBeNil()
		task.wait(0.35)
		expect(done[-6]).toBe(true)
	end)

	it("ignores anything that isn't one", function()
		local heard = 0
		Curses.listen(function()
			heard += 1
		end)
		for _, payload in
			{ false, 3, {}, { target = "7", immune = true }, { target = 0 / 0, immune = true }, { target = 7 } } :: { any }
		do
			Curses.receive(payload)
		end
		expect(heard).toBe(0)
	end)
end)
