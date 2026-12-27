--!strict
-- BotAim (#22): bots react late and aim with an error that starts wide and narrows while they keep a target, down
-- to a floor, so they land shots but stay below a good player and never feel like an aimbot (BigCheese).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local BotAim = require(ServerScriptService.Server.Bots.BotAim)
local BotConfig = require(ServerScriptService.Server.Bots.BotConfig)
local CombatConfig = require(ServerScriptService.Server.Combat.CombatConfig)
local PositionHistory = require(ServerScriptService.Server.Combat.PositionHistory)
local ProjectileSim = require(ServerScriptService.Server.Combat.ProjectileSim)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local AIM = BotConfig.Aim

describe("BotAim.acquire", function()
	it("waits a human reaction time before the first shot at a new target, never under 0.15 s", function()
		local rng = Random.new(1)
		for _ = 1, 100 do
			local aim = BotAim.new()
			BotAim.acquire(aim, 7, 10, rng)
			expect(BotAim.canFire(aim, 10)).toBe(false)
			expect(BotAim.canFire(aim, 10 + 0.15)).toBe(false)
			expect(aim.readyAt >= 10 + AIM.ReactionMin and aim.readyAt <= 10 + AIM.ReactionMax).toBe(true)
			expect(BotAim.canFire(aim, 10 + AIM.ReactionMax)).toBe(true)
		end
		expect(AIM.ReactionMin >= 0.15).toBe(true)
	end)

	it("keeps the same target without a new delay or a wider error", function()
		local rng = Random.new(2)
		local aim = BotAim.new()
		BotAim.acquire(aim, 7, 10, rng)
		BotAim.settle(aim, 3)
		local narrowed = aim.errorDeg
		BotAim.acquire(aim, 7, 13, rng)
		expect(aim.errorDeg).toBe(narrowed)
		expect(BotAim.canFire(aim, 13)).toBe(true)
	end)

	it("starts wide again on a new target", function()
		local rng = Random.new(3)
		local aim = BotAim.new()
		BotAim.acquire(aim, 7, 10, rng)
		BotAim.settle(aim, 5)
		BotAim.acquire(aim, 8, 15, rng)
		expect(aim.errorDeg).toBe(AIM.StartErrorDeg)
		expect(BotAim.canFire(aim, 15)).toBe(false)
	end)
end)

describe("BotAim.settle and disturb", function()
	it("narrows the error toward the floor and never below it", function()
		local aim = BotAim.new()
		BotAim.acquire(aim, 7, 0, Random.new(4))
		local last = aim.errorDeg
		for _ = 1, 50 do
			BotAim.settle(aim, 0.1)
			expect(aim.errorDeg <= last).toBe(true)
			expect(aim.errorDeg >= AIM.FloorErrorDeg).toBe(true)
			last = aim.errorDeg
		end
		BotAim.settle(aim, 1000)
		expect(math.abs(aim.errorDeg - AIM.FloorErrorDeg) < 1e-6).toBe(true)
	end)

	it("halves the distance to the floor every half-life", function()
		local aim = BotAim.new()
		BotAim.acquire(aim, 7, 0, Random.new(5))
		BotAim.settle(aim, AIM.HalfLifeSeconds)
		local expected = AIM.FloorErrorDeg + (AIM.StartErrorDeg - AIM.FloorErrorDeg) / 2
		expect(math.abs(aim.errorDeg - expected) < 0.01).toBe(true)
	end)

	it("widens the error when the bot is hit", function()
		local aim = BotAim.new()
		BotAim.acquire(aim, 7, 0, Random.new(6))
		BotAim.settle(aim, 100)
		BotAim.disturb(aim)
		expect(aim.errorDeg).toBe(AIM.HitErrorDeg)
		BotAim.disturb(aim) -- never stacks past the hit error
		expect(aim.errorDeg).toBe(AIM.HitErrorDeg)
	end)
end)

-- #332: a bot is easier only while it aims at a player in their first match, so nobody else's fight changes.
describe("BotAim on a player in their first match", function()
	local EASY = BotConfig.FirstMatchAim

	it("waits longer before the first shot than it ever does on anyone else", function()
		local rng = Random.new(9)
		local soonest = math.huge
		for _ = 1, 100 do
			local aim = BotAim.new()
			BotAim.acquire(aim, 7, 10, rng, true)
			expect(aim.readyAt >= 10 + EASY.ReactionMin and aim.readyAt <= 10 + EASY.ReactionMax).toBe(true)
			soonest = math.min(soonest, aim.readyAt)
		end
		expect(soonest > 10 + AIM.ReactionMax).toBe(true)
	end)

	it("aims wider the whole time: at first sight, while it keeps the target, and after it was hit", function()
		local new, other = BotAim.new(), BotAim.new()
		BotAim.acquire(new, 7, 0, Random.new(10), true)
		BotAim.acquire(other, 8, 0, Random.new(10), false)
		expect(new.errorDeg).toBe(EASY.StartErrorDeg)
		for _ = 1, 100 do
			expect(new.errorDeg > other.errorDeg).toBe(true)
			BotAim.settle(new, 0.1)
			BotAim.settle(other, 0.1)
		end
		expect(new.errorDeg).toBeCloseTo(EASY.FloorErrorDeg, 1)
		expect(other.errorDeg).toBeCloseTo(AIM.FloorErrorDeg, 1)
		BotAim.disturb(new)
		BotAim.disturb(other)
		expect(new.errorDeg).toBe(EASY.HitErrorDeg)
		expect(other.errorDeg).toBe(AIM.HitErrorDeg)
	end)

	it("is as good as ever the moment it turns to someone else, and easier again when it turns back", function()
		local rng = Random.new(11)
		local aim = BotAim.new()
		BotAim.acquire(aim, 7, 0, rng, true)
		BotAim.settle(aim, 1000)
		BotAim.acquire(aim, 8, 10, rng, false)
		expect(aim.errorDeg).toBe(AIM.StartErrorDeg)
		expect(BotAim.canFire(aim, 10 + AIM.ReactionMax)).toBe(true)
		BotAim.settle(aim, 1000)
		expect(aim.errorDeg).toBeCloseTo(AIM.FloorErrorDeg, 3)
		BotAim.acquire(aim, 7, 20, rng, true)
		expect(aim.errorDeg).toBe(EASY.StartErrorDeg)
		expect(BotAim.canFire(aim, 20 + AIM.ReactionMax)).toBe(false)
	end)

	it("eases off a target it already has when their save loads late and says first match", function()
		local rng = Random.new(12)
		local aim = BotAim.new()
		BotAim.acquire(aim, 7, 0, rng, false)
		BotAim.settle(aim, 1000)
		local readyAt = aim.readyAt
		BotAim.acquire(aim, 7, 10, rng, true)
		BotAim.settle(aim, 1000)
		expect(aim.errorDeg).toBeCloseTo(EASY.FloorErrorDeg, 3)
		expect(aim.readyAt).toBe(readyAt) -- the same target: no second wait
	end)
end)

describe("BotAim.direction", function()
	it("returns a unit vector inside the error cone around the aim point", function()
		local rng = Random.new(7)
		local from = Vector3.new(0, 5, 0)
		local at = Vector3.new(40, 5, 30)
		local forward = (at - from).Unit
		local widest = 0
		for _ = 1, 500 do
			local dir = BotAim.direction(from, at, 6, rng)
			expect(math.abs(dir.Magnitude - 1) < 1e-4).toBe(true)
			local angle = math.deg(math.acos(math.clamp(dir:Dot(forward), -1, 1)))
			expect(angle <= 6 + 1e-3).toBe(true)
			widest = math.max(widest, angle)
		end
		expect(widest > 3).toBe(true) -- it really spreads
	end)

	it("aims straight at a point with no error", function()
		local dir = BotAim.direction(Vector3.zero, Vector3.new(0, 0, -10), 0, Random.new(8))
		expect((dir - Vector3.new(0, 0, -1)).Magnitude < 1e-6).toBe(true)
	end)
end)

-- #309: shots land at once, so the time they used to fly is in how old the bot's picture of the target is.
describe("BotAim.trackingLag", function()
	it("is the base delay plus the time the gun's shot used to fly", function()
		local FLEW: { [string]: number } = { StarterPistol = 140, ChickenBlaster = 120, NoodleSniper = 90 }
		for weaponId, speed in FLEW do
			expect(BotAim.trackingLag(weaponId, 0)).toBe(AIM.TrackingLagSeconds)
			for _, distance in { 30, 60 } do
				expect(BotAim.trackingLag(weaponId, distance)).toBeCloseTo(AIM.TrackingLagSeconds + distance / speed, 5)
			end
		end
	end)

	it("knows every weapon, and gives one it doesn't know the base delay", function()
		for weaponId in WeaponConfig.Weapons do
			expect(`{weaponId}: {BotAim.trackingLag(weaponId, 60) > AIM.TrackingLagSeconds}`).toBe(`{weaponId}: true`)
		end
		expect(BotAim.trackingLag("Unknown", 60)).toBe(AIM.TrackingLagSeconds)
		expect(BotAim.trackingLag(nil, 60)).toBe(AIM.TrackingLagSeconds)
	end)

	it("never looks further back than the positions the bots keep", function()
		local longest = 0
		for weaponId in WeaponConfig.Weapons do
			longest = math.max(longest, BotAim.trackingLag(weaponId, AIM.ViewRange))
		end
		-- One position every half think at the most often, so the oldest one kept is this far back.
		expect((AIM.HistorySamples - 1) * (1 / BotConfig.ThinkHz / 2) > longest).toBe(true)
	end)
end)

describe("BotAim.seenAt", function()
	local NOW = Vector3.new(50, 0, 0)
	-- A target running along X at 16 studs a second, one position every 0.05 s from `from` to `to`.
	local function run(from: number, to: number): PositionHistory.Ring
		local ring = PositionHistory.new(AIM.HistorySamples)
		for t = from, to + 1e-6, 0.05 do
			PositionHistory.push(ring, t, Vector3.new(16 * t, 0, 0))
		end
		return ring
	end

	it("is where the target was that long ago", function()
		expect(BotAim.seenAt(run(10, 11.5), 11.5, 1, NOW).X).toBeCloseTo(16 * 10.5, 3)
	end)

	it("is the oldest position kept when the round is younger than the delay, never where the target is now", function()
		local ring = run(10, 10.5)
		expect(BotAim.seenAt(ring, 10.5, 1.2, NOW).X).toBeCloseTo(160, 3)
	end)

	it("is where the target is now when nothing is kept of it yet", function()
		expect(BotAim.seenAt(nil, 10, 0.2, NOW)).toBe(NOW)
		expect(BotAim.seenAt(PositionHistory.new(4), 10, 0.2, NOW)).toBe(NOW)
	end)
end)

-- #307: skins' heads sit lower than the default body's, and bots' normal shots must stay body shots on all of them.
describe("BotAim.aimPoint", function()
	local HEADS = { 1.04, 1.03, 1.05, 0.93, 0.94, 0.92, 0.75, 2.11, CombatConfig.HeadOffset }

	local PISTOL_RADIUS = 0.5
	local CHICKEN_RADIUS = 0.75
	local CHEST = Vector3.new(0, CombatConfig.ChestHeight, 0)

	local function open(_to: Vector3): boolean
		return true
	end

	it("is where bots always aimed on the default body, 0.9 above the root", function()
		local root = Vector3.new(3, 5, -7)
		local up = BotAim.aimPoint(Vector3.zero, root, CombatConfig.HeadOffset, PISTOL_RADIUS, open) - root
		expect((up - Vector3.new(0, 0.9, 0)).Magnitude < 1e-5).toBe(true)
	end)

	it("never aims lower at a high head than its neck, cover or not", function()
		local root = Vector3.new(3, 5, -7)
		local function blocked(_to: Vector3): boolean
			return false
		end
		local clear = BotAim.aimPoint(Vector3.zero, root, 2.11, PISTOL_RADIUS, open)
		expect(BotAim.aimPoint(Vector3.zero, root, 2.11, PISTOL_RADIUS, blocked)).toBe(clear)
	end)

	-- Real Low cover (3 and 3.5 studs high) and real casts. Only the head of a skin shows over the highest cover in front
	-- of it, and over a table (3) only a perfect shot reaches the body: a bot that aimed there would keep hitting the
	-- cover, so it aims 0.9 above the root, as before #307. Cover the player only leans on hides nothing, so the bot still
	-- aims under the neck.
	it("aims over Low cover only when the cover is in front of the target", function()
		local GROUND = Vector3.new(4000, 600, 4000) -- away from anything else in the place
		local root = GROUND + Vector3.new(0, 3, 0)
		local cover = Instance.new("Part")
		cover.Anchored = true
		cover.Parent = workspace
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { cover }

		-- the bot stands at -Z of the target; x and z go from the target to the cover's middle (half of it is 2 studs)
		local CASES = {
			{ name = "in front", top = 3.5, x = 0, z = -3, radius = PISTOL_RADIUS, over = true },
			{ name = "in front, a table", top = 3, x = 0, z = -3, radius = PISTOL_RADIUS, over = true },
			{ name = "behind", top = 3.5, x = 0, z = 2.55, radius = CHICKEN_RADIUS, over = false },
			{ name = "beside", top = 3.5, x = 2.62, z = 0, radius = PISTOL_RADIUS, over = false },
		}
		local got, expected = {}, {}
		for _, case in CASES do
			cover.Size = Vector3.new(4, case.top, 4)
			cover.CFrame = CFrame.new(GROUND + Vector3.new(case.x, case.top / 2, case.z))
			for _, head in { 1.04, 0.92, 0.75 } do
				for _, distance in { 10, 25 } do
					local from = root + CHEST - Vector3.new(0, 0, distance)
					local at = BotAim.aimPoint(from, root, head, case.radius, function(to: Vector3): boolean
						return workspace:Spherecast(from, case.radius, to - from, params) == nil
					end)
					local label = `{case.name}, head {head}, {distance} studs: over = `
					table.insert(got, label .. tostring(math.abs(at.Y - root.Y - 0.9) < 1e-3))
					table.insert(expected, label .. tostring(case.over))
				end
			end
		end
		cover:Destroy()
		expect(table.concat(got, "\n")).toBe(table.concat(expected, "\n"))
	end)

	it("asks for a clear path a little under the shot, up to where the shot meets the body", function()
		local root = Vector3.new(0, 0, -20)
		for _, radius in { PISTOL_RADIUS, CHICKEN_RADIUS } do
			local asked: { Vector3 } = {}
			local at = BotAim.aimPoint(CHEST, root, 0.75, radius, function(to: Vector3): boolean
				table.insert(asked, to)
				return true
			end)
			expect(#asked).toBe(1)
			local reach = (at - CHEST).Magnitude - CombatConfig.HitboxRadius - radius
			local low = (at - Vector3.new(0, AIM.CoverMargin, 0) - CHEST).Unit
			expect((asked[1] - CHEST - low * reach).Magnitude < 1e-3).toBe(true)
		end
	end)

	it("aims at the body without asking when the target is close enough to touch", function()
		local at = BotAim.aimPoint(CHEST, Vector3.new(0, 0, -0.5), 0.75, PISTOL_RADIUS, function(_to: Vector3): boolean
			return false
		end)
		expect((at - Vector3.new(0, 0, -0.5)).Magnitude < 1e-3).toBe(true)
	end)

	it("makes a dead-on shot a body shot on every skin, near and far", function()
		for _, head in HEADS do
			for _, distance in { 8, 30, 80 } do
				local root = Vector3.new(0, 0, -distance)
				local target = {
					id = 2,
					headOffset = head,
					positionAt = function(_t: number): Vector3?
						return root
					end,
					headScaleAt = function(_t: number): number?
						return 1
					end,
				}
				local at = BotAim.aimPoint(CHEST, root, head, PISTOL_RADIUS, open)
				local shot: ProjectileSim.Shot = {
					shotId = 1,
					attacker = 1,
					weaponId = "StarterPistol",
					origin = CHEST,
					direction = BotAim.direction(CHEST, at, 0, Random.new(1)),
					radius = PISTOL_RADIUS,
					maxRange = 160,
					startedAt = 0,
					rewind = 0,
				}
				local result = ProjectileSim.trace(shot, function()
					return nil, nil
				end, { target })
				local got = if result.kind == "Target" then tostring(result.headshot) else "miss"
				expect(`{head} at {distance}: {got}`).toBe(`{head} at {distance}: false`)
			end
		end
	end)
end)
