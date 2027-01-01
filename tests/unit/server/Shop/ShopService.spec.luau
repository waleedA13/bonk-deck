--!strict
-- ShopService (#450): asking Roblox who owns what (failed checks, purchases, cancelled prompts), ShopState, the Player
-- attributes everyone sees, and the EquipShopItem handler. No real Players, passes or DataStores: stand-in players, an
-- injected Roblox answer, an injected save and a clock that only moves when a test says so. The real prompt and
-- GetPassOwnershipAsync are checked in Studio.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ShopItems = require(ReplicatedStorage.Shared.Shop.ShopItems)
local ShopRules = require(ServerScriptService.Server.Shop.ShopRules)
local ShopService = require(ServerScriptService.Server.Shop.ShopService)
local Types = require(ReplicatedStorage.Shared.Types)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local PASS = { PopQuiz = 101, BigCheese = 102, Toasted = 103 }

local function fakePlayer(userId: number): Player
	local fake = { UserId = userId, Name = `P{userId}`, attributes = {} } :: any
	function fake.SetAttribute(self: any, name: string, value: any)
		self.attributes[name] = value
	end
	function fake.GetAttribute(self: any, name: string): any
		return self.attributes[name]
	end
	return fake :: Player
end

-- What the others see on this player: slot = item id.
local function seen(player: Player): { [string]: string }
	local result = {}
	for _, item in ShopItems.List do
		local id = player:GetAttribute(ShopItems.attribute(item.slot))
		if id ~= nil then
			result[item.slot] = id :: string
		end
	end
	return result
end

type Sent = { player: Player, state: Types.ShopStatePayload }

type Setup = {
	service: ShopService.ShopService,
	owns: { [number]: boolean }, -- pass id: what Roblox answers
	without: { [Player]: boolean }, -- players for whom Roblox answers no to every pass
	failing: { on: boolean }, -- Roblox's check throws
	odd: { answer: any }, -- Roblox's check answers this instead, when set
	slow: { on: boolean }, -- Roblox takes its time: the answer of now arrives at `answer()`
	asked: { number }, -- the pass id of every check, in order
	saves: { [Player]: { [string]: string } }, -- the saved picks of each loaded player
	readOnly: { on: boolean }, -- the session is gone: picks can be read, not saved
	sent: { Sent },
	waits: { { seconds: number, thread: thread } }, -- checks that wait before they ask again
	load: (player: Player, saved: { [string]: string }?) -> (), -- the player's save loads
	last: (player: Player) -> Types.ShopStatePayload?, -- the newest ShopState this player got
	tick: () -> (), -- everything that waits goes on once
	answer: () -> (), -- every slow answer arrives
}

local function setup(passes: { [string]: number }?): Setup
	local passIds = passes or PASS
	local waiting: { [Player]: { (boolean) -> () } } = {}
	local answering: { thread } = {}
	local s = {
		owns = {},
		without = {},
		slow = { on = false },
		readOnly = { on = false },
		failing = { on = false },
		odd = { answer = nil },
		asked = {},
		saves = {},
		sent = {},
		waits = {},
	} :: Setup
	s.service = ShopService.new({
		passId = function(item: ShopItems.Item): number?
			return passIds[item.id]
		end,
		ask = function(player: Player, passId: number): any
			table.insert(s.asked, passId)
			local owned = s.owns[passId] == true and not s.without[player]
			if s.slow.on then
				table.insert(answering, coroutine.running())
				coroutine.yield()
			end
			if s.failing.on then
				error("HTTP 500")
			end
			if s.odd.answer ~= nil then
				return s.odd.answer
			end
			return { Owned = owned, Active = owned }
		end,
		wait = function(seconds: number)
			table.insert(s.waits, { seconds = seconds, thread = coroutine.running() })
			coroutine.yield()
		end,
		saved = function(player: Player): { [string]: string }?
			local saved = s.saves[player]
			return if saved then table.clone(saved) else nil
		end,
		save = function(player: Player, slot: Types.ShopSlot, id: Types.ShopItemId?): boolean
			local saved = s.saves[player]
			if not saved or s.readOnly.on then
				return false
			end
			saved[slot] = id :: any
			return true
		end,
		whenLoaded = function(player: Player, callback: (loaded: boolean) -> ())
			local list = waiting[player] or {}
			waiting[player] = list
			table.insert(list, callback)
		end,
		send = function(player: Player, state: Types.ShopStatePayload)
			table.insert(s.sent, { player = player, state = state })
		end,
	})
	s.load = function(player: Player, saved: { [string]: string }?)
		s.saves[player] = saved or {}
		local callbacks = waiting[player]
		waiting[player] = nil
		if callbacks then
			for _, callback in callbacks do
				callback(true)
			end
		end
	end
	s.last = function(player: Player): Types.ShopStatePayload?
		for i = #s.sent, 1, -1 do
			if s.sent[i].player == player then
				return s.sent[i].state
			end
		end
		return nil
	end
	s.tick = function()
		local now = s.waits
		s.waits = {}
		for _, entry in now do
			task.spawn(entry.thread)
		end
	end
	s.answer = function()
		local now = answering
		answering = {}
		for _, thread in now do
			task.spawn(thread)
		end
	end
	return s
end

local function ownership(state: Types.ShopStatePayload?): { [string]: string }
	assert(state, "no ShopState was sent")
	return state.ownership :: any
end

local function equipped(state: Types.ShopStatePayload?): { [string]: string }
	assert(state, "no ShopState was sent")
	return state.equipped :: any
end

describe("ShopService on join", function()
	it("asks Roblox once about every item and tells the player what they own", function()
		local s = setup()
		local player = fakePlayer(1)
		s.owns[PASS.BigCheese] = true
		s.service:playerAdded(player)
		s.load(player)
		table.sort(s.asked)
		expect(s.asked).toEqual({ 101, 102, 103 })
		expect(ownership(s.last(player))).toEqual({
			PopQuiz = "NotOwned",
			BigCheese = "Owned",
			Toasted = "NotOwned",
		})
		expect(#s.waits).toBe(0)
	end)

	it("sends nothing before the save has loaded, so the page never shows half a state", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		expect(#s.sent).toBe(0)
		s.load(player)
		expect(s.last(player)).never.toBe(nil)
	end)

	it("shows the saved picks they own to everybody, and keeps a refunded one in the save only", function()
		local s = setup()
		local player = fakePlayer(1)
		s.owns[PASS.PopQuiz] = true
		s.service:playerAdded(player)
		s.load(player, { KnockoutEffect = "PopQuiz", WinCrown = "BigCheese" })
		expect(seen(player)).toEqual({ KnockoutEffect = "PopQuiz" })
		expect(equipped(s.last(player))).toEqual({ KnockoutEffect = "PopQuiz" })
		expect(s.saves[player]).toEqual({ KnockoutEffect = "PopQuiz", WinCrown = "BigCheese" })
	end)

	it("shows a saved pick until Roblox says no, when the save loads before the answer", function()
		local s = setup()
		local player = fakePlayer(1)
		s.slow.on = true
		s.service:playerAdded(player)
		s.load(player, { WinCrown = "BigCheese" })
		expect(seen(player)).toEqual({ WinCrown = "BigCheese" })
		s.answer()
		expect(seen(player)).toEqual({})
		expect(s.saves[player]).toEqual({ WinCrown = "BigCheese" })
	end)

	it("never asks about an item without a pass id: it is not for sale, so nobody owns it", function()
		local s = setup({ PopQuiz = 101 })
		local player = fakePlayer(1)
		s.owns[101] = true
		s.service:playerAdded(player)
		s.load(player, { WinCrown = "BigCheese" })
		expect(s.asked).toEqual({ 101 })
		expect(ownership(s.last(player))).toEqual({
			PopQuiz = "Owned",
			BigCheese = "NotOwned",
			Toasted = "NotOwned",
		})
		expect(seen(player)).toEqual({})
	end)
end)

describe("ShopService when a check fails", function()
	it('says "Unknown", never "NotOwned", keeps the saved pick showing and asks again until Roblox answers', function()
		local s = setup({ PopQuiz = 101 })
		local player = fakePlayer(1)
		s.owns[101] = true
		s.failing.on = true
		s.service:playerAdded(player)
		s.load(player, { KnockoutEffect = "PopQuiz" })
		local delays = {}
		for try = 1, 7 do
			expect(ownership(s.last(player)).PopQuiz).toBe("Unknown")
			expect(seen(player)).toEqual({ KnockoutEffect = "PopQuiz" })
			expect(#s.asked).toBe(try)
			expect(#s.waits).toBe(1)
			delays[try] = s.waits[1].seconds
			s.tick()
		end
		expect(delays).toEqual({ 1, 2, 4, 8, 16, 30, 30 })
		s.failing.on = false
		s.tick()
		expect(ownership(s.last(player)).PopQuiz).toBe("Owned")
		expect(#s.waits).toBe(0)
	end)

	it("treats an answer it can't read as a failed check", function()
		for _, answer in { true, "yes", {}, { Owned = "true" }, { Owned = 1 }, { Active = true } } :: { any } do
			local s = setup({ PopQuiz = 101 })
			local player = fakePlayer(1)
			s.odd.answer = answer
			s.service:playerAdded(player)
			s.load(player)
			expect(ownership(s.last(player)).PopQuiz).toBe("Unknown")
			expect(#s.waits).toBe(1)
		end
	end)

	it("stops asking once the player has left, and forgets them", function()
		local s = setup()
		local player = fakePlayer(1)
		s.failing.on = true
		s.service:playerAdded(player)
		s.load(player)
		expect(#s.asked).toBe(3)
		local sentBefore = #s.sent
		s.service:playerRemoving(player)
		s.failing.on = false
		s.tick()
		expect(#s.asked).toBe(3)
		expect(#s.waits).toBe(0)
		expect(#s.sent).toBe(sentBefore)
		expect(s.service:trackedCount()).toBe(0)
	end)

	it("does nothing with an answer that arrives after the player left", function()
		local s = setup()
		local player = fakePlayer(1)
		s.owns[PASS.PopQuiz] = true
		s.slow.on = true
		s.service:playerAdded(player)
		s.load(player, { KnockoutEffect = "PopQuiz" })
		local sentBefore = #s.sent
		s.service:playerRemoving(player)
		s.answer()
		expect(#s.sent).toBe(sentBefore)
		expect(#s.waits).toBe(0)
		expect(s.service:trackedCount()).toBe(0)
	end)
end)

describe("ShopService after a purchase prompt", function()
	-- A player who owns nothing, loaded, with one item for sale.
	local function shopper(): (Setup, Player)
		local s = setup({ PopQuiz = 101 })
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		s.load(player)
		table.clear(s.asked)
		return s, player
	end

	it("asks Roblox, then says Owned, and the item can be equipped at once", function()
		local s, player = shopper()
		s.owns[101] = true
		s.service:purchaseEnded(player, 101, true, 10)
		expect(s.asked).toEqual({ 101 })
		expect(ownership(s.last(player)).PopQuiz).toBe("Owned")
		expect(s.service:equip(player, { itemId = "PopQuiz", equip = true }, 10)).toBe(nil)
		expect(seen(player)).toEqual({ KnockoutEffect = "PopQuiz" })
	end)

	it("gives nothing for a purchase Roblox doesn't confirm (a free trial, or a faked event)", function()
		local s, player = shopper()
		s.odd.answer = { Owned = false, Active = true }
		s.service:purchaseEnded(player, 101, true, 10)
		for _ = 1, ShopRules.ConfirmChecks - 1 do
			expect(ownership(s.last(player)).PopQuiz).toBe("Unknown") -- being confirmed: the page waits
			expect(s.service:equip(player, { itemId = "PopQuiz", equip = true }, 10 + #s.asked)).toBe("NotKnownYet")
			s.tick()
		end
		expect(#s.asked).toBe(ShopRules.ConfirmChecks)
		expect(#s.waits).toBe(0)
		expect(ownership(s.last(player)).PopQuiz).toBe("NotOwned")
		expect(seen(player)).toEqual({})
		expect(s.saves[player]).toEqual({})
	end)

	it("keeps asking when Roblox is a moment behind the purchase", function()
		local s, player = shopper()
		s.service:purchaseEnded(player, 101, true, 10)
		s.tick()
		expect(ownership(s.last(player)).PopQuiz).toBe("Unknown")
		s.owns[101] = true
		s.tick()
		expect(ownership(s.last(player)).PopQuiz).toBe("Owned")
		expect(#s.waits).toBe(0)
	end)

	it("doesn't count failed checks against a purchase: an outage never turns it into not owned", function()
		local s, player = shopper()
		s.failing.on = true
		s.service:purchaseEnded(player, 101, true, 10)
		for _ = 1, ShopRules.ConfirmChecks * 2 do
			s.tick()
		end
		expect(ownership(s.last(player)).PopQuiz).toBe("Unknown")
		s.failing.on = false
		s.owns[101] = true
		s.tick()
		expect(ownership(s.last(player)).PopQuiz).toBe("Owned")
	end)

	it("gives nothing for a cancelled prompt, and the page's BUY never blinks away", function()
		local s, player = shopper()
		local sentBefore = #s.sent
		s.service:purchaseEnded(player, 101, false, 10)
		expect(ownership(s.last(player)).PopQuiz).toBe("NotOwned")
		expect(#s.sent).toBe(sentBefore)
		expect(#s.waits).toBe(0)
	end)

	it("finds a pass bought outside the game when Roblox's prompt says they already have it", function()
		local s, player = shopper()
		s.owns[101] = true
		s.service:purchaseEnded(player, 101, false, 10)
		expect(ownership(s.last(player)).PopQuiz).toBe("Owned")
	end)

	it("asks about a purchase at once, even when an older check waits half a minute to ask again", function()
		local s = setup({ PopQuiz = 101 })
		local player = fakePlayer(1)
		s.failing.on = true
		s.service:playerAdded(player)
		s.load(player)
		for _ = 1, 6 do
			s.tick()
		end
		expect(s.waits[1].seconds).toBe(30)
		s.failing.on = false
		s.owns[101] = true
		local before = #s.asked
		s.service:purchaseEnded(player, 101, true, 10)
		expect(#s.asked).toBe(before + 1)
		expect(ownership(s.last(player)).PopQuiz).toBe("Owned")
		s.tick() -- the older check wakes up: it has nothing left to do
		expect(#s.asked).toBe(before + 1)
		expect(#s.waits).toBe(0)
	end)

	it("doubts an answer Roblox gave before the purchase, however late it arrives", function()
		for _, cancelledFirst in { false, true } do
			local s = setup({ PopQuiz = 101 })
			local player = fakePlayer(1)
			s.slow.on = not cancelledFirst
			s.service:playerAdded(player)
			s.load(player)
			if cancelledFirst then
				s.slow.on = true
				s.service:purchaseEnded(player, 101, false, 10)
			end
			s.service:purchaseEnded(player, 101, true, 12) -- "not owned" is still on its way
			s.slow.on = false
			s.answer()
			expect(ownership(s.last(player)).PopQuiz).toBe("Unknown")
			s.owns[101] = true
			s.tick()
			expect(ownership(s.last(player)).PopQuiz).toBe("Owned")
			expect(#s.waits).toBe(0)
		end
	end)

	it("doesn't take a bought item away when an older not owned arrives after it", function()
		local s = setup({ PopQuiz = 101 })
		local player = fakePlayer(1)
		s.slow.on = true
		s.service:playerAdded(player) -- the join check's "not owned" is on its way
		s.load(player)
		s.slow.on = false
		s.owns[101] = true
		s.service:purchaseEnded(player, 101, true, 10)
		expect(ownership(s.last(player)).PopQuiz).toBe("Owned")
		s.answer()
		expect(ownership(s.last(player)).PopQuiz).toBe("Owned")
		expect(#s.waits).toBe(0)
	end)

	it("starts doubting again for a purchase that ends during the last question", function()
		local s, player = shopper()
		s.service:purchaseEnded(player, 101, true, 10)
		for _ = 1, ShopRules.ConfirmChecks - 2 do
			s.tick()
		end
		s.slow.on = true
		s.tick() -- the last question; its "not owned" would settle it
		expect(#s.asked).toBe(ShopRules.ConfirmChecks)
		s.service:purchaseEnded(player, 101, true, 100)
		s.slow.on = false
		s.answer()
		expect(ownership(s.last(player)).PopQuiz).toBe("Unknown")
		expect(#s.waits).toBe(1)
	end)

	it("asks about a purchase right after a cancelled prompt", function()
		local s, player = shopper()
		s.service:purchaseEnded(player, 101, false, 10)
		s.owns[101] = true
		s.service:purchaseEnded(player, 101, true, 11)
		expect(ownership(s.last(player)).PopQuiz).toBe("Owned")
	end)

	it("confirms two items on their own, and tells the player once the save has loaded", function()
		local s = setup()
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		s.owns[PASS.BigCheese] = true
		s.service:purchaseEnded(player, PASS.PopQuiz, true, 10)
		s.service:purchaseEnded(player, PASS.BigCheese, true, 10)
		expect(#s.sent).toBe(0)
		s.load(player)
		expect(ownership(s.last(player))).toEqual({ PopQuiz = "Unknown", BigCheese = "Owned", Toasted = "NotOwned" })
	end)

	it("never takes an owned item away because of another prompt", function()
		local s, player = shopper()
		s.owns[101] = true
		s.service:purchaseEnded(player, 101, true, 10)
		s.owns[101] = false
		s.service:purchaseEnded(player, 101, true, 20)
		s.service:purchaseEnded(player, 101, false, 30)
		expect(ownership(s.last(player)).PopQuiz).toBe("Owned")
		expect(#s.asked).toBe(1)
	end)

	it("doesn't bring a refunded item back while a faked purchase is checked", function()
		local s = setup({ PopQuiz = 101 })
		local player = fakePlayer(1)
		s.service:playerAdded(player)
		s.load(player, { KnockoutEffect = "PopQuiz" })
		expect(seen(player)).toEqual({})
		s.service:purchaseEnded(player, 101, true, 10)
		expect(ownership(s.last(player)).PopQuiz).toBe("Unknown")
		expect(seen(player)).toEqual({})
		expect(equipped(s.last(player))).toEqual({})
		s.owns[101] = true -- bought again for real
		s.tick()
		expect(seen(player)).toEqual({ KnockoutEffect = "PopQuiz" })
	end)

	it("ignores other passes and players who aren't here", function()
		local s, player = shopper()
		s.service:purchaseEnded(player, 999, true, 10)
		s.service:purchaseEnded(fakePlayer(2), 101, true, 10)
		expect(#s.asked).toBe(0)
	end)

	it("asks about a purchase at once when a cancelled prompt's check waits (Roblox was down)", function()
		local s, player = shopper()
		s.failing.on = true
		s.service:purchaseEnded(player, 101, false, 10)
		for _ = 1, 4 do
			s.tick()
		end
		s.failing.on = false
		s.owns[101] = true
		s.service:purchaseEnded(player, 101, true, 25)
		expect(ownership(s.last(player)).PopQuiz).toBe("Owned")
	end)

	it("keeps its patience with a purchase when another prompt is cancelled meanwhile", function()
		local s, player = shopper()
		s.service:purchaseEnded(player, 101, true, 10)
		for _ = 1, 4 do
			s.tick()
		end
		local before = #s.asked
		s.service:purchaseEnded(player, 101, false, 45)
		expect(#s.asked).toBe(before)
		expect(#s.waits).toBe(1)
		expect(ownership(s.last(player)).PopQuiz).toBe("Unknown")
	end)

	it("asks Roblox only a few times a minute, however many events a client fakes", function()
		for _, purchased in { false, true } do
			local s, player = shopper()
			local sentBefore = #s.sent
			local wakeAt = math.huge
			for i = 0, 599 do -- ten a second for a minute, from 100 s, while the waits run out in their own time
				local now = 100 + i / 10
				if now >= wakeAt then
					wakeAt = math.huge
					s.tick()
				end
				s.service:purchaseEnded(player, 101, purchased, now)
				if #s.waits > 0 and wakeAt == math.huge then
					wakeAt = now + s.waits[#s.waits].seconds
				end
			end
			expect(#s.asked).toBe(if purchased then 6 else 2) -- at 0, 1, 3, 7, 15 and 31 s; every 30 s
			expect(#s.waits <= 1).toBe(true)
			expect(#s.sent <= sentBefore + 1).toBe(true)
		end
	end)
end)

describe("ShopService.equip", function()
	local function owner(): (Setup, Player)
		local s = setup()
		local player = fakePlayer(1)
		s.owns = { [PASS.PopQuiz] = true, [PASS.Toasted] = true }
		s.service:playerAdded(player)
		s.load(player)
		return s, player
	end

	it("equips an owned item: saved, on the player for everybody, and in the answer", function()
		local s, player = owner()
		expect(s.service:equip(player, { itemId = "PopQuiz", equip = true }, 1)).toBe(nil)
		expect(s.saves[player]).toEqual({ KnockoutEffect = "PopQuiz" })
		expect(seen(player)).toEqual({ KnockoutEffect = "PopQuiz" })
		expect(equipped(s.last(player))).toEqual({ KnockoutEffect = "PopQuiz" })
	end)

	it("takes an item off again and leaves the other slots alone", function()
		local s, player = owner()
		s.service:equip(player, { itemId = "PopQuiz", equip = true }, 1)
		s.service:equip(player, { itemId = "Toasted", equip = true }, 1)
		expect(s.service:equip(player, { itemId = "PopQuiz", equip = false }, 1)).toBe(nil)
		expect(s.saves[player]).toEqual({ KnockoutCard = "Toasted" })
		expect(seen(player)).toEqual({ KnockoutCard = "Toasted" })
	end)

	it("leaves a slot alone when the item to take off isn't the one in it", function()
		local s, player = owner()
		s.saves[player] = { KnockoutEffect = "SomethingNewer" }
		expect(s.service:equip(player, { itemId = "PopQuiz", equip = false }, 1)).toBe(nil)
		expect(s.saves[player]).toEqual({ KnockoutEffect = "SomethingNewer" })
	end)

	it("refuses an item the player doesn't own: nothing saved, nothing shown, and the answer says so", function()
		local s, player = owner()
		local sentBefore = #s.sent
		expect(s.service:equip(player, { itemId = "BigCheese", equip = true }, 1)).toBe("NotOwned")
		expect(s.saves[player]).toEqual({})
		expect(seen(player)).toEqual({})
		expect(#s.sent).toBe(sentBefore + 1)
		expect(equipped(s.last(player))).toEqual({})
		expect(ownership(s.last(player)).BigCheese).toBe("NotOwned")
	end)

	it("refuses a bad payload, and answers it", function()
		local s, player = owner()
		local sentBefore = #s.sent
		expect(s.service:equip(player, "PopQuiz", 1)).toBe("BadPayload")
		expect(#s.sent).toBe(sentBefore + 1)
		expect(seen(player)).toEqual({})
	end)

	it("answers at most 4 requests a second, bad ones counted, and refuses a broken clock", function()
		local s, player = owner()
		local sentBefore = #s.sent
		for _ = 1, 3 do
			s.service:equip(player, nil, 1)
		end
		expect(s.service:equip(player, { itemId = "PopQuiz", equip = true }, 1)).toBe(nil)
		expect(s.service:equip(player, { itemId = "PopQuiz", equip = false }, 1.5)).toBe("RateLimited")
		expect(#s.sent).toBe(sentBefore + 4)
		expect(seen(player)).toEqual({ KnockoutEffect = "PopQuiz" })
		expect(s.service:equip(player, { itemId = "PopQuiz", equip = false }, 0 / 0)).toBe("RateLimited")
		expect(s.service:equip(player, { itemId = "PopQuiz", equip = false }, 2)).toBe(nil)
		expect(seen(player)).toEqual({})
	end)

	it("shows nothing new when the pick couldn't be saved", function()
		local s, player = owner()
		s.readOnly.on = true
		expect(s.service:equip(player, { itemId = "PopQuiz", equip = true }, 1)).toBe("NotLoaded")
		expect(seen(player)).toEqual({})
		expect(equipped(s.last(player))).toEqual({})
	end)

	it("saves and sends nothing while the save isn't loaded, or for a player who left", function()
		local s = setup()
		local player = fakePlayer(1)
		s.owns[PASS.PopQuiz] = true
		s.service:playerAdded(player)
		expect(s.service:equip(player, { itemId = "PopQuiz", equip = true }, 1)).toBe("NotLoaded")
		expect(#s.sent).toBe(0)
		s.load(player)
		s.service:playerRemoving(player)
		local sentBefore = #s.sent
		expect(s.service:equip(player, { itemId = "PopQuiz", equip = true }, 1)).toBe("NotLoaded")
		expect(#s.sent).toBe(sentBefore)
		expect(s.service:trackedCount()).toBe(0)
	end)

	it("keeps two players apart", function()
		local s, player = owner()
		local other = fakePlayer(2)
		s.without[other] = true
		s.service:playerAdded(other)
		s.load(other)
		expect(ownership(s.last(other)).PopQuiz).toBe("NotOwned")
		expect(s.service:equip(other, { itemId = "PopQuiz", equip = true }, 1)).toBe("NotOwned")
		s.service:equip(player, { itemId = "PopQuiz", equip = true }, 1)
		expect(seen(other)).toEqual({})
		expect(equipped(s.last(other))).toEqual({})
	end)
end)
