--!strict
-- The draft (#16) on the real round loop (#13) and real combat (#4, #12): stand-in participants, no Players, and
-- the round loop stepped by hand. The pool is Thicc Skin only, so every seat is offered it and the close auto-picks
-- it. Pins the end-to-end order: the close applies the picks before the next round's characters exist, so each one
-- starts with the new max health.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)
local CombatService = require(ServerScriptService.Server.Combat.CombatService)
local DraftService = require(ServerScriptService.Server.Draft.DraftService)
local RoundService = require(ServerScriptService.Server.Rounds.RoundService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterAll = JestGlobals.afterAll

local A, B = -961, -962
local models: { Model } = {}
local spawnedWith: { [number]: { number } } = { [A] = {}, [B] = {} } -- max health at each spawn

local function rig(id: number, at: CFrame): Model
	local model = Instance.new("Model")
	model.Name = `DraftStandIn{id}`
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

local function join(id: number)
	RoundService.addParticipant(id, function(at: CFrame): Model?
		local model = rig(id, at)
		CombatService.track(id, model) -- what a real spawn does on CharacterAdded
		local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
		table.insert(spawnedWith[id], humanoid.MaxHealth)
		return model
	end)
end

local stop = RoundService.onPhase(DraftService.phase)

afterAll(function()
	stop()
	RoundService.removeParticipant(A)
	RoundService.removeParticipant(B)
	for _, m in models do
		m:Destroy()
	end
end)

describe("the draft on the round loop", function()
	DraftService.use({
		rng = Random.new(16),
		clock = function()
			return workspace:GetServerTimeNow()
		end,
		pool = { Cards.get("ThiccSkin") :: Cards.Card },
		humans = function()
			return {}
		end,
		sendOffers = function() end,
		sendPicked = function() end,
		sendCurses = function() end,
		setBuild = CombatService.setBuild,
		refreshHeld = CombatService.refreshHeld,
		log = function() end,
		newMatch = CombatService.newMatch,
	})

	it("deals every participant at the draft and builds the picks into the next round's characters", function()
		local t = workspace:GetServerTimeNow()
		join(A)
		join(B)
		RoundService.step(t)
		RoundService.step(RoundService.snapshot().endsAt) -- Intermission countdown
		if RoundService.snapshot().phase == "Intermission" then
			RoundService.step(RoundService.snapshot().endsAt)
		end
		expect(RoundService.snapshot().phase).toBe("Round")
		expect(DraftService.offersFor(A)).toBeNil() -- no draft before round 1

		RoundService.step(RoundService.snapshot().endsAt) -- time up, both standing: no winner, then the draft
		expect(RoundService.snapshot().phase).toBe("Draft")
		expect(DraftService.offersFor(A)).toEqual({ "ThiccSkin" })
		expect(DraftService.offersFor(B)).toEqual({ "ThiccSkin" })
		expect((DraftService.pick(A, "ThiccSkin"))).toBe(true)

		RoundService.step(RoundService.snapshot().endsAt) -- round 2: the close auto-picks for B, then everyone spawns
		expect(RoundService.snapshot().phase).toBe("Round")
		expect(#DraftService.cardsOf(A)).toBe(1)
		expect(#DraftService.cardsOf(B)).toBe(1)
		task.wait() -- spawns run on task.spawn after the listeners
		local healthA, healthB = spawnedWith[A], spawnedWith[B]
		expect(healthA[1]).toBe(100)
		expect(healthA[#healthA]).toBe(100 + 15)
		expect(healthB[#healthB]).toBe(100 + 15)
		expect(Config.Draft.Seconds > 0).toBe(true)
	end)
end)
