--!strict
-- One draft's state (#16): stored offers per player, pick checks, the auto-pick and the PickCard payload check.
-- This is the server check behind every card pick (HANDOFF rule 9).
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local DraftSession = require(ServerScriptService.Server.Draft.DraftSession)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local ENDS_AT = 100

local function isCurse(id: string): boolean
	return id == "Slow" or id == "Trail"
end

-- Player 1 is offered A, B, C (1 pick); player 2 Trail, D, E, F (2 picks, last place).
local function session(): DraftSession.Session
	local s = DraftSession.new(ENDS_AT)
	DraftSession.deal(s, 1, { "A", "B", "C" }, 1)
	DraftSession.deal(s, 2, { "Trail", "D", "E", "F" }, 2)
	return s
end

local function pick(s: DraftSession.Session?, id: number, cardId: string, now: number?): string
	local ok, reason = DraftSession.pick(s, id, cardId, now or 50)
	return if ok then "ok" else reason :: string
end

describe("DraftSession.pick", function()
	it("accepts a card from the player's own offers", function()
		expect(pick(session(), 1, "B")).toBe("ok")
	end)

	it("refuses another player's offer and a real card that wasn't offered", function()
		local s = session()
		expect(pick(s, 1, "D")).toBe("NotOffered")
		expect(pick(s, 1, "Zoomies")).toBe("NotOffered")
		expect(pick(s, 1, "")).toBe("NotOffered")
	end)

	it("refuses the same card twice and a 2nd pick with 1 allowed", function()
		local s = session()
		expect(pick(s, 1, "A")).toBe("ok")
		expect(pick(s, 1, "A")).toBe("AlreadyPicked")
		expect(pick(s, 1, "B")).toBe("NoPicksLeft")
	end)

	it("lets last place take 2 different cards", function()
		local s = session()
		expect(pick(s, 2, "D")).toBe("ok")
		expect(pick(s, 2, "D")).toBe("AlreadyPicked")
		expect(pick(s, 2, "Trail")).toBe("ok")
		expect(pick(s, 2, "E")).toBe("NoPicksLeft")
	end)

	it("refuses every pick once the draft is closed or past its end", function()
		local s = session()
		expect(pick(s, 1, "A", ENDS_AT + 0.01)).toBe("Closed")
		DraftSession.close(s)
		expect(pick(s, 1, "A", 0)).toBe("Closed")
	end)

	it("fails closed on a NaN time", function()
		expect(pick(session(), 1, "A", 0 / 0)).toBe("Closed")
	end)

	it("refuses a player with no seat, and any pick with no draft", function()
		expect(pick(session(), 3, "A")).toBe("NoDraft")
		expect(pick(nil, 1, "A")).toBe("NoDraft")
	end)
end)

describe("DraftSession.autoPick", function()
	it("fills only the unused picks, Upgrades first in offer order, then Curses", function()
		local s = session()
		DraftSession.close(s)
		expect(DraftSession.autoPick(s, 1, isCurse)).toEqual({ "A" })
		expect(DraftSession.autoPick(s, 2, isCurse)).toEqual({ "D", "E" })

		local partial = session()
		expect(pick(partial, 2, "E")).toBe("ok")
		expect(DraftSession.autoPick(partial, 2, isCurse)).toEqual({ "D" })

		local cursesLeft = DraftSession.new(ENDS_AT)
		DraftSession.deal(cursesLeft, 3, { "Slow", "G" }, 2)
		expect(DraftSession.autoPick(cursesLeft, 3, isCurse)).toEqual({ "G", "Slow" })
	end)

	it("returns nothing for a full seat or a player with no seat", function()
		local s = session()
		expect(pick(s, 1, "C")).toBe("ok")
		expect(DraftSession.autoPick(s, 1, isCurse)).toEqual({})
		expect(DraftSession.autoPick(s, 9, isCurse)).toEqual({})
		expect(pick(s, 1, "A")).toBe("NoPicksLeft")
	end)

	it("skips a card whose type check throws, so one bad card can't stop the close", function()
		local s = DraftSession.new(ENDS_AT)
		DraftSession.deal(s, 1, { "Gone", "A", "B" }, 2)
		DraftSession.deal(s, 2, { "C" }, 1)
		local function throwsOnGone(id: string): boolean
			if id == "Gone" then
				error("no such card")
			end
			return false
		end
		expect(DraftSession.autoPick(s, 1, throwsOnGone)).toEqual({ "A", "B" })
		expect(DraftSession.autoPick(s, 2, throwsOnGone)).toEqual({ "C" })
	end)
end)

describe("DraftSession.deal", function()
	it("deals once per player: a second deal changes nothing and keeps the picks already made", function()
		local s = session()
		expect(pick(s, 1, "A")).toBe("ok")
		expect(DraftSession.deal(s, 1, { "X", "Y" }, 2)).toBe(false)
		expect(DraftSession.offersOf(s, 1)).toEqual({ "A", "B", "C" })
		expect(pick(s, 1, "B")).toBe("NoPicksLeft")
		expect(pick(s, 1, "X")).toBe("NotOffered")
		expect(DraftSession.deal(s, 3, { "X" }, 1)).toBe(true)
	end)
end)

describe("DraftSession.drop and offersOf", function()
	it("shows a player's own offers and forgets them when they leave", function()
		local s = session()
		expect(DraftSession.offersOf(s, 2)).toEqual({ "Trail", "D", "E", "F" })
		DraftSession.drop(s, 2)
		expect(DraftSession.offersOf(s, 2)).toBe(nil)
		expect(pick(s, 2, "D")).toBe("NoDraft")
	end)

	it("keeps its own copy of the offers", function()
		local offers = { "A", "B" }
		local s = DraftSession.new(ENDS_AT)
		DraftSession.deal(s, 1, offers, 1)
		offers[1] = "Zoomies"
		expect(pick(s, 1, "Zoomies")).toBe("NotOffered")
		expect(table.isfrozen(DraftSession.offersOf(s, 1) :: any)).toBe(true)
	end)
end)

describe("DraftSession.parsePick", function()
	it("accepts exactly { cardId = <string of at most 64 characters> }", function()
		expect(DraftSession.parsePick({ cardId = "Zoomies" })).toBe("Zoomies")
		expect(DraftSession.parsePick({ cardId = string.rep("a", 64) })).toBe(string.rep("a", 64))
	end)

	it("refuses anything else without throwing", function()
		local bad: { any } = {
			"Zoomies",
			42,
			0 / 0,
			true,
			Instance.new("Folder"),
			{},
			{ cardId = 42 },
			{ cardId = 0 / 0 },
			{ cardId = { "Zoomies" } },
			{ cardId = string.rep("a", 65) },
			{ cardId = string.rep("a", 1024 * 1024) },
			{ cardId = "Zoomies", playerId = 1 },
			{ card = "Zoomies" },
			{ "Zoomies" },
			"\255\254",
			{ cardId = "\255\254" },
			setmetatable({}, {
				__index = function()
					return "Zoomies"
				end,
			}),
			setmetatable({ cardId = "Zoomies" }, {}),
			setmetatable({ cardId = "Zoomies" }, { __metatable = false }),
			setmetatable({}, {
				__iter = function()
					error("iterating a hostile table")
				end,
			}),
		}
		for index, payload in bad do
			-- Only says whether it was accepted: the raw value may be bytes a test report can't carry.
			expect(`{index} accepted={DraftSession.parsePick(payload) ~= nil}`).toBe(`{index} accepted=false`)
		end
		expect(DraftSession.parsePick(nil)).toBe(nil)
	end)
end)

return nil
