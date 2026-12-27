--!strict
-- BotFill (#22): how many bots to add (positive) or remove (negative) at a moment of the round loop.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local BotConfig = require(ServerScriptService.Server.Bots.BotConfig)
local BotFill = require(ServerScriptService.Server.Bots.BotFill)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local MAX = BotConfig.MaxPlayers
local AFTER = BotConfig.FillAfterSeconds

local function decide(fields: { [string]: any }): number
	local given: { [string]: any } = {
		phase = "Intermission",
		waiting = true,
		waitedSeconds = 0,
		humans = 1,
		bots = 0,
		inMenu = 0,
	}
	for k, v in fields do
		given[k] = v
	end
	return BotFill.decide(given :: any)
end

describe("BotFill.decide", function()
	it("waits 5 s for other players, so a new player alone is in a fight before they leave (#330)", function()
		expect(BotConfig.FillAfterSeconds).toBe(5)
	end)

	it("leaves a player alone in the lobby for that wait, then fills every empty slot", function()
		expect(decide({ waitedSeconds = AFTER - 0.1 })).toBe(0)
		expect(decide({ waitedSeconds = AFTER })).toBe(MAX - 1)
	end)

	-- #135: `humans` counts players in the match (pressed PLAY); the wait counts from the first player in the server,
	-- so time spent in the menu is queue time and a late PLAY gets bots at once.
	it("adds no bot for players who only sit in the menu, however long they wait", function()
		expect(decide({ humans = 0, waitedSeconds = AFTER * 10 })).toBe(0)
		expect(decide({ humans = 0, bots = 3, waitedSeconds = AFTER * 10 })).toBe(-3)
		expect(decide({ humans = 1, waitedSeconds = AFTER * 10 })).toBe(MAX - 1)
	end)

	it("keeps a seat for each player still in the menu, so their late PLAY doesn't overfill the match", function()
		-- one player in the match, two in the menu: 3 bots, and room for both menu players
		expect(decide({ waitedSeconds = AFTER, inMenu = 2 })).toBe(MAX - 3)
		expect(decide({ waiting = false, humans = 2, inMenu = 1 })).toBe(MAX - 3)
		-- a player who opens the server's menu during the countdown gets a bot's seat back
		expect(decide({ waiting = false, humans = 2, bots = 4, inMenu = 1 })).toBe(-1)
	end)

	it("still gives a player alone in the match one bot to play, however many sit in the menu", function()
		expect(decide({ waitedSeconds = AFTER, inMenu = MAX - 1 })).toBe(1)
		expect(decide({ waitedSeconds = AFTER, inMenu = MAX - 1, bots = 1 })).toBe(0)
		expect(decide({ waitedSeconds = AFTER - 0.1, inMenu = MAX - 1 })).toBe(0)
		-- two in the match need no bot to start
		expect(decide({ waiting = false, humans = 2, inMenu = MAX - 2 })).toBe(0)
	end)

	it("fills the empty slots as soon as a countdown starts with 2 or more players", function()
		expect(decide({ waiting = false, humans = 2 })).toBe(MAX - 2)
		expect(decide({ waiting = false, humans = 2, bots = 4 })).toBe(0)
	end)

	it("adds no bot during a match: a leaver's slot is taken over instead", function()
		for _, phase in { "Round", "Draft", "MatchEnd" } do
			expect(decide({ phase = phase, waiting = false, humans = 3, bots = 0, waitedSeconds = 999 })).toBe(0)
		end
	end)

	it("makes room for a joining player by removing a bot, only in the lobby", function()
		expect(decide({ waiting = false, humans = 2, bots = 5 })).toBe(-1)
		-- on the podium a bot may be the match winner: the joiner waits a few seconds for the lobby
		expect(decide({ phase = "MatchEnd", waiting = false, humans = 2, bots = 5 })).toBe(0)
		-- mid-match a bot may hold a leaver's round wins: the joiner waits for the next match's lobby
		expect(decide({ phase = "Round", waiting = false, humans = 2, bots = 5 })).toBe(0)
		expect(decide({ phase = "Draft", waiting = false, humans = 2, bots = 5 })).toBe(0)
	end)

	it("removes every bot when no player is left", function()
		expect(decide({ phase = "Round", humans = 0, bots = 5 })).toBe(-5)
		expect(decide({ humans = 0, bots = 0 })).toBe(0)
	end)
end)

-- #135: a player who presses PLAY while the match is full gets a seat by removing a bot at the next safe point.
describe("BotFill.seatFor", function()
	local function bot(id: number, wins: number, takeover: boolean?, leads: boolean?): BotFill.SeatBot
		return { id = id, wins = wins, takeover = takeover == true, leads = leads == true }
	end

	it("mid-match frees only a fill bot with no round wins, the newest first", function()
		local bots = { bot(-1001, 2), bot(-1002, 0), bot(-1003, 0), bot(-1004, 1) }
		expect(BotFill.seatFor(bots, "Draft")).toBe(-1003)
		expect(BotFill.seatFor(bots, "Round")).toBe(-1003)
		-- a bot with wins would take them out of the race (the Leader, the Curses picked against it): nobody goes
		expect(BotFill.seatFor({ bot(-1001, 2), bot(-1004, 1) }, "Draft")).toBe(nil)
	end)

	it("never frees the Leader or the last round's winner mid-match", function()
		expect(BotFill.seatFor({ bot(-1001, 0, false, true), bot(-1002, 0) }, "Draft")).toBe(-1002)
		expect(BotFill.seatFor({ bot(-1001, 0, false, true) }, "Round")).toBe(nil)
	end)

	it("never frees a bot holding a leaver's slot mid-match", function()
		expect(BotFill.seatFor({ bot(-1001, 0, true), bot(-1002, 0) }, "Round")).toBe(-1002)
		expect(BotFill.seatFor({ bot(-1001, 0, true) }, "Draft")).toBe(nil)
	end)

	it("frees any bot in the lobby, where every slot starts again at 0 wins", function()
		expect(BotFill.seatFor({ bot(-1001, 0, true), bot(-1002, 0) }, "Intermission")).toBe(-1002)
		expect(BotFill.seatFor({ bot(-1001, 0, true, true) }, "Intermission")).toBe(-1001)
		expect(BotFill.seatFor({ bot(-1001, 3), bot(-1002, 1) }, "Intermission")).toBe(-1002)
	end)

	it("frees nobody with no bot, or on the podium (a bot there may be the match winner)", function()
		expect(BotFill.seatFor({}, "Round")).toBe(nil)
		expect(BotFill.seatFor({ bot(-1002, 0) }, "MatchEnd")).toBe(nil)
	end)
end)

describe("BotFill.takesOver", function()
	local function takes(fields: { [string]: any }): boolean
		local given: { [string]: any } =
			{ phase = "Round", participants = MAX, othersLeft = true, replacedBefore = false, hasStake = false }
		for k, v in fields do
			given[k] = v
		end
		return BotFill.takesOver(given :: any)
	end

	it("takes a leaver's slot mid-match while another player is still in", function()
		expect(takes({})).toBe(true)
		expect(takes({ phase = "Draft" })).toBe(true)
	end)

	it("leaves the slot alone outside a match, or when no other player is left", function()
		expect(takes({ phase = "Intermission" })).toBe(false)
		expect(takes({ phase = "MatchEnd" })).toBe(false)
		expect(takes({ othersLeft = false })).toBe(false)
	end)

	-- #135: MENU then PLAY then MENU again in one match: the second leave is a plain removal, so toggling adds one
	-- bot at most per player per match
	it("takes over a player's slot once per match when there is nothing to keep", function()
		expect(takes({ replacedBefore = true })).toBe(false)
		expect(takes({ replacedBefore = true, phase = "Draft" })).toBe(false)
	end)

	-- MENU (a bot took the slot), PLAY again, then wins rounds and leads: a real disconnect must not lose that
	it("takes over again when the slot has wins, cards or the Leader to keep", function()
		expect(takes({ replacedBefore = true, hasStake = true })).toBe(true)
		expect(takes({ replacedBefore = false, hasStake = true })).toBe(true)
		expect(takes({ replacedBefore = true, hasStake = true, othersLeft = false })).toBe(false)
	end)

	it("doesn't take over past a full match, so leaving and rejoining can't keep adding bots", function()
		-- a rejoiner comes back as a new participant, so the match can hold one more than MaxPlayers
		expect(takes({ participants = MAX + 1 })).toBe(false)
	end)
end)

-- #168: when the lobby has a bot too many (a player joined), the bot that leaves.
describe("BotFill.toRemove", function()
	it("removes the bot with the fewest round wins", function()
		expect(BotFill.toRemove({ { id = -1001, wins = 2 }, { id = -1002, wins = 0 }, { id = -1003, wins = 1 } })).toBe(
			-1002
		)
	end)

	it("removes the lowest id (the newest bot: ids count down) on a tie, whatever the list order", function()
		expect(BotFill.toRemove({ { id = -1001, wins = 0 }, { id = -1003, wins = 0 }, { id = -1002, wins = 0 } })).toBe(
			-1003
		)
		expect(BotFill.toRemove({ { id = -1003, wins = 0 }, { id = -1001, wins = 0 }, { id = -1002, wins = 0 } })).toBe(
			-1003
		)
		-- fewest wins comes before the id: the newest bot holding a leaver's win stays
		expect(BotFill.toRemove({ { id = -1003, wins = 1 }, { id = -1001, wins = 0 } })).toBe(-1001)
	end)

	it("removes nobody when there is no bot", function()
		expect(BotFill.toRemove({})).toBe(nil)
	end)
end)
