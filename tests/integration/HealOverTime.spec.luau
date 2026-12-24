--!strict
-- Healing cards through the real combat step: Hot Spring (#105) and Snack Break (#205), the server's samples of the
-- body, the ticks, the `Healing` signal and the pause outside the Storm circle. Rigs and made-up times, so nothing
-- waits.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local CombatConfig = require(ServerScriptService.Server.Combat.CombatConfig)
local CombatService = require(ServerScriptService.Server.Combat.CombatService)
local Config = require(ReplicatedStorage.Shared.Config)
local RoundService = require(ServerScriptService.Server.Rounds.RoundService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach
local afterAll = JestGlobals.afterAll
local beforeAll = JestGlobals.beforeAll

local DT = 1 / CombatConfig.HistoryHz
local TICK = CombatConfig.HealTickSeconds
local BASE = Vector3.new(-3000, 50, 0)

local clock = 80000
local nextId = 700000
local made: { { id: number, model: Model, player: any } } = {}

type Body = { id: number, root: BasePart, humanoid: Humanoid, player: any, attributes: { [string]: any } }

-- A tracked rig with `cards`, at `health`. `bot`: a bot's negative id and no Player behind it.
local function body(cards: { any }, health: number, bot: boolean?): Body
	nextId += 1
	local id = if bot then -nextId else nextId
	local model = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.CanCollide = false
	root.Size = Vector3.new(2, 2, 1)
	root.Position = BASE
	root.Parent = model
	local humanoid = Instance.new("Humanoid")
	humanoid.Parent = model
	model.PrimaryPart = root
	model.Parent = workspace
	local attributes: { [string]: any } = {}
	local player: any = {
		UserId = id,
		Character = model,
		GetNetworkPing = function(_self)
			return 0
		end,
		SetAttribute = function(_self, name, value)
			attributes[name] = value
		end,
	}
	CombatService.setBuild(id, CardBuild.new(cards))
	CombatService.track(id, model, if bot then nil else player, clock)
	humanoid.Health = health
	table.insert(made, { id = id, model = model, player = player })
	return { id = id, root = root, humanoid = humanoid, player = player, attributes = attributes }
end

-- Runs combat for `seconds` at the sample rate, `each(secondsIn)` before every frame.
local function run(seconds: number, each: ((number) -> ())?)
	for i = 1, math.round(seconds / DT) do
		clock += DT
		if each then
			each(i * DT)
		end
		CombatService.sample(clock)
		CombatService.step(clock)
	end
end

local function hotSpring(): Cards.Card
	return Cards.get("HotSpring") :: Cards.Card
end

local function snackBreak(): Cards.Card
	return Cards.get("SnackBreak") :: Cards.Card
end

-- An accepted shot from where the body stands.
local function shoot(b: Body, shotId: number)
	local origin = b.root.Position + Vector3.new(0, CombatConfig.ChestHeight, 0)
	local fire = { shotId = shotId, origin = origin, direction = Vector3.xAxis, firedAt = clock }
	expect((CombatService.request(b.player, fire, clock))).toBe(true)
end

afterEach(function()
	for _, entry in made do
		CombatService.forget(entry.player)
		CombatService.untrack(entry.id)
		entry.model:Destroy()
	end
	table.clear(made)
	clock += 1000
end)

describe("healing over time (#105)", function()
	it("heals nothing in the first second, then 5 HP a second", function()
		local b = body({ hotSpring() }, 40)
		run(0.95)
		expect(b.humanoid.Health).toBe(40)
		run(4.05) -- 4 s of healing by now, given in ticks
		expect(math.abs(b.humanoid.Health - 60) <= 5 * TICK + 0.5).toBe(true)
	end)

	it("keeps the full rate at a frame rate the tick doesn't divide into", function()
		local b = body({ hotSpring() }, 5)
		for _ = 1, 19 * 19 do
			clock += 1 / 19
			CombatService.sample(clock)
			CombatService.step(clock)
		end
		-- 18 s past the wait: 90 HP, give or take the tick that is due (a tick a frame late each time loses 4.5)
		expect(math.abs(b.humanoid.Health - 95) <= 5 * TICK).toBe(true)
	end)

	it("gives one tick after a server hitch, not every tick it missed", function()
		local b = body({ hotSpring() }, 10)
		run(3)
		local before = b.humanoid.Health
		clock += 6
		CombatService.sample(clock)
		CombatService.step(clock)
		CombatService.step(clock + DT)
		expect(b.humanoid.Health - before <= 5 * TICK + 1e-3).toBe(true)
	end)

	it("gives the health in ticks, never every frame", function()
		local b = body({ hotSpring() }, 40)
		run(2)
		local changes, last = 0, b.humanoid.Health
		run(4, function()
			if b.humanoid.Health ~= last then
				changes += 1
				last = b.humanoid.Health
			end
		end)
		expect(changes >= 6 and changes <= 4 / TICK).toBe(true)
	end)

	it("stops while the player moves and waits the second again", function()
		local b = body({ hotSpring() }, 40)
		run(3)
		local before = b.humanoid.Health
		expect(before > 40).toBe(true)
		run(3, function(s)
			b.root.Position = BASE + Vector3.new(16 * s, 0, 0)
		end)
		expect(b.humanoid.Health <= before + 5 * TICK).toBe(true) -- at most the tick already due
		local stopped = b.humanoid.Health
		run(0.9)
		expect(b.humanoid.Health).toBe(stopped)
		run(1.1)
		expect(b.humanoid.Health > stopped).toBe(true)
	end)

	it("keeps healing through physics jitter and through shooting", function()
		local b = body({ hotSpring() }, 40)
		local rng = Random.new(5)
		local shotId = 0
		run(5, function(s)
			b.root.Position = BASE + rng:NextUnitVector() * 0.2
			if math.floor(s) > shotId then
				shotId += 1
				local origin = b.root.Position + Vector3.new(0, CombatConfig.ChestHeight, 0)
				local fire = { shotId = shotId, origin = origin, direction = Vector3.xAxis, firedAt = clock }
				expect((CombatService.request(b.player, fire, clock))).toBe(true)
			end
		end)
		expect(b.humanoid.Health >= 57).toBe(true)
	end)

	it("never goes above max health", function()
		local b = body({ hotSpring() }, 99)
		run(4)
		expect(b.humanoid.Health).toBe(b.humanoid.MaxHealth)
	end)

	it("never heals a knocked-out body, even with health put back on it", function()
		local b = body({ hotSpring() }, 40)
		run(0.5)
		CombatService.hazardHits("FoodLauncher", 500, BASE, clock, { { victim = b.id } })
		expect(b.humanoid.Health <= 0).toBe(true)
		run(3)
		expect(b.humanoid.Health <= 0).toBe(true)
		b.humanoid.Health = 10
		run(3)
		expect(b.humanoid.Health).toBe(10)
	end)

	it("heals nobody without the card", function()
		local b = body({ Cards.get("ThiccSkin") }, 40)
		run(4)
		expect(b.humanoid.Health).toBe(40)
	end)

	it("treats a bot the same: it heals when it stands, not when it walks", function()
		local b = body({ hotSpring() }, 40, true)
		run(3, function(s)
			b.root.Position = BASE + Vector3.new(16 * s, 0, 0)
		end)
		expect(b.humanoid.Health).toBe(40)
		run(3)
		expect(b.humanoid.Health > 45).toBe(true)
	end)

	it("restarts on shooting, not moving, for Snack Break (#205)", function()
		local b = body({ snackBreak() }, 40)
		run(4, function(s)
			b.root.Position = BASE + Vector3.new(16 * s, 0, 0)
		end)
		local before = b.humanoid.Health
		expect(before > 40).toBe(true)
		shoot(b, 1)
		run(2.9)
		expect(b.humanoid.Health).toBe(before)
		run(1)
		expect(b.humanoid.Health > before).toBe(true)
	end)

	it("keeps Snack Break's wait going through a hit (#205, owner)", function()
		local b = body({ snackBreak() }, 80)
		run(2.5)
		CombatService.hazardHits("FoodLauncher", 20, BASE, clock, { { victim = b.id } })
		expect(b.humanoid.Health).toBe(60)
		run(1.5)
		expect(b.humanoid.Health > 60).toBe(true)
	end)

	it("says so in `Healing` while ticks raise health, and only then (#205, for the effects)", function()
		local b = body({ snackBreak() }, 90)
		expect(b.attributes.Healing).toBe(false)
		run(2.9)
		expect(b.attributes.Healing).toBe(false)
		run(1.2)
		expect(b.attributes.Healing).toBe(true)
		shoot(b, 1)
		run(2 * TICK)
		expect(b.attributes.Healing).toBe(false)
		run(10) -- full health again long before this
		expect(b.humanoid.Health).toBe(b.humanoid.MaxHealth)
		expect(b.attributes.Healing).toBe(false)
	end)

	it("sends `Healing` when it changes, not every tick", function()
		local b = body({ snackBreak() }, 10)
		local sent = 0
		b.player.SetAttribute = function(_self, name, _value)
			sent += if name == "Healing" then 1 else 0
		end
		run(10)
		expect(sent).toBe(1)
	end)

	it("clears `Healing` when the body is knocked out, goes away or starts a new life", function()
		local b = body({ snackBreak() }, 10)
		run(4)
		expect(b.attributes.Healing).toBe(true)
		CombatService.hazardHits("FoodLauncher", 500, BASE, clock, { { victim = b.id } })
		run(2 * TICK)
		expect(b.attributes.Healing).toBe(false)

		local gone = body({ snackBreak() }, 10)
		run(4)
		expect(gone.attributes.Healing).toBe(true)
		CombatService.untrack(gone.id)
		expect(gone.attributes.Healing).toBe(false)

		local menu = body({ snackBreak() }, 10)
		run(4)
		expect(menu.attributes.Healing).toBe(true)
		CombatService.forget(menu.player, true) -- MENU mid-match: the Player stays, and its attributes with it
		expect(menu.attributes.Healing).toBe(false)

		local again = body({ snackBreak() }, 10)
		run(4)
		expect(again.attributes.Healing).toBe(true)
		CombatService.track(again.id, again.root.Parent :: Model, again.player, clock)
		expect(again.attributes.Healing).toBe(false)
	end)
end)

-- These run a real round and never set the pause themselves, so they fail if RoundService stops handing it to combat.
describe("the healing pause outside the Storm circle (#105, owner on #113)", function()
	local ids = { -951, -952 }
	local rigs: { Instance } = {}
	local started, endsAt = 0, 0
	local centre, spot = BASE, BASE

	beforeAll(function()
		for _, id in ids do
			RoundService.addParticipant(id, function(at: CFrame): Model?
				local model = Instance.new("Model")
				local root = Instance.new("Part")
				root.Name = "HumanoidRootPart"
				root.Anchored = true
				root.Parent = model
				Instance.new("Humanoid").Parent = model
				model.PrimaryPart = root
				model:PivotTo(at)
				model.Parent = workspace
				table.insert(rigs, model)
				return model
			end)
		end
		expect(RoundService.outsideStorm(BASE * 100, clock)).toBe(false) -- no round, no storm
		RoundService.step(clock)
		RoundService.step(RoundService.snapshot().endsAt)
		expect(RoundService.snapshot().phase).toBe("Round")
		endsAt = RoundService.snapshot().endsAt
		started = endsAt - Config.Round.RoundSeconds
		centre = RoundService.storm(started) :: Vector3
		-- halfway between the full circle and the last one: inside when the storm starts, outside from 47.5 s
		spot = centre + Vector3.new((Config.Storm.StartRadius + Config.Storm.EndRadius) / 2, 0, 0)
	end)

	afterAll(function()
		for _, id in ids do
			RoundService.removeParticipant(id)
		end
		for _, model in rigs do
			model:Destroy()
		end
	end)

	-- One timeline for both cards: a heal tick never runs backwards.
	it(
		"stops whoever the circle shrinks past; back inside, Hot Spring waits its second and Snack Break heals",
		function()
			clock = started
			local b, snack = body({ hotSpring() }, 1), body({ snackBreak() }, 40)
			b.root.Position, snack.root.Position = spot, spot
			run(5)
			expect(b.humanoid.Health > 15).toBe(true)
			expect(snack.humanoid.Health > 40).toBe(true)

			clock = endsAt - 10
			b.humanoid.Health, snack.humanoid.Health = 1, 40
			run(8)
			expect(RoundService.outsideStorm(spot, clock)).toBe(true)
			expect(b.humanoid.Health).toBe(1)
			expect(snack.humanoid.Health).toBe(40)
			expect(snack.attributes.Healing).toBe(false)

			b.root.Position, snack.root.Position = centre, centre -- moving restarts Hot Spring's second, not Snack Break's 3
			run(0.9)
			expect(b.humanoid.Health).toBe(1)
			expect(snack.humanoid.Health > 40).toBe(true)
			expect(snack.humanoid.Health <= 40 + 3 * (0.9 + TICK)).toBe(true) -- the seconds outside aren't paid back
			run(1.1)
			expect(b.humanoid.Health > 1).toBe(true)
		end
	)
end)

return nil
