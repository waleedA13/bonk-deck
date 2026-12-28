--!strict
-- The pure checks on a Fire request (#4): payload shape, shot ids, the firedAt clamp, the rewind window, the fire-rate
-- bank and the per-player request limit. Every rejection path has a test. Times are passed in, never read.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CombatConfig = require(ServerScriptService.Server.Combat.CombatConfig)
local ShotRules = require(ServerScriptService.Server.Combat.ShotRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local NAN = 0 / 0
local INF = math.huge

local function payload(overrides: { [string]: any }?): { [string]: any }
	local p: { [string]: any } = {
		shotId = 1,
		origin = Vector3.new(0, 3, 0),
		direction = Vector3.new(0, 0, -1),
		firedAt = 100,
	}
	local extra: { [string]: any } = overrides or {}
	for key, value in extra do
		p[key] = value
	end
	return p
end

describe("ShotRules.parseFire", function()
	it("accepts a well-formed payload and returns a clean copy", function()
		local fire, reason = ShotRules.parseFire(payload())
		expect(reason).toBe(nil)
		assert(fire, "expected a parsed shot")
		expect(fire.shotId).toBe(1)
		expect(fire.origin).toEqual(Vector3.new(0, 3, 0))
		expect(fire.direction).toEqual(Vector3.new(0, 0, -1))
		expect(fire.firedAt).toBe(100)
	end)

	it("rejects anything that isn't a table", function()
		for _, value in { nil, 1, "fire", true, Vector3.zero } :: { any } do
			local fire, reason = ShotRules.parseFire(value)
			expect(fire).toBe(nil)
			expect(reason).toBe("BadPayload")
		end
	end)

	it("rejects extra or missing keys", function()
		local extra = payload({ damage = 999 })
		expect(select(2, ShotRules.parseFire(extra))).toBe("BadPayload")
		local missing = payload()
		missing.firedAt = nil
		expect(select(2, ShotRules.parseFire(missing))).toBe("BadPayload")
	end)

	it("rejects a shot id that isn't a positive bounded integer", function()
		for _, id in { 0, -1, 1.5, NAN, INF, CombatConfig.MaxShotId + 1, "1" } :: { any } do
			expect(select(2, ShotRules.parseFire(payload({ shotId = id })))).toBe("BadShotId")
		end
	end)

	it("rejects an origin that isn't a finite Vector3 inside the world bounds", function()
		for _, origin in
			{
				Vector3.new(NAN, 0, 0),
				Vector3.new(0, INF, 0),
				Vector3.new(0, 0, CombatConfig.MaxCoordinate + 1),
				{ X = 0, Y = 0, Z = 0 },
				"origin",
			} :: { any }
		do
			expect(select(2, ShotRules.parseFire(payload({ origin = origin })))).toBe("BadOrigin")
		end
	end)

	it("rejects a direction that isn't a finite unit vector", function()
		for _, direction in
			{
				Vector3.zero,
				Vector3.new(0, 0, -2),
				Vector3.new(NAN, 0, 0),
				Vector3.new(0, INF, 0),
				CFrame.new(),
			} :: { any }
		do
			expect(select(2, ShotRules.parseFire(payload({ direction = direction })))).toBe("BadDirection")
		end
	end)

	it("rejects a firedAt that isn't a finite number", function()
		for _, firedAt in { NAN, INF, -INF, "100" } :: { any } do
			expect(select(2, ShotRules.parseFire(payload({ firedAt = firedAt })))).toBe("BadTime")
		end
	end)
end)

-- #221: the client's aimed point. The server aims at it from its own muzzle, which trails a moving player's.
describe("ShotRules.parseFire with an aimed point (#221)", function()
	it("returns the aimed point, and none when the shooter sent none (bots)", function()
		local fire, reason = ShotRules.parseFire(payload({ aim = Vector3.new(1, 2, -30) }))
		expect(reason).toBe(nil)
		assert(fire, "expected a parsed shot")
		expect(fire.aim).toEqual(Vector3.new(1, 2, -30))
		local without = ShotRules.parseFire(payload())
		assert(without, "expected a parsed shot")
		expect(without.aim).toBe(nil)
	end)

	it("rejects an aimed point that isn't a finite Vector3 inside the world bounds", function()
		for _, aim in
			{
				Vector3.new(NAN, 0, 0),
				Vector3.new(0, -INF, 0),
				Vector3.new(0, 0, CombatConfig.MaxCoordinate + 1),
				{ X = 0, Y = 0, Z = 0 },
				false,
			} :: { any }
		do
			expect(select(2, ShotRules.parseFire(payload({ aim = aim })))).toBe("BadAim")
		end
	end)

	it("still rejects an extra key, and an aimed point standing in for a missing field", function()
		expect(select(2, ShotRules.parseFire(payload({ aim = Vector3.zero, damage = 1 })))).toBe("BadPayload")
		local missing = payload({ aim = Vector3.zero })
		missing.direction = nil
		expect(select(2, ShotRules.parseFire(missing))).toBe("BadPayload")
	end)
end)

describe("ShotRules.aimDirection (#221)", function()
	local FORWARD = Vector3.new(0, 0, -1)
	local CHEST = Vector3.new(0, 5, 0)

	it("points from the server's chest to the aimed point", function()
		expect(ShotRules.aimDirection(CHEST, FORWARD, CHEST + Vector3.new(3, 0, -4))).toEqual(Vector3.new(0.6, 0, -0.8))
	end)

	it("keeps the client's direction with no aimed point", function()
		expect(ShotRules.aimDirection(CHEST, FORWARD, nil)).toEqual(FORWARD)
	end)

	it("keeps the client's direction when the point is under 1 stud from the chest", function()
		for _, offset in { Vector3.zero, Vector3.new(0.5, 0, -0.8), Vector3.new(-0.9, 0, 0), Vector3.new(0, 0, 0.9) } do
			expect(ShotRules.aimDirection(CHEST, FORWARD, CHEST + offset)).toEqual(FORWARD)
		end
	end)

	it("points at a close enemy beside or behind the trailing chest", function()
		expect(ShotRules.aimDirection(CHEST, FORWARD, CHEST + Vector3.new(3, 0, 0))).toEqual(Vector3.new(1, 0, 0))
		expect(ShotRules.aimDirection(CHEST, FORWARD, CHEST + Vector3.new(0, 0, 4))).toEqual(Vector3.new(0, 0, 1))
	end)
end)

describe("ShotRules.leftCover (#309)", function()
	local MUZZLE = Vector3.new(0, 5, 0)
	local CLAIMED = Vector3.new(3, 5, 0)
	local AIM = Vector3.new(3, 5, -30)
	local GAP = CombatConfig.LeavingCoverGap
	-- `short` studs before the aimed point, on the way there from `from`.
	local function stop(from: Vector3, short: number): Vector3
		return AIM + (from - AIM).Unit * short
	end

	it("is a shot that stopped before the aimed point when the shooter's own would have got there", function()
		expect(ShotRules.leftCover(MUZZLE, stop(MUZZLE, 25), CLAIMED, AIM, AIM)).toBe(true)
		expect(ShotRules.leftCover(MUZZLE, stop(MUZZLE, GAP + 0.1), CLAIMED, AIM, AIM)).toBe(true)
		expect(ShotRules.leftCover(MUZZLE, stop(MUZZLE, GAP - 0.1), CLAIMED, AIM, AIM)).toBe(false)
	end)

	it("isn't one when both stop about as far from the aimed point (the same cover, or a slanted floor)", function()
		expect(ShotRules.leftCover(MUZZLE, stop(MUZZLE, 25), CLAIMED, stop(CLAIMED, 25), AIM)).toBe(false)
		expect(ShotRules.leftCover(MUZZLE, stop(MUZZLE, 11), CLAIMED, stop(CLAIMED, 10), AIM)).toBe(false)
	end)

	it("isn't one when the shot went past the aimed point, or got further than the shooter's own", function()
		expect(ShotRules.leftCover(MUZZLE, stop(MUZZLE, -40), CLAIMED, AIM, AIM)).toBe(false)
		expect(ShotRules.leftCover(MUZZLE, AIM, CLAIMED, stop(CLAIMED, 25), AIM)).toBe(false)
	end)
end)

describe("ShotRules.checkShotId", function()
	it("accepts ids that increase by up to the allowed gap", function()
		expect(ShotRules.checkShotId(0, 1)).toBe(true)
		expect(ShotRules.checkShotId(5, 6)).toBe(true)
		expect(ShotRules.checkShotId(5, 5 + CombatConfig.MaxShotIdGap)).toBe(true)
	end)

	it("accepts any first id when nothing was accepted yet (a fresh state, #162)", function()
		expect(ShotRules.checkShotId(nil, 1)).toBe(true)
		expect(ShotRules.checkShotId(nil, 1500)).toBe(true)
		expect(ShotRules.checkShotId(nil, CombatConfig.MaxShotId)).toBe(true)
	end)

	it("rejects repeats, ids that go back, and jumps past the gap", function()
		expect(ShotRules.checkShotId(5, 5)).toBe(false)
		expect(ShotRules.checkShotId(5, 4)).toBe(false)
		expect(ShotRules.checkShotId(5, 6 + CombatConfig.MaxShotIdGap)).toBe(false)
	end)
end)

describe("ShotRules.rewindSeconds", function()
	it("is half the round-trip ping plus the interpolation delay", function()
		expect(ShotRules.rewindSeconds(0.1)).toBeCloseTo(0.05 + CombatConfig.InterpDelaySeconds, 5)
	end)

	it("is capped, so an inflated ping can't reach far into the past", function()
		expect(ShotRules.rewindSeconds(10)).toBe(CombatConfig.MaxRewindSeconds)
	end)

	it("treats a bad ping as zero", function()
		expect(ShotRules.rewindSeconds(NAN)).toBeCloseTo(CombatConfig.InterpDelaySeconds, 5)
		expect(ShotRules.rewindSeconds(-1)).toBeCloseTo(CombatConfig.InterpDelaySeconds, 5)
	end)
end)

describe("ShotRules.targetRewind", function()
	it("is the usual rewind when the fire time wasn't backdated", function()
		expect(ShotRules.targetRewind(0.1, 50, 50)).toBeCloseTo(ShotRules.rewindSeconds(0.1), 5)
	end)

	it("caps the TOTAL look-back (fire time backdate plus target rewind) at MaxRewindSeconds", function()
		local cap = CombatConfig.MaxRewindSeconds
		-- A huge ping lets the fire time go back the full cap, so targets get no extra rewind on top.
		expect(ShotRules.targetRewind(10, 50, 50 - cap)).toBeCloseTo(0, 5)
		-- Half the cap used by the backdate leaves at most the other half for targets.
		local rewind = ShotRules.targetRewind(10, 50, 50 - cap / 2)
		expect(rewind).toBeCloseTo(cap / 2, 5)
		expect((50 - (50 - cap / 2)) + rewind <= cap + 1e-9).toBe(true)
	end)

	it("never goes negative", function()
		expect(ShotRules.targetRewind(0, 50, 49)).toBe(0)
	end)
end)

describe("ShotRules.clampFiredAt", function()
	it("keeps an honest time inside the window", function()
		-- 150 ms round trip: the shot left the client about 75 ms before it arrived.
		expect(ShotRules.clampFiredAt(99.925, 100, 0.15)).toBeCloseTo(99.925, 5)
	end)

	it("clamps a backdated time to the receive time minus a window sized from ping", function()
		local earliest = 100 - (0.15 / 2 + CombatConfig.FiredAtSlackSeconds)
		expect(ShotRules.clampFiredAt(90, 100, 0.15)).toBeCloseTo(earliest, 5)
	end)

	it("never lets the window grow past the rewind cap, whatever the ping", function()
		expect(ShotRules.clampFiredAt(0, 100, 50)).toBeCloseTo(100 - CombatConfig.MaxRewindSeconds, 5)
	end)

	it("clamps a time in the future to the receive time", function()
		expect(ShotRules.clampFiredAt(105, 100, 0.15)).toBe(100)
	end)
end)

describe("ShotRules.allowShot (fire rate)", function()
	local INTERVAL = 0.25

	it("allows shots at the weapon's pace", function()
		local gate = ShotRules.newFireGate()
		for i = 0, 9 do
			expect(ShotRules.allowShot(gate, 10 + i * INTERVAL, INTERVAL)).toBe(true)
		end
	end)

	it("rejects a shot that comes too early", function()
		local gate = ShotRules.newFireGate()
		expect(ShotRules.allowShot(gate, 10, INTERVAL)).toBe(true)
		expect(ShotRules.allowShot(gate, 10 + INTERVAL / 2, INTERVAL)).toBe(false)
	end)

	it("lets a bunched pair through (network jitter) but caps the sustained rate", function()
		local gate = ShotRules.newFireGate()
		expect(ShotRules.allowShot(gate, 10, INTERVAL)).toBe(true)
		-- Sent INTERVAL apart, arrived closer together: inside the grace.
		expect(ShotRules.allowShot(gate, 10 + INTERVAL - CombatConfig.FireRateGraceSeconds, INTERVAL)).toBe(true)

		-- An autoclicker sending as fast as the network allows: over 2 s, no more than the weapon's pace
		-- (plus the grace's worth of early shots) gets through.
		local spam = ShotRules.newFireGate()
		local accepted = 0
		local t = 20
		while t < 22 do
			if ShotRules.allowShot(spam, t, INTERVAL) then
				accepted += 1
			end
			t += 0.01
		end
		local maxAllowed = math.floor(2 / INTERVAL) + 1 + math.ceil(CombatConfig.FireRateGraceSeconds / INTERVAL)
		expect(accepted <= maxAllowed).toBe(true)
		expect(accepted >= math.floor(2 / INTERVAL)).toBe(true)
	end)

	it("doesn't count a rejected shot against the next one", function()
		local gate = ShotRules.newFireGate()
		expect(ShotRules.allowShot(gate, 10, INTERVAL)).toBe(true)
		expect(ShotRules.allowShot(gate, 10.05, INTERVAL)).toBe(false)
		expect(ShotRules.allowShot(gate, 10 + INTERVAL, INTERVAL)).toBe(true)
	end)
end)

describe("ShotRules.allowRequest (request limit)", function()
	it("drops requests past the per-second limit and resets the next second", function()
		local limit = ShotRules.newLimit()
		for _ = 1, CombatConfig.MaxRequestsPerSecond do
			expect(ShotRules.allowRequest(limit, 5)).toBe(true)
		end
		expect(ShotRules.allowRequest(limit, 5.5)).toBe(false)
		expect(ShotRules.allowRequest(limit, 6)).toBe(true)
	end)
end)

describe("ShotRules.originOk", function()
	it("accepts an origin near where the server had the shooter", function()
		expect(ShotRules.originOk(CombatConfig.MaxOriginOffset - 0.1)).toBe(true)
	end)

	it("rejects an origin too far from the shooter, or no known position at all", function()
		expect(ShotRules.originOk(CombatConfig.MaxOriginOffset + 0.1)).toBe(false)
		expect(ShotRules.originOk(math.huge)).toBe(false)
		expect(ShotRules.originOk(NAN)).toBe(false)
	end)
end)

describe("ShotRules.allowRequest with its own limit (#12: dodge and weapon picks)", function()
	it("caps a remote at the limit it is given instead of the Fire limit", function()
		local limit = ShotRules.newLimit()
		for _ = 1, 3 do
			expect(ShotRules.allowRequest(limit, 5, 3)).toBe(true)
		end
		expect(ShotRules.allowRequest(limit, 5.5, 3)).toBe(false)
		expect(ShotRules.allowRequest(limit, 6, 3)).toBe(true)
	end)
end)

describe("ShotRules.parseDodge (#12)", function()
	it("accepts a direction and returns it flat (no up or down) and unit length", function()
		local dodge, reason = ShotRules.parseDodge({ direction = Vector3.new(3, 4, 0) })
		expect(reason).toBe(nil)
		assert(dodge, "expected a dodge")
		expect(dodge.direction.Y).toBe(0)
		expect(dodge.direction.X).toBeCloseTo(1, 6)
	end)

	it("rejects anything but a table with exactly the direction key", function()
		expect(select(2, ShotRules.parseDodge(nil))).toBe("BadPayload")
		expect(select(2, ShotRules.parseDodge("left"))).toBe("BadPayload")
		expect(select(2, ShotRules.parseDodge({}))).toBe("BadPayload")
		expect(select(2, ShotRules.parseDodge({ direction = Vector3.xAxis, extra = 1 }))).toBe("BadPayload")
	end)

	it("rejects a direction that isn't a finite Vector3 with some sideways length", function()
		local bads: { any } = { "x", 5, Vector3.new(NAN, 0, 1), Vector3.new(INF, 0, 0), Vector3.yAxis, Vector3.zero }
		for _, bad in bads do
			expect(`{bad}: {select(2, ShotRules.parseDodge({ direction = bad }))}`).toBe(`{bad}: BadDirection`)
		end
	end)
end)

-- #114: the weapon's own damage multipliers on one hit, the last-shot boost and the headshot, capped together.
describe("ShotRules.hitMultiplier (#114)", function()
	local SNIPER = { lastShotMultiplier = 2, headshotMultiplier = 1.5 }

	it("is 1 for a body hit that wasn't the last shot", function()
		expect(ShotRules.hitMultiplier(SNIPER, false, false)).toBe(1)
	end)

	it("uses the weapon's headshot multiplier on a headshot", function()
		expect(ShotRules.hitMultiplier(SNIPER, false, true)).toBe(1.5)
	end)

	it("uses the last-shot multiplier on a boosted body hit", function()
		expect(ShotRules.hitMultiplier(SNIPER, true, false)).toBe(2)
	end)

	it("caps a boosted headshot at MaxHitMultiplier (87.5 for a card-free last noodle)", function()
		expect(CombatConfig.MaxHitMultiplier < 2 * 1.5).toBe(true)
		expect(ShotRules.hitMultiplier(SNIPER, true, true)).toBe(CombatConfig.MaxHitMultiplier)
	end)

	it("never cuts a last-shot boost on a body hit, even one above the cap", function()
		local big = { lastShotMultiplier = CombatConfig.MaxHitMultiplier + 1, headshotMultiplier = 1.5 }
		expect(ShotRules.hitMultiplier(big, true, false)).toBe(CombatConfig.MaxHitMultiplier + 1)
	end)
end)

describe("ShotRules.parsePickWeapon (#12)", function()
	it("accepts a weapon id from the config", function()
		expect((ShotRules.parsePickWeapon({ weaponId = "NoodleSniper" }))).toBe("NoodleSniper")
	end)

	it("rejects a bad shape, a non-string, a long string or an id the config doesn't have", function()
		expect(select(2, ShotRules.parsePickWeapon(nil))).toBe("BadPayload")
		expect(select(2, ShotRules.parsePickWeapon({ weaponId = "NoodleSniper", x = 1 }))).toBe("BadPayload")
		expect(select(2, ShotRules.parsePickWeapon({ weaponId = 2 }))).toBe("BadWeapon")
		expect(select(2, ShotRules.parsePickWeapon({ weaponId = string.rep("a", 1000) }))).toBe("BadWeapon")
		expect(select(2, ShotRules.parsePickWeapon({ weaponId = "GoldenBazooka" }))).toBe("BadWeapon")
		expect(select(2, ShotRules.parsePickWeapon({ weaponId = "__index" }))).toBe("BadWeapon")
	end)
end)

describe("ShotRules.parseInputDevice (#309)", function()
	it("accepts touch, gamepad and mouse", function()
		for _, device in { "Touch", "Gamepad", "Mouse" } do
			expect(ShotRules.parseInputDevice({ device = device })).toBe(device)
		end
	end)

	it("refuses everything else", function()
		for _, bad in
			{
				"Touch",
				{},
				{ device = "Touch", x = 1 },
				{ device = "touch" },
				{ device = 1 },
				{ device = { "Touch" } },
				{ device = 0 / 0 },
				{ device = string.rep("a", 1000) },
				{ "Touch" },
			} :: { any }
		do
			expect(ShotRules.parseInputDevice(bad)).toBe(nil)
		end
		expect(ShotRules.parseInputDevice(nil)).toBe(nil)
	end)
end)

return nil
