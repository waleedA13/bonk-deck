--!strict
-- The pack cards that read the round (#205), on the real round loop and real shots: Main Character Energy (how many
-- are left when the shot lands) and Underdog Arc (the round wins behind the Leader at the start of the round).
-- Stand-ins and made-up times, so nothing waits. Nothing here sets the count or the gap itself, so these fail if
-- RoundService stops telling combat.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local BananaPeels = require(ServerScriptService.Server.Movement.BananaPeels)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local Cards = require(ReplicatedStorage.Shared.Cards)
local CombatConfig = require(ServerScriptService.Server.Combat.CombatConfig)
local CombatService = require(ServerScriptService.Server.Combat.CombatService)
local RoundService = require(ServerScriptService.Server.Rounds.RoundService)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterAll = JestGlobals.afterAll

local DAMAGE = WeaponConfig.Weapons.StarterPistol.Damage
-- A holds the cards, B leads, C is the third player. BOT takes A's slot.
local A, B, C, BOT = -971, -972, -973, -974
local HIGH = Vector3.new(0, 300, 0) -- over the storm's centre, clear of the map
local PLACES: { [number]: Vector3 } = {
	[A] = Vector3.zero,
	[B] = Vector3.new(0, 0, -30),
	[C] = Vector3.new(60, 0, 0),
	[BOT] = Vector3.zero,
}

local shooters: { [number]: any } = {}
local models: { [number]: Model } = {}
local all: { Model } = {}
local shotId = 0
local loading: { [number]: boolean } = {}

-- One per id: combat keeps the first one it sees until `forget`, as it does with a Player.
local function shooterFor(id: number): any
	if shooters[id] then
		return shooters[id]
	end
	local attributes: { [string]: any } = {}
	local shooter: any = {
		UserId = id,
		Character = nil,
		attributes = attributes,
		GetNetworkPing = function(_self)
			return 0
		end,
		SetAttribute = function(_self, name: string, value: any)
			attributes[name] = value
		end,
	}
	shooters[id] = shooter
	return shooter
end

local function respawnFor(id: number): RoundService.Respawn
	local shooter = shooterFor(id)
	return function(_at: CFrame): Model?
		if loading[id] then
			task.wait(0.2)
		end
		local centre = RoundService.storm(RoundService.snapshot().endsAt) or Vector3.zero
		local model = Instance.new("Model")
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Anchored = true
		root.CanCollide = false
		root.Size = Vector3.new(2, 2, 1)
		root.Position = centre + HIGH + PLACES[id]
		root.Parent = model
		Instance.new("Humanoid").Parent = model
		model.PrimaryPart = root
		model.Parent = workspace
		models[id] = model
		table.insert(all, model)
		shooter.Character = model
		CombatService.track(id, model, shooter)
		return model
	end
end

local function humanoid(id: number): Humanoid
	return models[id]:FindFirstChildOfClass("Humanoid") :: Humanoid
end

local function hold(id: number, cards: { string })
	local list: { any } = {}
	for _, cardId in cards do
		table.insert(list, Cards.get(cardId))
	end
	CombatService.setBuild(id, CardBuild.new(list))
end

local function knockOut(id: number)
	humanoid(id).Health = 0
	task.wait() -- its Died handler
end

-- To the next round, whatever is running now.
local function nextRound()
	repeat
		RoundService.step(RoundService.snapshot().endsAt)
	until RoundService.snapshot().phase == "Round"
	task.wait()
end

-- B wins the running round.
local function finishRound()
	for _, id in RoundService.snapshot().participants do
		if id ~= B and humanoid(id).Health > 0 then
			humanoid(id).Health = 0
		end
	end
	task.wait()
	RoundService.step(workspace:GetServerTimeNow())
end

-- Ends whatever match is running and starts a new one's first round, with A, B and C in it and no cards.
local function newMatch()
	for id in shooters do
		RoundService.removeParticipant(id)
	end
	while RoundService.snapshot().phase ~= "Intermission" do
		RoundService.step(RoundService.snapshot().endsAt)
	end
	for _, id in { A, B, C } do
		RoundService.addParticipant(id, respawnFor(id))
		hold(id, {})
	end
	nextRound()
	expect(RoundService.snapshot().round).toBe(0)
end

