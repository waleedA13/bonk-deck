--!strict
-- RoundService (#13) driven by time with stand-in participants: no real players, every respawn builds a rig, and
-- `step(t)` is called with made-up times, so nothing waits. Covers the phase order, what listeners see, and that
-- listeners run before anyone spawns (#16 applies cards picked at the draft close before combat reads max health
-- and the shield from a new character, even for a bot whose respawn doesn't yield).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local RoundService = require(ServerScriptService.Server.Rounds.RoundService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterAll = JestGlobals.afterAll

local models: { Model } = {}
local events: { string } = {}

local function rig(id: number, at: CFrame): Model
	local model = Instance.new("Model")
	model.Name = `RoundStandIn{id}`
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Size = Vector3.new(2, 2, 1)
	root.Parent = model
	Instance.new("Humanoid").Parent = model
	model.PrimaryPart = root
	model:PivotTo(at)
	model.Parent = workspace
	table.insert(models, model)
	return model
end

-- A participant whose respawn never yields (a bot's might not).
local function join(id: number)
	RoundService.addParticipant(id, function(at: CFrame): Model?
		table.insert(events, `spawn {id}`)
		return rig(id, at)
	end)
end

afterAll(function()
	for _, m in models do
		m:Destroy()
	end
end)

describe("RoundService", function()
	local snaps: { [string]: RoundService.Snapshot } = {}
	local stop = RoundService.onPhase(function(phase, snap)
		table.insert(events, `phase {phase}`)
		snaps[phase] = snap
	end)

	it("waits in the Intermission until 2 players are in, then counts down to round 1", function()
		local t = 1000
		join(-901)
		RoundService.step(t)
		expect(RoundService.snapshot().phase).toBe("Intermission")
		join(-902)
		RoundService.step(t + 1)
		local snap = RoundService.snapshot()
		expect(snap.phase).toBe("Intermission")
		expect(snap.endsAt).toBe(t + 1 + Config.Round.IntermissionSeconds)

		table.clear(events)
		RoundService.step(snap.endsAt)
		expect(RoundService.snapshot().phase).toBe("Round")
	end)

	it("runs the phase listeners before anyone spawns for the round", function()
		expect(events[1]).toBe("phase Round")
		expect(table.find(events, "spawn -901") ~= nil).toBe(true)
		expect(table.find(events, "spawn -901") > 1).toBe(true)
		expect(table.find(events, "spawn -902") > 1).toBe(true)
	end)

	it("lists who is standing in the round with their characters (#84's launchers read it)", function()
		local standing = RoundService.standing()
		local a, b = standing[-901], standing[-902]
		expect(a and a.Name).toBe("RoundStandIn-901")
		expect(b and b.Name).toBe("RoundStandIn-902")
	end)

	it("gives a time-up round with 2 standing no winner, and tells the draft so", function()
		local snap = RoundService.snapshot()
		RoundService.step(snap.endsAt)
		local draft = RoundService.snapshot()
		expect(draft.phase).toBe("Draft")
		expect(draft.round).toBe(1)
		expect(draft.winner).toBeNil()
		expect(snaps.Draft.winner).toBeNil()
		expect(draft.endsAt).toBe(snap.endsAt + Config.Draft.Seconds)
		expect((next(RoundService.standing()))).toBeNil() -- nobody stands in a round outside one
	end)

	it("ends the match with no winner when a player leaves and only one is left", function()
		RoundService.removeParticipant(-902)
		RoundService.step(RoundService.snapshot().endsAt)
		local over = RoundService.snapshot()
		expect(over.phase).toBe("MatchEnd")
		expect(over.winner).toBeNil()
		RoundService.removeParticipant(-901)
	end)

	it("knocks out anyone who reaches the kill floor, and the last one standing wins the round", function()
		local floor = Instance.new("Part")
		floor.Name = "RoundSpecKillFloor"
		floor.Anchored = true
		floor.CanCollide = false
		floor.Size = Vector3.new(50, 2, 50)
		floor.Position = Vector3.new(5000, -40, 0)
		CollectionService:AddTag(floor, "KillFloor")
		floor.Parent = workspace
		table.insert(models, floor :: any)

		RoundService.step(RoundService.snapshot().endsAt) -- MatchEnd -> Intermission
		join(-903)
		join(-904)
		RoundService.step(RoundService.snapshot().endsAt) -- waiting ends: the countdown starts
		RoundService.step(RoundService.snapshot().endsAt) -- round 1
		expect(RoundService.snapshot().phase).toBe("Round")

		local fallen = models[#models] :: Model -- the last rig spawned
		local fallenId = if fallen.Name == "RoundStandIn-903" then -903 else -904
		fallen:PivotTo(CFrame.new(5000, -45, 0))
		local t = RoundService.snapshot().endsAt - 30
		RoundService.step(t) -- the kill floor takes its health
		RoundService.step(t + 0.1) -- counted out (and the round over)
		local draft = RoundService.snapshot()
		expect(draft.phase).toBe("Draft")
		expect(draft.winner).toBe(if fallenId == -903 then -904 else -903)
		RoundService.removeParticipant(-903)
		RoundService.removeParticipant(-904)
		stop()
	end)

	-- #136: at a round start a player's new body loads (LoadCharacterAsync yields) while last round's body is still
	-- theirs. That old body reaching the kill floor then is not a knockout: no Knockout to the clients, and they stay
	-- in the round they are about to spawn into.
	it("leaves last round's body alone on the kill floor while the new one loads", function()
		RoundService.step(RoundService.snapshot().endsAt) -- the empty Draft left above ends the match
		RoundService.step(RoundService.snapshot().endsAt) -- MatchEnd -> Intermission
		expect(RoundService.snapshot().phase).toBe("Intermission")

		local holding = false
		local release = Instance.new("BindableEvent")
		RoundService.addParticipant(-905, function(at: CFrame): Model?
			if holding then
				release.Event:Wait()
			end
			return rig(-905, at)
		end)
		join(-906)
		RoundService.step(RoundService.snapshot().endsAt) -- waiting ends: the countdown starts
		RoundService.step(RoundService.snapshot().endsAt) -- round 1
		RoundService.step(RoundService.snapshot().endsAt) -- time up, 2 standing: the draft
		expect(RoundService.snapshot().phase).toBe("Draft")

		local old: Model? = nil
		for _, m in models do
			if m.Name == "RoundStandIn-905" and m.Parent then
				old = m
			end
		end
		assert(old, "-905 has a body from round 1")
		local humanoid = old:FindFirstChildOfClass("Humanoid")
		assert(humanoid, "the stand-in rig has a Humanoid")

		holding = true
		local start = RoundService.snapshot().endsAt
		RoundService.step(start) -- round 2: -905's new body is loading
		old:PivotTo(CFrame.new(5000, -45, 0)) -- last round's body falls onto the kill floor
		RoundService.step(start + 0.1)
		expect(humanoid.Health > 0).toBe(true)

		holding = false
		release:Fire()
		task.wait()
		RoundService.step(start + 0.2)
		local snap = RoundService.snapshot()
		expect(snap.phase).toBe("Round")
		expect(table.find(snap.knockoutOrder, -905)).toBeNil()
		RoundService.removeParticipant(-905)
		RoundService.removeParticipant(-906)
		release:Destroy()
	end)

	-- #170: the step reads who is standing without copying the list every frame.
	describe("a body that goes away without dying", function()
		local ids = { -911, -912, -913 }

		-- Ends whatever phase the loop is in until a round with exactly `ids` starts.
		local function startRound()
			for _, id in RoundService.snapshot().participants do
				RoundService.removeParticipant(id)
			end
			for _ = 1, 10 do
				if RoundService.snapshot().phase == "Intermission" then
					break
				end
				RoundService.step(RoundService.snapshot().endsAt)
			end
			for _, id in ids do
				join(id)
			end
			RoundService.step(RoundService.snapshot().endsAt) -- waiting ends: the countdown starts
			RoundService.step(RoundService.snapshot().endsAt) -- round 1
			expect(RoundService.snapshot().phase).toBe("Round")
		end

		it("is out, and the round goes on while 2 are standing", function()
			startRound()
			local standing = RoundService.standing()
			local t = RoundService.snapshot().endsAt - 1
			standing[-911]:Destroy()
			RoundService.step(t)
			local snap = RoundService.snapshot()
			expect(snap.phase).toBe("Round")
			expect(snap.knockoutOrder).toEqual({ -911 })
			RoundService.step(t)
			expect(RoundService.snapshot().phase).toBe("Round")

			standing[-912]:Destroy()
			RoundService.step(t)
			local draft = RoundService.snapshot()
			expect(draft.phase).toBe("Draft")
			expect(draft.winner).toBe(-913)
			expect(draft.knockoutOrder).toEqual({ -911, -912 })
		end)

		it("gives the round no winner when everyone's goes in the same step", function()
			startRound()
			for _, model in RoundService.standing() do
				model:Destroy()
			end
			RoundService.step(RoundService.snapshot().endsAt - 1)
			local draft = RoundService.snapshot()
			expect(draft.phase).toBe("Draft")
			expect(draft.winner).toBeNil()
			expect(#draft.knockoutOrder).toBe(3)
		end)
	end)

	it("keeps a participant in the round while their new body loads, even with the old one gone (#170)", function()
		local holding = false
		local release = Instance.new("BindableEvent")
		RoundService.addParticipant(-914, function(at: CFrame): Model?
			if holding then
				release.Event:Wait()
			end
			return rig(-914, at)
		end)
		RoundService.step(RoundService.snapshot().endsAt) -- a round with -914 in it
		local old = RoundService.standing()[-914]
		assert(old, "-914 has a body")
		RoundService.step(RoundService.snapshot().endsAt) -- time up: the draft
		expect(RoundService.snapshot().phase).toBe("Draft")

		old:Destroy()
		holding = true
		local start = RoundService.snapshot().endsAt
		RoundService.step(start) -- the next round: the new body is loading
		RoundService.step(start + 0.1)
		expect(RoundService.snapshot().phase).toBe("Round")
		expect(RoundService.snapshot().knockoutOrder).toEqual({})

		holding = false
		release:Fire()
		task.wait()
		RoundService.step(start + 0.2)
		expect(RoundService.standing()[-914] ~= nil).toBe(true)
		RoundService.removeParticipant(-914)
		release:Destroy()
		RoundService.step(RoundService.snapshot().endsAt) -- time up: back to the draft
	end)

	it("tells the phase on its own, without a snapshot (#170)", function()
		expect(RoundService.phase()).toBe("Draft")
		RoundService.step(RoundService.snapshot().endsAt)
		expect(RoundService.phase()).toBe("Round")
		expect(RoundService.phase()).toBe(RoundService.snapshot().phase)
	end)
end)
