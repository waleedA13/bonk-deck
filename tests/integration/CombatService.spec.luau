--!strict
-- CombatService (#4) end to end on the server: a Fire request goes through every check, and an accepted shot lands in
-- the same call (#309): a hit takes health off the target. Test runs have no real players, so shooters are stand-ins with the few
-- things the service reads from a Player (UserId, Character, GetNetworkPing, attributes). Targets are rigs placed
-- far from the other specs' parts. Time is passed in, so nothing waits. How the shot looks between two lagging
-- players is checked by playtesting.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Types = require(ReplicatedStorage.Shared.Types)

local jest = JestGlobals.jest

-- What every client is sent for a shot and for a hit: a spec has no client to receive ShotFired, HitLanded and
-- Knockout, so this one keeps the payloads, and the order the first two went out in. Every other remote is the real one. It has to be set before
-- CombatService is required.
local fired: { Types.ShotFiredPayload } = {}
local landed: { Types.HitLandedPayload } = {}
local sent: { string } = {}
local outs: { Types.KnockoutPayload } = {}
jest.mock(ReplicatedStorage.Shared.Remotes, function()
	local remotes = table.clone(jest.requireActual(ReplicatedStorage.Shared.Remotes))
	remotes.ShotFired = {
		FireAllClients = function(_self, payload: Types.ShotFiredPayload)
			table.insert(fired, payload)
			table.insert(sent, "ShotFired")
		end,
	}
	remotes.HitLanded = {
		FireAllClients = function(_self, payload: Types.HitLandedPayload)
			table.insert(landed, payload)
			table.insert(sent, "HitLanded")
		end,
	}
	remotes.Knockout = {
		FireAllClients = function(_self, payload: Types.KnockoutPayload)
			table.insert(outs, payload)
		end,
	}
	return table.freeze(remotes)
end)

local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local AimedCurses = require(ServerScriptService.Server.Combat.AimedCurses)
local CombatConfig = require(ServerScriptService.Server.Combat.CombatConfig)
local CombatService = require(ServerScriptService.Server.Combat.CombatService)
local DeviceHits = require(ServerScriptService.Server.Combat.DeviceHits)
local DodgeCount = require(ServerScriptService.Server.Combat.DodgeCount)
local DataRuntime = require(ServerScriptService.Server.Data.DataRuntime)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local Cards = require(ReplicatedStorage.Shared.Cards)
local DodgeRules = require(ReplicatedStorage.Shared.Weapons.DodgeRules)
local LeaderCurses = require(ServerScriptService.Server.Cards.LeaderCurses)
local WeaponStats = require(ServerScriptService.Server.Combat.WeaponStats)
local MatchActivity = require(ServerScriptService.Server.Data.MatchActivity)
local MatchStats = require(ServerScriptService.Server.Rounds.MatchStats)
local BananaPeels = require(ServerScriptService.Server.Movement.BananaPeels)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local STARTER = WeaponConfig.Weapons.StarterPistol -- everyone spawns with it (#177)
local STARTER_INTERVAL = 1 / STARTER.FireRate
local BLASTER = WeaponConfig.Weapons.ChickenBlaster
local SNIPER = WeaponConfig.Weapons.NoodleSniper
local SNIPER_INTERVAL = 1 / SNIPER.FireRate
local DODGE = DodgeRules.Config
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
local function wall(offset: Vector3): Part
	local part = Instance.new("Part")
	part.Name = "TestWall"
	part.Anchored = true
	part.Size = Vector3.new(20, 20, 1)
	part.Position = BASE + offset
	part.Parent = workspace
	table.insert(models, part)
	return part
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

-- Puts everyone tracked where they stand now into the position history, for the last half second: a shot looks up to
-- 0.4 s back. Bodies that already have newer samples keep them.
local function settle(now: number)
	CombatService.sample(now - 0.5)
	CombatService.sample(now)
end

-- A combatant: a rig, its stand-in player, tracked, and standing there for half a second at `now`.
local function combatant(name: string, offset: Vector3, now: number, ping: number?): (any, Model)
	local model = rig(name, offset)
	local player = fakePlayer(model, ping)
	CombatService.track(player.UserId, model, player, now)
	settle(now)
	return player, model
end

local function fire(shotId: number, from: Vector3, direction: Vector3, firedAt: number): { [string]: any }
	return { shotId = shotId, origin = BASE + from, direction = direction, firedAt = firedAt }
end

-- The request an honest client sends with its chest at `chest` and the crosshair on `aim` (#221).
local function fireAt(shotId: number, chest: Vector3, aim: Vector3, firedAt: number): { [string]: any }
	local direction = (aim - chest).Unit
	local payload = fire(shotId, chest + direction * CombatConfig.MuzzleForward, direction, firedAt)
	payload.aim = BASE + aim
	return payload
end

-- Fires a shot the server has to accept, and returns what it met.
local function resolve(player: any, payload: { [string]: any }, now: number): CombatService.ShotResult
	local ok, reason, result = CombatService.request(player, payload, now)
	assert(ok and result, `the shot was refused: {reason}`)
	return result
end

-- #177: a weapon card in the build, the only way to get a card weapon (DraftService does this at the draft's close).
local function grant(player: any, weaponId: string, now: number, extra: { any }?)
	local cards: { any } = table.clone(extra or {})
	table.insert(cards, Cards.get(weaponId))
	CombatService.setBuild(player.UserId, CardBuild.new(cards :: any), now)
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
	LeaderCurses.reset()
	AimedCurses.reset()
	BananaPeels.clear()
	MatchStats.matchStarted()
	DeviceHits.reset()
	DodgeCount.reset()
	CombatService.setPlayersLeft(nil)
	CombatService.setAllHeld(false)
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
	table.clear(fired)
	table.clear(landed)
	table.clear(sent)
	table.clear(outs)
end)

describe("CombatService.request", function()
	it("accepts an honest shot: it takes a round and flies to its full range when nothing is in the way", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)

		local accepted, reason, result =
			CombatService.request(shooter, fire(1, Vector3.new(0, 1, -2), Vector3.new(0, 0, -1), t), t)

		expect(reason).toBe(nil)
		expect(accepted).toBe(true)
		expect(result and result.kind).toBe("Expired")
		expect(shooter:GetAttribute("Ammo")).toBe(STARTER.MagSize - 1)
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

	-- #162: MENU forgets the server's state, but the client's shot ids keep counting from where they were.
	it("accepts the first shot after MENU then PLAY however far the client's ids ran, then each id once", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		expect((CombatService.request(shooter, fire(1, Vector3.new(0, 1, -2), Vector3.new(0, 0, -1), t), t))).toBe(true)

		CombatService.forget(shooter, true) -- MENU (MatchEntryService's Leave)
		local back = t + 60
		local model = rig("ShooterBack", Vector3.zero) -- PLAY: a new character
		shooter.Character = model
		CombatService.track(shooter.UserId, model, shooter, back)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), back)

		local ok, reason =
			CombatService.request(shooter, fire(1500, Vector3.new(0, 1, -2), Vector3.new(0, 0, -1), back), back)
		expect(reason).toBe(nil)
		expect(ok).toBe(true)
		expect(healthOf(target)).toBe(100 - STARTER.Damage) -- #177: everyone holds the starter pistol

		local again = back + 2
		CombatService.sample(again)
		local _, repeated =
			CombatService.request(shooter, fire(1500, Vector3.new(0, 1, -2), Vector3.new(0, 0, -1), again), again)
		expect(repeated).toBe("ShotIdNotNewer")
		local _, jumped = CombatService.request(
			shooter,
			fire(1501 + CombatConfig.MaxShotIdGap, Vector3.new(0, 1, -2), Vector3.new(0, 0, -1), again),
			again
		)
		expect(jumped).toBe("ShotIdNotNewer")
	end)

	it("rejects shots faster than the weapon's fire rate", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		CombatService.request(shooter, fire(1, Vector3.zero, Vector3.new(0, 0, -1), t), t)
		local early = t + STARTER_INTERVAL / 4
		local _, reason = CombatService.request(shooter, fire(2, Vector3.zero, Vector3.new(0, 0, -1), early), early)
		expect(reason).toBe("TooFast")
	end)

	it("rejects shots while the magazine reloads, and allows them after", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local now = t
		for id = 1, STARTER.MagSize do
			now += STARTER_INTERVAL
			CombatService.sample(now)
			local ok = CombatService.request(shooter, fire(id, Vector3.zero, Vector3.new(0, 0, -1), now), now)
			expect(`shot {id} ok={ok}`).toBe(`shot {id} ok=true`)
		end
		now += STARTER_INTERVAL
		CombatService.sample(now)
		local _, reason = CombatService.request(shooter, fire(100, Vector3.zero, Vector3.new(0, 0, -1), now), now)
		expect(reason).toBe("Reloading")
		expect(shooter:GetAttribute("Ammo")).toBe(0)
		expect(shooter:GetAttribute("ReloadEndsAt") > now).toBe(true)

		now += STARTER.ReloadTime
		CombatService.sample(now)
		CombatService.step(now)
		expect(shooter:GetAttribute("Ammo")).toBe(STARTER.MagSize)
		local ok = CombatService.request(shooter, fire(101, Vector3.zero, Vector3.new(0, 0, -1), now), now)
		expect(ok).toBe(true)
	end)

	-- #214: a player moves their own character, so the server's copy trails what they see.
	it("accepts a shot from a jumping player whose server copy is still lower", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local muzzle = Vector3.new(0, 1.5 + 3.6, -2) -- 3.6 studs up on their own screen, about 0.08 s into a jump
		local accepted, reason = CombatService.request(shooter, fire(1, muzzle, Vector3.new(0, 0, -1), t), t)
		expect(reason).toBe(nil)
		expect(accepted).toBe(true)
	end)

	it("accepts a shot from a dashing player 16 studs ahead of the server's copy (measured in Studio)", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local muzzle = Vector3.new(0, 1.5, -16.1)
		local _, reason = CombatService.request(shooter, fire(1, muzzle, Vector3.new(0, 0, -1), t), t)
		expect(reason).toBe(nil)
	end)

	it("accepts a shot from a player who stepped out of cover the server still has them behind", function()
		local t = freshTime()
		-- Cover that ends at x = 1.5. On their own screen the player is already past its edge.
		block(Vector3.new(-4.25, 0.75, -2), Vector3.new(11.5, 7.5, 1))
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, reason = CombatService.request(shooter, fire(1, Vector3.new(2, 1.5, -3), Vector3.new(0, 0, -1), t), t)
		expect(reason).toBe(nil)
	end)

	it("rejects a muzzle claimed far from where the server had the shooter, and it does no damage", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -(CombatConfig.MaxOriginOffset + 8)), t)
		local far = Vector3.new(0, 0, -(CombatConfig.MaxOriginOffset + 5))
		local _, reason = CombatService.request(shooter, fire(1, far, Vector3.new(0, 0, -1), t), t)
		expect(reason).toBe("OriginFar")
		expect(healthOf(target)).toBe(100)
	end)

	it("doesn't shoot through a wall with a muzzle claimed on its far side", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -20), t)
		wall(Vector3.new(0, 0, -2))
		local result = resolve(shooter, fire(1, Vector3.new(0, 1.5, -3.5), Vector3.new(0, 0, -1), t), t)
		expect(result.kind).toBe("Wall")
		expect(healthOf(target)).toBe(100)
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

	it(
		"rejects a chest 3.5 studs inside a 12-stud terrain wall whose voxels are only a quarter full (C4-1, T2)",
		function()
			local t = freshTime()
			-- A 24 x 24 x 12 wall of Concrete at occupancy 0.25, on the 4-stud voxel grid, from z -12 to -24.
			local low = BASE + Vector3.new(-12, -10, -24)
			local high = BASE + Vector3.new(12, 14, -12)
			local region = Region3.new(low, high)
			local nx, ny, nz = 6, 6, 3
			local materials, occupancies = {}, {}
			for x = 1, nx do
				materials[x], occupancies[x] = {}, {}
				for y = 1, ny do
					materials[x][y], occupancies[x][y] = {}, {}
					for z = 1, nz do
						materials[x][y][z] = Enum.Material.Concrete
						occupancies[x][y][z] = 0.25
					end
				end
			end
			workspace.Terrain:WriteVoxels(region, 4, materials, occupancies)
			table.insert(terrainBlocks, { cframe = CFrame.new((low + high) / 2), size = high - low })
			task.wait()
			local shooter = combatant("Shooter", Vector3.new(0, 0, -15.5), t)
			local _, target = combatant("Target", Vector3.new(0, 0, -40), t)

			local _, reason =
				CombatService.request(shooter, fire(1, Vector3.new(0, 1.5, -17.5), Vector3.new(0, 0, -1), t), t)

			expect(reason).toBe("OriginBlocked")
			expect(healthOf(target)).toBe(100)
		end
	)

	-- Known limit of the any-fill rule (#12 review N3): a casts puts a low-fill voxel's face at the voxel centre,
	-- but the chest test counts the whole voxel solid, so an honest chest up to about 2 studs in front of that face
	-- is refused. Documents today's behaviour; fix before any terrain map (HANDOFF Known issues).
	local function chestBesideTerrain(fillStartX: number, gap: number): (string?, number)
		local t = freshTime()
		terrainBlock(Vector3.new(fillStartX + 6, 0, 0), Vector3.new(12, 24, 24))
		local face = workspace:Raycast(BASE + Vector3.new(-8, 0, 0), Vector3.new(20, 0, 0))
		assert(face, "expected the terrain face")
		local faceX = face.Position.X - BASE.X
		local chest = Vector3.new(faceX - gap, 0, 0)
		local shooter = combatant("Shooter", chest - Vector3.new(0, 1.5, 0), t)
		local direction = Vector3.new(-1, 0, 0)
		local _, reason = CombatService.request(shooter, fire(1, chest + direction * 0.5, direction, t), t)
		return reason, faceX
	end

	it("refuses an honest chest 1.5 studs in front of a terrain wall whose voxel is 1/8 full (known limit)", function()
		local reason, faceX = chestBesideTerrain(3.5, 1.5)
		expect(faceX).toBeCloseTo(2, 1) -- the cast face sits at the voxel centre, 1.5 studs before the fill
		expect(reason).toBe("OriginBlocked")
	end)

	it("accepts the same chest beside a wall whose voxel is mostly full (the face is where the fill is)", function()
		local reason = chestBesideTerrain(0.5, 1.5)
		expect(reason).toBe(nil)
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
		local result = resolve(shooter, fire(1, Vector3.new(0, 1.5, -0.45), Vector3.new(0, 0, -1), t), t)
		expect(result.kind).toBe("Wall")
		expect(healthOf(target)).toBe(100)
	end)

	it("doesn't shoot through a 10-stud wall the shooter stands pressed against", function()
		local t = freshTime()
		block(Vector3.new(0, 0, -5.55), Vector3.new(20, 20, 10))
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -20), t)
		local result = resolve(shooter, fire(1, Vector3.new(0, 1.5, -0.45), Vector3.new(0, 0, -1), t), t)
		expect(result.kind).toBe("Wall")
		expect(healthOf(target)).toBe(100)
	end)

	it("still hits when the shooter stands right beside a wall and fires along it", function()
		local t = freshTime()
		-- A wall running along the lane, its face 0.55 studs to the shooter's right.
		block(Vector3.new(1.05, 0, -10), Vector3.new(1, 20, 30))
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -20), t)
		local result = resolve(shooter, fire(1, Vector3.new(0, 1.5, -2), Vector3.new(0, 0, -1), t), t)
		expect(result.kind).toBe("Target")
		expect(healthOf(target)).toBe(100 - STARTER.Damage)
	end)

	it("does no damage with a muzzle held up over full cover (periscope): the shot leaves from the chest", function()
		local t = freshTime()
		-- Floor 3 below the root, 7.5-stud full cover 4 studs in front (top at root + 4.5).
		block(Vector3.new(0, 0.75, -4), Vector3.new(20, 7.5, 1))
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		local origin = Vector3.new(0, 8, 0) -- high enough that a shot from here would clear the cover and hit
		local direction = (Vector3.new(0, 0, -30) - origin).Unit
		local result = resolve(shooter, fire(1, origin, direction, t), t)
		expect(result.kind).toBe("Wall")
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
			local result = resolve(shooter, fire(1, origin, direction, t), t)
			expect(result.kind).toBe("Wall")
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
			local result = resolve(shooter, fire(1, origin, direction, t), t)
			expect(result.kind).toBe("Wall")
			expect(healthOf(target)).toBe(100)
		end
	)

	-- #221: the server's copy of a moving shooter trails their screen, so the aim has to be redone from there.
	for name, ahead in
		{
			["3 studs to the side (strafing)"] = Vector3.new(3, 0, 0),
			["3.6 studs up (jumping)"] = Vector3.new(0, 3.6, 0),
			["16 studs to the side (a dash)"] = Vector3.new(16, 0, 0),
		} :: { [string]: Vector3 }
	do
		it(`hits what the shooter aimed at when their screen has them {name} of the server's copy`, function()
			local t = freshTime()
			local shooter = combatant("Shooter", Vector3.zero, t)
			local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
			local chest = Vector3.new(0, CombatConfig.ChestHeight, 0) + ahead
			resolve(shooter, fireAt(1, chest, Vector3.new(0, 0, -30), t), t)
			expect(healthOf(target)).toBe(100 - STARTER.Damage)
		end)
	end

	for name, trail in
		{ ["standing still"] = 0, ["strafing, 3 studs ahead of the server's copy"] = 3 } :: { [string]: number }
	do
		it(`hits an enemy right in front of a shooter {name} (#221)`, function()
			for _, distance in { 1, 1.5, 2, 3 } do
				local t = freshTime()
				local x = distance * 100
				local shooter = combatant("Shooter", Vector3.new(x - trail, 0, 0), t)
				local _, target = combatant("Target", Vector3.new(x, 0, -distance), t)
				local chest = Vector3.new(x, CombatConfig.ChestHeight, 0)
				local face = chest + Vector3.new(0, 0, -(distance - 0.5))
				local now = t + 0.5 -- the target has been there longer than the rewind looks back
				CombatService.sample(now)
				CombatService.request(shooter, fireAt(1, chest, face, now), now)
				expect(`{distance} studs: {healthOf(target)}`).toBe(`{distance} studs: {100 - STARTER.Damage}`)
			end
		end)
	end

	it("does no damage over full cover with a raised muzzle and the target as the aimed point (#221)", function()
		local t = freshTime()
		block(Vector3.new(0, 0.75, -4), Vector3.new(20, 7.5, 1))
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		local result = resolve(shooter, fireAt(1, Vector3.new(0, 8, 0), Vector3.new(0, 0, -30), t), t)
		expect(result.kind).toBe("Wall")
		expect(healthOf(target)).toBe(100)
	end)

	it(
		"does no damage round a cover edge with a muzzle moved past it and the target as the aimed point (#221)",
		function()
			local t = freshTime()
			block(Vector3.new(-4.25, 0.75, -4), Vector3.new(11.5, 7.5, 1))
			local shooter = combatant("Shooter", Vector3.zero, t)
			local _, target = combatant("Target", Vector3.new(3, 0, -30), t)
			local result = resolve(shooter, fireAt(1, Vector3.new(3, 1.5, -1), Vector3.new(3, 0, -30), t), t)
			expect(result.kind).toBe("Wall")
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
			now += STARTER_INTERVAL
			CombatService.request(shooter, fire(id, Vector3.zero, Vector3.new(0, 0, -1), now), now)
		end
		expect(shooter:GetAttribute("Ammo")).toBe(STARTER.MagSize - 3)
		local respawned = rig("Shooter2", Vector3.new(0, 0, 10))
		shooter.Character = respawned
		CombatService.track(shooter.UserId, respawned)
		expect(shooter:GetAttribute("Ammo")).toBe(STARTER.MagSize)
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

describe("CombatService: what a shot meets", function()
	it("takes the health in the same call, with a hit stat", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)

		local result = resolve(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)

		expect(result.kind).toBe("Target")
		expect(healthOf(target)).toBe(100 - STARTER.Damage)
		local summary = CombatService.statsFor(shooter.UserId)
		assert(summary, "expected stats")
		expect(summary.hits).toBe(1)
		expect(summary.hitRate).toBe(1)
	end)

	-- #309: no aiming ahead. The crosshair is on the runner as the shooter's screen draws them, and the shot lands at any
	-- distance the gun reaches.
	it("hits a runner under the crosshair at 30, 60 and 120 studs, with 150 ms of ping and no lead", function()
		local PING = 0.15
		for _, distance in { 30, 60, 120 } do
			local start = freshTime()
			local shooter = combatant("Shooter", Vector3.zero, start, PING)
			local runner, model = combatant("Runner", Vector3.new(-8, 0, -distance), start)
			local function across(at: number): Vector3 -- 16 studs a second
				return Vector3.new(-8 + 16 * (at - start), 0, -distance)
			end
			for i = 1, 30 do
				moveTo(model, across(start + i / 30), start + i / 30)
			end
			local now = start + 1
			local firedAt = now - PING / 2
			-- Their screen shows others half the ping and the interpolation delay ago.
			local seen = across(firedAt - PING / 2 - CombatConfig.InterpDelaySeconds)
			local chest = Vector3.new(0, CombatConfig.ChestHeight, 0)
			local result = resolve(shooter, fireAt(1, chest, seen, firedAt), now)
			expect(`{distance}: {result.kind}`).toBe(`{distance}: Target`)
			expect((result.position - BASE - seen).Magnitude < CombatConfig.HitboxRadius + 1).toBe(true)
			CombatService.untrack(runner.UserId)
		end
	end)

	-- waleedA13, 2026-12-26: about 1 in 10 perfect shots at someone with their back to a wall hit the wall instead.
	it("hits a target with its back to a wall, straight on and at an angle", function()
		for _, x in { 0, 15, 30 } do
			local t = freshTime()
			local shooter = combatant("Shooter", Vector3.new(x, 0, 0), t)
			grant(shooter, "ChickenBlaster", t) -- the widest shot
			local now = t + 1
			local target, model = combatant("Target", Vector3.new(0, 0, -30), t)
			block(Vector3.new(0, 0, -31), Vector3.new(40, 20, 1)) -- its face is 0.5 behind the root
			settle(now)
			local chest = Vector3.new(x, CombatConfig.ChestHeight, 0)
			local result = resolve(shooter, fireAt(1, chest, Vector3.new(0, 0, -30), now), now)
			expect(`from {x}: {result.kind} {healthOf(model)}`).toBe(`from {x}: Target {100 - BLASTER.Damage}`)
			CombatService.untrack(target.UserId)
		end
	end)

	it("doesn't hit a target pressed against the far side of a thin wall", function()
		for _, x in { 0, 15, 30 } do
			local t = freshTime()
			local shooter = combatant("Shooter", Vector3.new(x, 0, 0), t)
			grant(shooter, "ChickenBlaster", t)
			local now = t + 1
			local target, model = combatant("Target", Vector3.new(0, 0, -30), t)
			block(Vector3.new(0, 0, -29.4), Vector3.new(40, 20, 0.2)) -- 0.5 in front of the root
			settle(now)
			local chest = Vector3.new(x, CombatConfig.ChestHeight, 0)
			local result = resolve(shooter, fireAt(1, chest, Vector3.new(0, 0, -30), now), now)
			expect(`from {x}: {result.kind} {healthOf(model)}`).toBe(`from {x}: Wall 100`)
			CombatService.untrack(target.UserId)
		end
	end)

	it("doesn't hit through a thin wall that both the shooter and the target are pressed against", function()
		local t = freshTime()
		block(Vector3.new(0, 0, -0.7), Vector3.new(20, 20, 0.2)) -- 0.6 in front of the shooter's root
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -1.4), t)
		local result = resolve(shooter, fire(1, Vector3.new(0, 1.5, -0.5), Vector3.new(0, 0, -1), t), t)
		expect(result.kind).toBe("Wall")
		expect(healthOf(target)).toBe(100)
	end)

	it("doesn't hurt a target behind a wall", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		wall(Vector3.new(0, 0, -15))

		local result = resolve(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)

		expect(result.kind).toBe("Wall")
		expect(healthOf(target)).toBe(100)
	end)

	it("doesn't hurt a target out of range", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -(STARTER.maxRange + 20)), t)

		local result = resolve(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)

		expect(result.kind).toBe("Expired")
		expect(healthOf(target)).toBe(100)
	end)

	it("knocks a target out once, and ignores it after that", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		humanoidOf(target).Health = STARTER.Damage

		local first = resolve(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		expect(first.knockout).toBe(true)
		expect(healthOf(target)).toBe(0)

		local later = t + 1 + STARTER_INTERVAL
		CombatService.sample(later)
		local second = resolve(shooter, fire(2, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), later), later)
		-- The knocked-out target is no longer a target, so the shot flies on until its range runs out.
		expect(second.kind).toBe("Expired")
	end)

	it("knocks out once per life even if health comes back (regen or a heal) before a respawn", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		humanoidOf(target).Health = STARTER.Damage

		expect(resolve(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t).knockout).toBe(true)
		humanoidOf(target).Health = 50

		local later = t + 1 + STARTER_INTERVAL
		CombatService.sample(later)
		local second = resolve(shooter, fire(2, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), later), later)
		expect(second.kind).toBe("Expired")
		expect(second.knockout).toBe(false)
		expect(healthOf(target)).toBe(50)
	end)

	it("doesn't let a knocked-out player shoot, even with health back", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local victim, target = combatant("Target", Vector3.new(0, 0, -30), t)
		humanoidOf(target).Health = STARTER.Damage
		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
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
		local result = resolve(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		expect(result.kind).toBe("Target")
		expect(result.knockout).toBe(false)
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
		local result = resolve(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		expect(result.kind).toBe("Wall")
		expect(healthOf(target)).toBe(100)
	end)
end)

describe("CombatService and the #21 activity hooks", function()
	-- Wires DataRuntime with a real activity counter; the service and analytics are not used by these hooks.
	-- `knockouts` lists each player combat credited with one (#331).
	local function wireActivity(): (MatchActivity.MatchActivity, { any })
		local activity = MatchActivity.new()
		local knockouts = {}
		local analytics = {
			shotAccepted = function(_self, _player) end,
			knockout = function(_self, player)
				table.insert(knockouts, player)
			end,
		}
		DataRuntime.use({} :: any, analytics :: any, activity)
		return activity, knockouts
	end

	it("reports each accepted shot and the damage it applied, and nothing for a rejected shot", function()
		local activity = wireActivity()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)

		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		CombatService.request(shooter, fire(2, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t) -- too fast

		local counts = activity:get(shooter)
		expect(counts.shots).toBe(1)
		expect(counts.damage).toBe(STARTER.Damage)
		expect(healthOf(target)).toBe(100 - STARTER.Damage)
	end)

	it("counts only the health a hit really took", function()
		local activity = wireActivity()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		humanoidOf(target).Health = 5

		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)

		expect(activity:get(shooter).damage).toBe(5)
	end)

	it("reports a knockout to whoever landed it, once, and not a hit that leaves health (#331)", function()
		local _, knockouts = wireActivity()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		humanoidOf(target).Health = STARTER.Damage + 1

		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		CombatService.step(t + 1)
		expect(#knockouts).toBe(0)
		local later = t + 1 + STARTER_INTERVAL
		CombatService.sample(later)
		CombatService.request(shooter, fire(2, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), later), later)
		CombatService.step(later + 1)
		expect(#knockouts).toBe(1)
		expect(knockouts[1]).toBe(shooter)
	end)

	it(
		"reports a map hazard's knockout for the player credited, never for hitting themselves or nobody (#331)",
		function()
			local _, knockouts = wireActivity()
			local t = freshTime()
			local stepper = combatant("Stepper", Vector3.zero, t)
			local a = combatant("A", Vector3.new(0, 0, -30), t)
			local b = combatant("B", Vector3.new(0, 0, -60), t)
			CombatService.hazardHits("FoodLauncher", 1000, BASE, t + 1, {
				{ victim = a.UserId, attacker = stepper.UserId },
				{ victim = b.UserId, attacker = nil },
				{ victim = stepper.UserId, attacker = stepper.UserId },
			})
			expect(#knockouts).toBe(1)
			expect(knockouts[1]).toBe(stepper)
		end
	)
end)

-- #12 -----------------------------------------------------------------------------------------------------------

-- A tracked combatant whose card build is `cards` (set before tracking, as #16 will between rounds).
local function carded(name: string, offset: Vector3, now: number, cards: { any }): (any, Model)
	local model = rig(name, offset)
	local player = fakePlayer(model)
	WeaponStats.setBuild(player.UserId, CardBuild.new(cards :: any))
	CombatService.track(player.UserId, model, player, now)
	settle(now)
	return player, model
end

-- A combatant whose rig has a Head part, tracked like a real character or bot.
local function headedCombatant(name: string, offset: Vector3, now: number): (any, Model)
	local model = rig(name, offset)
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Anchored = true
	head.CanCollide = false
	head.Size = Vector3.new(1.2, 1.2, 1.2)
	head.Position = BASE + offset + Vector3.new(0, CombatConfig.HeadOffset, 0)
	head.Parent = model
	local player = fakePlayer(model)
	CombatService.track(player.UserId, model, player, now)
	settle(now)
	return player, model
end

-- An Upgrade card with these effects (test only, like the card engine's own spec).
local function upgrade(id: string, effects: { any }): any
	return { id = id, name = id, rarity = "Mid", type = "Upgrade", target = "Self", text = id, effects = effects }
end
local WRAP = upgrade("Wrap", { { kind = "shield", amount = 30 } })
local STREAK = upgrade("Streak", { { kind = "streak", everySeconds = 3, bonus = 0.05, maxBonus = 0.3 } })

local function pick(player: any, weaponId: string, now: number): (boolean, string?)
	return CombatService.pickWeapon(player, { weaponId = weaponId }, now)
end

local function dodge(player: any, now: number): (boolean, string?)
	return CombatService.dodge(player, { direction = Vector3.new(1, 0, 0) }, now)
end

describe("CombatService: the starter pistol, weapon cards and swaps (#177)", function()
	it("spawns everyone with the starter pistol only", function()
		local t = freshTime()
		local player = combatant("Starter", Vector3.zero, t)
		expect(player:GetAttribute("Weapon")).toBe("StarterPistol")
		expect(player:GetAttribute("CardWeapon")).toBe("")
		expect(player:GetAttribute("MagSize")).toBe(STARTER.MagSize)
		expect(player:GetAttribute("FireRate")).toBe(STARTER.FireRate)
		expect(WeaponStats.equipped(player.UserId)).toBe("StarterPistol")
	end)

	it("refuses a PickWeapon for a weapon the player holds no card for, and keeps firing the pistol", function()
		local t = freshTime()
		local shooter = combatant("Claimer", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		for _, id in { "NoodleSniper", "ChickenBlaster" } do
			local ok, reason = pick(shooter, id, t)
			expect(`{id} ok={ok} reason={reason}`).toBe(`{id} ok=false reason=NotHeld`)
		end
		expect(shooter:GetAttribute("Weapon")).toBe("StarterPistol")
		resolve(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		expect(healthOf(target)).toBe(100 - STARTER.Damage)
	end)

	it("equips a weapon card's weapon at once in slot 2, with a full magazine and the swap hold", function()
		local t = freshTime()
		local shooter = combatant("Carded", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		grant(shooter, "NoodleSniper", t)
		expect(shooter:GetAttribute("Weapon")).toBe("NoodleSniper")
		expect(shooter:GetAttribute("CardWeapon")).toBe("NoodleSniper")
		expect(shooter:GetAttribute("Ammo")).toBe(SNIPER.MagSize)
		local early = t + WeaponConfig.SwapSeconds - 0.05
		CombatService.sample(early)
		local _, reason =
			CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), early), early)
		expect(reason).toBe("TooFast")
		local now = t + WeaponConfig.SwapSeconds
		CombatService.sample(now)
		local ok = CombatService.request(shooter, fire(2, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), now), now)
		expect(ok).toBe(true)
		expect(shooter:GetAttribute("Ammo")).toBe(SNIPER.MagSize - 1)
		expect(healthOf(target)).toBe(100 - SNIPER.Damage)
	end)

	it("swaps between the pistol (key 1) and the card weapon (key 2), each keeping its own magazine", function()
		local t = freshTime()
		local shooter = combatant("Swapper", Vector3.zero, t)
		local now = t
		for id = 1, 2 do
			now += STARTER_INTERVAL
			CombatService.request(shooter, fire(id, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), now), now)
		end
		expect(shooter:GetAttribute("Ammo")).toBe(STARTER.MagSize - 2)
		now += STARTER_INTERVAL
		grant(shooter, "ChickenBlaster", now)
		expect(shooter:GetAttribute("Ammo")).toBe(BLASTER.MagSize)
		now += WeaponConfig.SwapSeconds
		expect((pick(shooter, "StarterPistol", now))).toBe(true)
		expect(shooter:GetAttribute("Weapon")).toBe("StarterPistol")
		expect(shooter:GetAttribute("Ammo")).toBe(STARTER.MagSize - 2) -- a swap never refills
		local _, early = CombatService.request(shooter, fire(3, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), now), now)
		expect(early).toBe("TooFast")
		now += WeaponConfig.SwapSeconds
		expect((pick(shooter, "ChickenBlaster", now))).toBe(true)
		expect(shooter:GetAttribute("Weapon")).toBe("ChickenBlaster")
		expect(shooter:GetAttribute("Ammo")).toBe(BLASTER.MagSize)
	end)

	it("lets the other weapon card replace slot 2, and refuses the replaced weapon after", function()
		local t = freshTime()
		local player = combatant("Replacer", Vector3.zero, t)
		grant(player, "ChickenBlaster", t)
		grant(player, "NoodleSniper", t + 1, { Cards.get("ChickenBlaster") })
		expect(player:GetAttribute("Weapon")).toBe("NoodleSniper")
		expect(player:GetAttribute("CardWeapon")).toBe("NoodleSniper")
		local ok, reason = pick(player, "ChickenBlaster", t + 2)
		expect(ok).toBe(false)
		expect(reason).toBe("NotHeld")
	end)

	it("doesn't re-equip or refill the card weapon when cards change but the weapon card stays", function()
		local t = freshTime()
		local shooter = combatant("Keeper", Vector3.zero, t)
		grant(shooter, "ChickenBlaster", t)
		local now = t + WeaponConfig.SwapSeconds
		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), now), now)
		now += WeaponConfig.SwapSeconds
		pick(shooter, "StarterPistol", now)
		grant(shooter, "ChickenBlaster", now + 0.1, { Cards.get("ThiccSkin") })
		expect(shooter:GetAttribute("Weapon")).toBe("StarterPistol")
		now += WeaponConfig.SwapSeconds
		pick(shooter, "ChickenBlaster", now)
		expect(shooter:GetAttribute("Ammo")).toBe(BLASTER.MagSize - 1)
	end)

	it("goes back to the pistol only when the weapon card leaves the build (a new match)", function()
		local t = freshTime()
		local player = combatant("Reset", Vector3.zero, t)
		grant(player, "NoodleSniper", t)
		CombatService.setBuild(player.UserId, CardBuild.new({}), t + 1)
		expect(player:GetAttribute("Weapon")).toBe("StarterPistol")
		expect(player:GetAttribute("CardWeapon")).toBe("")
		local _, reason = pick(player, "NoodleSniper", t + 2)
		expect(reason).toBe("NotHeld")
	end)

	it("gives a bot its weapon card's weapon the same way, before it has fired", function()
		local t = freshTime()
		local model = rig("Bot", Vector3.zero)
		local bot = fakePlayer(model)
		CombatService.track(bot.UserId, model, nil, t)
		grant(bot, "NoodleSniper", t)
		expect(WeaponStats.equipped(bot.UserId)).toBe("NoodleSniper")
	end)

	it("publishes the held weapon's fire rate and reload time with cards, for client pacing", function()
		local t = freshTime()
		local player = carded("Spammer", Vector3.zero, t, { Cards.get("SpamClicker") })
		local starter = WeaponStats.get(player.UserId, "StarterPistol")
		assert(starter, "expected starter stats")
		expect(starter.FireRate > STARTER.FireRate).toBe(true)
		expect(player:GetAttribute("FireRate")).toBe(starter.FireRate)
		expect(player:GetAttribute("ReloadTime")).toBe(starter.ReloadTime)
		grant(player, "NoodleSniper", t, { Cards.get("SpamClicker") })
		local sniper = WeaponStats.get(player.UserId, "NoodleSniper")
		assert(sniper, "expected Sniper stats")
		expect(player:GetAttribute("FireRate")).toBe(sniper.FireRate)
	end)

	it("holds every weapon while the Practice Range has them all held, and tells clients", function()
		local t = freshTime()
		local player = combatant("Ranger", Vector3.zero, t)
		CombatService.setAllHeld(true)
		expect(workspace:GetAttribute("AllWeaponsHeld")).toBe(true)
		expect((pick(player, "NoodleSniper", t))).toBe(true)
		expect((pick(player, "ChickenBlaster", t + 1))).toBe(true)
		CombatService.setAllHeld(false)
		expect(workspace:GetAttribute("AllWeaponsHeld")).toBe(false)
		expect(player:GetAttribute("Weapon")).toBe("StarterPistol")
	end)

	-- #162, #177, HANDOFF §7: MENU mid-match drops the cards (a leave, #135) but keeps the weapon a weapon card gave
	-- (hatimthegoat-ui, 2026-12-21: "Keep weapon card"), for the rest of that match. A new match or leaving the server
	-- drops it.
	local function menuThenPlay(player: any, t: number)
		CombatService.forget(player, true) -- MENU
		local model = rig("BackFromMenu", Vector3.zero) -- PLAY
		player.Character = model
		CombatService.track(player.UserId, model, player, t)
	end

	it("keeps the card weapon through MENU then PLAY and drops the cards (#162, #177)", function()
		local t = freshTime()
		local player = combatant("Keeper", Vector3.zero, t)
		local spam = Cards.get("SpamClicker")
		assert(spam, "expected Spam Clicker")
		grant(player, "NoodleSniper", t, { spam })
		menuThenPlay(player, t + 60)
		expect(WeaponStats.equipped(player.UserId)).toBe("NoodleSniper")
		expect(player:GetAttribute("Weapon")).toBe("NoodleSniper")
		expect(player:GetAttribute("CardWeapon")).toBe("NoodleSniper")
		expect(WeaponStats.get(player.UserId, "NoodleSniper")).toBe(SNIPER) -- no cards left
		expect((pick(player, "StarterPistol", t + 61))).toBe(true)
		expect((pick(player, "NoodleSniper", t + 62))).toBe(true) -- still held
		CombatService.forget(player)
	end)

	it("drops the kept card weapon when a new match starts, even with no cards left", function()
		local t = freshTime()
		local player = combatant("NextMatch", Vector3.zero, t)
		grant(player, "ChickenBlaster", t)
		menuThenPlay(player, t + 60)
		CombatService.newMatch(t + 61)
		expect(WeaponStats.cardWeapon(player.UserId)).toBe(nil)
		expect(player:GetAttribute("Weapon")).toBe("StarterPistol")
		expect(player:GetAttribute("CardWeapon")).toBe("")
		expect((pick(player, "ChickenBlaster", t + 62))).toBe(false)
		CombatService.forget(player)
	end)

	it("lets a newly drafted weapon card override the kept one and equips it", function()
		local t = freshTime()
		local player = combatant("Redraft", Vector3.zero, t)
		grant(player, "NoodleSniper", t)
		menuThenPlay(player, t + 60)
		expect(player:GetAttribute("CardWeapon")).toBe("NoodleSniper")
		grant(player, "ChickenBlaster", t + 61) -- the next draft closes with the other weapon card
		expect(WeaponStats.cardWeapon(player.UserId)).toBe("ChickenBlaster")
		expect(WeaponStats.equipped(player.UserId)).toBe("ChickenBlaster")
		expect(player:GetAttribute("Weapon")).toBe("ChickenBlaster")
		expect(player:GetAttribute("CardWeapon")).toBe("ChickenBlaster")
		expect(player:GetAttribute("Ammo")).toBe(BLASTER.MagSize)
		expect((pick(player, "NoodleSniper", t + 62))).toBe(false) -- slot 2 holds one weapon
		CombatService.forget(player)
	end)

	it("drops the kept card weapon when the player leaves the server", function()
		local t = freshTime()
		local player = combatant("Leaver", Vector3.zero, t)
		grant(player, "NoodleSniper", t)
		CombatService.forget(player, true) -- MENU
		expect(WeaponStats.cardWeapon(player.UserId)).toBe("NoodleSniper")
		CombatService.forget(player) -- leaves
		expect(WeaponStats.cardWeapon(player.UserId)).toBe(nil)
		expect(WeaponStats.equipped(player.UserId)).toBe("StarterPistol")
	end)

	it("republishes pacing stats and trims magazines when cards change mid-life (#16)", function()
		local t = freshTime()
		local player = combatant("Carded", Vector3.zero, t)
		expect(player:GetAttribute("FireRate")).toBe(STARTER.FireRate)
		local half = upgrade("HalfMag", { { kind = "stat", stat = "MagSize", mul = 0.5 } })
		CombatService.setBuild(player.UserId, CardBuild.new({ Cards.get("SpamClicker"), half } :: any))
		local stats = WeaponStats.get(player.UserId, "StarterPistol")
		assert(stats, "expected stats")
		expect(player:GetAttribute("FireRate")).toBe(stats.FireRate)
		expect(player:GetAttribute("MagSize")).toBe(math.floor(stats.MagSize))
		expect(player:GetAttribute("Ammo")).toBe(math.floor(stats.MagSize))
	end)

	it("keeps a running reload's end time when cards change mid-reload, then refills to the new size (#16)", function()
		local t = freshTime()
		local player = combatant("Reloader", Vector3.zero, t)
		local now = t
		for id = 1, STARTER.MagSize do
			now += STARTER_INTERVAL
			CombatService.sample(now)
			local ok = CombatService.request(player, fire(id, Vector3.zero, Vector3.new(0, 0, -1), now), now)
			expect(`shot {id} ok={ok}`).toBe(`shot {id} ok=true`)
		end
		local reloadEnd = player:GetAttribute("ReloadEndsAt")
		expect(reloadEnd).toBe(now + STARTER.ReloadTime)

		local half = upgrade("HalfMag", { { kind = "stat", stat = "MagSize", mul = 0.5 } })
		CombatService.setBuild(player.UserId, CardBuild.new({ half } :: any), now + 0.5)
		expect(player:GetAttribute("Ammo")).toBe(0)
		expect(player:GetAttribute("MagSize")).toBe(STARTER.MagSize / 2)
		expect(player:GetAttribute("ReloadEndsAt")).toBe(reloadEnd)

		CombatService.step(reloadEnd)
		expect(player:GetAttribute("Ammo")).toBe(STARTER.MagSize / 2)
		expect(player:GetAttribute("ReloadEndsAt")).toBe(0)
	end)

	it("makes the last noodle in the magazine do 2x, and marks that shot boosted", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		humanoidOf(target).MaxHealth = 1000
		humanoidOf(target).Health = 1000
		grant(shooter, "NoodleSniper", t)

		local now = t + WeaponConfig.SwapSeconds
		for id = 1, SNIPER.MagSize do
			now += SNIPER_INTERVAL
			CombatService.sample(now)
			local before = healthOf(target)
			local result = resolve(shooter, fire(id, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), now), now)
			local last = id == SNIPER.MagSize
			local expected = if last then SNIPER.Damage * SNIPER.lastShotMultiplier else SNIPER.Damage
			expect(`shot {id} took {before - healthOf(target)}`).toBe(`shot {id} took {expected}`)
			expect(`shot {id} boosted={result.boosted}`).toBe(`shot {id} boosted={last}`)
		end
	end)

	it("ignores a pick of the weapon already held (no swap delay)", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		expect((pick(shooter, "StarterPistol", t))).toBe(true)
		local ok = CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		expect(ok).toBe(true)
	end)

	it("rejects a weapon the config doesn't have, and drops a flood of picks", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, reason = pick(shooter, "GoldenBazooka", t)
		expect(reason).toBe("BadWeapon")
		local limited = 0
		for _ = 1, 20 do
			local _, r = pick(shooter, "NoodleSniper", t)
			if r == "RateLimited" then
				limited += 1
			end
		end
		expect(limited > 0).toBe(true)
	end)
