--!strict
-- The Practice Range teleport (#24): bounded retries when TeleportAsync throws, and which late failures
-- (TeleportInitFailed) are sent again. TeleportService is passed in, so no teleport happens here.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local RangeTeleport = require(ServerScriptService.Server.Range.RangeTeleport)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function fakePlayer(userId: number): Player
	return ({ UserId = userId } :: any) :: Player
end

-- A teleport that throws `failures` times, then works. Records each call and each wait.
local function fakeDeps(failures: number)
	local calls: { { placeId: number, players: { Player }, options: TeleportOptions? } } = {}
	local waits: { number } = {}
	local deps: RangeTeleport.Deps = {
		teleport = function(placeId: number, players: { Player }, options: TeleportOptions?)
			table.insert(calls, { placeId = placeId, players = players, options = options })
			if #calls <= failures then
				error("HTTP 503")
			end
		end,
		wait = function(seconds: number)
			table.insert(waits, seconds)
		end,
	}
	return deps, calls, waits
end

describe("RangeTeleport.send", function()
	it("teleports once when the first call works", function()
		local deps, calls, waits = fakeDeps(0)
		local player = fakePlayer(1)
		expect(RangeTeleport.send(deps, 1002, { player }, nil)).toBe("Sent")
		expect(#calls).toBe(1)
		expect(calls[1].placeId).toBe(1002)
		expect(calls[1].players[1]).toBe(player)
		expect(waits).toEqual({})
	end)

	it("tries again after a throw, waiting longer each time", function()
		local deps, calls, waits = fakeDeps(2)
		expect(RangeTeleport.send(deps, 1002, { fakePlayer(1) }, nil)).toBe("Sent")
		expect(#calls).toBe(3)
		expect(waits).toEqual({ RangeTeleport.Backoff[1], RangeTeleport.Backoff[2] })
	end)

	it("gives up after its tries, without waiting after the last one", function()
		local deps, calls, waits = fakeDeps(math.huge)
		expect(RangeTeleport.send(deps, 1002, { fakePlayer(1) }, nil)).toBe("Failed")
		expect(#calls).toBe(RangeTeleport.Tries)
		expect(#waits).toBe(RangeTeleport.Tries - 1)
	end)

	it("stops trying once the trip is no longer wanted (the player pressed PLAY meanwhile)", function()
		local deps, calls = fakeDeps(math.huge)
		local wanted = true
		deps.wait = function()
			wanted = false
		end
		expect(RangeTeleport.send(deps, 1002, { fakePlayer(1) }, nil, function(): boolean
			return wanted
		end)).toBe("Cancelled")
		expect(#calls).toBe(1)
	end)

	it("doesn't even try a trip that is no longer wanted", function()
		local deps, calls = fakeDeps(0)
		expect(RangeTeleport.send(deps, 1002, { fakePlayer(1) }, nil, function(): boolean
			return false
		end)).toBe("Cancelled")
		expect(#calls).toBe(0)
	end)
end)

describe("RangeTeleport.lateRetryDelay", function()
	it("sends a flooded or failed teleport again, later for a flooded one", function()
		local flooded = RangeTeleport.lateRetryDelay(Enum.TeleportResult.Flooded, 0)
		local failed = RangeTeleport.lateRetryDelay(Enum.TeleportResult.Failure, 0)
		expect(failed).toBeGreaterThan(0)
		expect(flooded).toBeGreaterThan(failed :: number)
	end)

	it("never retries a teleport that can't work (bad place, not allowed, full game)", function()
		for _, result in
			{
				Enum.TeleportResult.Unauthorized,
				Enum.TeleportResult.GameNotFound,
				Enum.TeleportResult.GameEnded,
				Enum.TeleportResult.GameFull,
				Enum.TeleportResult.IsTeleporting,
			}
		do
			expect(RangeTeleport.lateRetryDelay(result, 0)).toBe(nil)
		end
	end)

	it("stops after its late retries", function()
		expect(RangeTeleport.lateRetryDelay(Enum.TeleportResult.Failure, RangeTeleport.LateRetries - 1)).never.toBe(nil)
		expect(RangeTeleport.lateRetryDelay(Enum.TeleportResult.Failure, RangeTeleport.LateRetries)).toBe(nil)
	end)
end)
