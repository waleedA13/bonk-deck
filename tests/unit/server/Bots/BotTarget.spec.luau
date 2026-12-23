--!strict
-- BotTarget (#22, #168): who a bot shoots at. In range, in view (or close enough to hear, or already its target),
-- with room for a shot; the nearest wins, and its current target holds unless someone is much closer.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local BotConfig = require(ServerScriptService.Server.Bots.BotConfig)
local BotTarget = require(ServerScriptService.Server.Bots.BotTarget)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local AIM = BotConfig.Aim
local SELF = -1001
local AHEAD = Vector3.new(0, 0, -1)

local function viewer(current: number?): BotTarget.Viewer
	return { id = SELF, position = Vector3.zero, look = AHEAD, current = current }
end

local function at(id: number, x: number, z: number): BotTarget.Target
	return { id = id, position = Vector3.new(x, 0, z) }
end

local function clear(_target: BotTarget.Target): boolean
	return true
end

local function idOf(target: BotTarget.Target?): number?
	return if target then target.id else nil
end

describe("BotTarget.pick", function()
	it("never picks the bot itself", function()
		expect(idOf(BotTarget.pick(viewer(), { at(SELF, 0, 0), at(2, 0, -40) }, clear))).toBe(2)
		expect(BotTarget.pick(viewer(), { at(SELF, 0, 0) }, clear)).toBe(nil)
	end)

	it("picks the nearest target in view", function()
		expect(idOf(BotTarget.pick(viewer(), { at(1, 0, -50), at(2, 0, -30), at(3, 10, -70) }, clear))).toBe(2)
	end)

	it("ignores targets past the view range", function()
		expect(idOf(BotTarget.pick(viewer(), { at(1, 0, -AIM.ViewRange) }, clear))).toBe(1)
		expect(BotTarget.pick(viewer(), { at(1, 0, -(AIM.ViewRange + 0.5)) }, clear)).toBe(nil)
		expect(BotTarget.pick(viewer(1), { at(1, 0, -(AIM.ViewRange + 0.5)) }, clear)).toBe(nil) -- its current one too
	end)

	it("measures range and view from where the bot stands", function()
		local away: BotTarget.Viewer = { id = SELF, position = Vector3.new(200, 0, -300), look = AHEAD, current = nil }
		expect(idOf(BotTarget.pick(away, { at(1, 200, -330) }, clear))).toBe(1) -- 30 studs ahead of it
		expect(BotTarget.pick(away, { at(1, 0, -30) }, clear)).toBe(nil) -- near the world's origin, far from it
	end)

	it("doesn't see a target behind or beside it, unless it is close enough to hear", function()
		local far = AIM.HearRange + 5
		expect(BotTarget.pick(viewer(), { at(1, 0, far) }, clear)).toBe(nil) -- behind
		expect(BotTarget.pick(viewer(), { at(1, far, 0) }, clear)).toBe(nil) -- 90 degrees off
		expect(idOf(BotTarget.pick(viewer(), { at(1, 0, AIM.HearRange - 1) }, clear))).toBe(1) -- heard behind it
		expect(idOf(BotTarget.pick(viewer(), { at(1, 0, AIM.HearRange) }, clear))).toBe(1) -- the edge counts
	end)

	it("sees a target at the edge of its view cone", function()
		-- ViewDot is the cosine of the widest angle it notices; just inside that angle at 40 studs
		local angle = math.acos(AIM.ViewDot) - math.rad(1)
		local inside = at(1, 40 * math.sin(angle), -40 * math.cos(angle))
		local outside = at(2, 40 * math.sin(angle + math.rad(2)), -40 * math.cos(angle + math.rad(2)))
		expect(idOf(BotTarget.pick(viewer(), { inside }, clear))).toBe(1)
		expect(BotTarget.pick(viewer(), { outside }, clear)).toBe(nil)
	end)

	it("keeps its current target even when it moves out of view", function()
		expect(idOf(BotTarget.pick(viewer(1), { at(1, 0, 40) }, clear))).toBe(1)
	end)

	it("keeps its current target unless someone is much closer", function()
		local current = at(1, 0, -40) -- scores 40 x KeepTargetFactor
		local keepAt = 40 * AIM.KeepTargetFactor
		expect(idOf(BotTarget.pick(viewer(1), { current, at(2, 0, -(keepAt + 1)) }, clear))).toBe(1)
		expect(idOf(BotTarget.pick(viewer(1), { current, at(2, 0, -(keepAt - 1)) }, clear))).toBe(2)
		expect(idOf(BotTarget.pick(viewer(1), { at(2, 0, -(keepAt - 1)), current }, clear))).toBe(2) -- in any order
		-- without a current target, the nearer one wins
		expect(idOf(BotTarget.pick(viewer(), { current, at(2, 0, -(keepAt + 1)) }, clear))).toBe(2)
	end)

	it("skips a target with no room for a shot, and only checks the ones in range and view", function()
		local asked: { number } = {}
		local function blocksTwo(target: BotTarget.Target): boolean
			table.insert(asked, target.id)
			return target.id ~= 2
		end
		local targets = { at(1, 0, -50), at(2, 0, -30), at(3, 0, AIM.HearRange + 5), at(4, 0, -(AIM.ViewRange + 1)) }
		expect(idOf(BotTarget.pick(viewer(), targets, blocksTwo))).toBe(1)
		table.sort(asked)
		expect(asked).toEqual({ 1, 2 })
	end)

	it("drops its current target when there is no room for a shot at it", function()
		local function blocksOne(target: BotTarget.Target): boolean
			return target.id ~= 1
		end
		expect(BotTarget.pick(viewer(1), { at(1, 0, -30) }, blocksOne)).toBe(nil)
		expect(idOf(BotTarget.pick(viewer(1), { at(1, 0, -30), at(2, 0, -50) }, blocksOne))).toBe(2)
	end)
end)
