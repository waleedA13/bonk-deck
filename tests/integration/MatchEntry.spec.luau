--!strict
-- The main menu's ready state (#135) on the real round loop: a player is in the match only after PLAY
-- (RoundService.enterMatch), leaves it from the menu (leaveMatch), waits for a seat while the match is full, and never
-- keeps a body outside the match. No real Players: fake ones with a LoadCharacterAsync that builds a rig (optionally
-- slowly), stand-ins for bots, and the loop stepped by hand with made-up times.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local DataRuntime = require(ServerScriptService.Server.Data.DataRuntime)
local MatchActivity = require(ServerScriptService.Server.Data.MatchActivity)
local MatchEntryService = require(ServerScriptService.Server.Rounds.MatchEntryService)
local RoundService = require(ServerScriptService.Server.Rounds.RoundService)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local WeaponStats = require(ServerScriptService.Server.Combat.WeaponStats)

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

-- Waits until `done()` (a load landed, a retry ran), up to a generous timeout, instead of a fixed sleep.
local function waitFor(done: () -> boolean, timeout: number?): boolean
	local deadline = os.clock() + (timeout or 5)
	while not done() do
		if os.clock() > deadline then
			return false
		end
		task.wait()
	end
	return true
end

local function built(id: number): number
	return #(bodies[id] or {})
end

local function has(id: number): boolean
	return table.find(RoundService.snapshot().participants, id) ~= nil
end

local function standIn(id: number)
	RoundService.addParticipant(id, function(at: CFrame): Model?
		return rig(id, at)
	end)
end

