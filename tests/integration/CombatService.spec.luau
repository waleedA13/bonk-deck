--!strict
-- CombatService (#4) end to end on the server: a Fire request goes through every check, becomes a simulated shot,
-- and a hit takes health off the target. Test runs have no real players, so shooters are stand-ins with the few
-- things the service reads from a Player (UserId, Character, GetNetworkPing, attributes). Targets are rigs placed
-- far from the other specs' parts. Time is passed in, so nothing waits. How the shot looks between two lagging
-- players is checked by playtesting.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local CombatConfig = require(ServerScriptService.Server.Combat.CombatConfig)
local CombatService = require(ServerScriptService.Server.Combat.CombatService)
local DataRuntime = require(ServerScriptService.Server.Data.DataRuntime)
local MatchActivity = require(ServerScriptService.Server.Data.MatchActivity)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local BLASTER = WeaponConfig.Weapons.ChickenBlaster
local INTERVAL = 1 / BLASTER.FireRate
local BASE = Vector3.new(3000, 50, 0)

local models: { Instance } = {}
local terrainBlocks: { { cframe: CFrame, size: Vector3 } } = {}
local players: { any } = {}
local nextUserId = 900000

-- A rig standing at BASE + offset, its root at that point.
local function rig(name: string, offset: Vector3): Model
	local model = Instance.new("Model")
	model.Name = name
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.CanCollide = false
	root.Size = Vector3.new(2, 2, 1)
	root.Position = BASE + offset
	root.Parent = model
	Instance.new("Humanoid").Parent = model
	model.PrimaryPart = root
	model.Parent = workspace
	table.insert(models, model)
	return model
end

-- An anchored wall across the -Z lane at BASE + offset.
local function wall(offset: Vector3)
	local part = Instance.new("Part")
	part.Name = "TestWall"
	part.Anchored = true
	part.Size = Vector3.new(20, 20, 1)
	part.Position = BASE + offset
	part.Parent = workspace
	table.insert(models, part)
end

-- An anchored block of `size` centred at BASE + offset (cover, walls with edges).
local function block(offset: Vector3, size: Vector3)
	local part = Instance.new("Part")
	part.Name = "TestBlock"
	part.Anchored = true
	part.Size = size
	part.Position = BASE + offset
	part.Parent = workspace
	table.insert(models, part)
end

-- Stands in for a Player.
local function fakePlayer(character: Model?, ping: number?): any
	nextUserId += 1
	local attributes = {}
	local player = {
		UserId = nextUserId,
		Character = character,
		GetNetworkPing = function(_self)
			return ping or 0
		end,
		SetAttribute = function(_self, key: string, value: any)
			(attributes :: any)[key] = value
		end,
		GetAttribute = function(_self, key: string)
			return (attributes :: any)[key]
		end,
	}
	table.insert(players, player)
	return player
end

-- A combatant: a rig, its stand-in player, tracked with a position history sampled at `now`.
local function combatant(name: string, offset: Vector3, now: number, ping: number?): (any, Model)
	local model = rig(name, offset)
	local player = fakePlayer(model, ping)
	CombatService.track(player.UserId, model)
	CombatService.sample(now)
	return player, model
end

local function fire(shotId: number, from: Vector3, direction: Vector3, firedAt: number): { [string]: any }
	return { shotId = shotId, origin = BASE + from, direction = direction, firedAt = firedAt }
end

local function humanoidOf(model: Model): Humanoid
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	assert(humanoid, `{model.Name} has no Humanoid`)
	return humanoid
end

local function healthOf(model: Model): number
	return humanoidOf(model).Health
end

local clock = 50000

-- A fresh time far from the last test's, so no state carries over.
local function freshTime(): number
	clock += 1000
	return clock
end

-- Solid terrain (concrete) of `size` centred at BASE + offset, cleared after the test. Yields one frame.
local function terrainBlock(offset: Vector3, size: Vector3)
	local cframe = CFrame.new(BASE + offset)
	workspace.Terrain:FillBlock(cframe, size, Enum.Material.Concrete)
	table.insert(terrainBlocks, { cframe = cframe, size = size })
	task.wait() -- casts only see new terrain from the next frame (the map's terrain is there from the start)
end

-- Moves a tracked rig (its root is anchored) and records the move in the server's history, as a frame would.
local function moveTo(model: Model, offset: Vector3, now: number)
	local root = model:FindFirstChild("HumanoidRootPart")
	assert(root and root:IsA("BasePart"), `{model.Name} has no HumanoidRootPart`)
	root.Position = BASE + offset
	CombatService.sample(now)
end

afterEach(function()
	DataRuntime.reset()
	if #terrainBlocks > 0 then
		for _, filled in terrainBlocks do
			workspace.Terrain:FillBlock(filled.cframe, filled.size + Vector3.new(8, 8, 8), Enum.Material.Air)
		end
		table.clear(terrainBlocks)
		task.wait() -- the next test's casts must see the terrain gone
	end
	for _, player in players do
		CombatService.forget(player)
	end
	table.clear(players)
	for _, model in models do
		model:Destroy()
	end
	table.clear(models)
end)

describe("CombatService.request", function()
	it("accepts an honest shot and starts simulating it", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)

		local accepted, reason =
			CombatService.request(shooter, fire(1, Vector3.new(0, 1, -2), Vector3.new(0, 0, -1), t), t)

		expect(reason).toBe(nil)
		expect(accepted).toBe(true)
		expect(CombatService.liveShotCount(shooter.UserId)).toBe(1)
		expect(shooter:GetAttribute("Ammo")).toBe(BLASTER.MagSize - 1)
	end)

	it("rejects a malformed payload before anything else", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local accepted, reason = CombatService.request(shooter, { shotId = 1 }, t)
		expect(accepted).toBe(false)
		expect(reason).toBe("BadPayload")
	end)

	it("rejects a shooter with no living character", function()
		local t = freshTime()
		local shooter, model = combatant("Shooter", Vector3.zero, t)
		humanoidOf(model).Health = 0
		local _, reason = CombatService.request(shooter, fire(1, Vector3.zero, Vector3.new(0, 0, -1), t), t)
		expect(reason).toBe("NotAlive")
	end)

	it("rejects a repeated shot id", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		CombatService.request(shooter, fire(5, Vector3.zero, Vector3.new(0, 0, -1), t), t)
		local _, reason = CombatService.request(shooter, fire(5, Vector3.zero, Vector3.new(0, 0, -1), t + 1), t + 1)
		expect(reason).toBe("ShotIdNotNewer")
	end)

	it("rejects shots faster than the weapon's fire rate", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		CombatService.request(shooter, fire(1, Vector3.zero, Vector3.new(0, 0, -1), t), t)
		local early = t + INTERVAL / 4
		local _, reason = CombatService.request(shooter, fire(2, Vector3.zero, Vector3.new(0, 0, -1), early), early)
		expect(reason).toBe("TooFast")
	end)

	it("rejects shots while the magazine reloads, and allows them after", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local now = t
		for id = 1, BLASTER.MagSize do
			now += INTERVAL
			CombatService.sample(now)
			local ok = CombatService.request(shooter, fire(id, Vector3.zero, Vector3.new(0, 0, -1), now), now)
			expect(`shot {id} ok={ok}`).toBe(`shot {id} ok=true`)
		end
		now += INTERVAL
		CombatService.sample(now)
		local _, reason = CombatService.request(shooter, fire(100, Vector3.zero, Vector3.new(0, 0, -1), now), now)
		expect(reason).toBe("Reloading")
		expect(shooter:GetAttribute("Ammo")).toBe(0)
		expect(shooter:GetAttribute("ReloadEndsAt") > now).toBe(true)

		now += BLASTER.ReloadTime
		CombatService.sample(now)
		CombatService.step(now)
		expect(shooter:GetAttribute("Ammo")).toBe(BLASTER.MagSize)
		local ok = CombatService.request(shooter, fire(101, Vector3.zero, Vector3.new(0, 0, -1), now), now)
		expect(ok).toBe(true)
	end)

	it("rejects an origin far from where the server had the shooter", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local far = Vector3.new(0, 0, -(CombatConfig.MaxOriginOffset + 5))
		local _, reason = CombatService.request(shooter, fire(1, far, Vector3.new(0, 0, -1), t), t)
		expect(reason).toBe("OriginFar")
	end)

	it("rejects a muzzle pushed through a wall", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		wall(Vector3.new(0, 0, -2))
		local _, reason =
			CombatService.request(shooter, fire(1, Vector3.new(0, 1.5, -3.5), Vector3.new(0, 0, -1), t), t)
		expect(reason).toBe("OriginBlocked")
	end)

	it(
		"rejects a shooter whose chest went into a wall (a character moved into a part), and while it stays there",
		function()
			local t = freshTime()
			local shooter, model = combatant("Shooter", Vector3.zero, t)
			block(Vector3.new(0, 1.5, -6), Vector3.new(6, 6, 6))
			moveTo(model, Vector3.new(0, 0, -6), t + 0.05)
			local _, reason = CombatService.request(
				shooter,
				fire(1, Vector3.new(0, 1.5, -8), Vector3.new(0, 0, -1), t + 0.05),
				t + 0.05
			)
			expect(reason).toBe("OriginBlocked")
			-- Still inside a second later, after many samples taken inside.
			for i = 1, 30 do
				CombatService.sample(t + 0.05 + i / 30)
			end
			local _, again = CombatService.request(
				shooter,
				fire(2, Vector3.new(0, 1.5, -8), Vector3.new(0, 0, -1), t + 1.1),
				t + 1.1
			)
			expect(again).toBe("OriginBlocked")
		end
	)

	it("rejects a shooter whose chest went into a cylinder, which isn't a block", function()
		local t = freshTime()
		local shooter, model = combatant("Shooter", Vector3.zero, t)
		local cylinder = Instance.new("Part")
		cylinder.Name = "TestCylinder"
		cylinder.Shape = Enum.PartType.Cylinder
		cylinder.Anchored = true
		cylinder.Size = Vector3.new(6, 6, 6)
		cylinder.Position = BASE + Vector3.new(0, 1.5, -6)
		cylinder.Parent = workspace
		table.insert(models, cylinder)
		moveTo(model, Vector3.new(0, 0, -6), t + 0.05)
		local _, reason =
			CombatService.request(shooter, fire(1, Vector3.new(0, 1.5, -8), Vector3.new(0, 0, -1), t + 0.05), t + 0.05)
		expect(reason).toBe("OriginBlocked")
	end)

	it("rejects a shooter whose chest went into terrain", function()
		local t = freshTime()
		local shooter, model = combatant("Shooter", Vector3.zero, t)
		terrainBlock(Vector3.new(0, 1.5, -8), Vector3.new(8, 8, 8))
		moveTo(model, Vector3.new(0, 0, -8), t + 0.05)
		local _, reason =
			CombatService.request(shooter, fire(1, Vector3.new(0, 1.5, -10), Vector3.new(0, 0, -1), t + 0.05), t + 0.05)
		expect(reason).toBe("OriginBlocked")
	end)

	-- A cylinder part of `size` (axis along X) centred at BASE + offset.
	local function cylinderAt(offset: Vector3, size: Vector3)
		local cylinder = Instance.new("Part")
		cylinder.Name = "TestCylinder"
		cylinder.Shape = Enum.PartType.Cylinder
		cylinder.Anchored = true
		cylinder.Size = size
		cylinder.Position = BASE + offset
		cylinder.Parent = workspace
		table.insert(models, cylinder)
	end

	it("lets a player shoot in the open after the server moved them through a wall, with no call needed", function()
		local t = freshTime()
		local shooter, model = combatant("Shooter", Vector3.zero, t)
		wall(Vector3.new(0, 0, -6))
		moveTo(model, Vector3.new(0, 0, -12), t + 0.05)
		for i = 1, 5 do
			CombatService.sample(t + 0.05 + i / 30)
		end
		local now = t + 0.3
		local accepted, reason =
			CombatService.request(shooter, fire(1, Vector3.new(0, 1.5, -14), Vector3.new(0, 0, -1), now), now)
		expect(reason).toBe(nil)
		expect(accepted).toBe(true)
	end)

	it("lets a player shoot after a lag spike showed them jumping past a pillar into the open", function()
		local t = freshTime()
		-- A 4-stud pillar on the straight line between where the server last saw them and where they turn up.
		block(Vector3.new(3, 0, -6), Vector3.new(4, 20, 4))
		local shooter, model = combatant("Shooter", Vector3.zero, t)
		moveTo(model, Vector3.new(6, 0, -12), t + 0.4)
		for i = 1, 60 do
			CombatService.sample(t + 0.4 + i / 30)
		end
		local now = t + 2.5
		local accepted, reason =
			CombatService.request(shooter, fire(1, Vector3.new(6, 1.5, -14), Vector3.new(0, 0, -1), now), now)
		expect(reason).toBe(nil)
		expect(accepted).toBe(true)
	end)

	it(
		"rejects a shooter whose first sample is already inside a wall (a spawn or a teleport raced into one)",
		function()
			local t = freshTime()
			block(Vector3.new(0, 1.5, 0), Vector3.new(6, 6, 6))
			local shooter = combatant("Shooter", Vector3.zero, t)
			local _, reason =
				CombatService.request(shooter, fire(1, Vector3.new(0, 1.5, -2), Vector3.new(0, 0, -1), t), t)
			expect(reason).toBe("OriginBlocked")
		end
	)

	it("rejects a shooter whose chest is where two walls overlap", function()
		local t = freshTime()
		local shooter, model = combatant("Shooter", Vector3.zero, t)
		block(Vector3.new(-1, 1.5, -8), Vector3.new(6, 6, 6))
		block(Vector3.new(1, 1.5, -8), Vector3.new(6, 6, 6))
		moveTo(model, Vector3.new(0, 0, -8), t + 0.05)
		local _, reason =
			CombatService.request(shooter, fire(1, Vector3.new(0, 1.5, -10), Vector3.new(0, 0, -1), t + 0.05), t + 0.05)
		expect(reason).toBe("OriginBlocked")
	end)

	it("rejects a shooter who crept into a wall in steps too small to notice", function()
		local t = freshTime()
		-- A 10-stud wall whose face is 0.55 studs in front of the root.
		block(Vector3.new(0, 0, -5.55), Vector3.new(20, 20, 10))
		local shooter, model = combatant("Shooter", Vector3.zero, t)
		local now = t
		for i = 1, 200 do
			now = t + i / 30
			moveTo(model, Vector3.new(0, 0, -0.009 * i), now)
		end
		local _, reason =
			CombatService.request(shooter, fire(1, Vector3.new(0, 1.5, -3.8), Vector3.new(0, 0, -1), now), now)
		expect(reason).toBe("OriginBlocked")
	end)

	it("rejects a shooter a solid moved onto while they stood still (a closing door)", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		block(Vector3.new(0, 1.5, 0), Vector3.new(4, 6, 4))
		CombatService.sample(t + 0.05)
		local _, reason =
			CombatService.request(shooter, fire(1, Vector3.new(0, 1.5, -2), Vector3.new(0, 0, -1), t + 0.05), t + 0.05)
		expect(reason).toBe("OriginBlocked")
	end)

	it("accepts a chest inside a cylinder's bounding box but outside its round shape", function()
		local t = freshTime()
		-- The chest sits 2.6 studs from the axis on two sides: inside the 6-stud box, outside the 3-stud radius.
		cylinderAt(Vector3.new(0, 4.1, 2.6), Vector3.new(6, 6, 6))
		local shooter = combatant("Shooter", Vector3.zero, t)
		local accepted, reason =
			CombatService.request(shooter, fire(1, Vector3.new(0, 1.5, -2), Vector3.new(0, 0, -1), t), t)
		expect(reason).toBe(nil)
		expect(accepted).toBe(true)
	end)

	it("doesn't shoot through a 1-stud wall the shooter stands pressed against", function()
		local t = freshTime()
		-- The wall's face is 0.55 studs in front of the root (a character's body is about 1 stud deep).
		block(Vector3.new(0, 0, -1.05), Vector3.new(20, 20, 1))
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -20), t)
		-- An honest client pulls its muzzle back to just short of the wall.
		local accepted =
			CombatService.request(shooter, fire(1, Vector3.new(0, 1.5, -0.45), Vector3.new(0, 0, -1), t), t)
		expect(accepted).toBe(true)
		local results = CombatService.step(t + 1)
		expect(results[1].kind).toBe("Wall")
		expect(healthOf(target)).toBe(100)
	end)

	it("doesn't shoot through a 10-stud wall the shooter stands pressed against", function()
		local t = freshTime()
		block(Vector3.new(0, 0, -5.55), Vector3.new(20, 20, 10))
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -20), t)
		CombatService.request(shooter, fire(1, Vector3.new(0, 1.5, -0.45), Vector3.new(0, 0, -1), t), t)
		local results = CombatService.step(t + 1)
		expect(results[1].kind).toBe("Wall")
		expect(healthOf(target)).toBe(100)
	end)

	it("still hits when the shooter stands right beside a wall and fires along it", function()
		local t = freshTime()
		-- A wall running along the lane, its face 0.55 studs to the shooter's right.
		block(Vector3.new(1.05, 0, -10), Vector3.new(1, 20, 30))
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -20), t)
		CombatService.request(shooter, fire(1, Vector3.new(0, 1.5, -2), Vector3.new(0, 0, -1), t), t)
		local results = CombatService.step(t + 1)
		expect(results[1].kind).toBe("Target")
		expect(healthOf(target)).toBe(100 - BLASTER.Damage)
	end)

	it("rejects a muzzle held up over full cover (periscope), measured from the chest", function()
		local t = freshTime()
		-- Floor 3 below the root, 7.5-stud full cover 4 studs in front (top at root + 4.5).
		block(Vector3.new(0, 0.75, -4), Vector3.new(20, 7.5, 1))
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		local origin = Vector3.new(0, 6, 0)
		local direction = (Vector3.new(0, 0, -30) - origin).Unit
		local accepted, reason = CombatService.request(shooter, fire(1, origin, direction, t), t)
		CombatService.step(t + 1)
		expect(accepted).toBe(false)
		expect(reason).toBe("OriginFar")
		expect(healthOf(target)).toBe(100)
	end)

	it(
		"fires from the server's own muzzle, so a raised muzzle inside the bound still can't shoot over cover",
		function()
			local t = freshTime()
			block(Vector3.new(0, 0.75, -4), Vector3.new(20, 7.5, 1))
			local shooter = combatant("Shooter", Vector3.zero, t)
			local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
			local origin = Vector3.new(0, 3.5, 0)
			local direction = (Vector3.new(0, 0, -30) - origin).Unit
			CombatService.request(shooter, fire(1, origin, direction, t), t)
			local results = CombatService.step(t + 1)
			expect(results[1].kind).toBe("Wall")
			expect(healthOf(target)).toBe(100)
		end
	)

	it(
		"fires from the server's own muzzle, so a muzzle moved sideways past a cover edge can't shoot round it",
		function()
			local t = freshTime()
			-- Cover in front of the shooter that ends at x = 1.5; the target stands in the open at x = 3.
			block(Vector3.new(-4.25, 0.75, -4), Vector3.new(11.5, 7.5, 1))
			local shooter = combatant("Shooter", Vector3.zero, t)
			local _, target = combatant("Target", Vector3.new(3, 0, -30), t)
			local origin = Vector3.new(3, 1.5, -1)
			local direction = (Vector3.new(3, 0, -30) - origin).Unit
			CombatService.request(shooter, fire(1, origin, direction, t), t)
			local results = CombatService.step(t + 1)
			expect(results[1].kind).toBe("Wall")
			expect(healthOf(target)).toBe(100)
		end
	)

	it("logs how late a shot arrived past half the ping, and that its fire time was clamped", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t - 0.3), t)
		local summary = CombatService.statsFor(shooter.UserId)
		assert(summary, "expected stats")
		expect(summary.timing.count).toBe(1)
		expect(summary.timing.meanLateSeconds).toBeCloseTo(0.3, 3)
		expect(summary.timing.clamped).toBe(1)
	end)

	it("gives a full magazine on respawn", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local now = t
		for id = 1, 3 do
			now += INTERVAL
			CombatService.request(shooter, fire(id, Vector3.zero, Vector3.new(0, 0, -1), now), now)
		end
		expect(shooter:GetAttribute("Ammo")).toBe(BLASTER.MagSize - 3)
		local respawned = rig("Shooter2", Vector3.new(0, 0, 10))
		shooter.Character = respawned
		CombatService.track(shooter.UserId, respawned)
		expect(shooter:GetAttribute("Ammo")).toBe(BLASTER.MagSize)
	end)

	it("drops a flood of requests past the per-second limit", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local limited = 0
		for id = 1, CombatConfig.MaxRequestsPerSecond + 5 do
			local _, reason = CombatService.request(shooter, fire(id, Vector3.zero, Vector3.new(0, 0, -1), t), t)
			if reason == "RateLimited" then
				limited += 1
			end
		end
		expect(limited).toBe(5)
	end)

	it("counts every reject reason in the player's stats", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		CombatService.request(shooter, "nonsense", t)
		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -50), Vector3.new(0, 0, -1), t), t)
		local summary = CombatService.statsFor(shooter.UserId)
		assert(summary, "expected stats")
		expect(summary.rejects.BadPayload).toBe(1)
		expect(summary.rejects.OriginFar).toBe(1)
	end)