end)

describe("CombatService and the match summary's counts (#25)", function()
	-- Puts these stand-ins in a running round, and reads one's line.
	local function play(...: any)
		local list = {}
		for _, player in { ... } :: { any } do
			table.insert(list, { id = player.UserId, name = "Stand-in", isBot = true })
		end
		MatchStats.matchStarted()
		MatchStats.roundStarted(list)
		for _, entrant in list do
			MatchStats.spawned(entrant.id)
		end
	end
	local function lineOf(player: any)
		for _, line in MatchStats.lines({}, {}) do
			if line.id == player.UserId then
				return line
			end
		end
		error("no line")
	end

	it("counts accepted shots, the hits that land and the knockout, for shooter and victim", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local victim, target = combatant("Target", Vector3.new(0, 0, -30), t)
		play(shooter, victim)
		humanoidOf(target).Health = STARTER.Damage

		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t) -- refused: same id
		local later = t + 1 + STARTER_INTERVAL
		CombatService.sample(later)
		CombatService.request(shooter, fire(2, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), later), later) -- a miss

		expect(lineOf(shooter).shots).toBe(2)
		expect(lineOf(shooter).hits).toBe(1)
		expect(lineOf(shooter).knockouts).toBe(1)
		expect(lineOf(victim).knockedOut).toBe(1)
		expect(lineOf(victim).selfOuts).toBe(0)
	end)

	it("counts no hit for a shot that didn't count (fired before anyone's new body is in the round)", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local victim, target = combatant("Target", Vector3.new(0, 0, -30), t)
		local before = healthOf(target)
		play(shooter, victim)
		MatchStats.roundStarted({}) -- the next round: nobody's new body is in yet
		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		MatchStats.spawned(shooter.UserId)
		MatchStats.spawned(victim.UserId)
		expect(healthOf(target) < before).toBe(true) -- it did land
		expect(lineOf(shooter).shots).toBe(0)
		expect(lineOf(shooter).hits).toBe(0)
	end)

	it("counts accepted dodges only, and no hit for a shot a dodge took", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local victim = combatant("Target", Vector3.new(0, 0, -30), t)
		play(shooter, victim)
		CombatService.dodge(victim, { direction = Vector3.new(1, 0, 0) }, t)
		CombatService.dodge(victim, {}, t + 0.01) -- refused: bad payload
		local shot = resolve(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t + 0.05), t + 0.05)
		expect(shot.kind).toBe("Dodged")
		expect(lineOf(victim).dodges).toBe(1)
		expect(lineOf(shooter).hits).toBe(0)
	end)

	it("credits a map hazard's knockout but counts no shot or hit for it (#84)", function()
		local t = freshTime()
		local stepper = combatant("Stepper", Vector3.zero, t)
		local victim, target = combatant("Target", Vector3.new(0, 0, -30), t)
		play(stepper, victim)
		CombatService.hazardHits("FoodLauncher", healthOf(target), BASE, t + 1, {
			{ victim = victim.UserId, attacker = stepper.UserId },
		})
		expect(lineOf(stepper).knockouts).toBe(1)
		expect(lineOf(stepper).hits).toBe(0)
		expect(lineOf(victim).knockedOut).toBe(1)
	end)
