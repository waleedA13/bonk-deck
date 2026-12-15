--!strict
-- A leaver's slot handed to a bot (#22) on the real round loop: stand-ins, no Players, the loop stepped by hand.
-- The bot keeps the leaver's round wins (so the Leader), their place in this round's knockout order, and their
-- life: a leaver still standing mid-round is replaced by a bot standing where they were; one already knocked out
-- stays out until the next round; in the Intermission the bot spawns like a joiner.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local RoundService = require(ServerScriptService.Server.Rounds.RoundService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterAll = JestGlobals.afterAll

local A, B, C, D = -931, -932, -933, -934
local BOT_A, BOT_C, BOT_D = -941, -943, -944
local models: { [number]: Model? } = {}
local all: { Model } = {}
local slowSpawns: { [number]: boolean } = {} -- these stand-ins take a while to load, like LoadCharacterAsync
local spawnedAt: { [number]: CFrame } = {} -- where each stand-in was last asked to spawn

local function rig(id: number, at: CFrame): Model
	local model = Instance.new("Model")
	model.Name = `HandOverStandIn{id}`
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Size = Vector3.new(2, 2, 1)
	root.Parent = model
	Instance.new("Humanoid").Parent = model
	model.PrimaryPart = root
	model:PivotTo(at)
	model.Parent = workspace
	models[id] = model
	table.insert(all, model)
	return model
end

local function respawnFor(id: number): RoundService.Respawn
	return function(at: CFrame): Model?
		spawnedAt[id] = at
		if slowSpawns[id] then
			task.wait(0.3)
		end
		return rig(id, at)
	end
end

local function knockOut(id: number)
	local humanoid = (models[id] :: Model):FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.Health = 0
	task.wait()
end

-- Who takes whose slot when they leave; the listener only records, the specs assert outside it.
local takers: { [number]: number } = {}
local handedOver: { [number]: boolean } = {}
local stopLeaving = RoundService.onLeaving(function(id: number)
	local bot = takers[id]
	if bot then
		handedOver[id] = RoundService.handOver(id, bot, respawnFor(bot))
	end
end)

local function has(id: number): boolean
	return table.find(RoundService.snapshot().participants, id) ~= nil
end

local function stepNow()
	RoundService.step(workspace:GetServerTimeNow())
end

afterAll(function()
	stopLeaving()
	for _, id in { A, B, C, D, BOT_A, BOT_C, BOT_D, -960 } do
		RoundService.removeParticipant(id)
	end
	for _, m in all do
		m:Destroy()
	end
end)

describe("RoundService.handOver", function()
	it("spawns the bot like a joiner when the slot is handed over in the Intermission", function()
		RoundService.addParticipant(D, respawnFor(D))
		task.wait()
		expect(RoundService.snapshot().phase).toBe("Intermission")
		takers[D] = BOT_D
		RoundService.playerLeaving(D)
		task.wait()
		expect(handedOver[D]).toBe(true)
		expect(has(D)).toBe(false)
		expect(has(BOT_D)).toBe(true)
		local botD = models[BOT_D]
		expect(botD ~= nil and botD.Parent ~= nil).toBe(true)
		RoundService.removeParticipant(BOT_D)
	end)

	it("gives the bot the leader's wins and their life mid-round, standing where they stood", function()
		RoundService.addParticipant(A, respawnFor(A))
		RoundService.addParticipant(B, respawnFor(B))
		RoundService.addParticipant(C, respawnFor(C))
		stepNow()
		RoundService.step(RoundService.snapshot().endsAt) -- the countdown
		if RoundService.snapshot().phase == "Intermission" then
			RoundService.step(RoundService.snapshot().endsAt)
		end
		expect(RoundService.snapshot().phase).toBe("Round")
		task.wait()
		knockOut(B)
		knockOut(C)
		stepNow()
		expect(RoundService.snapshot().phase).toBe("Draft") -- A won round 1
		expect(RoundService.snapshot().leader).toBe(A)

		RoundService.step(RoundService.snapshot().endsAt) -- round 2
		task.wait()
		knockOut(C)
		stepNow()
		local whereA = (models[A] :: Model):GetPivot().Position

		takers[A] = BOT_A
		RoundService.playerLeaving(A)
		task.wait()
		expect(handedOver[A]).toBe(true)
		local snap = RoundService.snapshot()
		expect(has(A)).toBe(false)
		expect(has(BOT_A)).toBe(true)
		expect(snap.wins[BOT_A]).toBe(1)
		expect(snap.leader).toBe(BOT_A)
		expect(snap.knockoutOrder).toEqual({ C })
		expect(snap.phase).toBe("Round") -- the round goes on: the bot and B are still standing
		local centre, radius = RoundService.storm()
		expect(typeof(centre)).toBe("Vector3")
		expect((radius :: number) > 0).toBe(true)
		expect(((models[BOT_A] :: Model):GetPivot().Position - whereA).Magnitude < 0.01).toBe(true)
	end)

	it("keeps a knocked-out leaver out until the next round, holding their place in the knockout order", function()
		takers[C] = BOT_C
		RoundService.playerLeaving(C) -- C is out in round 2
		task.wait()
		expect(handedOver[C]).toBe(true)
		expect(models[BOT_C]).toBeNil() -- no body this round
		local snap = RoundService.snapshot()
		expect(snap.knockoutOrder).toEqual({ BOT_C })
		expect(snap.phase).toBe("Round")

		knockOut(B)
		stepNow()
		local draft = RoundService.snapshot()
		expect(draft.phase).toBe("Draft")
		expect((RoundService.storm())).toBeNil() -- no circle outside a round
		expect(draft.winner).toBe(BOT_A) -- the bot that took A's life won it, not the bot with no body
		expect(draft.wins[BOT_A]).toBe(2)
		expect(draft.knockoutOrder).toEqual({ BOT_C, B })
	end)

	it("spawns the bot on the leaver's round pad when they leave while it is still loading them", function()
		slowSpawns[B] = true
		local oldB = models[B] :: Model -- last round's body, left where it fell (under the map, like the kill floor)
		oldB:PivotTo(CFrame.new(0, -500, 0))
		RoundService.step(RoundService.snapshot().endsAt) -- round 3: B's body loads slowly
		takers[B] = -942
		RoundService.playerLeaving(B)
		task.wait(0.5)
		expect(handedOver[B]).toBe(true)
		local bot = models[-942]
		assert(bot, "the bot spawned")
		expect((bot:GetPivot().Position - oldB:GetPivot().Position).Magnitude > 0.01).toBe(true)
		expect((bot:GetPivot().Position - (spawnedAt[B] :: CFrame).Position).Magnitude < 0.01).toBe(true) -- B's pad
		expect(models[BOT_C] ~= nil).toBe(true) -- the bot with C's slot plays this round
	end)

	it("counts a leaver who died this frame as out, before their Died handler runs", function()
		local bot = models[BOT_C] :: Model
		local humanoid = bot:FindFirstChildOfClass("Humanoid") :: Humanoid
		takers[BOT_C] = -953
		humanoid.Health = 0
		RoundService.playerLeaving(BOT_C) -- same frame: Died hasn't been handled
		task.wait()
		expect(handedOver[BOT_C]).toBe(true)
		expect(models[-953]).toBeNil()
		local order = RoundService.snapshot().knockoutOrder
		expect(order[#order]).toBe(-953)
		RoundService.removeParticipant(-953)
	end)

	it("refuses an id that isn't in the match, or one already taken", function()
		expect(RoundService.handOver(-999, -998, respawnFor(-998))).toBe(false)
		expect(RoundService.handOver(BOT_A, -942, respawnFor(-942))).toBe(false) -- -942 still has B's slot
	end)

	it("removes a leaver nobody takes over", function()
		RoundService.playerLeaving(-942)
		expect(has(-942)).toBe(false)
	end)

	it("removes the leaver at once even if a listener yields (listeners must not)", function()
		local stopSlow = RoundService.onLeaving(function()
			task.wait(0.2)
		end)
		local E = -960
		RoundService.addParticipant(E, respawnFor(E))
		expect(has(E)).toBe(true)
		task.spawn(RoundService.playerLeaving, E)
		local removedAtOnce = not has(E)
		stopSlow()
		task.wait(0.3)
		expect(removedAtOnce).toBe(true)
	end)
end)