local A, B, C, D, E, F, G, H = -9101, -9102, -9103, -9104, -9105, -9106, -9107, -9108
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
		expect(waitFor(function()
			return RoundService.entered(D)
		end)).toBe(true)
		expect(d.attrs.InMatch).toBe(true)
		RoundService.leaveMatch(d)
	end)

	it("tells the funnel when it takes a player into the match, and about no other request (#331)", function()
		local told: { any } = {}
		local analytics = {
			playPressed = function(_self, player)
				table.insert(told, player)
			end,
		}
		DataRuntime.use({} :: any, analytics :: any, MatchActivity.new())
		local p = fakePlayer(-9131)
		table.insert(fakes, p)
		local c = os.clock() + 300 -- a window of its own
		MatchEntryService.request(p, { ready = "yes" }, c)
		expect(#told).toBe(0)
		expect((MatchEntryService.request(p, { ready = true }, c + 0.01))).toBe("Join")
		expect(#told).toBe(1)
		expect(told[1]).toBe(p)
		MatchEntryService.request(p, { ready = true }, c + 2) -- already in: nothing happens
		expect((MatchEntryService.request(p, { ready = false }, c + 4))).toBe("Leave")
		expect(#told).toBe(1)
		DataRuntime.reset()
	end)

	it("counts bad payloads and requests over the limit apart", function()
		local e = fakePlayer(E)
		local c = os.clock() + 100 -- a window of its own, no retry fires before the spec ends
		MatchEntryService.request(e, { ready = "yes" }, c)
		MatchEntryService.request(e, { ready = true, extra = 1 }, c + 0.01)
		MatchEntryService.request(e, nil, c + 0.02) -- over the limit before the parse: limited, not malformed
		local malformed, limited = MatchEntryService.rejects(e)
		expect(malformed).toBe(2)
		expect(limited).toBe(1)
		expect(RoundService.entered(E)).toBe(false)
	end)

	-- #162, #177, HANDOFF §7: MENU mid-match drops the cards but keeps the weapon the weapon card gave (decided by
	-- hatimthegoat-ui on 2026-12-21).
	it("keeps the card weapon through MENU and drops the cards (#162, #177)", function()
		local id = -9121
		local p = fakePlayer(id)
		table.insert(fakes, p)
		local spam, sniper = Cards.get("SpamClicker"), Cards.get("NoodleSniper")
		assert(spam and sniper, "expected Spam Clicker and the Noodle Sniper card")
		WeaponStats.setBuild(id, CardBuild.new({ spam, sniper }))
		expect(WeaponStats.choose(id, "NoodleSniper")).toBe(true)
		expect(WeaponStats.get(id, "NoodleSniper")).never.toBe(WeaponConfig.Weapons.NoodleSniper) -- cards on
		local c = os.clock() + 200 -- a window of its own
		expect((MatchEntryService.request(p, { ready = true }, c))).toBe("Join")
		expect((MatchEntryService.request(p, { ready = false }, c + 0.01))).toBe("Leave")
		expect(WeaponStats.equipped(id)).toBe("NoodleSniper")
		expect(WeaponStats.cardWeapon(id)).toBe("NoodleSniper")
		expect(WeaponStats.get(id, "NoodleSniper")).toBe(WeaponConfig.Weapons.NoodleSniper) -- cards gone
		WeaponStats.forget(id)
	end)

	it("removes a body that lands after the player went back to the menu", function()
		local a = fakePlayer(A, 0.3)
		table.insert(fakes, a)
		bodies[A] = {}
		RoundService.enterMatch(a) -- the lobby spawns at once; this load takes 0.3 s
		RoundService.leaveMatch(a)
		expect(waitFor(function()
			return built(A) == 1
		end)).toBe(true)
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
		expect(waitFor(function()
			return built(B) == 2 and b.Character ~= nil
		end)).toBe(true)
		expect(#live(B)).toBe(1)
		expect(b.Character).toBe(live(B)[1])
		expect(has(B)).toBe(true)
		RoundService.leaveMatch(b)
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
		expect(waitFor(function()
			return built(C) == 1
		end)).toBe(true)
		expect(#live(C)).toBe(0)
		expect(c.Character).toBe(nil)
	end)

	it(
		"takes a waiting player out of the line on MENU or on leaving the server, and seats the rest in order",
		function()
			expect(#RoundService.snapshot().participants).toBe(Config.Match.MaxPlayers)
			local asked: { string } = {}
			RoundService.setSeatMaker(function(phase): boolean
				table.insert(asked, phase)
				return false -- no fill bot can go (all have wins, or hold a leaver's slot)
			end)
			local e, f, g, h = fakePlayer(E), fakePlayer(F), fakePlayer(G), fakePlayer(H)
			for _, fake in { e, f, g, h } do
				table.insert(fakes, fake)
				expect(RoundService.enterMatch(fake)).toBe(true)
			end
			expect(RoundService.queued()).toBe(4)
			expect(RoundService.enterMatch(g)).toBe(false) -- a repeat PLAY doesn't take a second place in line

			expect(RoundService.leaveMatch(e)).toBe(true) -- MENU while waiting
			expect(RoundService.entered(E)).toBe(false)
			expect(e.attrs.InMatch).toBe(false)
			expect(e.attrs.MatchQueued).toBe(false)
			RoundService.playerLeaving(F) -- left the server while waiting
			expect(RoundService.entered(F)).toBe(false)
			expect(RoundService.queued()).toBe(2)

			-- a phase start where the seat maker frees nobody: both keep waiting, the match stays full
			RoundService.step(RoundService.snapshot().endsAt)
			expect(RoundService.snapshot().phase).toBe("Draft")
			expect(asked).toEqual({ "Draft" })
			expect(RoundService.queued()).toBe(2)
			expect(#RoundService.snapshot().participants).toBe(Config.Match.MaxPlayers)

			-- seats free one at a time: first come, first seated
			RoundService.removeParticipant(BOTS[4])
			expect(has(G)).toBe(true)
			expect(has(H)).toBe(false)
			RoundService.removeParticipant(BOTS[3])
			expect(has(H)).toBe(true)
			expect(has(E) or has(F)).toBe(false)
			expect(RoundService.queued()).toBe(0)
		end
	)
end)
