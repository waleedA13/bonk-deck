--!strict
-- OpenPack requests (#107): each player is rate limited first, the request must carry nothing, and every request the
-- limit lets through gets an answer.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local PackRequests = require(ServerScriptService.Server.Packs.PackRequests)
local Types = require(ReplicatedStorage.Shared.Types)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function fakePlayer(userId: number): Player
	return ({ Name = `P{userId}`, UserId = userId } :: any) :: Player
end

local OPENED: { Types.PackCard } = { { cardId = "Zoomies", level = 2, new = false, brainCells = 0 } }

-- An `open` that answers with the given values and records who called it.
local function recorder(ok: boolean, reason: Types.PackRefusal?, packs: number?): ({ Player }, PackRequests.Open)
	local calls: { Player } = {}
	return calls,
		function(player: Player)
			table.insert(calls, player)
			return ok, reason, if ok then OPENED else nil, packs
		end
end

describe("PackRequests.handle", function()
	it("opens a pack for a request that carries nothing and answers with the cards and the packs left", function()
		local requests = PackRequests.new()
		local player = fakePlayer(1)
		local calls, open = recorder(true, nil, 2)
		expect(requests:handle(player, nil, 10, open)).toEqual({ ok = true, cards = OPENED, packs = 2 })
		expect(calls).toEqual({ player })
	end)

	it("passes a refusal on, with the packs left when the save is loaded", function()
		local requests = PackRequests.new()
		local _, noPacks = recorder(false, "NoPacks", 0)
		expect(requests:handle(fakePlayer(1), nil, 10, noPacks)).toEqual({ ok = false, reason = "NoPacks", packs = 0 })
		local _, notLoaded = recorder(false, "NotLoaded", nil)
		expect(requests:handle(fakePlayer(2), nil, 10, notLoaded)).toEqual({ ok = false, reason = "NotLoaded" })
	end)

	it("answers anything sent with the request with BadPayload and never opens a pack", function()
		local requests = PackRequests.new()
		local calls, open = recorder(true, nil, 1)
		local bad: { any } = { 1, "pack", true, {}, { count = 5 }, 0 / 0, setmetatable({}, {}) }
		for i, payload in bad do
			expect(requests:handle(fakePlayer(i), payload, 10, open)).toEqual({ ok = false, reason = "BadPayload" })
		end
		expect(#calls).toBe(0)
	end)

	it("drops requests over the rate limit with no answer, per player, and lets them through next second", function()
		local requests = PackRequests.new()
		local a, b = fakePlayer(1), fakePlayer(2)
		local calls, open = recorder(true, nil, 1)
		for _ = 1, Config.Packs.OpenRequestsPerSecond do
			expect(requests:handle(a, nil, 10, open)).never.toBe(nil)
		end
		expect(requests:handle(a, nil, 10.5, open)).toBe(nil)
		expect(requests:handle(a, "junk", 10.5, open)).toBe(nil)
		expect(requests:handle(b, nil, 10.5, open)).never.toBe(nil)
		expect(requests:handle(a, nil, 11, open)).never.toBe(nil)
		expect(#calls).toBe(Config.Packs.OpenRequestsPerSecond + 2)
	end)

	it("forgets a player who left", function()
		local requests = PackRequests.new()
		local player = fakePlayer(1)
		local _, open = recorder(true, nil, 1)
		requests:handle(player, nil, 10, open)
		expect(requests:trackedCount()).toBe(1)
		requests:forget(player)
		expect(requests:trackedCount()).toBe(0)
	end)
end)

return nil
