--!strict
-- #332: a round only bots still fight in is fast-forwarded to its last seconds, storm and all, so nobody who is out
-- watches them for up to a minute. The real round loop, stepped by hand with made-up times; stand-in players and bots,
-- whose spawns never wait.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local RoundService = require(ServerScriptService.Server.Rounds.RoundService)
local StormRules = require(ServerScriptService.Server.Rounds.StormRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local ONLY_BOTS = Config.Round.BotsOnlySeconds
local PLAYER, FRIEND, BOT_A, BOT_B = -9321, -9322, -9331, -9332

local bodies: { [number]: Model } = {}
local clock = 50000 -- made-up server time, only ever forward

-- A new body for `id` at `at`, in place of the old one.
local function body(id: number, at: CFrame): Model
	local old = bodies[id]
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Parent = model
	Instance.new("Humanoid").Parent = model
	model.PrimaryPart = root
	model:PivotTo(at)
	model.Parent = workspace
	bodies[id] = model
	return model
end

local function join(id: number, isPlayer: boolean)
	local player: any = nil
	if isPlayer then
		player = { UserId = id, DisplayName = `P{id}`, SetAttribute = function() end }
	end
	RoundService.addParticipant(id, function(at: CFrame): Model?
		return body(id, at)
	end, player)
end

local function knockOut(id: number)
	(bodies[id]:FindFirstChildOfClass("Humanoid") :: Humanoid).Health = 0
end

-- Steps to the start of a round with these participants; returns the server time it started.
local function startRound(): number
	for _ = 1, 4 do
		if RoundService.phase() == "Round" then
			break
		end
		clock = math.max(clock + 1, RoundService.snapshot().endsAt)
		RoundService.step(clock)
	end
	expect(RoundService.phase()).toBe("Round")
	expect(RoundService.snapshot().endsAt).toBe(clock + Config.Round.RoundSeconds)
	return clock
end

afterEach(function()
	for _, id in { PLAYER, FRIEND, BOT_A, BOT_B } do
		RoundService.removeParticipant(id)
		if bodies[id] then
			bodies[id]:Destroy()
			bodies[id] = nil
		end
	end
	for _ = 1, 4 do -- back to an empty Intermission
		clock = math.max(clock + 1, RoundService.snapshot().endsAt)
		RoundService.step(clock)
	end
	expect(RoundService.phase()).toBe("Intermission")
end)

describe("a round with only bots left (#332)", function()
	it("skips to the last BotsOnlySeconds a second after the last player is out, no winner while two stand", function()
		join(PLAYER, true)
		join(BOT_A, false)
		join(BOT_B, false)
		local t = startRound()
		knockOut(PLAYER)
		RoundService.step(t + 5)
		expect(RoundService.snapshot().endsAt).toBe(t + Config.Round.RoundSeconds) -- a second to see the knockout
		RoundService.step(t + 6)
		expect(RoundService.snapshot().endsAt).toBe(t + 6 + ONLY_BOTS)
		RoundService.step(t + 7) -- it doesn't start over
		expect(RoundService.snapshot().endsAt).toBe(t + 6 + ONLY_BOTS)
		expect(RoundService.phase()).toBe("Round")
		RoundService.step(t + 6 + ONLY_BOTS)
		expect(RoundService.phase()).toBe("Draft")
		expect(RoundService.snapshot().winner).toBeNil()
	end)

	-- The HUD works out when the storm starts from the round's end, so it would say STORM! with no storm.
	it("brings the storm to where it stands with that much time left, and the next round starts without one", function()
		join(PLAYER, true)
		join(BOT_A, false)
		join(BOT_B, false)
		local t = startRound()
		knockOut(PLAYER)
		RoundService.step(t + 5)
		local _, before = RoundService.storm(t + 5)
		expect(before).toBe(Config.Storm.StartRadius)
		RoundService.step(t + 6)
		local _, after = RoundService.storm(t + 6)
		expect(after).toBeCloseTo(StormRules.radiusAt(Config.Round.RoundSeconds - ONLY_BOTS), 3)
		local _, last = RoundService.storm(t + 6 + ONLY_BOTS)
		expect(last).toBeCloseTo(Config.Storm.EndRadius, 3)

		RoundService.step(t + 6 + ONLY_BOTS) -- the draft
		clock = RoundService.snapshot().endsAt
		RoundService.step(clock) -- round 2
		expect(RoundService.phase()).toBe("Round")
		expect(RoundService.snapshot().endsAt).toBe(clock + Config.Round.RoundSeconds)
		local _, fresh = RoundService.storm(clock + 1)
		expect(fresh).toBe(Config.Storm.StartRadius)
		RoundService.step(clock + 5) -- the player stands again: nothing is skipped
		expect(RoundService.snapshot().endsAt).toBe(clock + Config.Round.RoundSeconds)
	end)

	it("still gives the round to the last bot standing in that time", function()
		join(PLAYER, true)
		join(BOT_A, false)
		join(BOT_B, false)
		local t = startRound()
		knockOut(PLAYER)
		RoundService.step(t + 5)
		RoundService.step(t + 6)
		knockOut(BOT_A)
		RoundService.step(t + 8)
		expect(RoundService.phase()).toBe("Draft")
		expect(RoundService.snapshot().winner).toBe(BOT_B)
	end)

	it("never cuts a round short while a player still stands in it", function()
		join(PLAYER, true)
		join(FRIEND, true)
		join(BOT_A, false)
		join(BOT_B, false)
		local t = startRound()
		knockOut(PLAYER)
		RoundService.step(t + 5)
		RoundService.step(t + 7)
		expect(RoundService.snapshot().endsAt).toBe(t + Config.Round.RoundSeconds)
		knockOut(FRIEND)
		RoundService.step(t + 8)
		RoundService.step(t + 9)
		expect(RoundService.snapshot().endsAt).toBe(t + 9 + ONLY_BOTS)
	end)

	it("counts a player whose body is still loading as standing", function()
		local release = Instance.new("BindableEvent")
		local holding = false
		join(BOT_A, false)
		join(BOT_B, false)
		local player: any = { UserId = PLAYER, DisplayName = "Slow", SetAttribute = function() end }
		RoundService.addParticipant(PLAYER, function(at: CFrame): Model?
			if holding then
				release.Event:Wait()
			end
			return body(PLAYER, at)
		end, player)
		holding = true
		local t = startRound()
		RoundService.step(t + 2)
		RoundService.step(t + 4)
		expect(RoundService.snapshot().endsAt).toBe(t + Config.Round.RoundSeconds)
		holding = false
		release:Fire()
		task.wait()
		release:Destroy()
	end)

	it("never makes a round longer", function()
		join(PLAYER, true)
		join(BOT_A, false)
		join(BOT_B, false)
		local t = startRound()
		local ends = t + Config.Round.RoundSeconds
		knockOut(PLAYER)
		RoundService.step(ends - 5)
		RoundService.step(ends - 3)
		expect(RoundService.snapshot().endsAt).toBe(ends)
	end)
end)

return nil
