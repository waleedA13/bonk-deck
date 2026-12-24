--!strict
-- The Backyard pieces (#101) end to end on the server, on a spec map loaded through MapService: which pieces it
-- finds, the events with their server times, who is pushed or hit, and the round end. Bodies are injected rigs and
-- time is passed in. How a push moves a body, and how it all looks, is checked in Studio.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local BackyardService = require(ServerScriptService.Server.Interactives.BackyardService)
local CombatService = require(ServerScriptService.Server.Combat.CombatService)
local MapService = require(ServerScriptService.Server.Maps.MapService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach
local afterAll = JestGlobals.afterAll

local T, S, G = Config.Trampoline, Config.Sprinkler, Config.GnomeTurret
local STAND = Vector3.new(0, Config.Push.StandHeight, 0)
local BASE = Vector3.new(9000, 50, 0) -- the spec map's floor
local MAT = BASE + Vector3.new(0, 0.4, 0) -- the mat's top
local SPRINKLER = BASE + Vector3.new(0, 0, 100)
local GNOME = BASE + Vector3.new(0, 0, 200)
local PLATE = GNOME + Vector3.new(0, 0, -5)

local clock = 190000
local function freshTime(): number
	clock += 1000
	return clock
end

local models: { Model } = {}
local players: { any } = {}
local nextUserId = 860000
local bodies: { { id: number, position: Vector3, model: Model? } } = {}

-- A fighter standing on the floor at `at`, known to combat and to the service.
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
	table.insert(bodies, { id = nextUserId, position = root.Position })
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
folder.Name = "BackyardSpecMaps"

local function piece(parent: Instance, name: string, kind: string, size: Vector3, at: Vector3): BasePart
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

local mapCount = 0
local function loadMap(wallAt: Vector3?, wallHeight: number?, change: ((map: Model) -> ())?)
	mapCount += 1
	local map = Instance.new("Model")
	map.Name = `BackyardSpec{mapCount}` -- a new name each time: MapService keeps a map that is already loaded
	piece(map, "Trampoline_A", "Trampoline", Vector3.new(8, 0.4, 8), BASE + Vector3.new(0, 0.2, 0))
	piece(map, "Sprinkler", "Sprinkler", Vector3.new(2, 0.2, 2), SPRINKLER + Vector3.new(0, 0.1, 0))
	local gnome = piece(map, "GnomeTurret", "GnomeTurret", Vector3.new(2, 3.4, 2), GNOME + Vector3.new(0, 1.7, 0))
	local plate = Instance.new("Part")
	plate.Name = "Plate"
	plate.Anchored = true
	plate.CanCollide = false
	plate.Size = Vector3.new(4, 0.2, 4)
	plate.Position = PLATE
	plate.Parent = gnome
	if wallAt then
		local height = wallHeight or 9
		local wall = Instance.new("Part")
		wall.Anchored = true
		wall.Size = Vector3.new(12, height, 1)
		wall.Position = wallAt + Vector3.new(0, height / 2, 0)
		wall.Parent = map
	end
	if change then
		change(map)
	end
	folder:ClearAllChildren()
	map.Parent = folder
	MapService.useFolder(folder)
	MapService.loadForMatch(map.Name)
end

folder.Parent = ServerScriptService
BackyardService.useBodies(function()
	return bodies
end)
local stopListening = BackyardService.onEvent(function(name: string, payload: any, id: number?)
	table.insert(events, { name = name, payload = payload, id = id })
end)

afterEach(function()
	BackyardService.endRound()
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
	BackyardService.useBodies(nil)
	MapService.unload()
	MapService.useFolder(nil)
	folder:Destroy()
end)

describe("CombatService.pushable", function()
	it("says no to a spawn-protected, dodging or knocked-out body", function()
		local t = freshTime()
		local id, humanoid, player = fighter(BASE, t)
		expect(CombatService.pushable(id, t)).toBe(true)
		local field = Instance.new("ForceField")
		field.Parent = humanoid.Parent
		expect(CombatService.pushable(id, t)).toBe(false)
		field:Destroy()
		CombatService.dodge(player, { direction = Vector3.xAxis }, t)
		expect(CombatService.pushable(id, t + 0.01)).toBe(false)
		expect(CombatService.pushable(id, t + 5)).toBe(true)
		humanoid.Health = 0
		expect(CombatService.pushable(id, t + 5)).toBe(false)
		expect(CombatService.pushable(-12345, t)).toBe(false)
	end)
end)

describe("BackyardService trampolines", function()
	it("dips, then throws whoever stepped on the way they are moving, from the round's start", function()
		loadMap()
		local t = freshTime()
		local id = fighter(MAT, t)
		BackyardService.beginRound(t)
		BackyardService.step(t)
		local bounced, pushed = named("TrampolineBounced"), named("Pushed")
		expect(#bounced).toBe(1)
		expect(bounced[1].payload.pieceId).toBe("Trampoline_A")
		expect(bounced[1].payload.combatantId).toBe(id)
		expect(bounced[1].payload.launchesAt).toBe(t + T.DipSeconds)
		expect(#pushed).toBe(1)
		expect(pushed[1].id).toBe(id)
		expect(pushed[1].payload.at).toBe(t + T.DipSeconds)
		expect(pushed[1].payload.speed).toBe(T.Speed)
		expect(pushed[1].payload.direction).toBeNil() -- the way the player is moving at take-off
		expect(math.abs(pushed[1].payload.apexY - (MAT.Y + STAND.Y + T.Rise)) < 1e-3).toBe(true)
		BackyardService.step(t + 0.05)
		expect(#named("Pushed")).toBe(1)
	end)

	it(
		"doesn't throw someone twice while the server still sees them on the mat, but does once they land back",
		function()
			loadMap()
			local t = freshTime()
			fighter(MAT, t)
			BackyardService.beginRound(t)
			BackyardService.step(t)
			BackyardService.step(t + 1) -- a high ping: they are in the air, the server doesn't know yet
			expect(#named("Pushed")).toBe(1)
			bodies[1].position += Vector3.new(0, 10, 0)
			BackyardService.step(t + 1.1)
			bodies[1].position -= Vector3.new(0, 10, 0)
			BackyardService.step(t + 1.2)
			expect(#named("Pushed")).toBe(2)
		end
	)

	it("throws a Studio test player, whose id is negative too", function()
		loadMap()
		local t = freshTime()
		table.insert(bodies, { id = -2, position = MAT + STAND })
		BackyardService.beginRound(t)
		BackyardService.step(t)
		expect(#named("Pushed")).toBe(1)
	end)

	it("leaves bots alone", function()
		loadMap()
		local t = freshTime()
		table.insert(bodies, { id = -1001, position = MAT + STAND })
		BackyardService.beginRound(t)
		BackyardService.step(t)
		expect(#events).toBe(0)
	end)
end)

describe("BackyardService piece shapes", function()
	it("finds the mat's top on a cylinder rolled to lie flat", function()
		loadMap(nil, nil, function(map)
			local mat = map:FindFirstChild("Trampoline_A") :: Part
			mat.Shape = Enum.PartType.Cylinder
			mat.Size = Vector3.new(0.4, 8, 8)
			mat.CFrame = CFrame.new(mat.Position) * CFrame.Angles(0, 0, math.pi / 2)
		end)
		local t = freshTime()
		fighter(MAT, t)
		BackyardService.beginRound(t)
		BackyardService.step(t)
		local pushed = named("Pushed")
		expect(#pushed).toBe(1)
		expect(math.abs(pushed[1].payload.apexY - (MAT.Y + STAND.Y + T.Rise)) < 1e-2).toBe(true)
	end)

	it("aims a Model gnome from its body, not from between it and its plate", function()
		loadMap(nil, nil, function(map)
			local body = map:FindFirstChild("GnomeTurret") :: BasePart
			local plate = body:FindFirstChild("Plate") :: BasePart
			local model = Instance.new("Model")
			model.Name = "GnomeTurret"
			model:SetAttribute("Kind", "GnomeTurret")
			CollectionService:AddTag(model, "Interactive")
			CollectionService:RemoveTag(body, "Interactive")
			body.Name = "Body"
			body.Parent = model
			plate.Parent = model
			model.Parent = map
		end)
		local t = freshTime()
		fighter(PLATE, t)
		fighter(GNOME + Vector3.new(0, 0, 20), t)
		BackyardService.beginRound(t)
		BackyardService.step(t + G.ArmDelaySeconds)
		local fired = named("GnomeFired")
		expect(#fired).toBe(1)
		expect((fired[1].payload.origin - GNOME).Magnitude < 1e-2).toBe(true)
	end)

	it("gives two pieces with the same name their own ids", function()
		loadMap(nil, nil, function(map)
			local first = map:FindFirstChild("Trampoline_A") :: BasePart
			local second = first:Clone()
			second.Position += Vector3.new(30, 0, 0)
			second.Parent = map
		end)
		local t = freshTime()
		fighter(MAT, t)
		fighter(MAT + Vector3.new(30, 0, 0), t)
		BackyardService.beginRound(t)
		BackyardService.step(t)
		local bounced = named("TrampolineBounced")
		expect(#bounced).toBe(2)
		expect(bounced[1].payload.pieceId).never.toBe(bounced[2].payload.pieceId)
	end)
end)

describe("BackyardService sprinkler", function()
	it("warns once, then pushes everyone in the ring outwards and hurts nobody", function()
		loadMap()
		local t = freshTime()
		local inside, humanoid = fighter(SPRINKLER + Vector3.new(4, 0, 0), t)
		fighter(SPRINKLER + Vector3.new(S.Radius + 1, 0, 0), t)
		BackyardService.beginRound(t)
		local burstsAt = t + S.FirstBurstSeconds
		BackyardService.step(burstsAt - S.WarnSeconds)
		local warned = named("SprinklerBurst")
		expect(#warned).toBe(1)
		expect(warned[1].payload.burstsAt).toBe(burstsAt)
		expect(warned[1].payload.radius).toBe(S.Radius)
		expect(#named("Pushed")).toBe(0)
		BackyardService.step(burstsAt)
		local pushed = named("Pushed")
		expect(#pushed).toBe(1)
		expect(pushed[1].id).toBe(inside)
		expect(pushed[1].payload.direction).toEqual(Vector3.xAxis)
		expect(pushed[1].payload.speed).toBe(S.Speed)
		expect(humanoid.Health).toBe(100)
	end)

	it("pushes a bot's body itself, since the server simulates it", function()
		loadMap()
		local t = freshTime()
		local at = SPRINKLER + Vector3.new(4, 0, 0)
		local model = Instance.new("Model")
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Anchored = true
		root.Position = at + STAND
		root.Parent = model
		Instance.new("Humanoid").Parent = model
		model.PrimaryPart = root
		model.Parent = workspace
		table.insert(models, model)
		table.insert(bodies, { id = -1001, position = root.Position, model = model })
		CombatService.track(-1001, model, nil, t)
		BackyardService.beginRound(t)
		BackyardService.step(t + S.FirstBurstSeconds - S.WarnSeconds)
		BackyardService.step(t + S.FirstBurstSeconds)
		CombatService.untrack(-1001)
		expect(#named("Pushed")).toBe(1)
		local push = root:FindFirstChild("PiecePush") :: LinearVelocity?
		assert(push, "the bot wasn't pushed")
		expect(push.PlaneVelocity).toEqual(Vector2.new(S.Speed, 0))
	end)

	it("doesn't push someone inside a dodge", function()
		loadMap()
		local t = freshTime()
		local _, _, player = fighter(SPRINKLER + Vector3.new(4, 0, 0), t)
		BackyardService.beginRound(t)
		local burstsAt = t + S.FirstBurstSeconds
		BackyardService.step(burstsAt - S.WarnSeconds)
		CombatService.dodge(player, { direction = Vector3.xAxis }, burstsAt - 0.05)
		BackyardService.step(burstsAt)
		expect(#named("Pushed")).toBe(0)
	end)
end)

describe("BackyardService gnome", function()
	local function start(targetAt: Vector3): (number, number, Humanoid)
		local t = freshTime()
		local stepper = fighter(PLATE, t)
		local _, humanoid = fighter(targetAt, t)
		BackyardService.beginRound(t)
		return t + G.ArmDelaySeconds, stepper, humanoid
	end

	it("locks onto the nearest one it sees, then sprays them once for a flat 20", function()
		loadMap()
		local armed, _, humanoid = start(GNOME + Vector3.new(0, 0, 20))
		BackyardService.step(armed - 0.2)
		expect(#named("GnomeFired")).toBe(0)
		BackyardService.step(armed)
		local fired = named("GnomeFired")
		expect(#fired).toBe(1)
		expect(fired[1].payload.direction).toEqual(Vector3.zAxis)
		expect(fired[1].payload.spraysAt).toBe(armed + G.WarnSeconds)
		expect(humanoid.Health).toBe(100)
		BackyardService.step(armed + G.WarnSeconds)
		expect(humanoid.Health).toBe(100 - G.Damage)
		BackyardService.step(armed + G.WarnSeconds + 1)
		expect(humanoid.Health).toBe(100 - G.Damage)
	end)

	it("doesn't follow someone who walks out of the wedge", function()
		loadMap()
		local armed, _, humanoid = start(GNOME + Vector3.new(0, 0, 20))
		BackyardService.step(armed)
		bodies[2].position += Vector3.new(6, 0, 0)
		BackyardService.step(armed + G.WarnSeconds)
		expect(humanoid.Health).toBe(100)
	end)

	it("credits the knockout to whoever stepped on the plate", function()
		loadMap()
		local calls: { { attacker: number?, weaponId: string? } } = {}
		local disconnect = CombatService.onKnockout(function(_victim: number, attacker: number?, weaponId: string?)
			table.insert(calls, { attacker = attacker, weaponId = weaponId })
		end)
		local armed, stepper, humanoid = start(GNOME + Vector3.new(0, 0, 20))
		humanoid.Health = G.Damage
		BackyardService.step(armed)
		BackyardService.step(armed + G.WarnSeconds)
		disconnect()
		expect(calls).toEqual({ { attacker = stepper, weaponId = G.WeaponId } })
	end)

	it("is blocked by tall cover and keeps its shot, but sees over low cover", function()
		loadMap(GNOME + Vector3.new(0, 0, 10), 9)
		local armed = start(GNOME + Vector3.new(0, 0, 20))
		BackyardService.step(armed)
		expect(#named("GnomeFired")).toBe(0)
		BackyardService.endRound()
		loadMap(GNOME + Vector3.new(0, 0, 10), 3.5)
		local t = freshTime()
		BackyardService.beginRound(t)
		BackyardService.step(t + G.ArmDelaySeconds)
		expect(#named("GnomeFired")).toBe(1)
	end)

	it("drops a spray still pending when the round ends", function()
		loadMap()
		local armed, _, humanoid = start(GNOME + Vector3.new(0, 0, 20))
		BackyardService.step(armed)
		BackyardService.endRound()
		BackyardService.step(armed + G.WarnSeconds)
		expect(humanoid.Health).toBe(100)
	end)
end)

return nil