-- `by` fires at B; `inTheAir` runs before the shot lands. Returns the health it took.
local function shoot(by: number, inTheAir: (() -> ())?): number
	local target = humanoid(B)
	target.Health = target.MaxHealth
	shotId += 1
	local t = workspace:GetServerTimeNow() + shotId * 10 -- far enough apart for the fire rate and any reload
	CombatService.sample(t)
	local origin = (models[by].PrimaryPart :: BasePart).Position + Vector3.new(0, 0, -2)
	local fire = { shotId = shotId, origin = origin, direction = Vector3.new(0, 0, -1), firedAt = t }
	local ok, why = CombatService.request(shooters[by], fire, t)
	expect(`accepted={ok} {why}`).toBe("accepted=true nil")
	if inTheAir then
		inTheAir()
	end
	CombatService.step(t + 1)
	return target.MaxHealth - target.Health
end

-- `id` slips on a peel C dropped, for a second. Returns when.
local function slip(id: number): number
	shotId += 1
	local t = workspace:GetServerTimeNow() + shotId * 10
	BananaPeels.drop(C, (models[id].PrimaryPart :: BasePart).Position, 1, t)
	CombatService.sample(t)
	CombatService.step(t)
	return t
end

afterAll(function()
	for id, shooter in shooters do
		RoundService.removeParticipant(id)
		CombatService.forget(shooter)
	end
	for _, model in all do
		model:Destroy()
	end
end)

describe("RoundService.playersLeft (#205)", function()
	it("is 0 outside a round", function()
		for _, id in { A, B, C } do
			RoundService.addParticipant(id, respawnFor(id))
		end
		RoundService.step(workspace:GetServerTimeNow())
		expect(RoundService.snapshot().phase).toBe("Intermission")
		expect(RoundService.playersLeft()).toBe(0)
	end)

	it("counts everyone in the round, a body still loading included", function()
		loading[C] = true
		nextRound()
		expect(RoundService.playersLeft()).toBe(3)
		loading[C] = nil
		task.wait(0.3)
		expect(RoundService.playersLeft()).toBe(3)
	end)

	it("leaves out a body at 0 health at once, before its Died is handled", function()
		humanoid(C).Health = 0
		expect(RoundService.playersLeft()).toBe(2)
		task.wait()
		expect(RoundService.playersLeft()).toBe(2)
	end)
end)

describe("Main Character Energy in a round (#205)", function()
	it("adds nothing with 3 left, and 35% with exactly 2", function()
		newMatch()
		hold(A, { "MainCharacterEnergy" })
		expect(shoot(A)).toBeCloseTo(DAMAGE, 3)
		knockOut(C)
		expect(shoot(A)).toBeCloseTo(DAMAGE * 1.35, 3)
	end)

	it("counts who is left when the shot lands, not when it was fired", function()
		newMatch()
		hold(A, { "MainCharacterEnergy" })
		expect(shoot(A, function()
			knockOut(C)
		end)).toBeCloseTo(DAMAGE * 1.35, 3)
	end)

	it("gives nothing to a shot whose shooter is out: they aren't one of the two", function()
		newMatch()
		hold(A, { "MainCharacterEnergy" })
		expect(shoot(A, function()
			knockOut(A)
			expect(RoundService.playersLeft()).toBe(2) -- B and C
		end)).toBeCloseTo(DAMAGE, 3)
	end)

	it("never takes a hit over the damage cap", function()
		newMatch()
		knockOut(C)
		hold(A, { "MainCharacterEnergy", "MainCharacterEnergy", "ExtraCrispy", "ExtraCrispy", "NoodleSniper" })
		humanoid(B).MaxHealth = 1000
		local most = 0
		for _ = 1, WeaponConfig.Weapons.NoodleSniper.MagSize do
			most = math.max(most, shoot(A))
		end
		expect(most).toBe(CombatConfig.MaxHitDamage)
	end)
end)

