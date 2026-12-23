--!strict
-- Food launchers (#84) end to end on the server: CombatService.hazardHits (flat damage through the victim's rules:
-- i-frames, shield, Mewing Streak restart; no attacker cards) and FoodLauncherService on a spec map loaded through
-- MapService (plates, arm delay, wind-up, flight, cooldown, the ring, round end, map change). Bodies are injected
-- rigs tracked by combat with made-up ids, and time is passed in, so nothing waits. How it looks is feel's (#84's
-- hand-off) and is checked in Studio.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local Cards = require(ReplicatedStorage.Shared.Cards)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local DodgeRules = require(ReplicatedStorage.Shared.Weapons.DodgeRules)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local CombatService = require(ServerScriptService.Server.Combat.CombatService)
local WeaponStats = require(ServerScriptService.Server.Combat.WeaponStats)
local MapService = require(ServerScriptService.Server.Maps.MapService)
local FoodLauncherService = require(ServerScriptService.Server.Interactives.FoodLauncherService)
local LauncherRules = require(ServerScriptService.Server.Interactives.LauncherRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach
local afterAll = JestGlobals.afterAll

local C = Config.FoodLauncher
local STARTER = WeaponConfig.Weapons[WeaponConfig.DefaultWeaponId] -- everyone spawns with it (#177)
local BASE = Vector3.new(7000, 50, 0)
local WEAPON = C.WeaponId

local models: { Instance } = {}
local players: { any } = {}
local nextUserId = 840000
local clock = 90000

local function freshTime(): number
	clock += 1000
	return clock
end

local function rig(name: string, at: Vector3): Model
	local model = Instance.new("Model")
	model.Name = name
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.CanCollide = false
	root.Size = Vector3.new(2, 2, 1)
	root.Position = at
	root.Parent = model
	Instance.new("Humanoid").Parent = model
	model.PrimaryPart = root
	model.Parent = workspace
	table.insert(models, model)
	return model
end

local function fakePlayer(character: Model?): any
	nextUserId += 1
	local attributes = {}
	local player = {
		UserId = nextUserId,
		Character = character,
		GetNetworkPing = function(_self)
			return 0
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

-- A tracked combatant at `at` (world), optionally with cards.
local function combatant(name: string, at: Vector3, now: number, cards: { any }?): (any, Model)
	local model = rig(name, at)
	local player = fakePlayer(model)
	if cards then
		WeaponStats.setBuild(player.UserId, CardBuild.new(cards :: any))
	end
	CombatService.track(player.UserId, model, player, now)
	CombatService.sample(now)
	return player, model
end

local function humanoidOf(model: Model): Humanoid
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	assert(humanoid, `{model.Name} has no Humanoid`)
	return humanoid
end

local function healthOf(model: Model): number
	return humanoidOf(model).Health
end

local function upgrade(id: string, effects: { any }): any
	return { id = id, name = id, rarity = "Mid", type = "Upgrade", target = "Self", text = id, effects = effects }
end
local WRAP = upgrade("Wrap", { { kind = "shield", amount = 30 } })
local STREAK = upgrade("Streak", { { kind = "streak", everySeconds = 3, bonus = 0.05, maxBonus = 0.3 } })
local BIG_DAMAGE = upgrade("BigDamage", { { kind = "stat", stat = "Damage", mul = 2 } })

local function listen(): ({ { any } }, () -> ())
	local calls: { { any } } = {}
	local disconnect = CombatService.onKnockout(function(victim: number, attacker: number?, weaponId: string?)
		table.insert(calls, { victim :: any, attacker or 0, weaponId or "" })
	end)
	return calls, disconnect
end

afterEach(function()
	for _, player in players do
		CombatService.forget(player)
	end
	table.clear(players)
	for _, model in models do
		model:Destroy()
	end
	table.clear(models)
end)

describe("CombatService.hazardHits", function()
	it("takes a flat Damage off each victim, whatever the attacker's cards", function()
		local t = freshTime()
		local stepper, stepperModel = combatant("Stepper", BASE, t, { BIG_DAMAGE, STREAK, Cards.get("VampireFangs") })
		humanoidOf(stepperModel).Health = 50
		local victim, target = combatant("Victim", BASE + Vector3.new(10, 0, 0), t)
		local later = t + 20 -- a long Mewing Streak on the stepper
		local outcomes = CombatService.hazardHits(
			WEAPON,
			C.Damage,
			BASE,
			later,
			{ { victim = victim.UserId, attacker = stepper.UserId } }
		)
		expect(outcomes[victim.UserId]).toBe("Hit")
		expect(healthOf(target)).toBe(100 - C.Damage)
		expect(healthOf(stepperModel)).toBe(50) -- no Vampire Fangs heal
	end)

	it("lets the victim's shield take it first and publishes what is left", function()
		local t = freshTime()
		local victim, target = combatant("Victim", BASE, t, { WRAP })
		CombatService.hazardHits(WEAPON, C.Damage, BASE, t + 1, { { victim = victim.UserId, attacker = nil } })
		expect(healthOf(target)).toBe(100)
		expect(victim:GetAttribute("Shield")).toBe(30 - C.Damage)
		CombatService.hazardHits(WEAPON, C.Damage, BASE, t + 20, { { victim = victim.UserId, attacker = nil } })
		expect(healthOf(target)).toBe(100 - (C.Damage - (30 - C.Damage)))
		expect(victim:GetAttribute("Shield")).toBe(0)
	end)

	it("tells the onHit listeners each victim with the ring's centre, before a dodge (#158 bot flinches)", function()
		local calls: { { victim: number, position: Vector3, lethal: boolean } } = {}
		local disconnect = CombatService.onHit(function(victim: number, position: Vector3, lethal: boolean)
			table.insert(calls, { victim = victim, position = position, lethal = lethal })
		end)
		local t = freshTime()
		local victim = combatant("Victim", BASE + Vector3.new(3, 0, 0), t)
		local dodger = combatant("Dodger", BASE + Vector3.new(-3, 0, 0), t)
		expect((CombatService.dodge(dodger, { direction = Vector3.new(1, 0, 0) }, t))).toBe(true)
		CombatService.hazardHits(WEAPON, C.Damage, BASE, t + DodgeRules.Config.IFrameSeconds / 2, {
			{ victim = victim.UserId, attacker = nil },
			{ victim = dodger.UserId, attacker = nil },
		})
		disconnect()
		expect(#calls).toBe(1)
		expect(calls[1].victim).toBe(victim.UserId)
		expect(calls[1].position).toBe(BASE)
		expect(calls[1].lethal).toBe(false)
	end)

	it("does nothing inside a dodge's i-frames", function()
		local t = freshTime()
		local victim, target = combatant("Victim", BASE, t)
		expect((CombatService.dodge(victim, { direction = Vector3.new(1, 0, 0) }, t))).toBe(true)
		local outcomes = CombatService.hazardHits(
			WEAPON,
			C.Damage,
			BASE,
			t + DodgeRules.Config.IFrameSeconds / 2,
			{ { victim = victim.UserId, attacker = nil } }
		)
		expect(outcomes[victim.UserId]).toBe("Dodged")
		expect(healthOf(target)).toBe(100)
	end)

	it("restarts the victim's Mewing Streak", function()
		local t = freshTime()
		local streaker = combatant("Streaker", BASE, t, { STREAK, WRAP })
		local _, dummy = combatant("Dummy", BASE + Vector3.new(30, 0, 0), t)
		local now = t + 6 -- 6 s unhit: +10%, but the launcher hit restarts the count
		CombatService.sample(now)
		CombatService.hazardHits(WEAPON, C.Damage, BASE, now, { { victim = streaker.UserId, attacker = nil } })
		local payload =
			{ shotId = 1, origin = BASE + Vector3.new(2, 0, 0), direction = Vector3.new(1, 0, 0), firedAt = now }
		expect((CombatService.request(streaker, payload, now))).toBe(true)
		CombatService.step(now + 1)
		expect(100 - healthOf(dummy)).toBeCloseTo(STARTER.Damage, 6)
	end)

	it("skips a target under spawn protection, knocked out or not tracked", function()
		local t = freshTime()
		local guarded, guardedModel = combatant("Guarded", BASE, t)
		Instance.new("ForceField").Parent = guardedModel
		local down, downModel = combatant("Down", BASE + Vector3.new(5, 0, 0), t)
		humanoidOf(downModel).Health = 0
		local outcomes = CombatService.hazardHits(WEAPON, C.Damage, BASE, t + 1, {
			{ victim = guarded.UserId, attacker = nil },
			{ victim = down.UserId, attacker = nil },
			{ victim = -123456, attacker = nil },
		})
		expect(outcomes[guarded.UserId]).toBe("Missed")
		expect(outcomes[down.UserId]).toBe("Missed")
		expect(outcomes[-123456]).toBe("Missed")
		expect(healthOf(guardedModel)).toBe(100)
	end)

	it("ignores damage that isn't a finite number of 0 or more", function()
		local t = freshTime()
		local victim, target = combatant("Victim", BASE, t)
		for _, bad in { 0 / 0, math.huge, -5 } do
			CombatService.hazardHits(WEAPON, bad, BASE, t + 1, { { victim = victim.UserId, attacker = nil } })
		end
		expect(healthOf(target)).toBe(100)
	end)

	it("reports a knockout to listeners with the credited attacker and the weapon id, once per life", function()
		local calls, disconnect = listen()
		local t = freshTime()
		local stepper = combatant("Stepper", BASE, t)
		local victim, target = combatant("Victim", BASE + Vector3.new(4, 0, 0), t)
		local lone, loneModel = combatant("Lone", BASE + Vector3.new(8, 0, 0), t)
		humanoidOf(target).Health = C.Damage
		humanoidOf(loneModel).Health = 1
		local outcomes = CombatService.hazardHits(WEAPON, C.Damage, BASE, t + 1, {
			{ victim = victim.UserId, attacker = stepper.UserId },
			{ victim = lone.UserId, attacker = nil },
		})
		CombatService.hazardHits(
			WEAPON,
			C.Damage,
			BASE,
			t + 2,
			{ { victim = victim.UserId, attacker = stepper.UserId } }
		)
		disconnect()
		expect(outcomes[victim.UserId]).toBe("Knockout")
		expect(outcomes[lone.UserId]).toBe("Knockout")
		expect(target:GetAttribute("Ragdolled")).toBe(true)
		expect(calls).toEqual({ { victim.UserId, stepper.UserId, WEAPON }, { lone.UserId, 0, WEAPON } })
	end)
end)

describe("CombatService.hazardHits HitLanded", function()
	it(
		"sends each victim a HitLanded at their own body, with shotId 0, the weapon id and the credited attacker",
		function()
			local t = freshTime()
			local stepper = combatant("Stepper", BASE + Vector3.new(0, 0, -40), t)
			local victim, target = combatant("Victim", BASE + Vector3.new(3, 0, 0), t)
			local _, otherModel = combatant("Other", BASE + Vector3.new(-5, 0, 2), t)
			local other = players[#players]
			local _, landed = CombatService.hazardHits(WEAPON, C.Damage, BASE, t + 1, {
				{ victim = victim.UserId, attacker = stepper.UserId },
				{ victim = other.UserId, attacker = nil },
			})
			expect(#landed).toBe(2)
			expect(landed[1].shotId).toBe(0)
			expect(landed[1].from).toBe(BASE) -- #158: the flinch side comes from the ring's centre
			expect(landed[1].weaponId).toBe(WEAPON)
			expect(landed[1].attacker).toBe(stepper.UserId)
			expect(landed[1].victim).toBe(victim.UserId)
			expect((landed[1].position - (target.PrimaryPart :: BasePart).Position).Magnitude < 1e-3).toBe(true)
			expect(landed[2].attacker).toBe(0)
			expect(landed[2].victim).toBe(other.UserId)
			expect((landed[2].position - (otherModel.PrimaryPart :: BasePart).Position).Magnitude < 1e-3).toBe(true)
		end
	)

	it("credits nobody once the attacker has left (combat forgot them: quit, or MENU, #135)", function()
		local calls, disconnect = listen()
		local t = freshTime()
		local stepper = combatant("Stepper", BASE + Vector3.new(0, 0, -40), t)
		local victim, target = combatant("Victim", BASE, t)
		humanoidOf(target).Health = C.Damage
		CombatService.forget(stepper)
		local outcomes, landed = CombatService.hazardHits(
			WEAPON,
			C.Damage,
			BASE,
			t + 1,
			{ { victim = victim.UserId, attacker = stepper.UserId } }
		)
		disconnect()
		expect(outcomes[victim.UserId]).toBe("Knockout")
		expect(landed[1].attacker).toBe(0)
		expect(calls).toEqual({ { victim.UserId, 0, WEAPON } })
	end)
end)

-- A spec map with one launcher, loaded through MapService, and a stray launcher outside it.
local folder = Instance.new("Folder")
folder.Name = "LauncherSpecMaps"

local function taggedPart(parent: Instance, tag: string, name: string, position: Vector3): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = Vector3.new(2, 3, 2)
	part.Position = position
	CollectionService:AddTag(part, tag)
	part.Parent = parent
	return part
end

-- Launcher at BASE (its floor is BASE.Y - 1.5), target 45 studs along +z, plate 5 studs toward it.
local LAUNCHER_AT = BASE
local FLOOR_Y = BASE.Y - 1.5
local TARGET = Vector3.new(BASE.X, FLOOR_Y, BASE.Z + 45)
local PLATE = Vector3.new(BASE.X, FLOOR_Y, BASE.Z + 5)

local function specMap(name: string, withMarkers: boolean, spawnAt: Vector3?): Model
	local model = Instance.new("Model")
	model.Name = name
	local launcher = taggedPart(model, "Interactive", "FoodLauncher_Spec", LAUNCHER_AT)
	launcher:SetAttribute("Kind", "FoodLauncher")
	if withMarkers then
		local plate = Instance.new("Part")
		plate.Name = "Plate"
		plate.Anchored = true
		plate.CanCollide = false
		plate.Size = Vector3.new(6, 0.2, 6)
		plate.Position = PLATE
		plate.Parent = launcher
		local target = Instance.new("Attachment")
		target.Name = "Target"
		target.Parent = launcher
		target.WorldPosition = TARGET
	end
	local other = taggedPart(model, "Interactive", "NotALauncher", BASE + Vector3.new(0, 0, -50))
	other:SetAttribute("Kind", "Trampoline")
	taggedPart(model, "Spawn", "Pad", spawnAt or (BASE + Vector3.new(80, -1.5, 0)))
	return model
end

-- Loads `model` as the only map in the folder, so the rotation has nothing else to pick.
local function loadMap(model: Model)
	folder:ClearAllChildren()
	model.Parent = folder
	MapService.useFolder(folder)
	MapService.loadForMatch(model.Name)
end

local function body(id: number, position: Vector3): LauncherRules.Body
	return { id = id, position = position }
end

local bodies: { LauncherRules.Body } = {}
FoodLauncherService.useBodies(function()
	return bodies
end)
local fired: { any } = {}
local stopFired = FoodLauncherService.onFired(function(payload)
	table.insert(fired, payload)
end)

afterAll(function()
	stopFired()
	FoodLauncherService.endRound()
	FoodLauncherService.useBodies(nil)
	MapService.unload()
	MapService.useFolder(nil)
	folder:Destroy()
end)

local function liveLauncher(): BasePart
	for _, part in CollectionService:GetTagged("Interactive") do
		if part.Name == "FoodLauncher_Spec" and MapService.contains(part) and part:IsA("BasePart") then
			return part
		end
	end
	error("no launcher on the loaded map")
end

describe("FoodLauncherService", function()
	local stray = taggedPart(workspace, "Interactive", "FoodLauncher_Stray", BASE + Vector3.new(0, 0, 300))
	stray:SetAttribute("Kind", "FoodLauncher")
	table.insert(models, stray) -- destroyed after the first test: it is never live anyway

	it("ignores launchers outside the loaded map, and plates before the arm delay", function()
		loadMap(specMap("LauncherSpecA", true))
		local t = freshTime()
		table.clear(fired)
		FoodLauncherService.beginRound(t)
		expect(liveLauncher():GetAttribute("ReadyAt")).toBe(t + C.ArmDelaySeconds)
		-- someone on the map launcher's plate, and someone on the stray launcher's fallback plate (30 studs out)
		bodies = { body(1, PLATE + Vector3.new(0, 3, 0)), body(2, Vector3.new(BASE.X, FLOOR_Y + 3, BASE.Z + 305)) }
		FoodLauncherService.step(t + C.ArmDelaySeconds - 0.2)
		expect(#fired).toBe(0)
		FoodLauncherService.step(t + C.ArmDelaySeconds)
		expect(#fired).toBe(1)
		expect(fired[1].launcherId).toBe("FoodLauncher_Spec")
		FoodLauncherService.endRound()
	end)

	it("winds up, lands in the ring at the landing time, and hits who is inside only", function()
		local t = freshTime()
		local stepper, stepperModel = combatant("Stepper", PLATE + Vector3.new(0, 3, 0), t)
		local inside, insideModel = combatant("Inside", TARGET + Vector3.new(C.HitRadius - 1, 3, 0), t)
		local outside, outsideModel = combatant("Outside", TARGET + Vector3.new(C.HitRadius + 1, 3, 0), t)
		table.clear(fired)
		FoodLauncherService.beginRound(t)
		local armed = t + C.ArmDelaySeconds
		bodies = {
			body(stepper.UserId, (stepperModel.PrimaryPart :: BasePart).Position),
			body(inside.UserId, (insideModel.PrimaryPart :: BasePart).Position),
			body(outside.UserId, (outsideModel.PrimaryPart :: BasePart).Position),
		}
		FoodLauncherService.step(armed)
		expect(#fired).toBe(1)
		local payload = fired[1]
		expect(payload.steppedAt).toBe(armed)
		expect(payload.firesAt).toBe(armed + C.WindUpSeconds)
		expect(payload.landsAt).toBe(armed + C.WindUpSeconds + C.FlightSeconds)
		expect(payload.readyAt).toBe(armed + C.WindUpSeconds + C.CooldownSeconds)
		expect(payload.radius).toBe(C.HitRadius)
		expect((payload.landing - TARGET).Magnitude < 1e-3).toBe(true)
		expect(liveLauncher():GetAttribute("ReadyAt")).toBe(payload.readyAt)

		FoodLauncherService.step(payload.landsAt - 0.05)
		expect(healthOf(insideModel)).toBe(100)
		FoodLauncherService.step(payload.landsAt)
		expect(healthOf(insideModel)).toBe(100 - C.Damage)
		expect(healthOf(outsideModel)).toBe(100)
		expect(healthOf(stepperModel)).toBe(100)
		FoodLauncherService.step(payload.landsAt + 1)
		expect(healthOf(insideModel)).toBe(100 - C.Damage) -- once
		FoodLauncherService.endRound()
	end)

	it("waits out the cooldown from the launch before the plate works again", function()
		local t = freshTime()
		table.clear(fired)
		FoodLauncherService.beginRound(t)
		bodies = { body(1, PLATE + Vector3.new(0, 3, 0)) }
		local armed = t + C.ArmDelaySeconds
		FoodLauncherService.step(armed)
		local readyAt = fired[1].readyAt
		FoodLauncherService.step(fired[1].landsAt)
		FoodLauncherService.step(readyAt - 0.2)
		expect(#fired).toBe(1)
		FoodLauncherService.step(readyAt + 0.01)
		expect(#fired).toBe(2)
		FoodLauncherService.endRound()
	end)

	it("drops a landing still in the air when the round ends, and turns the plate off", function()
		local t = freshTime()
		local victim, victimModel = combatant("Victim", TARGET + Vector3.new(0, 3, 0), t)
		table.clear(fired)
		FoodLauncherService.beginRound(t)
		bodies = { body(1, PLATE + Vector3.new(0, 3, 0)), body(victim.UserId, TARGET + Vector3.new(0, 3, 0)) }
		FoodLauncherService.step(t + C.ArmDelaySeconds)
		local landsAt = fired[1].landsAt
		FoodLauncherService.endRound()
		FoodLauncherService.step(landsAt + 1)
		expect(healthOf(victimModel)).toBe(100)
		expect(liveLauncher():GetAttribute("ReadyAt")).toBe(0)
	end)

	it("credits the knockout to whoever stepped on the plate", function()
		local calls, disconnect = listen()
		local t = freshTime()
		local stepper = combatant("Stepper", PLATE + Vector3.new(0, 3, 0), t)
		local victim, victimModel = combatant("Victim", TARGET + Vector3.new(0, 3, 0), t)
		humanoidOf(victimModel).Health = C.Damage
		table.clear(fired)
		FoodLauncherService.beginRound(t)
		bodies =
			{ body(stepper.UserId, PLATE + Vector3.new(0, 3, 0)), body(victim.UserId, TARGET + Vector3.new(0, 3, 0)) }
		FoodLauncherService.step(t + C.ArmDelaySeconds)
		FoodLauncherService.step(fired[1].landsAt)
		disconnect()
		FoodLauncherService.endRound()
		expect(calls).toEqual({ { victim.UserId, stepper.UserId, WEAPON } })
	end)

	it("hits a stepper standing in their own ring, and credits nobody with the knockout", function()
		local calls, disconnect = listen()
		local t = freshTime()
		local stepper, stepperModel = combatant("Stepper", PLATE + Vector3.new(0, 3, 0), t)
		table.clear(fired)
		FoodLauncherService.beginRound(t)
		bodies = { body(stepper.UserId, PLATE + Vector3.new(0, 3, 0)) }
		FoodLauncherService.step(t + C.ArmDelaySeconds)
		local first = fired[1]
		bodies = { body(stepper.UserId, TARGET + Vector3.new(0, 3, 0)) } -- walked into the ring
		FoodLauncherService.step(first.landsAt)
		expect(healthOf(stepperModel)).toBe(100 - C.Damage)
		humanoidOf(stepperModel).Health = C.Damage
		bodies = { body(stepper.UserId, PLATE + Vector3.new(0, 3, 0)) }
		FoodLauncherService.step(first.readyAt)
		bodies = { body(stepper.UserId, TARGET + Vector3.new(0, 3, 0)) }
		FoodLauncherService.step(fired[2].landsAt)
		disconnect()
		FoodLauncherService.endRound()
		expect(healthOf(stepperModel)).toBe(0)
		expect(calls).toEqual({ { stepper.UserId, 0, WEAPON } })
	end)

	it("credits nobody when the stepper left before the landing", function()
		local calls, disconnect = listen()
		local t = freshTime()
		local stepper = combatant("Stepper", PLATE + Vector3.new(0, 3, 0), t)
		local victim, victimModel = combatant("Victim", TARGET + Vector3.new(0, 3, 0), t)
		humanoidOf(victimModel).Health = C.Damage
		table.clear(fired)
		FoodLauncherService.beginRound(t)
		bodies =
			{ body(stepper.UserId, PLATE + Vector3.new(0, 3, 0)), body(victim.UserId, TARGET + Vector3.new(0, 3, 0)) }
		FoodLauncherService.step(t + C.ArmDelaySeconds)
		CombatService.forget(stepper) -- quit or MENU during the wind-up
		bodies = { body(victim.UserId, TARGET + Vector3.new(0, 3, 0)) }
		FoodLauncherService.step(fired[1].landsAt)
		disconnect()
		FoodLauncherService.endRound()
		expect(calls).toEqual({ { victim.UserId, 0, WEAPON } })
	end)

	it("puts a stand-in's plate in front of it and its target at the fallback offset", function()
		loadMap(specMap("LauncherSpecB", false))
		local t = freshTime()
		table.clear(fired)
		FoodLauncherService.beginRound(t)
		local launcher = liveLauncher()
		local fallbackTarget = LauncherRules.fallbackTarget(LAUNCHER_AT, FLOOR_Y)
		local fallbackPlate = LauncherRules.fallbackPlate(LAUNCHER_AT, fallbackTarget, FLOOR_Y)
		expect(((launcher:GetAttribute("PlatePosition") :: Vector3) - fallbackPlate).Magnitude < 1e-3).toBe(true)
		expect(((launcher:GetAttribute("TargetPosition") :: Vector3) - fallbackTarget).Magnitude < 1e-3).toBe(true)
		bodies = { body(1, fallbackPlate + Vector3.new(0, 3, 0)) }
		FoodLauncherService.step(t + C.ArmDelaySeconds)
		expect(#fired).toBe(1)
		expect((fired[1].landing - fallbackTarget).Magnitude < 1e-3).toBe(true)
		FoodLauncherService.endRound()
	end)

	it("keeps a launcher whose target is too close to a spawn pad switched off", function()
		loadMap(specMap("LauncherSpecC", true, TARGET + Vector3.new(5, 0, 0)))
		local t = freshTime()
		table.clear(fired)
		FoodLauncherService.beginRound(t)
		bodies = { body(1, PLATE + Vector3.new(0, 3, 0)) }
		FoodLauncherService.step(t + C.ArmDelaySeconds)
		expect(#fired).toBe(0)
		expect(liveLauncher():GetAttribute("ReadyAt")).toBe(0)
		FoodLauncherService.endRound()
	end)

	it("forgets the old map's launchers when a new map loads mid-round", function()
		loadMap(specMap("LauncherSpecD", true))
		local t = freshTime()
		table.clear(fired)
		FoodLauncherService.beginRound(t)
		loadMap(specMap("LauncherSpecE", true))
		bodies = { body(1, PLATE + Vector3.new(0, 3, 0)) }
		FoodLauncherService.step(t + C.ArmDelaySeconds)
		expect(#fired).toBe(0)
		FoodLauncherService.endRound()
	end)
end)
