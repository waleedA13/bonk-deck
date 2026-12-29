--!strict
-- Spec for src/client/ui/CardBar/HandSync.luau: the hand the server says you hold, less the plays still on their way
-- (#105). The contract is Types.HandStatePayload's.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local HandSync = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardBar.HandSync)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function dealt(cards: { string }, character: string?): HandSync.Sync
	local sync = HandSync.new()
	HandSync.receive(sync, { cards = cards, character = character })
	return sync
end

local function expectShown(sync: HandSync.Sync, cards: { string }, character: string?)
	local ids, hero = HandSync.shown(sync)
	expect(ids).toEqual(cards)
	expect(hero).toBe(character)
end

describe("HandSync, a deal", function()
	it("shows nothing before the first deal", function()
		expectShown(HandSync.new(), {}, nil)
	end)

	it("shows the dealt cards and the character card", function()
		expectShown(dealt({ "A", "B" }, "Hero"), { "A", "B" }, "Hero")
	end)

	it("replaces the whole hand, so an empty one clears the bar", function()
		local sync = dealt({ "A", "B" }, "Hero")
		HandSync.receive(sync, { cards = {} })
		expectShown(sync, {}, nil)
	end)
end)

describe("HandSync, a play on its way", function()
	it("numbers the requests 1, 2, 3 across deals", function()
		local sync = dealt({ "A", "B" })
		expect(HandSync.play(sync, "A")).toEqual({ cardId = "A", request = 1 })
		expect(HandSync.play(sync, "B")).toEqual({ cardId = "B", request = 2 })
		HandSync.receive(sync, { cards = { "C" } })
		expect(HandSync.play(sync, "C")).toEqual({ cardId = "C", request = 3 })
	end)

	it("names who a Curse is thrown at, and nobody for an Upgrade", function()
		local sync = dealt({ "A", "B" })
		expect(HandSync.play(sync, "A", -4)).toEqual({ cardId = "A", request = 1, target = -4 })
		expect(HandSync.play(sync, "B").target).toBeNil() -- the server refuses an Upgrade with a target
	end)

	it("hides one copy of the card", function()
		local sync = dealt({ "A", "A", "B" })
		HandSync.play(sync, "A")
		expectShown(sync, { "A", "B" }, nil)
	end)

	it("hides the character card and keeps the others", function()
		local sync = dealt({ "A" }, "Hero")
		HandSync.play(sync, "Hero")
		expectShown(sync, { "A" }, nil)
	end)

	it("keeps a second play hidden when the first is answered", function()
		local sync = dealt({ "A", "B", "C" })
		HandSync.play(sync, "A")
		HandSync.play(sync, "B")
		HandSync.receive(sync, { cards = { "B", "C" }, answers = 1 })
		expectShown(sync, { "C" }, nil)
		HandSync.receive(sync, { cards = { "C" }, answers = 2 })
		expectShown(sync, { "C" }, nil)
	end)

	it("keeps the second of two copies hidden when the first is answered", function()
		local sync = dealt({ "A", "A" })
		HandSync.play(sync, "A")
		HandSync.play(sync, "A")
		HandSync.receive(sync, { cards = { "A" }, answers = 1 })
		expectShown(sync, {}, nil)
	end)

	it("brings a refused card back", function()
		local sync = dealt({ "A", "B" }, "Hero")
		HandSync.play(sync, "Hero")
		HandSync.receive(sync, { cards = { "A", "B" }, character = "Hero", answers = 1, refused = "NotAlive" })
		expectShown(sync, { "A", "B" }, "Hero")
	end)
end)

describe("HandSync, a play that gets no answer", function()
	it("comes back when a later play is answered", function()
		local sync = dealt({ "A", "B" })
		HandSync.play(sync, "A") -- over the rate limit: no reply
		HandSync.play(sync, "B")
		HandSync.receive(sync, { cards = { "A" }, answers = 2 })
		expectShown(sync, { "A" }, nil)
	end)

	it("is forgotten on a deal", function()
		local sync = dealt({ "A" })
		HandSync.play(sync, "A")
		HandSync.receive(sync, { cards = { "A", "B" } })
		expectShown(sync, { "A", "B" }, nil)
	end)

	it("comes back when the wait is given up, alone", function()
		local sync = dealt({ "A", "B", "C" })
		HandSync.play(sync, "A")
		HandSync.play(sync, "B")
		expect(HandSync.giveUp(sync, 1)).toBe(true)
		expectShown(sync, { "A", "C" }, nil)
	end)

	it("changes nothing when the play was answered before the wait ended", function()
		local sync = dealt({ "A", "B" })
		HandSync.play(sync, "A")
		HandSync.receive(sync, { cards = { "B" }, answers = 1 })
		expect(HandSync.giveUp(sync, 1)).toBe(false)
		expectShown(sync, { "B" }, nil)
	end)

	it("gives up only the play it is asked about, not a later one", function()
		local sync = dealt({ "A", "B" })
		HandSync.play(sync, "A")
		HandSync.play(sync, "B")
		HandSync.receive(sync, { cards = { "B" }, answers = 1 })
		expect(HandSync.giveUp(sync, 1)).toBe(false) -- A's wait ends while B is still on its way
		expectShown(sync, {}, nil)
		expect(HandSync.giveUp(sync, 2)).toBe(true)
		expectShown(sync, { "B" }, nil)
	end)

	it("takes a late answer as the server's word", function()
		local sync = dealt({ "A", "B" })
		HandSync.play(sync, "A")
		HandSync.giveUp(sync, 1)
		HandSync.receive(sync, { cards = { "B" }, answers = 1 })
		expectShown(sync, { "B" }, nil)
	end)

	it("waits about 2 seconds", function()
		expect(HandSync.WAIT_SECONDS).toBe(2)
	end)
end)

describe("HandSync.receive, which card was refused", function()
	it("names the card of a refused play", function()
		local sync = dealt({ "A", "B" })
		HandSync.play(sync, "A")
		HandSync.play(sync, "B")
		expect(HandSync.receive(sync, { cards = { "A", "B" }, answers = 1, refused = "AddsNothing" })).toBe("A")
		expect(HandSync.receive(sync, { cards = { "A", "B" }, answers = 2, refused = "AddsNothing" })).toBe("B")
	end)

	it("names nothing for a play that stood, or a deal", function()
		local sync = dealt({ "A", "B" })
		HandSync.play(sync, "A")
		expect(HandSync.receive(sync, { cards = { "B" }, answers = 1 })).toBeNil()
		HandSync.play(sync, "B")
		expect(HandSync.receive(sync, { cards = { "C" } })).toBeNil()
	end)

	it("names nothing when nobody waits for that answer any more", function()
		local sync = dealt({ "A" })
		HandSync.play(sync, "A")
		HandSync.giveUp(sync, 1)
		expect(HandSync.receive(sync, { cards = { "A" }, answers = 1, refused = "NotAlive" })).toBeNil()
	end)
end)

describe("HandSync.shown", function()
	it("leaves the server's hand as it was", function()
		local cards = { "A", "B" }
		local sync = dealt(cards)
		HandSync.play(sync, "A")
		HandSync.shown(sync)
		expect(cards).toEqual({ "A", "B" })
	end)
end)
