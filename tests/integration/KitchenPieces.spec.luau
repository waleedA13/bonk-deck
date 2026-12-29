--!strict
-- The Kitchen pieces (#244) end to end on the server, on a spec map loaded through MapService: which pieces it finds,
-- the events with their server times, who is thrown and who is frozen, and the round end. Bodies are injected rigs
-- and time is passed in. How a throw or the plate moves a body is checked in Studio.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local PlateRules = require(ReplicatedStorage.Shared.Movement.PlateRules)
local BotConfig = require(ServerScriptService.Server.Bots.BotConfig)
local CombatService = require(ServerScriptService.Server.Combat.CombatService)
local KitchenRules = require(ServerScriptService.Server.Interactives.KitchenRules)
local KitchenService = require(ServerScriptService.Server.Interactives.KitchenService)
local MapService = require(ServerScriptService.Server.Maps.MapService)
local RoundService = require(ServerScriptService.Server.Rounds.RoundService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach
local afterAll = JestGlobals.afterAll

local T, F = Config.Toaster, Config.Fridge
local ROUND = Config.Round.RoundSeconds
local STAND = Vector3.new(0, Config.Push.StandHeight, 0)
local BASE = Vector3.new(12000, 50, 0) -- the spec map's floor
local TRAY = BASE + Vector3.new(20, 0, -28)
local SPOT = BASE + Vector3.new(9, 0, 6)
local COLD = BASE + Vector3.new(-60, 12, 9)
local COLD_SIZE = Vector3.new(29, 24, 18)

local clock = 290000
local function freshTime(): number
	clock += 1000
	return clock
end

local models: { Model } = {}
local players: { any } = {}
local nextUserId = 870000
local bodies: { { id: number, position: Vector3, model: Model? } } = {}

local function fighter(at: Vector3, now: number): (number, Humanoid, any)
	nextUserId += 1
	local model = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Position = at + STAND
	root.Parent = model
	local humanoid = Instance.new("Humanoid")
	humanoid.Parent = model
	model.PrimaryPart = root
	model.Parent = workspace
	local player = {
		UserId = nextUserId,
		Character = model,
		GetNetworkPing = function(_self)
			return 0
		end,
		SetAttribute = function(_self, _key: string, _value: any) end,
	}
	table.insert(models, model)
	table.insert(players, player)
	table.insert(bodies, { id = nextUserId, position = root.Position, model = model })
	CombatService.track(nextUserId, model, player :: any, now)
	CombatService.sample(now)
	return nextUserId, humanoid, player
end

local events: { { name: string, payload: any, id: number? } } = {}
local function named(name: string): { any }
	local found = {}
	for _, event in events do
		if event.name == name then
			table.insert(found, event)
		end
	end
	return found
end

local folder = Instance.new("Folder")
folder.Name = "KitchenSpecMaps"

local function piece(parent: Instance, name: string, kind: string, size: Vector3, at: Vector3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.Position = at
	part:SetAttribute("Kind", kind)
	CollectionService:AddTag(part, "Interactive")
	part.Parent = parent
	return part
end

local function mark(parent: BasePart, name: string, at: Vector3)
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.Parent = parent
	attachment.WorldPosition = at
end

local mapCount = 0
local function loadMap(change: ((map: Model) -> ())?): Model
	mapCount += 1
	local map = Instance.new("Model")
	map.Name = `KitchenSpec{mapCount}`
	piece(map, "SpinningPlate", "SpinningPlate", Vector3.new(25, 1, 25), SPOT - Vector3.new(0, 0.35, 0))
	local toaster = piece(map, "Toaster", "Toaster", Vector3.new(27, 19, 17), BASE + Vector3.new(19, 9.5, -41.5))
	mark(toaster, "Plate", TRAY)
	mark(toaster, "Target", SPOT)
	for i, offset in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
		mark(toaster, `Target{i + 1}`, SPOT + offset * 6)
	end
	local cold = piece(map, "FridgeDoor", "FridgeDoor", COLD_SIZE, COLD)
	cold.CanCollide = false
	if change then
		change(map)
	end
	folder:ClearAllChildren()
	map.Parent = folder
	MapService.useFolder(folder)
	MapService.loadForMatch(map.Name)
	return workspace:FindFirstChild(map.Name) :: Model
end

folder.Parent = ServerScriptService
local reads = 0 -- how often the service asked for them
KitchenService.useBodies(function()
	reads += 1
	return bodies
end)
local stopListening = KitchenService.onEvent(function(name: string, payload: any, id: number?)
	table.insert(events, { name = name, payload = payload, id = id })
end)

-- Stands `id` out for the tray's whole warning from `t` on, and returns when it pops.
local function standOut(t: number): number
	KitchenService.step(t)
	local popsAt = t + T.StandSeconds
	KitchenService.step(popsAt)
	return popsAt
end

afterEach(function()
	KitchenService.useStorm(nil)
	KitchenService.endRound()
	for _, player in players do
		CombatService.forget(player)
	end
	for _, model in models do
		model:Destroy()
	end
	table.clear(players)
	table.clear(models)
	table.clear(bodies)
	table.clear(events)
end)

afterAll(function()
	stopListening()
	KitchenService.useBodies(nil)
	MapService.unload()
	MapService.useFolder(nil)
	folder:Destroy()
end)

describe("KitchenService plate", function()
	it("turns the solid disc's surface, which carries bodies the server simulates", function()
		local map = loadMap()
		KitchenService.turnPlates()
		local plate = map:FindFirstChild("SpinningPlate") :: BasePart
		expect(plate.AssemblyAngularVelocity).toEqual(PlateRules.velocity())
	end)
end)

describe("KitchenService toaster", function()
	it("throws whoever stood on the tray onto the plate, and tells everyone where they land", function()
		local map = loadMap()
		local t = freshTime()
		local id, humanoid = fighter(TRAY, t)
		KitchenService.beginRound(t)
		local toaster = map:FindFirstChild("Toaster") :: Instance
		KitchenService.step(t)
		expect(toaster:GetAttribute("Tray")).toBe("Wait")
		local ready = t + T.ArmDelaySeconds
		KitchenService.step(ready)
		expect(toaster:GetAttribute("Tray")).toBe("Ready")
		expect(toaster:GetAttribute("PopsAt")).toBe(ready + T.StandSeconds)
		expect(toaster:GetAttribute("PopsFor")).toBe(id)
		local popsAt = ready + T.StandSeconds
		KitchenService.step(popsAt)

		local fired, pushed = named("ToasterFired"), named("Pushed")
		expect(#fired).toBe(1)
		expect(fired[1].payload.pieceId).toBe("Toaster")
		expect(fired[1].payload.combatantId).toBe(id)
		expect(fired[1].payload.firedAt).toBe(popsAt)
		expect(math.abs(fired[1].payload.landsAt - (popsAt + KitchenRules.airSeconds())) < 1e-6).toBe(true)
		expect(fired[1].payload.readyAt).toBe(popsAt + T.CooldownSeconds)
		expect((fired[1].payload.target - SPOT).Magnitude < 1e-2).toBe(true)
		expect(#pushed).toBe(1)
		expect(pushed[1].id).toBe(id)
		expect(pushed[1].payload.at).toBe(popsAt)
		expect((pushed[1].payload.target - SPOT).Magnitude < 1e-2).toBe(true)
		expect((pushed[1].payload.tray.Position - TRAY).Magnitude < 1e-2).toBe(true)
		expect(math.abs(pushed[1].payload.apexY - (TRAY.Y + STAND.Y + T.Rise)) < 1e-2).toBe(true)
		expect(toaster:GetAttribute("Tray")).toBe("Wait")
		expect(toaster:GetAttribute("PopsAt")).toBe(0)
		expect(toaster:GetAttribute("PopsFor")).toBe(0)
		expect(humanoid.Health).toBe(100)
	end)

	it("never throws a bot, but a bot on a spot takes it", function()
		loadMap()
		local t = freshTime()
		fighter(TRAY, t)
		local bot = BotConfig.FirstId
		CombatService.track(bot, bodies[1].model :: Model, nil, t) -- a throw could take it, were it not a bot
		bodies[1].id = bot
		KitchenService.beginRound(t)
		standOut(t + T.ArmDelaySeconds)
		expect(#named("ToasterFired")).toBe(0)

		bodies[1].position = SPOT + STAND
		fighter(TRAY, t)
		standOut(t + T.ArmDelaySeconds + 2)
		local fired = named("ToasterFired")
		expect(#fired).toBe(1)
		expect((fired[1].payload.target - SPOT).Magnitude > T.SpotClearRadius).toBe(true)
		CombatService.untrack(bot)
	end)

	it("throws a Studio test player, whose id is negative too", function()
		loadMap()
		local t = freshTime()
		fighter(TRAY, t)
		local model = bodies[1].model :: Model
		CombatService.track(-2, model, nil, t)
		bodies[1].id = -2
		KitchenService.beginRound(t)
		standOut(t + T.ArmDelaySeconds)
		expect(#named("ToasterFired")).toBe(1)
		CombatService.untrack(-2)
	end)

	it("doesn't throw someone dodging as it pops", function()
		loadMap()
		local t = freshTime()
		local _, _, player = fighter(TRAY, t)
		KitchenService.beginRound(t)
		local ready = t + T.ArmDelaySeconds
		KitchenService.step(ready)
		CombatService.dodge(player, { direction = Vector3.xAxis }, ready + T.StandSeconds - 0.01)
		KitchenService.step(ready + T.StandSeconds)
		expect(#events).toBe(0)
	end)

	it("goes dark once the storm is close to any landing spot", function()
		local map = loadMap(function(template)
			(template:FindFirstChild("FridgeDoor") :: Instance):Destroy() -- it looks for bodies too
		end)
		local t = freshTime()
		fighter(TRAY, t)
		KitchenService.useStorm(function(position: Vector3, at: number): boolean
			return (position - (SPOT + Vector3.new(0, 0, 6))).Magnitude < 1 and at >= t + 40
		end)
		KitchenService.beginRound(t)
		local margin = KitchenRules.airSeconds() + T.StormMarginSeconds
		KitchenService.step(t + 40 - margin - 0.01)
		local toaster = map:FindFirstChild("Toaster") :: Instance
		expect(toaster:GetAttribute("Tray")).toBe("Ready")
		KitchenService.step(t + 40 - margin + 0.01)
		expect(toaster:GetAttribute("Tray")).toBe("Off")
		reads = 0
		standOut(t + 45)
		expect(#named("ToasterFired")).toBe(0)
		expect(reads).toBe(0) -- dark for the round: nobody to look at any more
	end)

	it("stays off without its Plate, and without a first Target", function()
		for _, missing in { "Plate", "Target" } do
			local map = loadMap(function(template)
				(template:FindFirstChild("Toaster") :: any)[missing]:Destroy()
			end)
			local t = freshTime()
			fighter(TRAY, t)
			KitchenService.beginRound(t)
			standOut(t + T.ArmDelaySeconds)
			expect(#named("ToasterFired")).toBe(0)
			expect((map:FindFirstChild("Toaster") :: Instance):GetAttribute("Tray")).toBeNil()
		end
	end)
end)

describe("KitchenService fridge", function()
	it("warns, then freezes everyone still in the cold and hurts nobody", function()
		loadMap()
		local t = freshTime()
		local cold = BASE + Vector3.new(-60, 0, 9)
		local _, inside = fighter(cold, t)
		local _, outside = fighter(cold + Vector3.new(16, 0, 0), t)
		KitchenService.beginRound(t)
		local blastsAt = t + ROUND - F.BlastsBeforeEnd[1]
		KitchenService.step(blastsAt - F.WarnSeconds)
		local warned = named("FridgeBlast")
		expect(#warned).toBe(1)
		expect(warned[1].payload.pieceId).toBe("FridgeDoor")
		expect(warned[1].payload.warnedAt).toBe(blastsAt - F.WarnSeconds)
		expect(warned[1].payload.blastsAt).toBe(blastsAt)
		expect(warned[1].payload.freezeSeconds).toBe(F.FreezeSeconds)
		expect(inside.WalkSpeed).toBe(16)
		KitchenService.step(blastsAt)
		expect(inside.WalkSpeed).toBe(0)
		expect(outside.WalkSpeed).toBe(16)
		expect(inside.Health).toBe(100)
		expect(#named("FridgeBlast")).toBe(1)
	end)

	it("counts back from the round's real end", function()
		loadMap()
		local t = freshTime()
		KitchenService.beginRound(t, t + ROUND + 5)
		KitchenService.step(t + ROUND - F.BlastsBeforeEnd[1] - F.WarnSeconds)
		expect(#named("FridgeBlast")).toBe(0)
		KitchenService.step(t + ROUND + 5 - F.BlastsBeforeEnd[1] - F.WarnSeconds)
		expect(#named("FridgeBlast")).toBe(1)
	end)
end)

describe("KitchenService round end", function()
	it("drops a pending stand and blast, and thaws whoever is frozen", function()
		local map = loadMap()
		local t = freshTime()
		local _, frozen = fighter(BASE + Vector3.new(-60, 0, 9), t)
		KitchenService.beginRound(t)
		local blastsAt = t + ROUND - F.BlastsBeforeEnd[1]
		KitchenService.step(blastsAt - F.WarnSeconds)
		KitchenService.step(blastsAt)
		expect(frozen.WalkSpeed).toBe(0)
		fighter(TRAY, t)
		KitchenService.step(blastsAt + 0.1)
		KitchenService.endRound()
		expect(frozen.WalkSpeed).toBe(16)
		local toaster = map:FindFirstChild("Toaster") :: Instance
		expect(toaster:GetAttribute("Tray")).toBe("Off")
		expect(toaster:GetAttribute("PopsAt")).toBe(0)
		expect(toaster:GetAttribute("PopsFor")).toBe(0)
		table.clear(events)
		KitchenService.step(blastsAt + 1)
		KitchenService.step(t + ROUND - F.BlastsBeforeEnd[2])
		expect(#events).toBe(0)
	end)
end)

-- Last in this file: `start` can't be undone, and from here on the service also steps itself, at the real server time.
describe("KitchenService.start", function()
	local A, B = -981, -982

	local function join(id: number)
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
			table.insert(models, model)
			return model
		end)
	end

	it("turns the plate of a map that loads, and runs its pieces from a Round's start to its end", function()
		KitchenService.start()
		KitchenService.useStorm(function()
			return false
		end)
		local map = loadMap()
		local toaster = map:FindFirstChild("Toaster") :: Instance
		local plate = map:FindFirstChild("SpinningPlate") :: BasePart
		expect(plate.AssemblyAngularVelocity).toEqual(PlateRules.velocity())
		expect(toaster:GetAttribute("Tray")).toBeNil() -- no round yet

		join(A)
		join(B)
		RoundService.step(workspace:GetServerTimeNow())
		RoundService.step(RoundService.snapshot().endsAt) -- the countdown ends: round 1
		expect(RoundService.snapshot().phase).toBe("Round")
		expect(toaster:GetAttribute("Tray")).toBe("Wait")
		local endsAt = RoundService.snapshot().endsAt -- the fridge counts back from the round loop's own end
		KitchenService.step(endsAt - F.BlastsBeforeEnd[1] - F.WarnSeconds)
		local warned = named("FridgeBlast")
		expect(#warned).toBe(1)
		expect(warned[1].payload.blastsAt).toBe(endsAt - F.BlastsBeforeEnd[1])

		RoundService.step(endsAt) -- time up: the draft
		expect(RoundService.snapshot().phase).toBe("Draft")
		expect(toaster:GetAttribute("Tray")).toBe("Off")
		RoundService.removeParticipant(A)
		RoundService.removeParticipant(B)
	end)
end)

return nil
