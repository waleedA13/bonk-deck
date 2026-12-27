--!strict
-- What each player did in the current match, counted from server hooks only (#21): accepted shots (#4) and damage
-- dealt. Rewards use it to pay only players who took part.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local MatchActivity = require(ServerScriptService.Server.Data.MatchActivity)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function fakePlayer(name: string): Player
	return ({ Name = name } :: any) :: Player
end

describe("MatchActivity", function()
	it("starts every player at no shots and no damage", function()
		local activity = MatchActivity.new()
		expect(activity:get(fakePlayer("A"))).toEqual({ shots = 0, damage = 0, streakKnockouts = 0 })
	end)

	it("counts accepted shots and adds up damage dealt", function()
		local activity = MatchActivity.new()
		local a = fakePlayer("A")
		activity:shotAccepted(a)
		activity:shotAccepted(a)
		activity:damageDealt(a, 12)
		activity:damageDealt(a, 3.5)
		expect(activity:get(a)).toEqual({ shots = 2, damage = 15.5, streakKnockouts = 0 })
	end)

	it("counts knockouts that carried a streak on (#314), and starts them again with the next match", function()
		local activity = MatchActivity.new()
		local a, b = fakePlayer("A"), fakePlayer("B")
		activity:streakKnockout(a)
		activity:streakKnockout(a)
		expect(activity:get(a).streakKnockouts).toBe(2)
		expect(activity:get(b).streakKnockouts).toBe(0)
		activity:matchStarted({ a, b })
		expect(activity:get(a).streakKnockouts).toBe(0)
	end)

	it("ignores damage that isn't a positive finite number", function()
		local activity = MatchActivity.new()
		local a = fakePlayer("A")
		for _, bad in { 0, -4, 0 / 0, math.huge, -math.huge } do
			activity:damageDealt(a, bad)
		end
		activity:damageDealt(a, "10" :: any)
		expect(activity:get(a)).toEqual({ shots = 0, damage = 0, streakKnockouts = 0 })
	end)

	it("starts every count again when a new match starts, so no activity carries over from an earlier match", function()
		local activity = MatchActivity.new()
		local a, b = fakePlayer("A"), fakePlayer("B")
		activity:shotAccepted(a)
		activity:shotAccepted(b)
		activity:matchStarted({ a })
		expect(activity:get(a)).toEqual({ shots = 0, damage = 0, streakKnockouts = 0 })
		expect(activity:get(b)).toEqual({ shots = 0, damage = 0, streakKnockouts = 0 }) -- not in the new match: nothing carries over
		expect(activity:trackedCount()).toBe(0)
	end)

	it("clears the players a finished match paid out, and forgets players who leave", function()
		local activity = MatchActivity.new()
		local a, b = fakePlayer("A"), fakePlayer("B")
		activity:shotAccepted(a)
		activity:shotAccepted(b)
		activity:clear({ a })
		expect(activity:get(a)).toEqual({ shots = 0, damage = 0, streakKnockouts = 0 })
		activity:playerRemoving(b)
		expect(activity:trackedCount()).toBe(0)
	end)

	it("returns a copy, so a caller can't change the counts", function()
		local activity = MatchActivity.new()
		local a = fakePlayer("A")
		activity:shotAccepted(a)
		local counts = activity:get(a)
		counts.shots = 99
		expect(activity:get(a).shots).toBe(1)
	end)
end)