describe("Underdog Arc in a match (#205)", function()
	local function bonusOf(id: number): number
		return shooters[id].attributes.UnderdogBonus
	end

	it("gives nothing while nobody is behind", function()
		newMatch()
		hold(A, { "UnderdogArc" })
		expect(bonusOf(A)).toBe(0)
		expect(humanoid(A).WalkSpeed).toBe(16)
		expect(shoot(A)).toBeCloseTo(DAMAGE, 3)
	end)

	it("gives 15% damage and speed one win behind, from the moment it is played until the round ends", function()
		hold(A, {})
		finishRound() -- B leads 1 to 0
		nextRound()
		expect(bonusOf(A)).toBe(0)
		expect(humanoid(A).WalkSpeed).toBe(16)
		hold(A, { "UnderdogArc" }) -- mid-round, as a card from the hand is
		expect(bonusOf(A)).toBeCloseTo(0.15, 6)
		expect(humanoid(A).WalkSpeed).toBeCloseTo(16 * 1.15, 3)
		expect(shoot(A)).toBeCloseTo(DAMAGE * 1.15, 3)

		finishRound()
		expect(RoundService.snapshot().phase).toBe("Draft")
		expect(bonusOf(A)).toBe(0)
	end)

	it("counts the gap at the start of the round: up to 30%, on a body that spawns with the card", function()
		nextRound() -- B leads 2 to 0
		expect(bonusOf(A)).toBeCloseTo(0.3, 6)
		expect(humanoid(A).WalkSpeed).toBeCloseTo(16 * 1.3, 3)
		expect(shoot(A)).toBeCloseTo(DAMAGE * 1.3, 3)
	end)

	it("never takes a hit over the damage cap", function()
		hold(A, { "UnderdogArc", "ExtraCrispy", "ExtraCrispy", "NoodleSniper" })
		local most = 0
		for _ = 1, WeaponConfig.Weapons.NoodleSniper.MagSize do
			most = math.max(most, shoot(A))
		end
		expect(most).toBe(CombatConfig.MaxHitDamage)
		hold(A, { "UnderdogArc" })
	end)

	it("gives the speed back when a banana spin ends", function()
		local t = slip(A)
		expect(humanoid(A).WalkSpeed).toBe(0)
		CombatService.step(t + 1.1)
		expect(humanoid(A).WalkSpeed).toBeCloseTo(16 * 1.3, 3)
	end)

	it("never helps the Leader", function()
		hold(B, { "UnderdogArc" })
		expect(bonusOf(B)).toBe(0)
		expect(humanoid(B).WalkSpeed).toBe(16)
		hold(B, {})
	end)

	it("goes with the slot when a bot takes it mid-round", function()
		local respawn = respawnFor(BOT)
		hold(BOT, { "UnderdogArc" })
		CombatService.forget(shooters[A]) -- combat may hear of the leaver first
		expect(bonusOf(A)).toBe(0)
		expect(RoundService.handOver(A, BOT, respawn)).toBe(true)
		task.wait()
		expect(bonusOf(BOT)).toBeCloseTo(0.3, 6)
		expect(humanoid(BOT).WalkSpeed).toBeCloseTo(16 * 1.3, 3)
	end)

	it("stays the same for the rest of the round when the Leader leaves", function()
		RoundService.removeParticipant(B)
		expect(bonusOf(BOT)).toBeCloseTo(0.3, 6)
	end)

	it("ends when its owner leaves the round, and a spinning body stays still until the spin is over", function()
		local t = slip(BOT)
		RoundService.removeParticipant(BOT)
		expect(bonusOf(BOT)).toBe(0)
		expect(humanoid(BOT).WalkSpeed).toBe(0)
		CombatService.step(t + 1.1)
		expect(humanoid(BOT).WalkSpeed).toBe(16)
	end)

	it("ends with the last round of a match", function()
		newMatch()
		hold(A, { "UnderdogArc" })
		finishRound()
		nextRound()
		finishRound()
		nextRound()
		expect(bonusOf(A)).toBeCloseTo(0.3, 6)
		finishRound() -- B's third win
		expect(RoundService.snapshot().phase).toBe("MatchEnd")
		expect(bonusOf(A)).toBe(0)
	end)
end)

describe("Gravity Is Optional in a match (#205)", function()
	it("does nothing to a bot that plays it, like any card it can't use", function()
		newMatch()
		RoundService.addParticipant(BOT, respawnFor(BOT))
		hold(BOT, { "GravityIsOptional" })
		nextRound()
		expect(humanoid(BOT).WalkSpeed).toBe(16)
		expect(humanoid(BOT).JumpHeight).toBeCloseTo(7.2, 3)
		expect(shoot(BOT)).toBeCloseTo(DAMAGE, 3)
	end)
end)

return nil