end)

-- #314: what someone does in a row, counted by the server and sent with the hit or the knockout. The rules by themselves:
-- tests/unit/server/Combat/Streaks.spec.luau.
describe("CombatService: streaks (#314)", function()
	local AHEAD, RIGHT = Vector3.new(0, 0, -1), Vector3.new(1, 0, 0)
	local AWAY = Vector3.new(-1, 0, 0) -- nobody stands there
	local lastId = 0

	-- Starts a round with these stand-ins, their bodies in.
	local function round(...: any)
		local list = {}
		for _, player in { ... } :: { any } do
			table.insert(list, { id = player.UserId, name = "Stand-in", isBot = true })
		end
		MatchStats.roundStarted(list)
		for _, entrant in list do
			MatchStats.spawned(entrant.id)
		end
	end

	local function shoot(shooter: any, way: Vector3, now: number): CombatService.ShotResult
		lastId += 1
		CombatService.sample(now)
		local root = shooter.Character.PrimaryPart :: BasePart
		local from = root.Position - BASE + way * 2
		return resolve(shooter, fire(lastId, from, way, now), now)
	end

	-- Shoots, and returns the hits and headshots in a row that everyone was told: "-" for a shot nobody was hit by.
	local function told(shooter: any, way: Vector3, now: number): string
		local before = #landed
		shoot(shooter, way, now)
		if #landed == before then
			return "-"
		end
		return `{landed[#landed].hitStreak} {landed[#landed].headshotStreak}`
	end

	-- Takes `victim` down to 1 health, knocks them out and returns the streak everyone was told.
	local function knockOut(shooter: any, victim: any, way: Vector3, now: number): number?
		humanoidOf(victim.Character).Health = 1
		expect(shoot(shooter, way, now).knockout).toBe(true)
		return outs[#outs].streak
	end

	-- `player` gets a new body where the old one stood.
	local function respawn(player: any, now: number)
		local old: Model = player.Character
		local offset = (old.PrimaryPart :: BasePart).Position - BASE
		old:Destroy()
		local model = rig("Body", offset)
		player.Character = model
		CombatService.track(player.UserId, model, player, now)
		settle(now)
	end

	local function tough(model: Model)
		humanoidOf(model).MaxHealth = 1e6
		humanoidOf(model).Health = 1e6
	end

	it("sends hits in a row from the 2nd, and starts over after a shot into the air or into a wall", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local victim, target = combatant("Target", AHEAD * 30, t)
		tough(target)
		round(shooter, victim)
		expect(told(shooter, AHEAD, t)).toBe("nil nil")
		expect(told(shooter, AHEAD, t + 1)).toBe("2 nil")
		expect(told(shooter, AHEAD, t + 2)).toBe("3 nil")
		expect(told(shooter, AWAY, t + 3)).toBe("-")
		expect(told(shooter, AHEAD, t + 4)).toBe("nil nil")
		expect(told(shooter, AHEAD, t + 5)).toBe("2 nil")
		block(AWAY * 10, Vector3.new(1, 20, 20))
		expect(shoot(shooter, AWAY, t + 6).kind).toBe("Wall")
		expect(told(shooter, AHEAD, t + 7)).toBe("nil nil")
	end)

	it("starts over 4 s after the last hit", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local victim, target = combatant("Target", AHEAD * 30, t)
		tough(target)
		round(shooter, victim)
		expect(told(shooter, AHEAD, t)).toBe("nil nil")
		expect(told(shooter, AHEAD, t + 4)).toBe("2 nil")
		expect(told(shooter, AHEAD, t + 8.1)).toBe("nil nil")
	end)

	it("neither adds nor ends anything for a shot a dodge or spawn protection cancels", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local victim, target = combatant("Target", AHEAD * 30, t)
		tough(target)
		round(shooter, victim)
		expect(told(shooter, AHEAD, t)).toBe("nil nil")
		expect(told(shooter, AHEAD, t + 1)).toBe("2 nil")
		expect((dodge(victim, t + 2))).toBe(true)
		expect(told(shooter, AHEAD, t + 2.05)).toBe("-")
		expect(told(shooter, AHEAD, t + 3.5)).toBe("3 nil")
		local bubble = Instance.new("ForceField")
		bubble.Parent = target
		expect(told(shooter, AHEAD, t + 4)).toBe("-")
		bubble:Destroy()
		expect(told(shooter, AHEAD, t + 4.5)).toBe("4 nil")
	end)

	it("counts a hit the shield takes whole", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local victim, target = carded("Target", AHEAD * 30, t, { WRAP })
		round(shooter, victim)
		expect(told(shooter, AHEAD, t)).toBe("nil nil")
		expect(told(shooter, AHEAD, t + 1)).toBe("2 nil")
		expect(healthOf(target)).toBe(100)
	end)

	it("sends headshots in a row from the 2nd, and starts over after any other shot", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local headed, head = headedCombatant("Head", AHEAD * 30, t)
		-- standing higher, so a level shot meets the chest
		local bodied, body = headedCombatant("Body", RIGHT * 30 + Vector3.new(0, CombatConfig.HeadOffset, 0), t)
		tough(head)
		tough(body)
		round(shooter, headed, bodied)
		expect(told(shooter, AHEAD, t)).toBe("nil nil")
		expect(told(shooter, AHEAD, t + 1)).toBe("2 2")
		expect(told(shooter, RIGHT, t + 2)).toBe("3 nil")
		expect(told(shooter, AHEAD, t + 3)).toBe("4 nil")
		expect(told(shooter, AHEAD, t + 4)).toBe("5 2")
		expect(told(shooter, AWAY, t + 5)).toBe("-")
		expect(told(shooter, AHEAD, t + 6)).toBe("nil nil")
	end)

	it("keeps knockouts in a row over a won round, sends 3 as 3, and counts the ones that pay", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local a = combatant("A", AHEAD * 30, t)
		local b = combatant("B", RIGHT * 30, t)
		DataRuntime.matchStarted({})
		local activity = MatchActivity.new()
		local analytics = { shotAccepted = function(_self, _player) end, knockout = function(_self, _player) end }
		DataRuntime.use({} :: any, analytics :: any, activity)
		round(shooter, a, b)
		expect(knockOut(shooter, a, AHEAD, t)).toBe(nil)
		expect(shoot(shooter, AWAY, t + 1).kind).toBe("Expired") -- a miss ends hits in a row, not this
		expect(knockOut(shooter, b, RIGHT, t + 2)).toBe(2)
		MatchStats.roundFinished()

		local later = t + 30
		CombatService.newMatch(later) -- the hands take back card weapons with this after every round (#105)
		for _, player in { shooter, a, b } do
			respawn(player, later)
		end
		round(shooter, a, b)
		expect(knockOut(shooter, a, AHEAD, later + 1)).toBe(3)
		expect(activity:get(shooter).streakKnockouts).toBe(2)
		expect(activity:get(a).streakKnockouts).toBe(0)
	end)

	it("ends every streak when they are knocked out, by a gun, a map piece or the storm", function()
		local causes: { [string]: (shooter: any, other: any, now: number) -> () } = {
			gun = function(shooter: any, other: any, now: number)
				humanoidOf(shooter.Character).Health = 1
				expect(shoot(other, -AHEAD, now).knockout).toBe(true)
			end,
			launcher = function(shooter: any, other: any, now: number)
				CombatService.hazardHits("FoodLauncher", 500, BASE, now, {
					{ victim = shooter.UserId, attacker = other.UserId },
				})
			end,
			storm = function(shooter: any, _other: any, now: number)
				humanoidOf(shooter.Character).Health = 0
				CombatService.sample(now) -- Died never fires in these runs
			end,
		}
		for cause, down in causes do
			local t = freshTime()
			local shooter = combatant("Shooter", Vector3.zero, t)
			local other = combatant("Other", AHEAD * 30, t)
			local dummy = combatant("Dummy", RIGHT * 30, t)
			round(shooter, other, dummy)
			knockOut(shooter, dummy, RIGHT, t)
			respawn(dummy, t + 0.5)
			expect(`{cause} {knockOut(shooter, dummy, RIGHT, t + 1)}`).toBe(`{cause} 2`)
			down(shooter, other, t + 2)
			for _, player in { shooter, other, dummy } do
				respawn(player, t + 3)
			end
			expect(`{cause} {told(shooter, AHEAD, t + 3.5)}`).toBe(`{cause} nil nil`)
			expect(`{cause} {knockOut(shooter, dummy, RIGHT, t + 4)}`).toBe(`{cause} nil`)
			for _, player in { shooter, other, dummy } do
				CombatService.forget(player)
				player.Character:Destroy()
			end
		end
	end)

	-- A round starts while last round's bodies still stand: skins load one player at a time (#136).
	local function roundBeforeBodies(inAlready: any, waiting: any)
		MatchStats.roundStarted({
			{ id = inAlready.UserId, name = "In", isBot = true },
			{ id = waiting.UserId, name = "Waiting", isBot = true },
		})
		MatchStats.spawned(inAlready.UserId)
	end

	it("doesn't end a streak when last round's body is knocked out before the new one is in", function()
		local t = freshTime()
		local winner = combatant("Winner", Vector3.zero, t)
		local early = combatant("Early", AHEAD * 30, t)
		local dummy = combatant("Dummy", RIGHT * 30, t)
		round(winner, early, dummy)
		knockOut(winner, dummy, RIGHT, t)
		respawn(dummy, t + 0.5)
		expect(knockOut(winner, dummy, RIGHT, t + 1)).toBe(2)

		roundBeforeBodies(early, winner)
		humanoidOf(winner.Character).Health = 1
		expect(shoot(early, -AHEAD, t + 2).knockout).toBe(true)
		respawn(winner, t + 3)
		respawn(dummy, t + 3)
		MatchStats.spawned(winner.UserId)
		MatchStats.spawned(dummy.UserId)
		expect(knockOut(winner, dummy, RIGHT, t + 4)).toBe(3)
	end)

	it("doesn't add a hit or a knockout on last round's body", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local late, body = combatant("Late", AHEAD * 30, t)
		round(shooter, late)
		tough(body)
		expect(told(shooter, AHEAD, t)).toBe("nil nil")

		roundBeforeBodies(shooter, late)
		expect(told(shooter, AHEAD, t + 1)).toBe("nil nil")
		expect(knockOut(shooter, late, AHEAD, t + 2)).toBe(nil)
		respawn(late, t + 2.5)
		MatchStats.spawned(late.UserId)
		expect(knockOut(shooter, late, AHEAD, t + 3)).toBe(nil)
		respawn(late, t + 3.5)
		expect(knockOut(shooter, late, AHEAD, t + 4)).toBe(2)
	end)

	it("doesn't add a map piece's knockout, and doesn't end the streak for it", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local a = combatant("A", AHEAD * 30, t)
		local b = combatant("B", RIGHT * 30, t)
		round(shooter, a, b)
		expect(knockOut(shooter, a, AHEAD, t)).toBe(nil)
		CombatService.hazardHits("FoodLauncher", 500, BASE, t + 1, {
			{ victim = b.UserId, attacker = shooter.UserId },
		})
		expect(#outs).toBe(2)
		expect(outs[2].streak).toBe(nil)
		respawn(a, t + 2)
		expect(knockOut(shooter, a, AHEAD, t + 3)).toBe(2)
	end)

	it("starts over with a new match, and for someone who left", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local a = combatant("A", AHEAD * 30, t)
		round(shooter, a)
		knockOut(shooter, a, AHEAD, t)
		respawn(a, t + 1)
		DataRuntime.matchStarted({})
		expect(knockOut(shooter, a, AHEAD, t + 2)).toBe(nil)
		respawn(a, t + 3)
		expect(knockOut(shooter, a, AHEAD, t + 4)).toBe(2)

		CombatService.forget(shooter, true) -- MENU, and back in
		respawn(shooter, t + 5)
		respawn(a, t + 5)
		expect(knockOut(shooter, a, AHEAD, t + 6)).toBe(nil)
	end)

	it("counts nothing outside a round", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local a = combatant("A", AHEAD * 30, t)
		for id = 0, 2 do
			expect(knockOut(shooter, a, AHEAD, t + id)).toBe(nil)
			expect(landed[#landed].hitStreak).toBe(nil)
			respawn(a, t + id + 0.5)
		end
		round(shooter, a)
		expect(told(shooter, AHEAD, t + 3)).toBe("nil nil")
	end)

	it("takes nothing about streaks from a client, and a refused shot changes none", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local victim, target = combatant("Target", AHEAD * 30, t)
		tough(target)
		round(shooter, victim)
		lastId += 1
		local claim = fire(lastId, AHEAD * 2, AHEAD, t)
		claim.hitStreak, claim.headshotStreak, claim.streak = 50, 50, 50
		expect((CombatService.request(shooter, claim, t))).toBe(false)
		expect(told(shooter, AHEAD, t)).toBe("nil nil")
		lastId += 1
		local early = t + STARTER_INTERVAL / 4
		expect((CombatService.request(shooter, fire(lastId, AWAY * 2, AWAY, early), early))).toBe(false)
		expect(told(shooter, AHEAD, t + 1)).toBe("2 nil")
	end)
end)

describe("CombatService: dodge charges and i-frames (#12)", function()
	it("spends a charge per dodge, publishes the charges, and refuses one with none left", function()
		local t = freshTime()
		local player = combatant("Dodger", Vector3.zero, t)
		expect(player:GetAttribute("DodgeCharges")).toBe(DODGE.MaxCharges)
		expect((dodge(player, t))).toBe(true)
		expect(player:GetAttribute("DodgeCharges")).toBe(DODGE.MaxCharges - 1)
		expect(player:GetAttribute("DodgeRechargeAt")).toBe(t + DODGE.RechargeSeconds)
		expect((dodge(player, t + DODGE.GapSeconds))).toBe(true)
		local _, reason = dodge(player, t + 2 * DODGE.GapSeconds)
		expect(reason).toBe("NoCharges")
	end)

	it("gives a charge back after the recharge time and tells the HUD", function()
		local t = freshTime()
		local player = combatant("Dodger", Vector3.zero, t)
		dodge(player, t)
		CombatService.step(t + DODGE.RechargeSeconds)
		expect(player:GetAttribute("DodgeCharges")).toBe(DODGE.MaxCharges)
		expect(player:GetAttribute("DodgeRechargeAt")).toBe(0)
	end)

	it("does nothing to a target hit inside its i-frames: no damage, no hit, no #21 damage", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local victim, target = combatant("Target", Vector3.new(0, 0, -30), t)
		expect((dodge(victim, t))).toBe(true)
		local now = t + DODGE.IFrameSeconds / 2
		local result = resolve(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), now), now)
		expect(result.kind).toBe("Dodged")
		expect(healthOf(target)).toBe(100)
		local summary = CombatService.statsFor(shooter.UserId)
		assert(summary, "expected stats")
		expect(summary.hits).toBe(0)
	end)

	it("lands a hit that arrives after the i-frames end", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local victim, target = combatant("Target", Vector3.new(0, 0, -30), t)
		dodge(victim, t)
		local later = t + DODGE.IFrameSeconds + 0.01 -- the last moment itself is still safe (DodgeRules)
		CombatService.sample(later)
		local result = resolve(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), later), later)
		expect(result.kind).toBe("Target")
		expect(healthOf(target)).toBe(100 - STARTER.Damage)
	end)

	-- #309: the 0.3 s of safety is checked when the shot reaches the server, not at its backdated fire time.
	it("never lets an older shot from a laggy shooter beat a dodge the server already accepted", function()
		for _, distance in { 10, 30, 120 } do
			local t = freshTime()
			local shooter = combatant("Shooter", Vector3.zero, t, 0.3)
			local victim, target = combatant("Target", Vector3.new(0, 0, -distance), t)
			local now = t + 1
			settle(now)
			expect((dodge(victim, now))).toBe(true)
			-- Fired 0.15 s before the dodge, received 0.01 s after it.
			local shot = fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), now - 0.15)
			local result = resolve(shooter, shot, now + 0.01)
			expect(`{distance}: {result.kind} {healthOf(target)}`).toBe(`{distance}: Dodged 100`)
			CombatService.untrack(victim.UserId)
		end
	end)

	it("doesn't undo a hit when the dodge comes after it", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local victim, target = combatant("Target", Vector3.new(0, 0, -30), t)
		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		expect((dodge(victim, t + 0.01))).toBe(true)
		CombatService.step(t + 0.05)
		expect(healthOf(target)).toBe(100 - STARTER.Damage)
		expect(victim:GetAttribute("DodgeCharges")).toBe(DODGE.MaxCharges - 1)
	end)

	it("doesn't let a knocked-out player dodge, and refuses a bad payload", function()
		local t = freshTime()
		local player, model = combatant("Dodger", Vector3.zero, t)
		local _, bad = CombatService.dodge(player, { direction = Vector3.yAxis }, t)
		expect(bad).toBe("BadDirection")
		humanoidOf(model).Health = 0
		local _, reason = dodge(player, t)
		expect(reason).toBe("NotAlive")
	end)

	it("drops a flood of dodge requests past their own limit", function()
		local t = freshTime()
		local player = combatant("Dodger", Vector3.zero, t)
		local limited = 0
		for _ = 1, 20 do
			local _, r = dodge(player, t)
			if r == "RateLimited" then
				limited += 1
			end
		end
		expect(limited > 0).toBe(true)
	end)

	it("logs an accepted dodge with no movement after it, as evidence only", function()
		local t = freshTime()
		local still = combatant("Still", Vector3.zero, t)
		local mover, moverModel = combatant("Mover", Vector3.new(20, 0, 0), t)
		expect((dodge(still, t))).toBe(true)
		expect((dodge(mover, t))).toBe(true)
		moveTo(moverModel, Vector3.new(32, 0, 0), t + DODGE.IFrameSeconds)
		CombatService.step(t + DODGE.IFrameSeconds + 0.05)
		local stillStats = CombatService.statsFor(still.UserId)
		local moverStats = CombatService.statsFor(mover.UserId)
		assert(stillStats and moverStats, "expected stats")
		expect(stillStats.dodges).toBe(1)
		expect(stillStats.stillDodges).toBe(1)
		expect(moverStats.dodges).toBe(1)
		expect(moverStats.stillDodges).toBe(0)
		expect(healthOf(moverModel)).toBe(100) -- nothing is done to either
	end)

	it("refills dodge charges on a new character", function()
		local t = freshTime()
		local player = combatant("Dodger", Vector3.zero, t)
		dodge(player, t)
		local respawned = rig("Dodger2", Vector3.new(0, 0, 10))
		player.Character = respawned
		CombatService.track(player.UserId, respawned)
		expect(player:GetAttribute("DodgeCharges")).toBe(DODGE.MaxCharges)
	end)
