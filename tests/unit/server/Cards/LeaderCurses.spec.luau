--!strict
-- LeaderCurses (#16): the one curse list, its target (the Leader at round start), and what combat and clients read.
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local LeaderCurses = require(ServerScriptService.Server.Cards.LeaderCurses)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local LEADER = 7
local OTHER = 8
local START = 100
local ROUND_END = 160

local function card(id: string): Cards.Card
	local found = Cards.get(id)
	assert(found, `{id} is missing from the catalog`)
	return found
end

local SAUCE = card("SauceTrail")
local BUTTER = card("ButterFingers")

afterEach(function()
	LeaderCurses.reset()
end)

describe("LeaderCurses.set and state", function()
	it("puts each card on the target from the round start, capped at the round's end", function()
		LeaderCurses.set(LEADER, { SAUCE, BUTTER }, START, ROUND_END)
		expect(LeaderCurses.state(START)).toEqual({
			target = LEADER,
			curses = {
				{ cardId = "SauceTrail", endsAt = START + 10 },
				{ cardId = "ButterFingers", endsAt = ROUND_END, usesLeft = 2 },
			},
		})
	end)

	it("refreshes a card picked twice instead of stacking it", function()
		LeaderCurses.set(LEADER, { BUTTER, BUTTER }, START, ROUND_END)
		expect(#LeaderCurses.state(START).curses).toBe(1)
		expect(LeaderCurses.value(LEADER, "ReloadTime", 2, START)).toBeCloseTo(3, 6)
	end)

	it("lists only running curses", function()
		LeaderCurses.set(LEADER, { SAUCE, BUTTER }, START, ROUND_END)
		expect(LeaderCurses.state(START + 10).curses).toEqual({
			{ cardId = "ButterFingers", endsAt = ROUND_END, usesLeft = 2 },
		})
		expect(LeaderCurses.state(ROUND_END).curses).toEqual({})
	end)

	it("replaces last round's list and target", function()
		LeaderCurses.set(LEADER, { BUTTER }, START, ROUND_END)
		LeaderCurses.set(OTHER, { SAUCE }, ROUND_END + 12, ROUND_END + 72)
		expect(LeaderCurses.state(ROUND_END + 12)).toEqual({
			target = OTHER,
			curses = { { cardId = "SauceTrail", endsAt = ROUND_END + 22 } },
		})
		expect(LeaderCurses.value(LEADER, "ReloadTime", 2, ROUND_END + 12)).toBe(2)
	end)

	it("is empty with no target before any set", function()
		expect(LeaderCurses.state(START)).toEqual({ curses = {} })
	end)
end)

describe("LeaderCurses.value and spend", function()
	it("changes a stat only for the target", function()
		LeaderCurses.set(LEADER, { BUTTER }, START, ROUND_END)
		expect(LeaderCurses.value(LEADER, "ReloadTime", 1.6, START + 1)).toBeCloseTo(2.4, 6)
		expect(LeaderCurses.value(OTHER, "ReloadTime", 1.6, START + 1)).toBe(1.6)
		expect(LeaderCurses.value(LEADER, "Damage", 20, START + 1)).toBe(20)
	end)

	it("spends a use only for the target, and says whether it spent one", function()
		LeaderCurses.set(LEADER, { BUTTER }, START, ROUND_END)
		expect(LeaderCurses.spend(OTHER, "ReloadTime", START + 1)).toBe(false)
		expect(LeaderCurses.spend(LEADER, "ReloadTime", START + 1)).toBe(true)
		expect(LeaderCurses.state(START + 1).curses[1].usesLeft).toBe(1)
		expect(LeaderCurses.spend(LEADER, "ReloadTime", START + 2)).toBe(true)
		expect(LeaderCurses.spend(LEADER, "ReloadTime", START + 3)).toBe(false)
		expect(LeaderCurses.value(LEADER, "ReloadTime", 1.6, START + 3)).toBe(1.6)
	end)

	it("spends nothing after the round's end", function()
		LeaderCurses.set(LEADER, { BUTTER }, START, ROUND_END)
		expect(LeaderCurses.spend(LEADER, "ReloadTime", ROUND_END)).toBe(false)
	end)
end)

describe("LeaderCurses.forget (the target leaves and nobody takes the slot)", function()
	it("ends the curses when the target is forgotten, and tells listeners", function()
		local heard: { string } = {}
		LeaderCurses.onChanged(function(previous: number?)
			table.insert(heard, tostring(previous))
		end)
		LeaderCurses.set(LEADER, { SAUCE, BUTTER }, START, ROUND_END)
		LeaderCurses.forget(LEADER)
		expect(LeaderCurses.state(START)).toEqual({ curses = {} })
		expect(LeaderCurses.value(LEADER, "ReloadTime", 1.6, START)).toBe(1.6)
		expect(heard).toEqual({ "nil", tostring(LEADER) })
	end)

	it("does nothing for anyone else", function()
		LeaderCurses.set(LEADER, { BUTTER }, START, ROUND_END)
		local calls = 0
		LeaderCurses.onChanged(function()
			calls += 1
		end)
		LeaderCurses.forget(OTHER)
		expect(LeaderCurses.state(START).target).toBe(LEADER)
		expect(calls).toBe(0)
	end)
end)

describe("LeaderCurses.handOver (a bot takes the slot, #22)", function()
	it("moves the target and its running curses to the bot, and tells listeners", function()
		LeaderCurses.set(LEADER, { SAUCE, BUTTER }, START, ROUND_END)
		local heard: { number? } = {}
		LeaderCurses.onChanged(function(previous: number?)
			table.insert(heard, previous)
		end)
		LeaderCurses.handOver(LEADER, OTHER)
		task.wait()
		expect(LeaderCurses.state(START).target).toBe(OTHER)
		expect(LeaderCurses.value(OTHER, "ReloadTime", 1.6, START) > 1.6).toBe(true)
		expect(LeaderCurses.value(LEADER, "ReloadTime", 1.6, START)).toBe(1.6)
		expect(heard).toEqual({ LEADER })
	end)

	it("does nothing when the leaver isn't the target", function()
		LeaderCurses.set(LEADER, { BUTTER }, START, ROUND_END)
		LeaderCurses.handOver(OTHER, -77)
		expect(LeaderCurses.state(START).target).toBe(LEADER)
	end)
end)

describe("LeaderCurses.clear and onChanged", function()
	it("clear empties the list and the target", function()
		LeaderCurses.set(LEADER, { SAUCE, BUTTER }, START, ROUND_END)
		LeaderCurses.clear()
		expect(LeaderCurses.state(START)).toEqual({ curses = {} })
		expect(LeaderCurses.value(LEADER, "ReloadTime", 1.6, START)).toBe(1.6)
	end)

	it("tells listeners the previous target on set, clear and a spend that changes uses", function()
		local calls: { string } = {}
		local disconnect = LeaderCurses.onChanged(function(previous: number?)
			table.insert(calls, tostring(previous))
		end)
		LeaderCurses.set(LEADER, { BUTTER }, START, ROUND_END)
		LeaderCurses.spend(OTHER, "ReloadTime", START + 1)
		LeaderCurses.spend(LEADER, "ReloadTime", START + 1)
		LeaderCurses.clear()
		LeaderCurses.clear()
		disconnect()
		LeaderCurses.set(LEADER, { BUTTER }, START, ROUND_END)
		expect(calls).toEqual({ "nil", tostring(LEADER), tostring(LEADER) })
	end)

	it("doesn't call a listener another one disconnected earlier in the same dispatch", function()
		local heardB = 0
		local disconnectB: () -> () = function() end
		LeaderCurses.onChanged(function()
			disconnectB()
		end)
		disconnectB = LeaderCurses.onChanged(function()
			heardB += 1
		end)
		LeaderCurses.set(LEADER, { SAUCE }, START, ROUND_END)
		expect(heardB).toBe(0)
	end)

	it("doesn't wait for a listener that yields: the caller and the next listener carry on", function()
		local order: { string } = {}
		LeaderCurses.onChanged(function()
			task.wait()
			table.insert(order, "slow")
		end)
		LeaderCurses.onChanged(function()
			table.insert(order, "next")
		end)
		LeaderCurses.set(LEADER, { SAUCE }, START, ROUND_END)
		table.insert(order, "caller")
		expect(order).toEqual({ "next", "caller" })
		task.wait()
		expect(order).toEqual({ "next", "caller", "slow" })
	end)

	it("keeps calling other listeners when one errors", function()
		local heard = 0
		LeaderCurses.onChanged(function()
			error("listener broke")
		end)
		LeaderCurses.onChanged(function()
			heard += 1
		end)
		LeaderCurses.set(LEADER, { SAUCE }, START, ROUND_END)
		expect(heard).toBe(1)
	end)
end)

return nil