end)

describe("CombatService.step", function()
	it("lands a hit on a target in the lane: damage, a hit stat, and the shot is done", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)

		expect((CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t))).toBe(true)
		local results = CombatService.step(t + 1)

		expect(#results).toBe(1)
		expect(results[1].kind).toBe("Target")
		expect(healthOf(target)).toBe(100 - BLASTER.Damage)
		expect(CombatService.liveShotCount(shooter.UserId)).toBe(0)
		local summary = CombatService.statsFor(shooter.UserId)
		assert(summary, "expected stats")
		expect(summary.hits).toBe(1)
		expect(summary.hitRate).toBe(1)
	end)

	it("doesn't hurt a target behind a wall", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		wall(Vector3.new(0, 0, -15))

		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		local results = CombatService.step(t + 1)

		expect(results[1].kind).toBe("Wall")
		expect(healthOf(target)).toBe(100)
	end)

	it("doesn't hurt a target out of range", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -(BLASTER.maxRange + 20)), t)

		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		CombatService.step(t + 5)

		expect(healthOf(target)).toBe(100)
		expect(CombatService.liveShotCount(shooter.UserId)).toBe(0)
	end)

	it("knocks a target out once, and ignores it after that", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		humanoidOf(target).Health = BLASTER.Damage

		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		local first = CombatService.step(t + 1)
		expect(first[1].knockout).toBe(true)
		expect(healthOf(target)).toBe(0)

		local later = t + 1 + INTERVAL
		CombatService.sample(later)
		CombatService.request(shooter, fire(2, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), later), later)
		local second = CombatService.step(later + 2)
		-- The knocked-out target is no longer a target, so the shot flies on until its range runs out.
		expect(second[1].kind).toBe("Expired")
	end)

	it("knocks out once per life even if health comes back (regen or a heal) before a respawn", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		humanoidOf(target).Health = BLASTER.Damage

		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		expect(CombatService.step(t + 1)[1].knockout).toBe(true)
		humanoidOf(target).Health = 50

		local later = t + 1 + INTERVAL
		CombatService.sample(later)
		CombatService.request(shooter, fire(2, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), later), later)
		local second = CombatService.step(later + 2)
		expect(second[1].kind).toBe("Expired")
		expect(second[1].knockout).toBe(false)
		expect(healthOf(target)).toBe(50)
	end)

	it("doesn't let a knocked-out player shoot, even with health back", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local victim, target = combatant("Target", Vector3.new(0, 0, -30), t)
		humanoidOf(target).Health = BLASTER.Damage
		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		CombatService.step(t + 1)
		humanoidOf(target).Health = 100
		local _, reason =
			CombatService.request(victim, fire(1, Vector3.new(0, 0, -32), Vector3.new(0, 0, 1), t + 1), t + 1)
		expect(reason).toBe("NotAlive")
	end)

	it("doesn't damage or report a hit on a target under a ForceField (spawn protection)", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		Instance.new("ForceField").Parent = target
		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		local results = CombatService.step(t + 1)
		expect(results[1].kind).toBe("Target")
		expect(results[1].knockout).toBe(false)
		expect(healthOf(target)).toBe(100)
		local summary = CombatService.statsFor(shooter.UserId)
		assert(summary, "expected stats")
		expect(summary.hits).toBe(0)
	end)

	it("doesn't hit a body hidden behind a wall edge the chicken would have to pass through", function()
		local t = freshTime()
		-- A wall covering x >= 0.1 at z = -15; the target's body spans x 0.6 to 2.6, behind it.
		block(Vector3.new(5.05, 0, -15), Vector3.new(9.9, 20, 1))
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(1.6, 0, -30), t)
		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		local results = CombatService.step(t + 1)
		expect(results[1].kind).toBe("Wall")
		expect(healthOf(target)).toBe(100)
	end)
end)

describe("CombatService and the #21 activity hooks", function()
	-- Wires DataRuntime with a real activity counter; the service and analytics are not used by these hooks.
	local function wireActivity(): MatchActivity.MatchActivity
		local activity = MatchActivity.new()
		local analytics = { shotAccepted = function(_self, _player) end }
		DataRuntime.use({} :: any, analytics :: any, activity)
		return activity
	end

	it("reports each accepted shot and the damage it applied, and nothing for a rejected shot", function()
		local activity = wireActivity()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)

		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		CombatService.request(shooter, fire(2, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t) -- too fast
		CombatService.step(t + 1)

		local counts = activity:get(shooter)
		expect(counts.shots).toBe(1)
		expect(counts.damage).toBe(BLASTER.Damage)
		expect(healthOf(target)).toBe(100 - BLASTER.Damage)
	end)

	it("counts only the health a hit really took", function()
		local activity = wireActivity()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		humanoidOf(target).Health = 5

		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		CombatService.step(t + 1)

		expect(activity:get(shooter).damage).toBe(5)
	end)
end)

return nil
