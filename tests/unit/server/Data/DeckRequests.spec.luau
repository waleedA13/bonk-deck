--!strict
-- SaveDeck requests (#104): the payload is parsed strictly before anything reads it, each player is rate limited,
-- and every request the limit lets through gets an answer.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local DeckRequests = require(ServerScriptService.Server.Data.DeckRequests)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function fakePlayer(userId: number): Player
	return ({ Name = `P{userId}`, UserId = userId } :: any) :: Player
end

local function cards(n: number): { string }
	local list = {}
	for i = 1, n do
		list[i] = if i % 2 == 0 then "Zoomies" else "ExtraCrispy"
	end
	return list
end

describe("DeckRequests.parse", function()
	it("reads { slot, cards } into the slot and a fresh list of ids", function()
		local payload = { slot = 1, cards = cards(25) }
		local slot, list = DeckRequests.parse(payload)
		expect(slot).toBe(1)
		expect(list).toEqual(cards(25))
		expect(list).never.toBe(payload.cards)
		expect(select(2, DeckRequests.parse({ slot = 1, cards = {} }))).toEqual({})
	end)

	it("refuses anything that isn't exactly { slot, cards }", function()
		local withMeta = setmetatable({ slot = 1, cards = cards(25) }, {})
		local bad: { any } = {
			nil,
			"deck",
			5,
			withMeta,
			{ cards = cards(25) },
			{ slot = 1 },
			{ slot = 1, cards = cards(25), extra = true },
			{ "slot", "cards" }, -- positional, not named
		}
		for i = 1, #bad + 1 do
			local slot, list = DeckRequests.parse(bad[i])
			expect(`{i}: {slot} {list}`).toBe(`{i}: nil nil`)
		end
	end)

	it("refuses a slot that isn't a whole number from 1 to MaxSavedDecks", function()
		for _, slot in { 0, Config.Deck.MaxSavedDecks + 1, 1.5, 0 / 0, math.huge, -math.huge, "1", true } :: { any } do
			expect((DeckRequests.parse({ slot = slot, cards = cards(25) }))).toBe(nil)
		end
	end)

	it("refuses a card list that isn't a plain list of short ids", function()
		local holed = cards(25)
		holed[10] = nil :: any
		local keyed: { [any]: any } = cards(25)
		keyed.extra = "Zoomies"
		local nonString: { any } = cards(25)
		nonString[3] = 7
		local longId = cards(25)
		longId[1] = string.rep("a", 65)
		local badUtf8 = cards(25)
		badUtf8[1] = "Zoom\255ies"
		local zeroKey: { [any]: any } = cards(25)
		zeroKey[0] = "Zoomies"
		local bad: { any } = {
			"Zoomies",
			holed,
			keyed,
			nonString,
			longId,
			badUtf8,
			zeroKey,
			cards(Config.Deck.MaxCards + 1),
			setmetatable(cards(25), {}),
		}
		for i, list in bad do
			expect(`{i}: {DeckRequests.parse({ slot = 1, cards = list })}`).toBe(`{i}: nil`)
		end
		expect((DeckRequests.parse({ slot = 1, cards = cards(Config.Deck.MaxCards) }))).toBe(1)
	end)

	it("keeps repeated ids as copies: the copy limit is a deck rule, not a payload rule", function()
		local _, list = DeckRequests.parse({ slot = 1, cards = { "Zoomies", "Zoomies", "Zoomies", "Zoomies" } })
		expect(list).toEqual({ "Zoomies", "Zoomies", "Zoomies", "Zoomies" })
	end)
end)

describe("DeckRequests.handle", function()
	type Call = { player: Player, slot: number, cards: { string } }

	local function recorder(ok: boolean, reason: any?, cardId: string?)
		local calls: { Call } = {}
		local function save(player: Player, slot: number, list: { string }): (boolean, any?, string?)
			table.insert(calls, { player = player, slot = slot, cards = list })
			return ok, reason, cardId
		end
		return calls, save
	end

	it("passes a good payload to save and answers with its result", function()
		local requests = DeckRequests.new()
		local player = fakePlayer(1)
		local calls, save = recorder(false, "NotOwned", "Zoomies")
		local reply = requests:handle(player, { slot = 1, cards = cards(25) }, 10, save)
		expect(reply).toEqual({ ok = false, reason = "NotOwned", cardId = "Zoomies" })
		expect(#calls).toBe(1)
		expect(calls[1].player).toBe(player)
		expect(calls[1].cards).toEqual(cards(25))

		local _, saveOk = recorder(true)
		expect(requests:handle(player, { slot = 1, cards = cards(25) }, 10, saveOk)).toEqual({ ok = true })
	end)

	it("answers a bad payload with BadPayload and never calls save", function()
		local requests = DeckRequests.new()
		local calls, save = recorder(true)
		expect(requests:handle(fakePlayer(1), { slot = 1 }, 10, save)).toEqual({ ok = false, reason = "BadPayload" })
		expect(#calls).toBe(0)
	end)

	it("drops requests over the rate limit with no answer, per player, and lets them through next second", function()
		local requests = DeckRequests.new()
		local a, b = fakePlayer(1), fakePlayer(2)
		local calls, save = recorder(true)
		local payload = { slot = 1, cards = cards(25) }
		for _ = 1, Config.Deck.SaveRequestsPerSecond do
			expect(requests:handle(a, payload, 10, save)).never.toBe(nil)
		end
		expect(requests:handle(a, payload, 10.5, save)).toBe(nil)
		expect(requests:handle(a, { junk = true }, 10.5, save)).toBe(nil)
		expect(requests:handle(b, payload, 10.5, save)).never.toBe(nil)
		expect(requests:handle(a, payload, 11, save)).never.toBe(nil)
		expect(#calls).toBe(Config.Deck.SaveRequestsPerSecond + 2)
	end)

	it("forgets a player who left", function()
		local requests = DeckRequests.new()
		local player = fakePlayer(1)
		local _, save = recorder(true)
		requests:handle(player, { slot = 1, cards = cards(25) }, 10, save)
		expect(requests:trackedCount()).toBe(1)
		requests:forget(player)
		expect(requests:trackedCount()).toBe(0)
	end)
end)

return nil
