--!strict
-- The shop and the save together (#450): what a player wears is still on after leaving and coming back. The real
-- ShopService on the real DataService through DataRuntime, as ShopService.start wires it, new for each visit like a new
-- server. Roblox's answer and the DataStore are stand-ins: a leave writes the save as JSON, the next visit reads it
-- back. ProfileStore itself is checked by hand in Studio.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local DataRuntime = require(ServerScriptService.Server.Data.DataRuntime)
local DataService = require(ServerScriptService.Server.Data.DataService)
local MatchActivity = require(ServerScriptService.Server.Data.MatchActivity)
local ProfileSchema = require(ServerScriptService.Server.Data.ProfileSchema)
local RewardConfig = require(ServerScriptService.Server.Data.RewardConfig)
local ShopItems = require(ReplicatedStorage.Shared.Shop.ShopItems)
local ShopService = require(ServerScriptService.Server.Shop.ShopService)
local Types = require(ReplicatedStorage.Shared.Types)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterAll = JestGlobals.afterAll

local USER = 450
local PASS = { PopQuiz = 101, BigCheese = 102, Toasted = 103 }

type Disk = { json: string? } -- the player's save between two visits
type Owns = { [string]: boolean } -- item id: what Roblox answers
type Visit = {
	worn: () -> { [string]: string }, -- what everybody sees on the player: slot = item id
	told: () -> Types.ShopStatePayload, -- the last thing the player's page heard
	equip: (id: string, on: boolean) -> (),
	leave: () -> (),
}

local function fakePlayer(): Player
	local attributes: { [string]: any } = {}
	return (
		{
			UserId = USER,
			Name = "P450",
			SetAttribute = function(_self: any, name: string, value: any)
				attributes[name] = value
			end,
			GetAttribute = function(_self: any, name: string): any
				return attributes[name]
			end,
		} :: any
	) :: Player
end

-- A ProfileStore that reads `disk` when a session starts and writes it when the session ends.
local function storeOn(disk: Disk): DataService.Store
	local nothing = {
		Connect = function()
			return {}
		end,
	}
	return {
		StartSessionAsync = function(): DataService.Profile?
			local json = disk.json
			local profile = {
				Data = if json then HttpService:JSONDecode(json) else ProfileSchema.template(),
				OnSessionEnd = nothing,
				OnLastSave = nothing,
			} :: any
			function profile.IsActive()
				return true
			end
			function profile.AddUserId() end
			function profile.EndSession(self: any)
				disk.json = HttpService:JSONEncode(self.Data)
			end
			return profile
		end,
	} :: any
end

-- The player joins a new server.
local function join(disk: Disk, owns: Owns): Visit
	local player = fakePlayer()
	local state: Types.ShopStatePayload? = nil
	local activity = MatchActivity.new()
	local data = DataService.new({
		store = storeOn(disk),
		rules = RewardConfig,
		kick = function(_player: Player, message: string)
			error(`kicked: {message}`)
		end,
		isInGame = function()
			return true
		end,
		activityOf = function(who: Player)
			return activity:get(who)
		end,
	})
	DataRuntime.use(data, { playerRemoving = function() end } :: any, activity)
	local shop = ShopService.new({
		passId = function(item: ShopItems.Item): number?
			return PASS[item.id]
		end,
		ask = function(_player: Player, passId: number): any
			for id, pass in PASS :: { [string]: number } do
				if pass == passId then
					return { Owned = owns[id] == true, Active = owns[id] == true }
				end
			end
			error("not one of ours")
		end,
		wait = function()
			error("nothing waits here: Roblox always answers")
		end,
		saved = DataRuntime.equippedShopItems,
		save = DataRuntime.setEquippedShopItem,
		whenLoaded = DataRuntime.whenLoaded,
		send = function(_player: Player, sent: Types.ShopStatePayload)
			state = sent
		end,
	})
	shop:playerAdded(player)
	data:playerAdded(player)
	return {
		worn = function()
			local worn = {}
			for _, item in ShopItems.List do
				worn[item.slot] = player:GetAttribute(ShopItems.attribute(item.slot)) :: string?
			end
			return worn :: any
		end,
		told = function()
			return (assert(state, "the player heard nothing")) -- in brackets: assert returns its message too
		end,
		equip = function(id: string, on: boolean)
			shop:equip(player, { itemId = id, equip = on }, 1) -- at most 4 a visit: under the rate limit
		end,
		leave = function()
			shop:playerRemoving(player)
			DataRuntime.playerRemoving(player)
		end,
	}
end

describe("leaving and coming back with shop items on (#450)", function()
	afterAll(DataRuntime.reset)

	it("still wears them on the next server, without pressing EQUIP", function()
		local disk: Disk = {}
		local owns: Owns = { PopQuiz = true, BigCheese = true, Toasted = true }
		local first = join(disk, owns)
		expect(first.worn()).toEqual({})
		first.equip("PopQuiz", true)
		first.equip("BigCheese", true)
		first.equip("Toasted", true)
		first.leave()

		local second = join(disk, owns)
		local all = { KnockoutEffect = "PopQuiz", WinCrown = "BigCheese", KnockoutCard = "Toasted" }
		expect(second.worn()).toEqual(all)
		expect(second.told().equipped).toEqual(all)
		second.equip("BigCheese", false)
		second.leave()

		expect(join(disk, owns).worn()).toEqual({ KnockoutEffect = "PopQuiz", KnockoutCard = "Toasted" })
	end)

	it("hides an item Roblox says they no longer own, and shows it again once they do", function()
		local disk: Disk = {}
		local first = join(disk, { BigCheese = true })
		first.equip("BigCheese", true)
		first.leave()

		local refunded = join(disk, {})
		expect(refunded.worn()).toEqual({})
		expect(refunded.told()).toEqual({
			ownership = { PopQuiz = "NotOwned", BigCheese = "NotOwned", Toasted = "NotOwned" },
			equipped = {},
		})
		refunded.equip("BigCheese", true) -- refused, and the saved pick stays
		refunded.leave()

		expect(join(disk, { BigCheese = true }).worn()).toEqual({ WinCrown = "BigCheese" })
	end)

	it("brings nothing back from a request that was refused", function()
		local disk: Disk = {}
		local first = join(disk, {})
		first.equip("PopQuiz", true)
		first.leave()

		expect(join(disk, { PopQuiz = true }).worn()).toEqual({})
	end)
end)
