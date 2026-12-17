--!strict
-- Who is in the match (#135): a player who joins sits in the main menu, out of the match, until their client sends
-- SetReady { ready = true } (PLAY). Opening the menu again sends { ready = false } and takes them out. The server
-- rate limits the request, parses it strictly and ignores repeats.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local MatchEntry = require(ServerScriptService.Server.Rounds.MatchEntry)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("MatchEntry.parse", function()
	it("takes exactly { ready = true } or { ready = false }", function()
		expect(MatchEntry.parse({ ready = true })).toBe(true)
		expect(MatchEntry.parse({ ready = false })).toBe(false)
	end)

	it("refuses anything else", function()
		local bad: { any } = {
			nil,
			true,
			1,
			"ready",
			0 / 0,
			{},
			{ ready = 1 },
			{ ready = "true" },
			{ ready = 0 / 0 },
			{ ready = { true } },
			{ ready = true, extra = 1 },
			{ true },
			{ Ready = true },
			Instance.new("Folder"),
		}
		for i = 1, 14 do
			expect(MatchEntry.parse(bad[i])).toBe(nil)
		end
	end)

	it("refuses a table with a metatable, even one that would answer ready", function()
		local sneaky = setmetatable({}, {
			__index = function()
				return true
			end,
		})
		expect(MatchEntry.parse(sneaky)).toBe(nil)
		local throws = setmetatable({ ready = true }, {
			__index = function()
				error("boom")
			end,
			__iter = function()
				error("boom")
			end,
		})
		expect(MatchEntry.parse(throws)).toBe(nil)
	end)
end)

describe("MatchEntry.decide", function()
	it("puts a player out of the match in on PLAY", function()
		expect(MatchEntry.decide(false, true)).toBe("Join")
	end)

	it("takes a player in the match out when they open the menu", function()
		expect(MatchEntry.decide(true, false)).toBe("Leave")
	end)

	it("ignores repeats: PLAY while in, menu while out", function()
		expect(MatchEntry.decide(true, true)).toBe("Ignore")
		expect(MatchEntry.decide(false, false)).toBe("Ignore")
	end)
end)

describe("MatchEntry.request", function()
	it("joins on a first PLAY and leaves on the menu", function()
		local limit = MatchEntry.newLimit()
		expect((MatchEntry.request(limit, false, { ready = true }, 10))).toBe("Join")
		expect((MatchEntry.request(limit, true, { ready = false }, 12))).toBe("Leave")
	end)

	it("refuses a bad payload before the rules, and says why", function()
		local action, reason = MatchEntry.request(MatchEntry.newLimit(), false, { ready = "yes" }, 10)
		expect(action).toBe("Ignore")
		expect(reason).toBe("BadPayload")
	end)

	it("says a repeat is a repeat", function()
		local action, reason = MatchEntry.request(MatchEntry.newLimit(), true, { ready = true }, 10)
		expect(action).toBe("Ignore")
		expect(reason).toBe("Repeat")
	end)

	it("rate limits before reading the payload, per player, and lets requests through again a second later", function()
		local limit = MatchEntry.newLimit()
		for _ = 1, MatchEntry.RequestsPerSecond do
			MatchEntry.request(limit, true, { ready = true }, 10)
		end
		local action, reason = MatchEntry.request(limit, false, { ready = true }, 10.5)
		expect(action).toBe("Ignore")
		expect(reason).toBe("RateLimited")
		-- a bad payload over the limit is still counted as rate limited, not parsed
		local _, again = MatchEntry.request(limit, false, 0 / 0, 10.9)
		expect(again).toBe("RateLimited")
		-- another player's limit is their own
		expect((MatchEntry.request(MatchEntry.newLimit(), false, { ready = true }, 10.5))).toBe("Join")
		-- a second later the window is fresh
		expect((MatchEntry.request(limit, false, { ready = true }, 11.1))).toBe("Join")
	end)

	it(
		"still reads the wish of a rate-limited request, so the latest one can be applied when the window reopens",
		function()
			local limit = MatchEntry.newLimit()
			for _ = 1, MatchEntry.RequestsPerSecond do
				MatchEntry.request(limit, true, { ready = true }, 10)
			end
			local action, reason, wish = MatchEntry.request(limit, true, { ready = false }, 10.3)
			expect(action).toBe("Ignore")
			expect(reason).toBe("RateLimited")
			expect(wish).toBe(false)
			local _, _, bad = MatchEntry.request(limit, true, { ready = "no" }, 10.4)
			expect(bad).toBe(nil)
			expect(MatchEntry.reopensAt(limit)).toBe(11)
		end
	)

	it("allows a menu open and a PLAY inside one second (the fastest honest use)", function()
		expect(MatchEntry.RequestsPerSecond >= 2).toBe(true)
		local limit = MatchEntry.newLimit()
		expect((MatchEntry.request(limit, true, { ready = false }, 10))).toBe("Leave")
		expect((MatchEntry.request(limit, false, { ready = true }, 10.4))).toBe("Join")
	end)

	it("fails closed on a NaN clock", function()
		local limit = MatchEntry.newLimit()
		local action = MatchEntry.request(limit, false, { ready = true }, 0 / 0)
		expect(action).toBe("Ignore")
	end)
end)
