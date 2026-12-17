--!strict
-- The main menu's ready state (#135) on the real round loop: a player is in the match only after PLAY
-- (RoundService.enterMatch), leaves it from the menu (leaveMatch), waits for a seat while the match is full, and never
-- keeps a body outside the match. No real Players: fake ones with a LoadCharacterAsync that builds a rig (optionally
-- slowly), stand-ins for bots, and the loop stepped by hand with made-up times.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local MatchEntryService = require(ServerScriptService.Server.Rounds.MatchEntryService)
local RoundService = require(ServerScriptService.Server.Rounds.RoundService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterAll = JestGlobals.afterAll

local all: { Model } = {}
local bodies: { [number]: { Model } } = {} -- every body built for an id, oldest first

local function rig(id: number, at: CFrame): Model
	local model = Instance.new("Model")
	model.Name = `MenuStandIn{id}`
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Size = Vector3.new(2, 2, 1)
	root.Parent = model
	Instance.new("Humanoid").Parent = model
	model.PrimaryPart = root
	model:PivotTo(at)
	model.Parent = workspace
	table.insert(all, model)
	bodies[id] = bodies[id] or {}
	table.insert(bodies[id], model)
	return model
end

-- A stand-in Player: what RoundService reads and writes on one, and a LoadCharacterAsync that replaces the old body.
-- `slow`: seconds each load takes, or one entry per load in call order.
local function fakePlayer(id: number, slow: (number | { number })?): any
	local calls = 0
	local fake = { UserId = id, Name = `Fake{id}`, Parent = workspace, Character = nil :: Model?, attrs = {} }
	function fake.SetAttribute(self: any, key: string, value: any)
		self.attrs[key] = value
	end
	function fake.GetAttribute(self: any, key: string): any
		return self.attrs[key]
	end
	function fake.IsDescendantOf(self: any, _of: Instance): boolean
		return self.Parent ~= nil
	end
	function fake.LoadCharacterAsync(self: any)
		calls += 1
		local wait = if typeof(slow) == "table" then slow[calls] else slow
		if wait then
			task.wait(wait)
		end
		local old = self.Character
		if old then
			old:Destroy()
		end
		self.Character = rig(id, CFrame.new(0, 5, 0))
	end
	return fake
end

-- Bodies built for `id` that are still in the world.
local function live(id: number): { Model }
	local list = {}
	local built: { Model } = bodies[id] or {}
	for _, model in built do
		if model.Parent ~= nil then
			table.insert(list, model)
		end
	end
	return list
end

local function has(id: number): boolean
	return table.find(RoundService.snapshot().participants, id) ~= nil
end

local function standIn(id: number)
	RoundService.addParticipant(id, function(at: CFrame): Model?
		return rig(id, at)
	end)
end

local A, B, C, D = -9101, -9102, -9103, -9104
local BOTS = { -9111, -9112, -9113, -9114, -9115, -9116 }
local fakes: { any } = {}

afterAll(function()
	RoundService.setSeatMaker(nil)
	for _, fake in fakes do
		RoundService.leaveMatch(fake)
	end
	for _, id in BOTS do
		RoundService.removeParticipant(id)
	end
	for _, m in all do
		m:Destroy()
	end
end)

describe("Menu ready state (#135)", function()
	local t = 50000
	local waiting: any = nil -- the player who waited for a seat, for the last spec

	it("counts only players who pressed PLAY for the Intermission countdown", function()
		-- other specs may have left the loop anywhere: run it on to an empty Intermission
		for _ = 1, 10 do
			if RoundService.snapshot().phase == "Intermission" then
				break
			end
			t = math.max(t, RoundService.snapshot().endsAt) + 1
			RoundService.step(t)
		end
		t += 1
		expect(RoundService.snapshot().phase).toBe("Intermission")
		expect(#RoundService.snapshot().participants).toBe(0)
		local a, b = fakePlayer(A), fakePlayer(B)
		table.insert(fakes, a)
		table.insert(fakes, b)
		RoundService.step(t)
		expect(RoundService.snapshot().endsAt).toBe(0)
		expect(#RoundService.snapshot().participants).toBe(0)

		expect(RoundService.enterMatch(a)).toBe(true)
		RoundService.step(t + 1)
		expect(has(A)).toBe(true)
		expect(RoundService.snapshot().endsAt).toBe(0) -- one in the match: still waiting

		RoundService.enterMatch(b)
		RoundService.step(t + 2)
		expect(RoundService.snapshot().endsAt).toBe(t + 2 + Config.Round.IntermissionSeconds)

		expect(RoundService.leaveMatch(a)).toBe(true)
		RoundService.step(t + 3)
		expect(has(A)).toBe(false)
		expect(RoundService.snapshot().endsAt).toBe(0) -- back to waiting
		expect(a.attrs.InMatch).toBe(false)
		expect(a.Character).toBe(nil)
		RoundService.leaveMatch(b)
		task.wait(0.1)
	end)

	it("applies a rate-limited SetReady once the player's window reopens", function()
		local d = fakePlayer(D)
		table.insert(fakes, d)
		local c = os.clock() -- the retry reads the real clock
		expect((MatchEntryService.request(d, { ready = true }, c))).toBe("Join")
		expect((MatchEntryService.request(d, { ready = false }, c + 0.01))).toBe("Leave")
		local _, reason = MatchEntryService.request(d, { ready = true }, c + 0.02)
		expect(reason).toBe("RateLimited")
		expect(RoundService.entered(D)).toBe(false)
		task.wait(1.3)
		expect(RoundService.entered(D)).toBe(true)
		expect(d.attrs.InMatch).toBe(true)
		RoundService.leaveMatch(d)
		task.wait(0.1)
	end)

	it("removes a body that lands after the player went back to the menu", function()
		local a = fakePlayer(A, 0.3)
		table.insert(fakes, a)
		RoundService.enterMatch(a) -- the lobby spawns at once; this load takes 0.3 s
		RoundService.leaveMatch(a)
		task.wait(0.5)
		expect(#live(A)).toBe(0)
		expect(a.Character).toBe(nil)
	end)

	it("ends a quick MENU then PLAY in the lobby with one body, the new entry's, whichever load ends first", function()
		-- the old entry's load is slower than the new one's, so without care it would land last and replace it
		local b = fakePlayer(B, { 0.4, 0.1 })
		table.insert(fakes, b)
		bodies[B] = {}
		RoundService.enterMatch(b)
		RoundService.leaveMatch(b)
		RoundService.enterMatch(b)
		task.wait(1)
		expect(#live(B)).toBe(1)
		expect(b.Character).toBe(live(B)[1])
		expect(has(B)).toBe(true)
		RoundService.leaveMatch(b)
		task.wait(0.1)
	end)

	it("queues a PLAY while the match is full and seats it at the next phase start, freeing a fill bot", function()
		for _, id in BOTS do
			standIn(id)
		end
		local freed: { string } = {}
		RoundService.setSeatMaker(function(phase): boolean
			table.insert(freed, phase)
			RoundService.removeParticipant(BOTS[6])
			return true
		end)
		t += 100
		RoundService.step(t)
		RoundService.step(RoundService.snapshot().endsAt)
		expect(RoundService.snapshot().phase).toBe("Round")

		local c = fakePlayer(C, 0.3)
		table.insert(fakes, c)
		waiting = c
		expect(RoundService.enterMatch(c)).toBe(true)
		expect(has(C)).toBe(false) -- full: waits for a seat, and no bot leaves mid-round
		expect(RoundService.entered(C)).toBe(true)
		expect(c.attrs.InMatch).toBe(true)
		expect(c.attrs.MatchQueued).toBe(true)
		expect(#freed).toBe(0)

		-- time up: the Draft starts, a fill bot gives up its seat before the draft deals
		local draftSnap: RoundService.Snapshot? = nil
		local stop = RoundService.onPhase(function(phase, snap)
			if phase == "Draft" then
				draftSnap = snap
			end
		end)
		RoundService.step(RoundService.snapshot().endsAt)
		stop()
		expect(RoundService.snapshot().phase).toBe("Draft")
		expect(freed).toEqual({ "Draft" })
		expect(has(C)).toBe(true)
		expect(has(BOTS[6])).toBe(false)
		expect(#RoundService.snapshot().participants).toBe(Config.Match.MaxPlayers)
		expect(table.find((draftSnap :: RoundService.Snapshot).participants, C) ~= nil).toBe(true)
		expect(c.attrs.MatchQueued).toBe(false)
	end)

	it("seats a waiting player at once when someone leaves the full match", function()
		local d = fakePlayer(D)
		table.insert(fakes, d)
		RoundService.setSeatMaker(function(): boolean
			return false -- no fill bot to free
		end)
		RoundService.enterMatch(d)
		expect(has(D)).toBe(false)
		RoundService.removeParticipant(BOTS[5])
		expect(has(D)).toBe(true)
		expect(#RoundService.snapshot().participants).toBe(Config.Match.MaxPlayers)
	end)

	it("leaves no body outside the match after a quick MENU then PLAY at round start", function()
		bodies[C] = {}
		RoundService.step(RoundService.snapshot().endsAt) -- Round: C's round spawn takes 0.3 s
		expect(RoundService.snapshot().phase).toBe("Round")
		local c = waiting
		RoundService.leaveMatch(c)
		RoundService.enterMatch(c) -- a seat is free again: in the match, plays from the next round
		expect(has(C)).toBe(true)
		task.wait(0.5)
		expect(#live(C)).toBe(0)
		expect(c.Character).toBe(nil)
	end)
end)