end)

describe("CombatService: what every client is told about a shot (#309)", function()
	it("sends where a shot at a player ended, before the hit", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		combatant("Target", Vector3.new(0, 0, -30), t)
		local result = resolve(shooter, fire(7, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		expect(sent).toEqual({ "ShotFired", "HitLanded" })
		expect(fired[1]).toEqual({
			shotId = 7,
			attacker = shooter.UserId,
			weaponId = "StarterPistol",
			origin = BASE + Vector3.new(0, CombatConfig.ChestHeight, -CombatConfig.MuzzleForward),
			direction = Vector3.new(0, 0, -1),
			endPosition = result.position,
			hit = "Player",
			startedAt = t,
		})
		expect(landed[1].position).toBe(result.position)
	end)

	it("sends the wall's side when a shot ends on one", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		wall(Vector3.new(0, 0, -15)) -- its face is at z -14.5
		resolve(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		expect(fired[1].hit).toBe("Wall")
		expect((fired[1].normal :: Vector3 - Vector3.zAxis).Magnitude < 1e-3).toBe(true)
		-- the middle of the shot, its own radius off the face
		local face = BASE + Vector3.new(0, CombatConfig.ChestHeight, -14.5 + STARTER.projectileRadius)
		expect((fired[1].endPosition - face).Magnitude < 0.1).toBe(true)
		expect(#landed).toBe(0)
	end)

	-- What clients are told about a shot at a wall with this name and transparency, which has to stop it either way. Its
	-- face is `studs` in front of the shooter's middle.
	local function stopAt(name: string, transparency: number, studs: number): string
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, behind = combatant("Behind", Vector3.new(0, 0, -30), t)
		local part = wall(Vector3.new(0, 0, -studs - 0.5))
		part.Name, part.Transparency = name, transparency
		local muzzle = Vector3.new(0, 0, -math.min(studs - 0.05, 2))
		local result = resolve(shooter, fire(1, muzzle, Vector3.new(0, 0, -1), t), t)
		local shot = fired[1]
		expect(result.kind).toBe("Wall")
		expect(healthOf(behind)).toBe(100)
		expect((shot.endPosition - shot.origin).Magnitude < studs).toBe(true)
		return `{shot.hit}, normal {shot.normal ~= nil}`
	end

	it("sends a shot stopped by a map's unseen barrier without a wall, so nobody draws a puff in mid-air", function()
		expect(stopAt("Barrier_S", 1, 14.5)).toBe("None, normal false")
	end)

	it("does so too for a barrier nearer than the shot is wide, which only its middle ray meets", function()
		expect(STARTER.projectileRadius).toBeGreaterThan(0.2)
		expect(stopAt("Barrier_S", 1, 0.2)).toBe("None, normal false")
	end)

	it("keeps the wall for an invisible box under a visible model, like the cafeteria's shell walls", function()
		expect(stopAt("Wall_East", 1, 14.5)).toBe("Wall, normal true")
	end)

	it("sends the weapon's full range for a shot that meets nothing", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		resolve(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		expect(fired[1].hit).toBe("None")
		expect(fired[1].normal).toBe(nil)
		expect((fired[1].endPosition - fired[1].origin).Magnitude).toBeCloseTo(STARTER.maxRange, 2)
	end)

	it("stops the drawn shot on a player who dodged it or has spawn protection, and shows no hit", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local dodger = combatant("Dodger", Vector3.new(0, 0, -30), t)
		local _, guarded = combatant("Guarded", Vector3.new(30, 0, 0), t)
		Instance.new("ForceField").Parent = guarded
		expect((dodge(dodger, t))).toBe(true)
		resolve(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		local now = t + 1
		CombatService.sample(now)
		resolve(shooter, fire(2, Vector3.new(2, 0, 0), Vector3.new(1, 0, 0), now), now)
		expect(`{fired[1].hit} {fired[2].hit}`).toBe("Player Player")
		expect(#landed).toBe(0)
	end)

	it("marks the last noodle boosted", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		grant(shooter, "NoodleSniper", t)
		local now = t + WeaponConfig.SwapSeconds
		for id = 1, SNIPER.MagSize do
			now += SNIPER_INTERVAL
			CombatService.sample(now)
			resolve(shooter, fire(id, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), now), now)
			local last = if id == SNIPER.MagSize then true else nil
			expect(`{id} {fired[id].boosted}`).toBe(`{id} {last}`)
		end
	end)
end)

-- #206, Bouncy Bullets: with a bounce card in the build a shot turns off walls (ProjectileSim.trace has the maths).
describe("CombatService: shots that turn off walls (#206)", function()
	local BOUNCY = upgrade("Bouncy", { { kind = "bounce", wallBounces = 1 } })
	local AHEAD = Vector3.new(0, 0, -1)
	local MUZZLE = AHEAD * CombatConfig.MuzzleForward
	local CHEST = Vector3.new(0, CombatConfig.ChestHeight, 0)

	local function near(a: Vector3, b: Vector3): boolean
		return (a - b).Magnitude < 0.01
	end

	-- Fires straight ahead (-Z) with `copies` of the card, and returns what the shot met.
	local function shoot(copies: number, t: number): (CombatService.ShotResult, any)
		local shooter = carded("Shooter", Vector3.zero, t, table.create(copies, BOUNCY))
		return resolve(shooter, fire(1, MUZZLE, AHEAD, t), t), shooter
	end

	it("comes back past the shooter into the player behind them", function()
		local t = freshTime()
		wall(Vector3.new(0, 0, -15)) -- its face is at z -14.5
		local target, model = combatant("Target", Vector3.new(0, 0, 20), t)
		local result = shoot(1, t)
		expect(result.targetId).toBe(target.UserId)
		expect(healthOf(model)).toBe(100 - STARTER.Damage)
		expect(near(landed[1].from :: Vector3, BASE + CHEST)).toBe(true) -- the shooter's side, not the wall's
	end)

	it("tells every client where the shot turned", function()
		local t = freshTime()
		wall(Vector3.new(0, 0, -15))
		combatant("Target", Vector3.new(0, 0, 20), t)
		local result = shoot(1, t)
		local bounces = fired[1].bounces or {}
		assert(#bounces == 1, `expected 1 bounce, got {#bounces}`)
		local face = BASE + CHEST + AHEAD * 14.5
		expect(near(bounces[1].mark, face)).toBe(true)
		expect(near(bounces[1].normal, -AHEAD)).toBe(true)
		expect(near(bounces[1].direction, -AHEAD)).toBe(true)
		expect(near(bounces[1].position, face - AHEAD * (STARTER.projectileRadius + 0.05))).toBe(true)
		expect(fired[1].direction).toEqual(AHEAD) -- as it left the muzzle
		expect(fired[1].hit).toBe("Player")
		expect(fired[1].endPosition).toBe(result.position)
	end)

	it("turns once with one copy and twice with two, and a 3rd adds nothing", function()
		wall(Vector3.new(0, 0, -15))
		wall(Vector3.new(0, 0, 15))
		local now = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, now)
		for copies, turns in { 1, 2, 2 } do
			now += 1
			CombatService.sample(now)
			CombatService.setBuild(shooter.UserId, CardBuild.new(table.create(copies, BOUNCY)), now)
			expect(resolve(shooter, fire(copies, MUZZLE, AHEAD, now), now).kind).toBe("Wall")
			expect(`{copies}: {#(fired[copies].bounces or {})}`).toBe(`{copies}: {turns}`)
		end
	end)

	it("stops at the wall without the card, and again once the card is gone", function()
		local t = freshTime()
		wall(Vector3.new(0, 0, -15))
		local result, shooter = shoot(1, t)
		expect(result.kind).toBe("Expired")
		CombatService.setBuild(shooter.UserId, CardBuild.new({}), t)
		local now = t + 1
		CombatService.sample(now)
		expect(resolve(shooter, fire(2, MUZZLE, AHEAD, now), now).kind).toBe("Wall")
		expect(fired[2].bounces).toBe(nil)
	end)

	-- 0.3 studs is less than the shot's radius: its sphere cast skips the wall, and only the ray down its middle meets it.
	for _, studs in { 1, 0.3 } do
		it(`turns at once off a wall {studs} studs in front of the shooter's chest`, function()
			local t = freshTime()
			wall(Vector3.new(0, 0, -studs - 0.5))
			local target = combatant("Target", Vector3.new(0, 0, 20), t)
			expect(shoot(1, t).targetId).toBe(target.UserId)
		end)
	end

	it("ends at a map's unseen barrier instead of turning in mid-air", function()
		local t = freshTime()
		local barrier = wall(Vector3.new(0, 0, -15))
		barrier.Name = "Barrier_N"
		barrier.Transparency = 1
		combatant("Target", Vector3.new(0, 0, 20), t)
		expect(shoot(1, t).kind).toBe("Wall")
		expect(fired[1].hit).toBe("None")
		expect(fired[1].bounces).toBe(nil)
	end)

	it("does the damage of where it lands, not of how far it flew", function()
		local t = freshTime()
		wall(Vector3.new(0, 0, -60)) -- there and back is over 120 studs, where the pistol does 40%
		local _, model = combatant("Target", Vector3.new(0, 0, 8), t)
		expect(shoot(1, t).kind).toBe("Target")
		expect(healthOf(model)).toBe(100 - STARTER.Damage)
	end)
end)

-- #309: a shot starts at the server's copy of the shooter, which trails their screen. Fired just as they step out, it can
-- still hit the cover they left. The log counts those shots for a person to read; the hit never looks at the count.
describe("CombatService: the count of shots fired leaving cover (#309)", function()
	local AIM = Vector3.new(3, 1.5, -30)
	local OUT = Vector3.new(3.5, 1.5, -2) -- a muzzle past the cover's edge
	local BEHIND = Vector3.new(0.2, 1.5, -2)

	-- A shooter the server still has behind cover that reaches 1.5 studs to their right.
	local function inCover(now: number): any
		block(Vector3.new(-4.25, 0.75, -4), Vector3.new(11.5, 7.5, 1))
		return (combatant("Shooter", Vector3.zero, now))
	end
	-- What the client sends with its muzzle at `muzzle` and the crosshair on `aim`.
	local function claim(muzzle: Vector3, aim: Vector3, now: number): { [string]: any }
		local payload = fire(1, muzzle, (aim - muzzle).Unit, now)
		payload.aim = BASE + aim
		return payload
	end
	local function counted(shooter: any): number
		local summary = CombatService.statsFor(shooter.UserId)
		assert(summary, "expected stats")
		return summary.coverShots
	end

	it("counts a shot that hit the cover while the shooter's own muzzle was past it, and takes no health", function()
		local t = freshTime()
		local shooter = inCover(t)
		local _, target = combatant("Target", Vector3.new(3, 0, -30), t)
		expect(resolve(shooter, claim(OUT, AIM, t), t).kind).toBe("Wall")
		expect(counted(shooter)).toBe(1)
		expect(healthOf(target)).toBe(100)
	end)

	it("counts it too when the shot turns off that cover (#206)", function()
		local t = freshTime()
		local shooter = inCover(t)
		local bouncy = upgrade("Bouncy", { { kind = "bounce", wallBounces = 1 } })
		CombatService.setBuild(shooter.UserId, CardBuild.new({ bouncy }), t)
		expect(resolve(shooter, claim(OUT, AIM, t), t).kind).toBe("Expired")
		expect(counted(shooter)).toBe(1)
	end)

	it("doesn't count a shot whose shooter was behind the cover on their own screen too", function()
		local t = freshTime()
		local shooter = inCover(t)
		expect(resolve(shooter, claim(BEHIND, AIM, t), t).kind).toBe("Wall")
		expect(counted(shooter)).toBe(0)
	end)

	it("doesn't count a shot that reached the aimed point, or a wall behind it", function()
		for _, aim in { Vector3.new(0, 1.5, -24.5), Vector3.new(0, 1.5, -15) } do
			local t = freshTime()
			local shooter = combatant("Shooter", Vector3.zero, t)
			wall(Vector3.new(0, 0, -25)) -- its face is at z -24.5
			expect(resolve(shooter, claim(Vector3.new(1, 1.5, -2), aim, t), t).kind).toBe("Wall")
			expect(counted(shooter)).toBe(0)
		end
	end)

	it("doesn't count a shot at the floor, where the shot's own size stops it well before the aimed point", function()
		local t = freshTime()
		block(Vector3.new(0, -3.5, -30), Vector3.new(40, 1, 80))
		local shooter = combatant("Shooter", Vector3.zero, t)
		expect(resolve(shooter, claim(Vector3.new(3, 1.5, -3), Vector3.new(0, -3, -40), t), t).kind).toBe("Wall")
		expect(counted(shooter)).toBe(0)
	end)

	it(
		"doesn't count a shot at the floor in a jump, where the shooter's own muzzle is higher than the server's",
		function()
			local t = freshTime()
			block(Vector3.new(0, -3.5, -30), Vector3.new(40, 1, 80))
			local shooter = combatant("Shooter", Vector3.zero, t)
			expect(resolve(shooter, claim(Vector3.new(0, 5.5, -2), Vector3.new(0, -3, -60), t), t).kind).toBe("Wall")
			expect(counted(shooter)).toBe(0)
		end
	)

	it("doesn't count a shot that only brushed cover with its side, also with the crosshair on the sky", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		block(Vector3.new(2.3, 0.75, -20), Vector3.new(4, 7.5, 1)) -- its edge is 0.3 beside the shot's middle
		local ahead = Vector3.new(0, 1.5, -6) -- running forward, further along than the server's copy
		expect(resolve(shooter, claim(ahead, Vector3.new(0, 1.5, -1000), t), t).kind).toBe("Wall")
		expect(counted(shooter)).toBe(0)
	end)

	it("doesn't count a shot that hit a player, or one with no aimed point (a bot's)", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		combatant("Target", Vector3.new(0, 0, -15), t)
		expect(resolve(shooter, claim(Vector3.new(0, 1.5, -2), Vector3.new(0, 1.5, -40), t), t).kind).toBe("Target")
		expect(counted(shooter)).toBe(0)

		local bot = inCover(t)
		expect(resolve(bot, fire(1, OUT, Vector3.new(0, 0, -1), t), t).kind).toBe("Wall")
		expect(counted(bot)).toBe(0)
	end)

	it("takes an aimed point far past the weapon's range", function()
		local t = freshTime()
		local shooter = inCover(t)
		local result = resolve(shooter, claim(OUT, Vector3.new(400, 1.5, -5000), t), t)
		expect(result.kind).toBe("Wall")
		expect(counted(shooter)).toBe(1)
	end)

	it("ends the shot at the same spot whatever muzzle the client claims", function()
		local ends = {}
		for _, muzzle in { OUT, BEHIND } do
			local t = freshTime()
			local shooter = inCover(t)
			table.insert(ends, resolve(shooter, claim(muzzle, AIM, t), t).position)
			CombatService.untrack(shooter.UserId)
		end
		expect((ends[1] - ends[2]).Magnitude < 1e-3).toBe(true)
	end)
end)

describe("CombatService: the hit share by device (#309)", function()
	local AHEAD, AWAY = Vector3.new(0, 0, -1), Vector3.new(0, 0, 1)
	local lastId = 0

	-- A shooter and someone 30 studs in front of them, in a running round.
	local function duel(now: number): (any, Model)
		local shooter = combatant("Shooter", Vector3.zero, now)
		local target, model = combatant("Target", AHEAD * 30, now)
		MatchStats.roundStarted({
			{ id = shooter.UserId, name = "Shooter", isBot = false },
			{ id = target.UserId, name = "Target", isBot = false },
		})
		MatchStats.spawned(shooter.UserId)
		MatchStats.spawned(target.UserId)
		return shooter, model
	end
	local function shoot(shooter: any, way: Vector3, now: number)
		lastId += 1
		settle(now)
		resolve(shooter, fire(lastId, way * 2, way, now), now)
	end
	local function share(device: string): string?
		return (string.match(DeviceHits.line(), device .. " (%d+ of %d+)"))
	end

	it("counts a round's shots and hits for the device the shooter named", function()
		local t = freshTime()
		local shooter = duel(t)
		expect((CombatService.inputDevice(shooter, { device = "Touch" }, t))).toBe(true)
		shoot(shooter, AHEAD, t)
		shoot(shooter, AWAY, t + 1)
		expect(share("touch")).toBe("1 of 2")
		expect(share("mouse")).toBe("0 of 0")
	end)

	it("counts nothing outside a round", function()
		local t = freshTime()
		local shooter = duel(t)
		CombatService.inputDevice(shooter, { device = "Touch" }, t)
		MatchStats.roundFinished()
		shoot(shooter, AHEAD, t)
		expect(share("touch")).toBe("0 of 0")
	end)

	it("counts a shot that spawn protection takes, or one on last round's body, as a miss", function()
		local t = freshTime()
		local shooter, guarded = duel(t)
		CombatService.inputDevice(shooter, { device = "Touch" }, t)
		local bubble = Instance.new("ForceField")
		bubble.Parent = guarded
		shoot(shooter, AHEAD, t)
		expect(share("touch")).toBe("0 of 1")
		guarded:Destroy()

		local _, late = combatant("Late", AHEAD * 30, t + 1) -- not spawned in this round
		shoot(shooter, AHEAD, t + 1)
		expect(healthOf(late)).toBe(100 - STARTER.Damage)
		expect(share("touch")).toBe("0 of 2")
	end)

	it("counts a hit that the target's shield takes whole", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local target, model = combatant("Shielded", AHEAD * 30, t)
		local bubble = CardBuild.new({ Cards.get("BubbleWrapArmor") :: any })
		expect(bubble.shield).toBeGreaterThanOrEqual(STARTER.Damage)
		CombatService.setBuild(target.UserId, bubble, t, true)
		MatchStats.roundStarted({
			{ id = shooter.UserId, name = "Shooter", isBot = false },
			{ id = target.UserId, name = "Shielded", isBot = false },
		})
		MatchStats.spawned(shooter.UserId)
		MatchStats.spawned(target.UserId)
		CombatService.inputDevice(shooter, { device = "Touch" }, t)
		shoot(shooter, AHEAD, t)
		expect(healthOf(model)).toBe(100)
		expect(share("touch")).toBe("1 of 1")
	end)

	it("never changes what a shot does", function()
		local left = {}
		for _, device in { "Touch", "Gamepad", "Mouse", "" } do
			local t = freshTime()
			local shooter, target = duel(t)
			CombatService.inputDevice(shooter, { device = device }, t)
			shoot(shooter, AHEAD, t)
			table.insert(left, healthOf(target))
			CombatService.forget(shooter)
			target:Destroy()
		end
		local expected = 100 - STARTER.Damage
		expect(left).toEqual({ expected, expected, expected, expected })
	end)

	it("keeps the last device it understood, and drops a flood unread", function()
		local t = freshTime()
		local shooter = duel(t)
		CombatService.inputDevice(shooter, { device = "Gamepad" }, t)
		expect(select(2, CombatService.inputDevice(shooter, { device = "Banana" }, t))).toBe("BadPayload")
		for _ = 3, CombatConfig.MaxDevicesPerSecond do
			expect((CombatService.inputDevice(shooter, { device = "Gamepad" }, t))).toBe(true)
		end
		expect(select(2, CombatService.inputDevice(shooter, { device = "Mouse" }, t))).toBe("RateLimited")
		shoot(shooter, AHEAD, t)
		expect(share("gamepad")).toBe("1 of 1")
	end)

	it("still knows the device after MENU and PLAY, because the client says it only once", function()
		local t = freshTime()
		local shooter, target = duel(t)
		CombatService.inputDevice(shooter, { device = "Touch" }, t)
		local body = shooter.Character
		CombatService.forget(shooter, true)
		CombatService.track(shooter.UserId, body, shooter, t + 1)
		shoot(shooter, AHEAD, t + 1)
		expect(healthOf(target)).toBe(100 - STARTER.Damage)
		expect(share("touch")).toBe("1 of 1")
	end)
end)

describe("CombatService: the count of dodges under fire (#205)", function()
	-- What RoundService says is left in the round: 0 outside one.
	local function round(left: number)
		CombatService.setPlayersLeft(function()
			return left
		end)
	end
	-- A shooter and a dodger at `offset`, both in place for 1 s at the time returned (a shot looks 0.1 s back).
	local function duel(offset: Vector3, ping: number?): (number, any, any, Model)
		local start = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, start)
		local dodger, model = combatant("Dodger", offset, start, ping)
		CombatService.sample(start + 1)
		return start + 1, shooter, dodger, model
	end
	local function shoot(shooter: any, shotId: number, now: number)
		local shot = fire(shotId, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), now)
		expect((CombatService.request(shooter, shot, now))).toBe(true)
	end
	local function counted(what: string): string?
		return (string.match(DodgeCount.line(), what .. " (%d+ of %d+)"))
	end

	it("counts a dodge that a weapon shot met, with the dodger's ping", function()
		round(2)
		local t, shooter, dodger = duel(Vector3.new(0, 0, -30), 0.15)
		expect((dodge(dodger, t))).toBe(true)
		shoot(shooter, 1, t + 0.05)
		expect(counted("under fire:")).toBe("1 of 1")
		expect(counted("ping")).toBe("1 of 1")
		expect(counted("all dodges")).toBe("1 of 1")
	end)

	it("counts nothing outside a round, and no dodge the server refused", function()
		local t, _, dodger = duel(Vector3.new(0, 0, -30))
		expect((dodge(dodger, t))).toBe(true) -- the Practice Range: nobody says how many are left
		round(0)
		expect((dodge(dodger, t + DODGE.GapSeconds))).toBe(true)
		round(2)
		expect((dodge(dodger, t + 2 * DODGE.GapSeconds))).toBe(false) -- no charge left
		expect(counted("all dodges")).toBe("0 of 0")
		expect((dodge(dodger, t + DODGE.RechargeSeconds))).toBe(true)
		expect(counted("all dodges")).toBe("0 of 1")
	end)

	it("looks where the server had the dodger when the shot was fired, not where they dodged", function()
		round(2)
		local t, shooter, dodger, model = duel(Vector3.new(16, 0, -30), 0.05)
		expect((dodge(dodger, t))).toBe(true)
		shoot(shooter, 1, t) -- passes 16 studs beside them
		expect(counted("under fire:")).toBe("0 of 0")
		moveTo(model, Vector3.new(0, 0, -30), t + 0.2) -- the dash took them into the line of fire
		shoot(shooter, 2, t + STARTER_INTERVAL)
		expect(counted("under fire:")).toBe("0 of 1")
		expect(counted("ping")).toBe("0 of 0") -- 50 ms isn't lag
	end)

	it("doesn't count a shot that hit the dodger's cover, however close", function()
		round(2)
		wall(Vector3.new(0, 0, -27))
		local t, shooter, dodger = duel(Vector3.new(0, 0, -30))
		expect((dodge(dodger, t))).toBe(true)
		shoot(shooter, 1, t)
		expect(counted("under fire:")).toBe("0 of 0")
	end)

	it("doesn't count a shot that hit their cover at an angle, a bit past them", function()
		round(2)
		wall(Vector3.new(25, 0, -22))
		local t, shooter, dodger = duel(Vector3.new(25, 0, -25))
		expect((dodge(dodger, t))).toBe(true)
		local slanted = fireAt(1, Vector3.zero, Vector3.new(30, 1.5, -21.5), t) -- closest to them before it lands
		expect((CombatService.request(shooter, slanted, t))).toBe(true)
		expect(counted("under fire:")).toBe("0 of 0")
	end)

	it("doesn't count a shot that flew past on the other side of a wall", function()
		round(2)
		block(Vector3.new(3, 0, -30), Vector3.new(1, 20, 20)) -- along the shot's path, 2.5 studs beside it
		local t, shooter, dodger = duel(Vector3.new(6, 0, -30))
		expect((dodge(dodger, t))).toBe(true)
		shoot(shooter, 1, t)
		expect(counted("under fire:")).toBe("0 of 0")
	end)

	it("counts a shot past someone in the open, whatever stands near the wall it ends at", function()
		round(2)
		wall(Vector3.new(0, 0, -60))
		block(Vector3.new(2, 0, -40), Vector3.new(2, 20, 2)) -- a pillar behind them, between them and that end
		local t, shooter, dodger = duel(Vector3.new(3, 0, -30))
		expect((dodge(dodger, t))).toBe(true)
		shoot(shooter, 1, t)
		expect(counted("under fire:")).toBe("0 of 1")
	end)

	it("counts a shot that hit the floor in front of the dodger's feet", function()
		round(2)
		block(Vector3.new(0, -4, -15), Vector3.new(20, 1, 50))
		local t, shooter, dodger = duel(Vector3.new(0, 0, -30))
		expect((dodge(dodger, t))).toBe(true)
		local low = fireAt(1, Vector3.zero, Vector3.new(0, -3.5, -30), t) -- aimed at their feet: ends 4 studs short
		expect((CombatService.request(shooter, low, t))).toBe(true)
		expect(counted("under fire:")).toBe("0 of 1")
	end)

	it("doesn't count a map hazard that a dodge took (#84)", function()
		round(2)
		local t, _, dodger = duel(Vector3.new(0, 0, -30))
		expect((dodge(dodger, t))).toBe(true)
		local outcomes = CombatService.hazardHits("FoodLauncher", 20, BASE, t + 0.1, {
			{ victim = dodger.UserId, attacker = nil },
		})
		expect(outcomes[dodger.UserId]).toBe("Dodged")
		expect(counted("all dodges")).toBe("0 of 1")
	end)
end)

describe("CombatService: damage, shields, heals and knockouts (#12)", function()
	it("gives a new character 100 HP, or more with Thicc Skin", function()
		local t = freshTime()
		local _, plain = combatant("Plain", Vector3.zero, t)
		expect(humanoidOf(plain).MaxHealth).toBe(100)
		expect(healthOf(plain)).toBe(100)
		local _, thicc = carded("Thicc", Vector3.new(10, 0, 0), t, { Cards.get("ThiccSkin") })
		expect(humanoidOf(thicc).MaxHealth).toBe(115)
		expect(healthOf(thicc)).toBe(115)
	end)

	it("lets a card shield take a hit first; the hit still counts, and #21 sees only the health taken", function()
		local activity = MatchActivity.new()
		DataRuntime.use({} :: any, { shotAccepted = function(_self, _player) end } :: any, activity)
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local victim, target = carded("Target", Vector3.new(0, 0, -30), t, { WRAP })
		expect(victim:GetAttribute("Shield")).toBe(30)

		local first = resolve(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		expect(first.kind).toBe("Target")
		expect(healthOf(target)).toBe(100)
		expect(victim:GetAttribute("Shield")).toBe(30 - STARTER.Damage)
		expect(activity:get(shooter).damage).toBe(0)
		local summary = CombatService.statsFor(shooter.UserId)
		assert(summary, "expected stats")
		expect(summary.hits).toBe(1)

		local later = t + 1 + STARTER_INTERVAL
		CombatService.sample(later)
		CombatService.request(shooter, fire(2, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), later), later)
		local spill = STARTER.Damage - (30 - STARTER.Damage)
		expect(healthOf(target)).toBe(100 - spill)
		expect(victim:GetAttribute("Shield")).toBe(0)
		expect(activity:get(shooter).damage).toBe(spill)
	end)

	it("heals a Vampire Fangs attacker from damage dealt, shield part included, never from overkill", function()
		local t = freshTime()
		-- The Blaster (its card in the build, #177): the numbers below are for a 20 damage hit.
		local shooter, shooterModel =
			carded("Shooter", Vector3.zero, t, { Cards.get("VampireFangs"), Cards.get("ChickenBlaster") })
		WeaponStats.choose(shooter.UserId, "ChickenBlaster")
		humanoidOf(shooterModel).Health = 50
		local _, target = carded("Target", Vector3.new(0, 0, -30), t, { WRAP })
		humanoidOf(target).Health = 5 -- 30 shield + 5 health: a 20 damage hit is all dealt, no overkill yet

		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		expect(healthOf(shooterModel)).toBeCloseTo(50 + 0.2 * BLASTER.Damage, 6)

		-- 10 shield + 5 health left: the next 20 damage hit only had 15 to take.
		local later = t + 1 + 1 / BLASTER.FireRate
		CombatService.sample(later)
		CombatService.request(shooter, fire(2, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), later), later)
		expect(healthOf(target) <= 0).toBe(true)
		expect(healthOf(shooterModel)).toBeCloseTo(50 + 0.2 * BLASTER.Damage + 0.2 * 15, 6)
	end)

	it("restarts the victim's Mewing Streak on any hit, even one a shield takes whole", function()
		local t = freshTime()
		local streaker, streakerModel = carded("Streaker", Vector3.zero, t, { STREAK, WRAP })
		local other = combatant("Other", Vector3.new(0, 0, -30), t)
		local _, dummy = combatant("Dummy", Vector3.new(30, 0, 0), t)

		-- 6 s unhit: +10% damage.
		local now = t + 6
		CombatService.sample(now)
		CombatService.request(streaker, fire(1, Vector3.new(2, 0, 0), Vector3.new(1, 0, 0), now), now)
		expect(healthOf(dummy)).toBeCloseTo(100 - STARTER.Damage * 1.1, 6)

		-- Hit (the shield takes it all), then fire straight away: back to x1.
		now += 1
		CombatService.sample(now)
		CombatService.request(other, fire(1, Vector3.new(0, 0, -28), Vector3.new(0, 0, 1), now), now)
		expect(healthOf(streakerModel)).toBe(100)
		now += 1
		CombatService.sample(now)
		local before = healthOf(dummy)
		CombatService.request(streaker, fire(2, Vector3.new(2, 0, 0), Vector3.new(1, 0, 0), now), now)
		expect(before - healthOf(dummy)).toBeCloseTo(STARTER.Damage, 6)
	end)

	it("ragdolls a knocked-out target (then feel plays the confetti on Knockout)", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		humanoidOf(target).Health = STARTER.Damage
		expect(resolve(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t).knockout).toBe(true)
		expect(target:GetAttribute("Ragdolled")).toBe(true)
	end)
end)

-- #310: the distance is the server's own, from its muzzle to the hit.
describe("CombatService: damage by distance (#310)", function()
	-- Fires `weaponId` built with `cards` at a body its shot first touches `studs` from the server's muzzle, and returns
	-- what the shot took from 1000 health.
	-- `claimed`: how far in front of the root (behind it: below 0) the client says its muzzle is.
	local function tookAt(weaponId: string, studs: number, cards: { any }?, claimed: number?): number
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local reach = CombatConfig.HitboxRadius + WeaponConfig.Weapons[weaponId].projectileRadius
		local z = -(CombatConfig.MuzzleForward + studs + reach)
		local victim, target = combatant("Target", Vector3.new(0, 0, z), t)
		humanoidOf(target).MaxHealth = 1000
		humanoidOf(target).Health = 1000
		if weaponId == "StarterPistol" then
			CombatService.setBuild(shooter.UserId, CardBuild.new((cards or {}) :: any), t)
		else
			grant(shooter, weaponId, t, cards)
		end
		local now = t + 1
		settle(now)
		local result = resolve(shooter, fire(1, Vector3.new(0, 0, -(claimed or 2)), Vector3.new(0, 0, -1), now), now)
		expect((result.position - fired[#fired].origin).Magnitude).toBeCloseTo(studs, 2)
		local took = 1000 - healthOf(target)
		CombatService.untrack(shooter.UserId)
		CombatService.untrack(victim.UserId)
		return took
	end

	it("does the table's damage near, halfway down and far", function()
		for _, row in
			{
				{ "StarterPistol", 30, 15 },
				{ "StarterPistol", 57.5, 10.5 },
				{ "StarterPistol", 81, 6 },
				{ "ChickenBlaster", 30, 20 },
				{ "ChickenBlaster", 65, 14 },
				{ "ChickenBlaster", 91, 8 },
				{ "ChickenBlaster", 150, 8 },
				{ "NoodleSniper", 30, 35 },
				{ "NoodleSniper", 91, 35 },
				{ "NoodleSniper", 200, 35 },
			} :: { { any } }
		do
			expect(tookAt(row[1], row[2])).toBeCloseTo(row[3], 2)
		end
	end)

	it("measures from its own muzzle, wherever in the allowed distance the client claims to shoot from", function()
		for _, claimed in { -18, 18 } do
			expect(tookAt("ChickenBlaster", 65, nil, claimed)).toBeCloseTo(14, 2)
			expect(tookAt("NoodleSniper", 69, { Cards.get("RocketNoodles") }, claimed)).toBeCloseTo(35, 2)
		end
	end)

	it("adds Rocket Noodles' 45% past 70 studs only", function()
		local rocket = { Cards.get("RocketNoodles") }
		expect(tookAt("NoodleSniper", 69, rocket)).toBeCloseTo(35, 2)
		expect(tookAt("NoodleSniper", 71, rocket)).toBeCloseTo(50.75, 2)
		expect(tookAt("ChickenBlaster", 91, rocket)).toBeCloseTo(11.6, 2)
	end)

	it("sends clients the damage the hit really did", function()
		tookAt("ChickenBlaster", 91)
		expect((landed[#landed] :: any).damage).toBeCloseTo(8, 2)
	end)
end)

describe("CombatService.onKnockout (#16 counts kills for the last-place tie-break)", function()
	local function listen(): ({ { number } }, () -> ())
		local calls: { { number } } = {}
		local disconnect = CombatService.onKnockout(function(victim: number, attacker: number?)
			table.insert(calls, { victim, attacker :: number })
		end)
		return calls, disconnect
	end

	it("tells listeners the victim and attacker of each weapon knockout, once per life", function()
		local calls, disconnect = listen()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local victim, target = combatant("Target", Vector3.new(0, 0, -30), t)
		humanoidOf(target).Health = STARTER.Damage

		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		humanoidOf(target).Health = STARTER.Damage -- a heal before the respawn doesn't make a second knockout
		local later = t + 1 + STARTER_INTERVAL
		CombatService.sample(later)
		CombatService.request(shooter, fire(2, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), later), later)
		disconnect()

		expect(calls).toEqual({ { victim.UserId, shooter.UserId } })
	end)

	it("gives nobody a knockout for shooting a body the storm took, and reports nothing once disconnected", function()
		local calls, disconnect = listen()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		local _, stormedModel = combatant("Stormed", Vector3.new(30, 0, 0), t)
		-- #168: the storm (or kill floor) takes the body to 0 with no attacker. Nothing here waits for Died, which
		-- never fires on a CI rig (HANDOFF Known issues). A shot fired at the body right after must pass through it:
		-- turning that storm knockout into the shooter's kill would hand them a draft kill and a kill feed line.
		humanoidOf(stormedModel).Health = 0
		local result = resolve(shooter, fire(1, Vector3.new(2, 0, 0), Vector3.new(1, 0, 0), t), t)
		expect(result.kind).toBe("Expired") -- through the body to its full range
		expect(result.knockout).toBe(false)
		expect(healthOf(stormedModel)).toBe(0)
		expect(#calls).toBe(0)

		disconnect()
		disconnect() -- a second call does nothing
		humanoidOf(target).Health = STARTER.Damage
		local later = t + 1
		CombatService.sample(later)
		local again = resolve(shooter, fire(2, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), later), later)
		expect(again.knockout).toBe(true)
		expect(#calls).toBe(0)
	end)

	it("lets a listener change combat (forget the shooter) and calls it before `request` returns", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		humanoidOf(target).Health = STARTER.Damage
		local called = 0
		local disconnect = CombatService.onKnockout(function()
			called += 1
			CombatService.forget(shooter)
		end)
		local ok, accepted, _, result =
			pcall(CombatService.request, shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		disconnect()

		expect(ok and accepted).toBe(true)
		expect(called).toBe(1) -- inside the call, before anything deferred (the round loop's Died handler)
		expect(result and result.knockout).toBe(true)
	end)

	it("gives one knockout when two shots that would each do it arrive in the same frame", function()
		local calls, disconnect = listen()
		local t = freshTime()
		local first = combatant("First", Vector3.zero, t)
		local second = combatant("Second", Vector3.new(4, 0, 0), t)
		local victim, target = combatant("Target", Vector3.new(0, 0, -30), t)
		humanoidOf(target).Health = STARTER.Damage
		local aim = Vector3.new(0, 0, -30)
		local a = resolve(first, fireAt(1, Vector3.new(0, 1.5, 0), aim, t), t)
		local b = resolve(second, fireAt(1, Vector3.new(4, 1.5, 0), aim, t), t)
		disconnect()
		expect(a.knockout).toBe(true)
		expect(b.kind).toBe("Expired") -- the body is no target any more
		expect(calls).toEqual({ { victim.UserId, first.UserId } })
	end)

	it("doesn't call a listener that an earlier listener disconnected during the same knockout", function()
		local order: { string } = {}
		local disconnectB: () -> ()
		local disconnectA = CombatService.onKnockout(function()
			table.insert(order, "A")
			disconnectB()
		end)
		disconnectB = CombatService.onKnockout(function()
			table.insert(order, "B")
		end)
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		humanoidOf(target).Health = STARTER.Damage
		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		disconnectA()

		expect(order).toEqual({ "A" })
	end)

	it("keeps combat and the other listeners going when one listener errors", function()
		local disconnectBad = CombatService.onKnockout(function()
			error("listener bug (expected in this spec)")
		end)
		local calls, disconnect = listen()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		humanoidOf(target).Health = STARTER.Damage
		local result = resolve(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		disconnectBad()
		disconnect()

		expect(result.knockout).toBe(true)
		expect(#calls).toBe(1)
	end)
end)

describe("CombatService.onHit (#158 bot flinches)", function()
	type Call = { victim: number, position: Vector3, lethal: boolean }
	local function listen(): ({ Call }, () -> ())
		local calls: { Call } = {}
		local disconnect = CombatService.onHit(function(victim: number, position: Vector3, lethal: boolean)
			table.insert(calls, { victim = victim, position = position, lethal = lethal })
		end)
		return calls, disconnect
	end

	it("tells listeners the victim, where the shot came from and whether it knocked out", function()
		local calls, disconnect = listen()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local victim, target = combatant("Target", Vector3.new(0, 0, -30), t)
		local first = resolve(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		humanoidOf(target).Health = STARTER.Damage
		local later = t + 1 + STARTER_INTERVAL
		CombatService.sample(later)
		CombatService.request(shooter, fire(2, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), later), later)
		disconnect()

		expect(#calls).toBe(2)
		expect(calls[1].victim).toBe(victim.UserId)
		-- `from` is the shot's muzzle by the shooter (at BASE), not the contact point by the target
		expect((calls[1].position - BASE).Magnitude < 5).toBe(true)
		expect((calls[1].position - first.position).Magnitude > 20).toBe(true)
		expect(calls[1].lethal).toBe(false)
		expect(calls[2].victim).toBe(victim.UserId)
		expect(calls[2].lethal).toBe(true)
	end)

	it("reports a hit a shield takes whole, and not storm damage", function()
		local calls, disconnect = listen()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local victim, target = carded("Target", Vector3.new(0, 0, -30), t, { WRAP })
		local _, stormed = combatant("Stormed", Vector3.new(30, 0, 0), t)
		humanoidOf(stormed):TakeDamage(10)
		CombatService.request(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		disconnect()

		expect(healthOf(target)).toBe(100)
		expect(#calls).toBe(1)
		expect(calls[1].victim).toBe(victim.UserId)
		expect(calls[1].lethal).toBe(false)
	end)

	it("keeps combat and the other listeners going when one listener errors, and stops once disconnected", function()
		local disconnectBad = CombatService.onHit(function()
			error("listener bug (expected in this spec)")
		end)
		local calls, disconnect = listen()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		local result = resolve(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t)
		disconnectBad()
		disconnect()
		disconnect() -- a second call does nothing
		expect(result.kind).toBe("Target")
		expect(healthOf(target)).toBe(100 - STARTER.Damage)
		expect(#calls).toBe(1)

		local later = t + 1 + STARTER_INTERVAL
		CombatService.sample(later)
		CombatService.request(shooter, fire(2, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), later), later)
		expect(#calls).toBe(1)
	end)
end)

describe("CombatService: Leader Curses (#16)", function()
	local SLOW_RELOAD = STARTER.ReloadTime * 2

	local function curse(player: any, now: number)
		LeaderCurses.set(player.UserId, { Cards.get("ButterFingers") } :: any, now, now + 60)
		CombatService.refreshHeld(player.UserId, now)
	end

	-- Fires a full Blaster magazine from `now` (muzzle at `at`), shot ids from `firstShot`. Returns the last shot's time.
	local function emptyMagazine(player: any, now: number, firstShot: number, at: Vector3?): number
		for id = firstShot, firstShot + STARTER.MagSize - 1 do
			now += STARTER_INTERVAL
			CombatService.sample(now)
			local ok = CombatService.request(player, fire(id, at or Vector3.zero, Vector3.new(0, 0, -1), now), now)
			expect(`shot {id} ok={ok}`).toBe(`shot {id} ok=true`)
		end
		return now
	end

	local function aimedCurse(player: any, now: number)
		AimedCurses.land(player.UserId, Cards.get("ButterFingers") :: any, 1, now, now + 60)
		CombatService.refreshHeld(player.UserId, now)
	end

	local function slowsTwoReloads(land: (player: any, now: number) -> ())
		local t = freshTime()
		local leader = combatant("Leader", Vector3.zero, t)
		land(leader, t)
		expect(leader:GetAttribute("ReloadTime")).toBeCloseTo(SLOW_RELOAD, 6)

		local now = t
		local expected = { SLOW_RELOAD, SLOW_RELOAD, STARTER.ReloadTime }
		local pacing = { SLOW_RELOAD, STARTER.ReloadTime, STARTER.ReloadTime }
		for reload = 1, 3 do
			now = emptyMagazine(leader, now, (reload - 1) * STARTER.MagSize + 1)
			local endsAt = leader:GetAttribute("ReloadEndsAt")
			expect(endsAt - now).toBeCloseTo(expected[reload], 6)
			-- The client's pacing for the next reload follows the uses left.
			expect(leader:GetAttribute("ReloadTime")).toBeCloseTo(pacing[reload], 6)
			now = endsAt
			CombatService.step(now)
			expect(leader:GetAttribute("Ammo")).toBe(STARTER.MagSize)
		end
	end

	it("makes the Leader's next 2 reloads take twice as long, and the 3rd normal", function()
		slowsTwoReloads(curse)
	end)

	it("does the same for a player hit by a thrown Butter Fingers (#106)", function()
		slowsTwoReloads(aimedCurse)
	end)

	it("spends a use of both when a player has one of each (#106)", function()
		local t = freshTime()
		local player = combatant("Both", Vector3.zero, t)
		curse(player, t)
		aimedCurse(player, t)
		local now = emptyMagazine(player, t, 1)
		expect(LeaderCurses.state(now).curses[1].usesLeft).toBe(1)
		expect(AimedCurses.state(player.UserId, now).usesLeft).toBe(1)
	end)

	it("leaves everyone else's reloads alone", function()
		local t = freshTime()
		local leader = combatant("Leader", Vector3.zero, t)
		local other = combatant("Other", Vector3.new(20, 0, 0), t)
		curse(leader, t)
		local now = emptyMagazine(other, t, 1, Vector3.new(20, 0, 0))
		expect(other:GetAttribute("ReloadEndsAt") - now).toBeCloseTo(STARTER.ReloadTime, 6)
		expect(other:GetAttribute("ReloadTime")).toBe(STARTER.ReloadTime)
		expect(LeaderCurses.state(now).curses[1].usesLeft).toBe(2)
	end)

	it("doesn't stretch a reload already running when the curse lands, or spend a use on it", function()
		local t = freshTime()
		local leader = combatant("Leader", Vector3.zero, t)
		local now = emptyMagazine(leader, t, 1)
		local reloadEnd = leader:GetAttribute("ReloadEndsAt")
		curse(leader, now + 0.5)
		expect(leader:GetAttribute("ReloadEndsAt")).toBe(reloadEnd)
		CombatService.step(reloadEnd)
		expect(leader:GetAttribute("Ammo")).toBe(STARTER.MagSize)
		expect(LeaderCurses.state(reloadEnd).curses[1].usesLeft).toBe(2)
	end)

	it("shows the normal reload time again once the curses are cleared", function()
		local t = freshTime()
		local leader = combatant("Leader", Vector3.zero, t)
		curse(leader, t)
		LeaderCurses.clear()
		CombatService.refreshHeld(leader.UserId, t + 1)
		expect(leader:GetAttribute("ReloadTime")).toBe(STARTER.ReloadTime)
	end)
end)

describe("CombatService.reload: a reload the player starts (#351)", function()
	local AWAY = Vector3.new(0, 0, -1)

	-- `player` fires one shot at `now` and the server accepts it.
	local function shoot(player: any, shotId: number, now: number)
		CombatService.sample(now)
		resolve(player, fire(shotId, Vector3.zero, AWAY, now), now)
	end
	local function press(player: any, now: number): string
		local started, reason = CombatService.reload(player, nil, now)
		return if started then "started" else tostring(reason)
	end

	it("reloads every gun with a shot missing: no shot until it ends, and full only then", function()
		for _, weaponId in { "StarterPistol", "ChickenBlaster", "NoodleSniper" } do
			local stats = WeaponConfig.Weapons[weaponId]
			local t = freshTime()
			local player = combatant(weaponId, Vector3.zero, t)
			if weaponId ~= "StarterPistol" then
				grant(player, weaponId, t)
				t += WeaponConfig.SwapSeconds + 0.1
			end
			shoot(player, 1, t)
			local pressed = t + 1 / stats.FireRate
			expect(`{weaponId} {press(player, pressed)}`).toBe(`{weaponId} started`)
			local ends = pressed + stats.ReloadTime
			expect(player:GetAttribute("ReloadEndsAt")).toBeCloseTo(ends, 6)
			expect(player:GetAttribute("Ammo")).toBe(stats.MagSize - 1)

			CombatService.sample(ends - 0.01)
			local _, reason = CombatService.request(player, fire(2, Vector3.zero, AWAY, ends - 0.01), ends - 0.01)
			expect(reason).toBe("Reloading")
			CombatService.step(ends - 0.01)
			expect(player:GetAttribute("Ammo")).toBe(stats.MagSize - 1)
			CombatService.step(ends)
			expect(player:GetAttribute("Ammo")).toBe(stats.MagSize)
			expect(player:GetAttribute("ReloadEndsAt")).toBe(0)
			shoot(player, 3, ends)
			CombatService.untrack(player.UserId)
		end
	end)

	it("counts a shot that came in right before the press", function()
		local t = freshTime()
		local player = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", AWAY * 30, t)
		shoot(player, 1, t)
		expect(press(player, t)).toBe("started")
		expect(healthOf(target)).toBe(100 - STARTER.Damage)
		expect(player:GetAttribute("Ammo")).toBe(STARTER.MagSize - 1)
	end)

	it("does nothing with a full magazine, or once knocked out", function()
		local t = freshTime()
		local player, model = combatant("Shooter", Vector3.zero, t)
		expect(press(player, t)).toBe("Full")
		shoot(player, 1, t)
		humanoidOf(model).Health = 0
		expect(press(player, t + 1)).toBe("NotAlive")
		expect(player:GetAttribute("ReloadEndsAt")).toBe(0)
	end)

	it("never restarts, shortens or extends a reload, however often it is asked", function()
		local t = freshTime()
		local player = combatant("Shooter", Vector3.zero, t)
		shoot(player, 1, t)
		press(player, t)
		local ends = t + STARTER.ReloadTime
		local answers = {}
		for i = 1, 60 do
			answers[press(player, t + i / 60)] = true
			expect(player:GetAttribute("ReloadEndsAt")).toBe(ends)
		end
		expect(answers).toEqual({ Reloading = true, RateLimited = true })
		CombatService.step(ends)
		expect(player:GetAttribute("Ammo")).toBe(STARTER.MagSize)
	end)

	it("takes nothing along with the request", function()
		local t = freshTime()
		local player = combatant("Shooter", Vector3.zero, t)
		shoot(player, 1, t)
		expect(select(2, CombatService.reload(player, { weaponId = "NoodleSniper" }, t))).toBe("BadPayload")
		expect(player:GetAttribute("ReloadEndsAt")).toBe(0)
	end)

	it("keeps running while the gun is put away, and leaves the other gun alone", function()
		local t = freshTime()
		local player = combatant("Shooter", Vector3.zero, t)
		grant(player, "ChickenBlaster", t)
		t += WeaponConfig.SwapSeconds + 0.1
		shoot(player, 1, t)
		press(player, t)
		expect((pick(player, "StarterPistol", t + 0.1))).toBe(true)
		expect(player:GetAttribute("ReloadEndsAt")).toBe(0)
		expect(press(player, t + 0.2)).toBe("Full")
		CombatService.step(t + BLASTER.ReloadTime)
		expect((pick(player, "ChickenBlaster", t + BLASTER.ReloadTime))).toBe(true)
		expect(player:GetAttribute("Ammo")).toBe(BLASTER.MagSize)
	end)

	it("spends one slow reload of each Butter Fingers when it starts, and none when it is refused", function()
		local t = freshTime()
		local player = combatant("Cursed", Vector3.zero, t)
		LeaderCurses.set(player.UserId, { Cards.get("ButterFingers") } :: any, t, t + 60)
		AimedCurses.land(player.UserId, Cards.get("ButterFingers") :: any, 1, t, t + 60)
		CombatService.refreshHeld(player.UserId, t)
		local function left(now: number): string
			local leader = LeaderCurses.state(now).curses[1]
			return `{if leader then leader.usesLeft else 0} {AimedCurses.state(player.UserId, now).usesLeft or 0}`
		end
		local slow = player:GetAttribute("ReloadTime")
		expect(slow > STARTER.ReloadTime).toBe(true)

		expect(press(player, t)).toBe("Full")
		expect(left(t)).toBe("2 2")
		local shots = 1
		shoot(player, shots, t)
		expect(press(player, t)).toBe("started")
		expect(player:GetAttribute("ReloadEndsAt")).toBeCloseTo(t + slow, 6)
		expect(left(t)).toBe("1 1")
		expect(press(player, t + 0.1)).toBe("Reloading")
		expect(left(t + 0.1)).toBe("1 1")

		-- the last use still slows the reload that spends it, and the one after is normal again
		for _, seconds in { slow, STARTER.ReloadTime } do
			t = player:GetAttribute("ReloadEndsAt")
			CombatService.step(t)
			shots += 1
			shoot(player, shots, t)
			expect(press(player, t)).toBe("started")
			expect(player:GetAttribute("ReloadEndsAt")).toBeCloseTo(t + seconds, 6)
			expect(left(t)).toBe("0 0")
		end
	end)

	it("shows the refill when a press comes right after the end, before the next step", function()
		local t = freshTime()
		local player = combatant("Shooter", Vector3.zero, t)
		shoot(player, 1, t)
		press(player, t)
		expect(press(player, t + STARTER.ReloadTime)).toBe("Full")
		expect(player:GetAttribute("Ammo")).toBe(STARTER.MagSize)
		expect(player:GetAttribute("ReloadEndsAt")).toBe(0)
	end)
end)

-- #106: may a card thrown now land? Checks come 1 s after the last sample unless a spec is about the time itself.
describe("CombatService.throwCheck (#106)", function()
	local RANGE = 120
	local AHEAD = Vector3.new(0, 0, -30)

	it("reaches a player in the open, up to the range", function()
		local t = freshTime()
		local thrower = combatant("Thrower", Vector3.zero, t)
		local target, model = combatant("Target", Vector3.new(0, 0, -119), t)
		expect(CombatService.throwCheck(thrower.UserId, target.UserId, RANGE, t + 1)).toBeNil()
		moveTo(model, Vector3.new(0, 0, -121), t + 1)
		expect(CombatService.throwCheck(thrower.UserId, target.UserId, RANGE, t + 2)).toBe("TooFar")
	end)

	it("fails through a wall", function()
		local t = freshTime()
		local thrower = combatant("Thrower", Vector3.zero, t)
		local target = combatant("Target", AHEAD, t)
		wall(Vector3.new(0, 0, -15))
		expect(CombatService.throwCheck(thrower.UserId, target.UserId, RANGE, t + 1)).toBe("NoSight")
	end)

	it("reaches a player whose head shows over low cover, or whose body shows under a beam", function()
		local t = freshTime()
		local thrower = combatant("Thrower", Vector3.zero, t)
		local target = combatant("Target", AHEAD, t)
		block(Vector3.new(0, -2, -28), Vector3.new(20, 5, 1)) -- its top 0.5 above the root
		expect(CombatService.throwCheck(thrower.UserId, target.UserId, RANGE, t + 1)).toBeNil()
		block(Vector3.new(0, 3, -28), Vector3.new(20, 4, 1)) -- its bottom 1 above the root: with both, nothing shows
		expect(CombatService.throwCheck(thrower.UserId, target.UserId, RANGE, t + 1)).toBe("NoSight")
		models[#models - 1]:Destroy() -- the low cover
		expect(CombatService.throwCheck(thrower.UserId, target.UserId, RANGE, t + 1)).toBeNil()
	end)

	it("reaches a Melon Head that shows over cover a normal head is behind", function()
		local t = freshTime()
		local thrower = combatant("Thrower", Vector3.zero, t)
		local target = combatant("Target", AHEAD, t)
		block(Vector3.new(0, -0.6, -28), Vector3.new(20, 5, 1)) -- its top 1.9 above the root
		expect(CombatService.throwCheck(thrower.UserId, target.UserId, RANGE, t + 1)).toBe("NoSight")
		AimedCurses.land(target.UserId, Cards.get("MelonHead") :: any, thrower.UserId, t + 1, t + 60)
		CombatService.sample(t + 1)
		expect(CombatService.throwCheck(thrower.UserId, target.UserId, RANGE, t + 2)).toBeNil()
	end)

	it("fails when another fighter stands in between, until they are knocked out", function()
		local t = freshTime()
		local thrower = combatant("Thrower", Vector3.zero, t)
		local target = combatant("Target", AHEAD, t)
		local _, between = combatant("Between", Vector3.new(0, 0, -15), t)
		expect(CombatService.throwCheck(thrower.UserId, target.UserId, RANGE, t + 1)).toBe("NoSight")
		humanoidOf(between).Health = 0
		expect(CombatService.throwCheck(thrower.UserId, target.UserId, RANGE, t + 1)).toBeNil()
	end)

	it("judges the target where the thrower saw them", function()
		local t = freshTime()
		local thrower = combatant("Thrower", Vector3.zero, t, 0.2) -- sees others 0.2 s late (0.1 ping, 0.1 drawing)
		local target, model = combatant("Target", AHEAD, t)
		block(Vector3.new(10, 0, -15), Vector3.new(8, 20, 1)) -- hides x = 20, not x = 0
		CombatService.sample(t + 1)
		moveTo(model, Vector3.new(20, 0, -30), t + 1.2)
		expect(CombatService.throwCheck(thrower.UserId, target.UserId, RANGE, t + 1.2)).toBeNil()
		expect(CombatService.throwCheck(thrower.UserId, target.UserId, RANGE, t + 2)).toBe("NoSight")
	end)

	it("fails from inside a wall, as a shot from there does", function()
		local t = freshTime()
		local thrower = combatant("Thrower", Vector3.zero, t)
		local target = combatant("Target", AHEAD, t)
		block(Vector3.new(0, CombatConfig.ChestHeight, 0), Vector3.new(4, 1, 4)) -- a ray that starts inside it misses it
		expect(CombatService.throwCheck(thrower.UserId, target.UserId, RANGE, t + 1)).toBe("NoSight")
	end)

	it("looks from the thrower's camera, however low their skin's head, at the target's own head (#307)", function()
		local t = freshTime()
		local function sized(name: string, offset: Vector3, headOffset: number): any
			local model = rig(name, offset)
			model:SetAttribute("HeadOffset", headOffset)
			local player = fakePlayer(model)
			CombatService.track(player.UserId, model, player, t)
			CombatService.sample(t)
			return player
		end
		local usual = combatant("Usual", Vector3.zero, t)
		local usualAhead = combatant("UsualAhead", AHEAD, t)
		local short = sized("Short", Vector3.new(60, 0, 0), 0.75)
		local shortAhead = combatant("ShortAhead", Vector3.new(60, 0, -30), t)
		block(Vector3.new(0, -1.3, -2), Vector3.new(200, 5, 1)) -- its top 1.2 above the roots, under every camera
		expect(CombatService.throwCheck(usual.UserId, usualAhead.UserId, RANGE, t + 1)).toBeNil()
		expect(CombatService.throwCheck(short.UserId, shortAhead.UserId, RANGE, t + 1)).toBeNil()

		local tall = sized("Tall", Vector3.new(20, 0, -30), 2.4)
		block(Vector3.new(0, -0.5, -28), Vector3.new(200, 5, 1)) -- its top 2 above the roots: only the tall head shows
		expect(CombatService.throwCheck(usual.UserId, usualAhead.UserId, RANGE, t + 1)).toBe("NoSight")
		expect(CombatService.throwCheck(usual.UserId, tall.UserId, RANGE, t + 1)).toBeNil()
	end)

	it("reaches nobody from a position that is no number, which a client could give its own body", function()
		local t = freshTime()
		local thrower, model = combatant("Thrower", Vector3.zero, t)
		local target = combatant("Target", AHEAD, t);
		(model:FindFirstChild("HumanoidRootPart") :: BasePart).Position = Vector3.new(0 / 0, 0 / 0, 0 / 0)
		expect(CombatService.throwCheck(thrower.UserId, target.UserId, RANGE, t + 1)).toBe("TooFar")
	end)

	it("judges someone in between where the thrower saw them, too", function()
		local t = freshTime()
		local thrower = combatant("Thrower", Vector3.zero, t, 0.2)
		local target = combatant("Target", AHEAD, t)
		local _, crosser = combatant("Crosser", Vector3.new(-10, 0, -15), t)
		CombatService.sample(t + 1)
		moveTo(crosser, Vector3.new(0, 0, -15), t + 1.2)
		expect(CombatService.throwCheck(thrower.UserId, target.UserId, RANGE, t + 1.2)).toBeNil()
		expect(CombatService.throwCheck(thrower.UserId, target.UserId, RANGE, t + 2)).toBe("NoSight")
	end)

	it("knows nobody combat doesn't track", function()
		local t = freshTime()
		local known = combatant("Known", Vector3.zero, t)
		expect(CombatService.throwCheck(known.UserId, -1, RANGE, t + 1)).toBe("NoSight")
		expect(CombatService.throwCheck(-1, known.UserId, RANGE, t + 1)).toBe("NoSight")
	end)
end)

-- #66 -----------------------------------------------------------------------------------------------------------

describe("CombatService: movement cards on the character (#66)", function()
	it("gives a new character walk speed 16 and jump height 7.2 with no cards, by jump height", function()
		local t = freshTime()
		local player, model = combatant("Plain", Vector3.zero, t)
		local humanoid = humanoidOf(model)
		expect(humanoid.WalkSpeed).toBe(16)
		expect(humanoid.UseJumpPower).toBe(false)
		expect(humanoid.JumpHeight).toBeCloseTo(7.2, 5)
		expect(player:GetAttribute("AirJumps")).toBe(0)
	end)

	it("gives Zoomies walk speed 16 x 1.2 and Moon Shoes jump height 7.2 x 1.4", function()
		local t = freshTime()
		local _, zoomy = carded("Zoomy", Vector3.zero, t, { Cards.get("Zoomies") })
		expect(humanoidOf(zoomy).WalkSpeed).toBeCloseTo(16 * 1.2, 5)
		expect(humanoidOf(zoomy).JumpHeight).toBeCloseTo(7.2, 5)
		local _, moon = carded("Moon", Vector3.new(10, 0, 0), t, { Cards.get("MoonShoes") })
		expect(humanoidOf(moon).WalkSpeed).toBe(16)
		expect(humanoidOf(moon).JumpHeight).toBeCloseTo(7.2 * 1.4, 5)
	end)

	it("starts a new life's jump evidence on the ground, so a death mid-air can't add to its first flight", function()
		local t = freshTime()
		local player, model = combatant("Faller", Vector3.zero, t)
		local evidence = CombatService.movementFor(player.UserId)
		assert(evidence, "expected movement evidence")
		evidence.inFlight = 2
		CombatService.track(player.UserId, model, player, t + 5)
		expect(evidence.inFlight).toBe(0)
	end)

	it("samples each flight's peak height for the high-flight evidence", function()
		local t = freshTime()
		local player, model = combatant("Flyer", Vector3.zero, t)
		local evidence = CombatService.movementFor(player.UserId)
		assert(evidence, "expected movement evidence")
		evidence.airborne, evidence.takeoffY, evidence.peakY = true, BASE.Y, BASE.Y
		moveTo(model, Vector3.new(0, 30, 0), t + 0.5)
		moveTo(model, Vector3.zero, t + 1)
		expect(evidence.peakY).toBeCloseTo(BASE.Y + 30, 5)
	end)

	it("scores a flight still open when the player leaves", function()
		local t = freshTime()
		local player, model = combatant("Leaver", Vector3.zero, t)
		local evidence = CombatService.movementFor(player.UserId)
		assert(evidence, "expected movement evidence")
		evidence.airborne, evidence.takeoffY, evidence.peakY = true, BASE.Y + 3, BASE.Y + 3
		moveTo(model, Vector3.new(0, 40, 0), t + 0.5)
		CombatService.forget(player)
		expect(evidence.maxRise).toBeCloseTo(37, 5)
		expect(evidence.highFlights).toBe(1)
	end)

	it("stops sampling a knocked-out body, so a flung ragdoll never counts as a flight's rise", function()
		local t = freshTime()
		local player, model = combatant("Ragdolled", Vector3.zero, t)
		local evidence = CombatService.movementFor(player.UserId)
		assert(evidence, "expected movement evidence")
		evidence.airborne, evidence.takeoffY, evidence.peakY = true, BASE.Y, BASE.Y
		moveTo(model, Vector3.new(0, 5, 0), t + 0.5)
		humanoidOf(model).Health = 0
		task.wait() -- Died may be deferred
		moveTo(model, Vector3.new(0, 40, 0), t + 1)
		expect(evidence.peakY).toBeCloseTo(BASE.Y + 5, 5)
	end)

	it("publishes Triple Jump's air jumps, capped at 2", function()
		local t = freshTime()
		local one = carded("One", Vector3.zero, t, { Cards.get("TripleJump") })
		expect(one:GetAttribute("AirJumps")).toBe(1)
		local triple = Cards.get("TripleJump")
		local four = carded("Four", Vector3.new(10, 0, 0), t, { triple, triple, triple, triple })
		expect(four:GetAttribute("AirJumps")).toBe(2)
	end)

	it(
		"publishes Gravity Is Optional's slow fall (#205): on a pick, a new life, and 0 without it or after leaving",
		function()
			local t = freshTime()
			local glider, model = combatant("Glider", Vector3.zero, t)
			expect(glider:GetAttribute("FallSpeedCut")).toBe(0)
			CombatService.setBuild(glider.UserId, CardBuild.new({ Cards.get("GravityIsOptional") } :: any), t + 1)
			expect(glider:GetAttribute("FallSpeedCut")).toBe(0.75)
			-- the 18 stud cap on a flight stays: nothing about the jump itself changes
			expect(humanoidOf(model).JumpHeight).toBeCloseTo(7.2, 5)
			CombatService.setBuild(glider.UserId, CardBuild.new({}), t + 2)
			expect(glider:GetAttribute("FallSpeedCut")).toBe(0)
			local born = carded("Born", Vector3.new(10, 0, 0), t, { Cards.get("GravityIsOptional") })
			expect(born:GetAttribute("FallSpeedCut")).toBe(0.75)
			CombatService.forget(born :: any)
			expect(born:GetAttribute("FallSpeedCut")).toBe(0)
		end
	)

	it("updates walk speed, jump height and air jumps at once on a mid-life setBuild", function()
		local t = freshTime()
		local player, model = combatant("Picker", Vector3.zero, t)
		CombatService.setBuild(
			player.UserId,
			CardBuild.new({ Cards.get("Zoomies"), Cards.get("MoonShoes"), Cards.get("TripleJump") } :: any),
			t + 1
		)
		expect(humanoidOf(model).WalkSpeed).toBeCloseTo(16 * 1.2, 5)
		expect(humanoidOf(model).JumpHeight).toBeCloseTo(7.2 * 1.4, 5)
		expect(player:GetAttribute("AirJumps")).toBe(1)
		CombatService.setBuild(player.UserId, CardBuild.new({}), t + 2)
		expect(humanoidOf(model).WalkSpeed).toBe(16)
		expect(player:GetAttribute("AirJumps")).toBe(0)
	end)
end)

describe("CombatService: Banana Drop (#66)", function()
	local BANANA = Cards.get("BananaDrop")

	-- A floor under the rigs: its top is where a standing rig's root (2 studs tall) ends.
	local function floor()
		block(Vector3.new(0, -1.5, 0), Vector3.new(60, 1, 60))
	end

	it("drops a peel on the floor under an accepted dodge with Banana Drop, and none without", function()
		local t = freshTime()
		floor()
		local dropper = carded("Dropper", Vector3.zero, t, { BANANA })
		local plain = combatant("Plain", Vector3.new(20, 0, 0), t)
		expect((dodge(dropper, t))).toBe(true)
		expect((dodge(plain, t))).toBe(true)
		expect(BananaPeels.countOf(dropper.UserId)).toBe(1)
		expect(BananaPeels.countOf(plain.UserId)).toBe(0)
		local _, reason = dodge(dropper, t + 0.01)
		expect(reason).toBe("TooSoon")
		expect(BananaPeels.countOf(dropper.UserId)).toBe(1)
	end)

	it("spins an enemy who steps on it for spinSeconds, then gives the movement cards back", function()
		local t = freshTime()
		floor()
		local dropper, dropperModel = carded("Dropper", Vector3.zero, t, { BANANA })
		dodge(dropper, t)
		moveTo(dropperModel, Vector3.new(10, 0, 0), t)
		local _, victim = carded("Victim", Vector3.new(0, 0, 0), t, { Cards.get("Zoomies") })
		CombatService.step(t + 0.1)
		local humanoid = humanoidOf(victim)
		expect(humanoid.WalkSpeed).toBe(0)
		expect(humanoid.JumpHeight).toBe(0)
		expect(victim:GetAttribute("SpinEndsAt")).toBe(t + 0.1 + 1)
		expect(BananaPeels.countOf(dropper.UserId)).toBe(0)
		expect(humanoidOf(dropperModel).WalkSpeed).toBe(16)

		CombatService.step(t + 1.2)
		expect(humanoid.WalkSpeed).toBeCloseTo(16 * 1.2, 5)
		expect(humanoid.JumpHeight).toBeCloseTo(7.2, 5)
	end)

	it("never makes the dropper slip on their own peel", function()
		local t = freshTime()
		floor()
		local dropper, model = carded("Dropper", Vector3.zero, t, { BANANA })
		dodge(dropper, t)
		CombatService.step(t + 0.1)
		expect(humanoidOf(model).WalkSpeed).toBe(16)
		expect(model:GetAttribute("SpinEndsAt")).toBe(nil)
		expect(BananaPeels.countOf(dropper.UserId)).toBe(1)
	end)

	it("keeps a spinner still through a mid-spin setBuild", function()
		local t = freshTime()
		floor()
		local dropper, dropperModel = carded("Dropper", Vector3.zero, t, { BANANA })
		dodge(dropper, t)
		moveTo(dropperModel, Vector3.new(10, 0, 0), t)
		local victimPlayer, victim = combatant("Victim", Vector3.zero, t)
		CombatService.step(t + 0.1)
		CombatService.setBuild(victimPlayer.UserId, CardBuild.new({ Cards.get("Zoomies") } :: any), t + 0.5)
		expect(humanoidOf(victim).WalkSpeed).toBe(0)
		CombatService.step(t + 1.2)
		expect(humanoidOf(victim).WalkSpeed).toBeCloseTo(16 * 1.2, 5)
	end)

	it("gives a short grace after a spin, so overlapping peels can't chain into a stunlock", function()
		local t = freshTime()
		floor()
		local dropper, dropperModel = carded("Dropper", Vector3.zero, t, { BANANA })
		dodge(dropper, t)
		dodge(dropper, t + DODGE.GapSeconds)
		moveTo(dropperModel, Vector3.new(10, 0, 0), t + DODGE.GapSeconds)
		local _, victim = combatant("Victim", Vector3.zero, t)
		CombatService.step(t + 0.5)
		expect(humanoidOf(victim).WalkSpeed).toBe(0)
		CombatService.step(t + 1.55)
		expect(humanoidOf(victim).WalkSpeed).toBe(16)
		expect(BananaPeels.countOf(dropper.UserId)).toBe(1)
		CombatService.step(t + 1.5 + BananaPeels.Config.SlipGraceSeconds + 0.05)
		expect(humanoidOf(victim).WalkSpeed).toBe(0)
	end)

	it("logs a spin the victim walked out of, but not one they dodged out of", function()
		local t = freshTime()
		floor()
		local dropper, dropperModel = carded("Dropper", Vector3.zero, t, { BANANA })
		dodge(dropper, t)
		moveTo(dropperModel, Vector3.new(20, 0, 0), t)
		local walker, walkerModel = combatant("Walker", Vector3.zero, t)
		CombatService.step(t + 0.1)
		moveTo(walkerModel, Vector3.new(0, 0, 8), t + 0.6)
		CombatService.step(t + 1.2)
		local evidence = CombatService.movementFor(walker.UserId)
		assert(evidence, "expected movement evidence")
		expect(evidence.spins).toBe(1)
		expect(evidence.movedSpins).toBe(1)

		dodge(dropper, t + 4)
		local dodger, dodgerModel = combatant("Dodger", Vector3.new(20, 0, 0), t + 4)
		CombatService.step(t + 4.1)
		expect(humanoidOf(dodgerModel).WalkSpeed).toBe(0)
		expect((dodge(dodger, t + 4.3))).toBe(true)
		moveTo(dodgerModel, Vector3.new(20, 0, 16), t + 4.5)
		CombatService.step(t + 5.2)
		local dodgerEvidence = CombatService.movementFor(dodger.UserId)
		assert(dodgerEvidence, "expected movement evidence")
		expect(dodgerEvidence.spins).toBe(1)
		expect(dodgerEvidence.movedSpins).toBe(0)
	end)

	it("still logs a spin the victim walked out of after a dodge, past the dash's reach", function()
		local t = freshTime()
		floor()
		local dropper, dropperModel = carded("Dropper", Vector3.zero, t, { BANANA })
		dodge(dropper, t)
		moveTo(dropperModel, Vector3.new(25, 0, 0), t)
		local cheat, cheatModel = combatant("Cheat", Vector3.zero, t)
		CombatService.step(t + 0.1)
		expect((dodge(cheat, t + 0.3))).toBe(true)
		moveTo(cheatModel, Vector3.new(0, 0, 24), t + 0.9)
		CombatService.step(t + 1.2)
		local evidence = CombatService.movementFor(cheat.UserId)
		assert(evidence, "expected movement evidence")
		expect(evidence.spins).toBe(1)
		expect(evidence.movedSpins).toBe(1)
	end)

	it("doesn't flag the drift of a victim knocked out mid-spin (the ragdoll slides)", function()
		local t = freshTime()
		floor()
		local dropper, dropperModel = carded("Dropper", Vector3.zero, t, { BANANA })
		dodge(dropper, t)
		moveTo(dropperModel, Vector3.new(0, 0, 20), t)
		local victim, victimModel = combatant("Victim", Vector3.zero, t)
		CombatService.step(t + 0.1)
		expect(humanoidOf(victimModel).WalkSpeed).toBe(0)
		humanoidOf(victimModel).Health = STARTER.Damage
		expect(resolve(dropper, fire(1, Vector3.new(0, 0, 18), Vector3.new(0, 0, -1), t + 0.2), t + 0.2).knockout).toBe(
			true
		)
		moveTo(victimModel, Vector3.new(0, 0, -10), t + 0.9)
		CombatService.step(t + 1.2)
		local evidence = CombatService.movementFor(victim.UserId)
		assert(evidence, "expected movement evidence")
		expect(evidence.spins).toBe(1)
		expect(evidence.movedSpins).toBe(0)
	end)

	it("lets a live enemy slip on a peel a knocked-out body lies on, and the body doesn't use it up", function()
		local t = freshTime()
		floor()
		local dropper, dropperModel = carded("Dropper", Vector3.zero, t, { BANANA })
		local body, bodyModel = combatant("Body", Vector3.new(0, 0, -30), t)
		humanoidOf(bodyModel).Health = STARTER.Damage
		expect(resolve(dropper, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t), t).knockout).toBe(true)
		dodge(dropper, t + 1)
		moveTo(dropperModel, Vector3.new(25, 0, 0), t + 1)
		moveTo(bodyModel, Vector3.zero, t + 1)
		CombatService.step(t + 1.1)
		expect(BananaPeels.countOf(dropper.UserId)).toBe(1)
		local _, live = combatant("Live", Vector3.new(1, 0, 0), t + 1.1)
		CombatService.step(t + 1.2)
		expect(humanoidOf(live).WalkSpeed).toBe(0)
		expect(BananaPeels.countOf(dropper.UserId)).toBe(0)
		local evidence = CombatService.movementFor(body.UserId)
		assert(evidence, "expected movement evidence")
		expect(evidence.spins).toBe(0)
	end)

	it("gives a character that respawns mid-spin its build's stats and no spin", function()
		local t = freshTime()
		floor()
		local dropper, dropperModel = carded("Dropper", Vector3.zero, t, { BANANA })
		dodge(dropper, t)
		moveTo(dropperModel, Vector3.new(25, 0, 0), t)
		local victim, victimModel = carded("Victim", Vector3.zero, t, { Cards.get("Zoomies") })
		CombatService.step(t + 0.1)
		expect(humanoidOf(victimModel).WalkSpeed).toBe(0)
		local respawned = rig("Victim2", Vector3.new(0, 0, 40))
		CombatService.track(victim.UserId, respawned, victim, t + 0.5)
		expect(humanoidOf(respawned).WalkSpeed).toBeCloseTo(16 * 1.2, 5)
		expect(respawned:GetAttribute("SpinEndsAt")).toBe(nil)
		CombatService.step(t + 1.2)
		expect(humanoidOf(respawned).WalkSpeed).toBeCloseTo(16 * 1.2, 5)
	end)

	it("spins a bot that steps on a peel and gives its stats back", function()
		local t = freshTime()
		floor()
		local dropper, dropperModel = carded("Dropper", Vector3.zero, t, { BANANA })
		dodge(dropper, t)
		moveTo(dropperModel, Vector3.new(25, 0, 0), t)
		local bot = rig("Bot", Vector3.zero)
		CombatService.track(-66, bot, nil, t)
		CombatService.sample(t)
		CombatService.step(t + 0.1)
		expect(humanoidOf(bot).WalkSpeed).toBe(0)
		expect(bot:GetAttribute("SpinEndsAt")).toBeCloseTo(t + 0.1 + 1, 5)
		CombatService.step(t + 1.2)
		expect(humanoidOf(bot).WalkSpeed).toBe(16)
		CombatService.untrack(-66)
	end)

	it("clears a player's peels when they leave", function()
		local t = freshTime()
		floor()
		local dropper = carded("Dropper", Vector3.zero, t, { BANANA })
		dodge(dropper, t)
		CombatService.forget(dropper)
		expect(BananaPeels.countOf(dropper.UserId)).toBe(0)
	end)
end)

-- #114: headshots. The server's muzzle sits at the eye line (ChestHeight), so a level shot at a target standing on
-- the same floor goes through its head zone. Only a model with a Head part has a head zone; the rigs above have none.
describe("CombatService: headshots and the head-size hook (#114)", function()
	local function shootLevel(shooter: any, now: number): CombatService.ShotResult
		return resolve(shooter, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), now), now)
	end

	it("does the weapon's headshot multiplier on a shot through the head, and marks the hit", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = headedCombatant("Target", Vector3.new(0, 0, -30), t)
		local before = healthOf(target)
		local result = shootLevel(shooter, t + STARTER_INTERVAL)
		expect(before - healthOf(target)).toBe(STARTER.Damage * STARTER.headshotMultiplier)
		expect(result.kind).toBe("Target")
		expect(result.headshot).toBe(true)
	end)

	it("does plain damage on a body shot", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		-- Standing higher, so the level shot meets the chest.
		local _, target = headedCombatant("Target", Vector3.new(0, CombatConfig.HeadOffset, -30), t)
		local before = healthOf(target)
		local result = shootLevel(shooter, t + STARTER_INTERVAL)
		expect(before - healthOf(target)).toBe(STARTER.Damage)
		expect(result.headshot).toBe(false)
	end)

	it("gives no headshot on a model without a Head part", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -30), t)
		local before = healthOf(target)
		local result = shootLevel(shooter, t + STARTER_INTERVAL)
		expect(before - healthOf(target)).toBe(STARTER.Damage)
		expect(result.headshot).toBe(false)
	end)

	it("grows the server's head zone for the 8 s of a Melon Head, and shows the scale on the model (#106)", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		-- Lower, so the level shot passes above a normal head but inside a 2x one.
		local above = 1.5 * CombatConfig.HeadRadius
		local target, model = headedCombatant("Target", Vector3.new(0, -above, -30), t)
		humanoidOf(model).MaxHealth, humanoidOf(model).Health = 1000, 1000

		local normal = shootLevel(shooter, t + STARTER_INTERVAL)
		expect(normal.headshot).toBe(false)

		local now = t + 2
		AimedCurses.land(target.UserId, Cards.get("MelonHead") :: any, shooter.UserId, now, now + 60)
		CombatService.sample(now)
		expect(model:GetAttribute("HeadScale")).toBe(2)
		-- a shot is judged a moment back, where the shooter saw the target (#309): the old head just after the Curse
		-- lands, the big one while it lasts and just after it ends
		local function headshotAt(id: number, at: number): boolean
			local shot = fire(id, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), at)
			return resolve(shooter, shot, at).headshot
		end
		expect(headshotAt(2, now + 0.05)).toBe(false)
		expect(headshotAt(3, now + 1)).toBe(true)

		CombatService.sample(now + 7.9)
		expect(model:GetAttribute("HeadScale")).toBe(2)
		CombatService.sample(now + 8)
		expect(model:GetAttribute("HeadScale")).toBe(1)
		expect(headshotAt(4, now + 8.05)).toBe(true)
		expect(headshotAt(5, now + 9)).toBe(false)
	end)

	it("puts a Melon Head back when the round ends, and leaves everyone else's head alone (#106)", function()
		local t = freshTime()
		local target, model = headedCombatant("Target", Vector3.new(0, 0, -30), t)
		local _, other = headedCombatant("Other", Vector3.new(0, 0, -60), t)
		AimedCurses.land(target.UserId, Cards.get("MelonHead") :: any, 1, t, t + 60)
		CombatService.sample(t + 0.1)
		expect(model:GetAttribute("HeadScale")).toBe(2)
		AimedCurses.clear()
		CombatService.sample(t + 0.2)
		expect(model:GetAttribute("HeadScale")).toBe(1)
		expect(other:GetAttribute("HeadScale")).toBe(nil)
	end)

	it("caps the 2x last noodle to the head at MaxHitMultiplier", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = headedCombatant("Target", Vector3.new(0, 0, -30), t)
		humanoidOf(target).MaxHealth = 1000
		humanoidOf(target).Health = 1000
		grant(shooter, "NoodleSniper", t)
		local now = t + WeaponConfig.SwapSeconds
		for id = 1, SNIPER.MagSize do
			now += SNIPER_INTERVAL
			CombatService.sample(now)
			local before = healthOf(target)
			local result = resolve(shooter, fire(id, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), now), now)
			local last = id == SNIPER.MagSize
			local expected = SNIPER.Damage * (if last then CombatConfig.MaxHitMultiplier else SNIPER.headshotMultiplier)
			expect(`shot {id} took {before - healthOf(target)}`).toBe(`shot {id} took {expected}`)
			expect(`shot {id} headshot={result.headshot}`).toBe(`shot {id} headshot=true`)
		end
	end)

	-- #205: fires a whole Noodle Sniper magazine built with `cards` at a target `offset` away, long enough after the
	-- shooter spawned for a full Mewing Streak, and returns the health its last noodle took. The target starts a new life
	-- at `health` before every shot; `targetCards` is its own build.
	local HEAD_LEVEL = Vector3.new(0, 0, -30)
	local CHEST_LEVEL = Vector3.new(0, CombatConfig.HeadOffset, -30)
	local function lastNoodle(cards: { any }, offset: Vector3, health: number, targetCards: { any }?): number
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local targetPlayer, target = headedCombatant("Target", offset, t)
		WeaponStats.setBuild(targetPlayer.UserId, CardBuild.new((targetCards or {}) :: any))
		grant(shooter, "NoodleSniper", t, cards)
		local stats = WeaponStats.get(shooter.UserId, "NoodleSniper")
		assert(stats, "expected stats")
		local now = t + 60
		local took = 0
		for id = 1, math.floor(stats.MagSize) do
			now += 1 / stats.FireRate + 0.01
			CombatService.track(targetPlayer.UserId, target, targetPlayer, now) -- a fresh life: a full shield again
			settle(now)
			humanoidOf(target).MaxHealth = health
			humanoidOf(target).Health = health
			resolve(shooter, fire(id, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), now), now)
			took = health - healthOf(target)
		end
		return took
	end

	it("leaves a full health player standing after a last noodle to the head with Extra Crispy (#205)", function()
		-- 35 x 1.15 x 2.5 = 100.6 without the cap
		expect(lastNoodle({ Cards.get("ExtraCrispy") }, HEAD_LEVEL, 100)).toBe(CombatConfig.MaxHitDamage)
	end)

	it("counts a full Mewing Streak inside the cap, on a body hit too (#205)", function()
		-- 35 x 1.15 x 2 x 1.3 = 104.7 without the cap
		local cards = { Cards.get("ExtraCrispy"), Cards.get("MewingStreak") }
		expect(lastNoodle(cards, CHEST_LEVEL, 100)).toBe(CombatConfig.MaxHitDamage)
	end)

	it("holds for three copies of every Upgrade at once (#205)", function()
		local cards = {}
		for _, card in Cards.all() do
			if card.type == "Upgrade" and card.effects[1].kind ~= "weapon" then
				for _ = 1, 3 do
					table.insert(cards, card)
				end
			end
		end
		expect(lastNoodle(cards, HEAD_LEVEL, 1000)).toBe(CombatConfig.MaxHitDamage)
	end)

	it("holds far away with Rocket Noodles too (#310)", function()
		-- 35 x 1.45 x 2.5 = 126.9 without the cap
		local far = Vector3.new(0, 0, -100)
		expect(lastNoodle({ Cards.get("RocketNoodles") }, far, 100)).toBe(CombatConfig.MaxHitDamage)
	end)

	it("leaves a hit under the cap as it is (#205)", function()
		expect(lastNoodle({ Cards.get("ExtraCrispy") }, CHEST_LEVEL, 100)).toBeCloseTo(SNIPER.Damage * 1.15 * 2, 3)
	end)

	it("caps the hit before the shield takes its part (#205)", function()
		local bubble = Cards.get("BubbleWrapArmor") :: any
		local shield = CardBuild.new({ bubble }).shield
		expect(shield).toBeGreaterThan(0)
		expect(lastNoodle({ Cards.get("ExtraCrispy") }, HEAD_LEVEL, 100, { bubble })).toBe(
			CombatConfig.MaxHitDamage - shield
		)
	end)

	it("doesn't cap a map hazard, which keeps its own damage (#205)", function()
		local t = freshTime()
		local victim, model = combatant("Victim", Vector3.new(0, 0, -30), t)
		humanoidOf(model).MaxHealth = 1000
		humanoidOf(model).Health = 1000
		local damage = CombatConfig.MaxHitDamage + 50
		CombatService.hazardHits("FoodLauncher", damage, BASE, t, { { victim = victim.UserId } } :: any)
		expect(1000 - healthOf(model)).toBe(damage)
	end)

	-- #115: HitLanded carries the damage, so the shooter's client can pop a headshot's number.
	it("sends a headshot's damage with the hit (#115)", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		headedCombatant("Target", HEAD_LEVEL, t)
		shootLevel(shooter, t + STARTER_INTERVAL)
		expect(#landed).toBe(1)
		expect(landed[1].headshot).toBe(true)
		expect(landed[1].damage).toBe(STARTER.Damage * STARTER.headshotMultiplier)
	end)

	it("sends a body hit's damage too, with the shooter's Mewing Streak in it (#115)", function()
		local t = freshTime()
		local shooter = carded("Shooter", Vector3.zero, t, { STREAK })
		headedCombatant("Target", CHEST_LEVEL, t)
		local now = t + 6 -- 6 s unhit: +10%
		CombatService.sample(now)
		shootLevel(shooter, now)
		expect(#landed).toBe(1)
		expect(landed[1].headshot).toBe(nil)
		expect(landed[1].damage).toBeCloseTo(STARTER.Damage * 1.1, 6)
	end)

	it("sends the capped damage, the part the victim's shield took included (#115)", function()
		-- 35 x 1.15 x 2.5 = 100.6 without the cap, and the health loses less: Bubble Wrap Armor takes its part first
		lastNoodle({ Cards.get("ExtraCrispy") }, HEAD_LEVEL, 100, { Cards.get("BubbleWrapArmor") })
		local last = landed[#landed]
		expect(last.shieldLeft).toBe(0)
		expect(last.damage).toBe(CombatConfig.MaxHitDamage)
	end)

	it("sends the whole hit on a knockout, not only the health that was left (#115)", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local _, target = headedCombatant("Target", HEAD_LEVEL, t)
		humanoidOf(target).Health = 1
		local result = shootLevel(shooter, t + STARTER_INTERVAL)
		expect(result.knockout).toBe(true)
		expect(landed[1].damage).toBe(STARTER.Damage * STARTER.headshotMultiplier)
	end)

	-- #307: a skin's body carries the head height the server measured on its model (attribute HeadOffset). Combat reads
	-- it once, when the body is tracked. A level shot passes `height` above this target's root.
	local function stamped(value: any, height: number, now: number): (any, Model)
		local model = rig("Target", Vector3.new(0, CombatConfig.ChestHeight - height, -30))
		local head = Instance.new("Part")
		head.Name = "Head"
		head.Anchored = true
		head.CanCollide = false
		head.Position = BASE + Vector3.new(0, 40, 0) -- the live head is somewhere else: combat must not read it
		head.Parent = model
		model:SetAttribute("HeadOffset", value)
		local player = fakePlayer(model)
		CombatService.track(player.UserId, model, player, now)
		settle(now)
		return player, model
	end

	it("judges headshots at the body's own head height (#307)", function()
		local cases = {
			{ height = 0.75, headshot = true },
			{ height = 0.75 + 0.7, headshot = false }, -- the air over the head
			{ height = 0.05, headshot = false }, -- under the neck
		}
		for _, case in cases do
			local t = freshTime()
			local shooter = combatant("Shooter", Vector3.zero, t)
			local target = stamped(0.75, case.height, t)
			local result = shootLevel(shooter, t + STARTER_INTERVAL)
			expect(`{case.height}: {result.headshot}`).toBe(`{case.height}: {case.headshot}`)
			CombatService.untrack(target.UserId)
			CombatService.untrack(shooter.UserId)
		end
	end)

	it("reads the head height once: a later change on the live body does nothing (#307)", function()
		local t = freshTime()
		local shooter = combatant("Shooter", Vector3.zero, t)
		local target, model = stamped(0.75, 0.75, t)
		model:SetAttribute("HeadOffset", 2.4)
		expect(CombatService.headOffset(target.UserId)).toBe(0.75)
		expect(shootLevel(shooter, t + STARTER_INTERVAL).headshot).toBe(true)
	end)

	it("uses the default head height for a body with none, or a broken one (#307)", function()
		for _, value in { "high", 0 / 0, math.huge } :: { any } do
			local target = stamped(value, 0, freshTime())
			expect(CombatService.headOffset(target.UserId)).toBe(CombatConfig.HeadOffset)
			CombatService.untrack(target.UserId)
		end
		local bare = combatant("Bare", Vector3.zero, freshTime())
		expect(CombatService.headOffset(bare.UserId)).toBe(CombatConfig.HeadOffset)
		expect(CombatService.headOffset(-12345)).toBe(CombatConfig.HeadOffset) -- nobody
	end)
end)

describe("CombatService.freeze (#244)", function()
	local BANANA = Cards.get("BananaDrop")

	-- Someone standing on another player's peel, at BASE.
	local function onPeel(t: number): (any, Model)
		block(Vector3.new(0, -1.5, 0), Vector3.new(60, 1, 60))
		local dropper, dropperModel = combatant("Dropper", Vector3.zero, t)
		CombatService.setBuild(dropper.UserId, CardBuild.new({ BANANA } :: any), t)
		CombatService.dodge(dropper, { direction = Vector3.xAxis }, t)
		local root = dropperModel:FindFirstChild("HumanoidRootPart") :: BasePart
		root.Position = BASE + Vector3.new(20, 0, 0)
		return combatant("Victim", Vector3.zero, t)
	end

	it("stops walking and jumping until it ends, and says so on the character", function()
		local t = freshTime()
		local player, model = combatant("Cold", Vector3.zero, t)
		expect(CombatService.freeze(player.UserId, t, 0.75)).toBe(true)
		expect(humanoidOf(model).WalkSpeed).toBe(0)
		expect(humanoidOf(model).JumpHeight).toBe(0)
		expect(model:GetAttribute("FrozenUntil")).toBe(t + 0.75)
		CombatService.step(t + 0.7)
		expect(humanoidOf(model).WalkSpeed).toBe(0)
		CombatService.step(t + 0.76)
		expect(humanoidOf(model).WalkSpeed).toBe(16)
		expect(humanoidOf(model).JumpHeight).toBeCloseTo(7.2, 5)
		expect(model:GetAttribute("FrozenUntil")).toBeNil()
	end)

	it("still lets them shoot", function()
		local t = freshTime()
		local player = combatant("Cold", Vector3.zero, t)
		local _, target = combatant("Target", Vector3.new(0, 0, -10), t)
		CombatService.freeze(player.UserId, t, 0.75)
		CombatService.request(player, fire(1, Vector3.new(0, 0, -2), Vector3.new(0, 0, -1), t + 0.1), t + 0.1)
		CombatService.step(t + 0.5)
		expect(healthOf(target)).toBe(100 - STARTER.Damage)
	end)

	it("misses a dodging, spawn-protected or knocked-out body", function()
		local t = freshTime()
		local dodger, dodgerModel = combatant("Dodger", Vector3.zero, t)
		CombatService.dodge(dodger, { direction = Vector3.xAxis }, t)
		expect(CombatService.freeze(dodger.UserId, t + 0.01, 0.75)).toBe(false)
		expect(humanoidOf(dodgerModel).WalkSpeed).toBe(16)
		local fresh, freshModel = combatant("Fresh", Vector3.new(10, 0, 0), t)
		Instance.new("ForceField").Parent = freshModel
		expect(CombatService.freeze(fresh.UserId, t, 0.75)).toBe(false)
		local out, outModel = combatant("Out", Vector3.new(20, 0, 0), t)
		humanoidOf(outModel).Health = 0
		expect(CombatService.freeze(out.UserId, t, 0.75)).toBe(false)
		expect(CombatService.freeze(-4242, t, 0.75)).toBe(false)
	end)

	it("breaks on a dodge, with the movement cards back", function()
		local t = freshTime()
		local player, model = combatant("Cold", Vector3.zero, t)
		CombatService.setBuild(player.UserId, CardBuild.new({ Cards.get("Zoomies") } :: any), t)
		CombatService.freeze(player.UserId, t, 0.75)
		expect((CombatService.dodge(player, { direction = Vector3.xAxis }, t + 0.2))).toBe(true)
		expect(humanoidOf(model).WalkSpeed).toBeCloseTo(16 * 1.2, 5)
		expect(model:GetAttribute("FrozenUntil")).toBeNil()
	end)

	it("holds through a mid-freeze setBuild and a change in wins behind", function()
		local t = freshTime()
		local player, model = combatant("Cold", Vector3.zero, t)
		CombatService.freeze(player.UserId, t, 0.75)
		CombatService.setBuild(player.UserId, CardBuild.new({ Cards.get("Zoomies") } :: any), t + 0.1)
		expect(humanoidOf(model).WalkSpeed).toBe(0)
		CombatService.setWinsBehind(player.UserId, 1)
		expect(humanoidOf(model).WalkSpeed).toBe(0)
		CombatService.setWinsBehind(player.UserId, 0)
	end)

	it("with a banana slip holds until the later end", function()
		local t = freshTime()
		local player, model = onPeel(t)
		CombatService.step(t + 0.1) -- slips: spinning until t + 1.1
		CombatService.freeze(player.UserId, t + 0.8, 0.75) -- frozen until t + 1.55
		CombatService.step(t + 1.2)
		expect(humanoidOf(model).WalkSpeed).toBe(0)
		CombatService.step(t + 1.6)
		expect(humanoidOf(model).WalkSpeed).toBe(16)
	end)

	it("with a banana slip breaks on a dodge, but the slip runs on", function()
		local t = freshTime()
		local player, model = onPeel(t)
		CombatService.step(t + 0.1)
		CombatService.freeze(player.UserId, t + 0.2, 0.75)
		CombatService.dodge(player, { direction = Vector3.xAxis }, t + 0.3)
		expect(model:GetAttribute("FrozenUntil")).toBeNil()
		expect(humanoidOf(model).WalkSpeed).toBe(0)
		CombatService.step(t + 1.2)
		expect(humanoidOf(model).WalkSpeed).toBe(16)
	end)

	it("can't be chained into a slip: none while frozen, nor for the grace after", function()
		local t = freshTime()
		local player, model = onPeel(t)
		CombatService.freeze(player.UserId, t + 0.05, 0.75) -- thaws at t + 0.8
		CombatService.step(t + 0.1)
		expect(model:GetAttribute("SpinEndsAt")).toBeNil()
		CombatService.step(t + 0.9)
		expect(humanoidOf(model).WalkSpeed).toBe(16)
		CombatService.step(t + 0.8 + BananaPeels.Config.SlipGraceSeconds + 0.05)
		expect(model:GetAttribute("SpinEndsAt")).never.toBeNil()
	end)

	it("thaws everyone at once when a round ends, but leaves a spin running", function()
		local t = freshTime()
		local player, model = combatant("Cold", Vector3.new(10, 0, 0), t)
		local slipped, slippedModel = onPeel(t)
		CombatService.step(t + 0.1)
		CombatService.freeze(player.UserId, t + 0.1, 0.75)
		CombatService.freeze(slipped.UserId, t + 0.1, 0.75)
		CombatService.thawAll(t + 0.2)
		expect(humanoidOf(model).WalkSpeed).toBe(16)
		expect(model:GetAttribute("FrozenUntil")).toBeNil()
		expect(humanoidOf(slippedModel).WalkSpeed).toBe(0)
	end)

	it("doesn't follow someone into their next life, and freezes a bot too", function()
		local t = freshTime()
		local player = combatant("Cold", Vector3.zero, t)
		CombatService.freeze(player.UserId, t, 0.75)
		local respawned = rig("Cold2", Vector3.new(0, 0, 40))
		CombatService.track(player.UserId, respawned, player, t + 0.2)
		expect(humanoidOf(respawned).WalkSpeed).toBe(16)
		expect(respawned:GetAttribute("FrozenUntil")).toBeNil()
		local bot = rig("Bot", Vector3.new(20, 0, 0))
		CombatService.track(-1077, bot, nil, t)
		CombatService.sample(t)
		expect(CombatService.freeze(-1077, t, 0.75)).toBe(true)
		expect(humanoidOf(bot).WalkSpeed).toBe(0)
		CombatService.untrack(-1077)
	end)
end)

return nil
