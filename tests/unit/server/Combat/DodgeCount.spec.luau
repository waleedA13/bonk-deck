--!strict
-- How often a dodge meets a shot (#205), the count that decides whether Perfect Dodge gets built. Shots, walls and
-- bodies are passed in, so these tests need no map and no players. They read the numbers from the log line, because
-- that is where a tester reads them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local DodgeCount = require(ServerScriptService.Server.Combat.DodgeCount)
local ProjectileSim = require(ServerScriptService.Server.Combat.ProjectileSim)

local beforeEach = JestGlobals.beforeEach
local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local DODGER, OTHER, SHOOTER, BOT = 1, 2, 3, -1001
local T = 100 -- when the dodge happens
local PING = 0.05
local AHEAD = Vector3.new(0, 0, -50) -- right in the way of `fire`'s shot
local ASIDE = AHEAD + Vector3.new(16, 0, 0) -- one dash away from it

local function noWalls(_from: Vector3, _displacement: Vector3, _radius: number): Vector3?
	return nil
end

-- A wall across the shot's path at z = wallZ. Like the real cast, it returns where the shot's centre first touches it.
local function wallAt(wallZ: number)
	return function(from: Vector3, displacement: Vector3, radius: number): Vector3?
		local fraction = (wallZ - from.Z) / displacement.Z - radius / math.abs(displacement.Z)
		return if fraction >= 0 and fraction <= 1 then from + displacement * fraction else nil
	end
end

local function standing(id: number, position: Vector3): ProjectileSim.Target
	return {
		id = id,
		positionAt = function(_t: number): Vector3?
			return position
		end,
	}
end

-- An accepted shot from (0, 0, 0) along -Z, 130 studs of range, fired at `at` by someone who sees others 0.1 s ago.
local function shotBy(attacker: number, at: number): ProjectileSim.Shot
	return ProjectileSim.newShot({
		shotId = 1,
		attacker = attacker,
		weaponId = "StarterPistol",
		origin = Vector3.zero,
		direction = Vector3.new(0, 0, -1),
		speed = 140,
		gravity = 0,
		radius = 0.3,
		maxRange = 130,
		startedAt = at,
		rewind = 0.1,
	})
end
local function fire(attacker: number, at: number, target: ProjectileSim.Target, raycast: ProjectileSim.Raycast?)
	DodgeCount.shot(shotBy(attacker, at), raycast or noWalls, { target })
end

-- "met of counted" in the log line.
local function underFire(): string?
	return (string.match(DodgeCount.line(), "under fire: (%d+ of %d+)"))
end
local function allDodges(): string?
	return (string.match(DodgeCount.line(), "all dodges (%d+ of %d+)"))
end

beforeEach(DodgeCount.reset)

describe("DodgeCount: a dodge under fire", function()
	it("is not one nobody shot at, which still counts in all dodges", function()
		DodgeCount.dodge(DODGER, T, PING)
		expect(underFire()).toBe("0 of 0")
		expect(allDodges()).toBe("0 of 1")
	end)

	it("has a shot fired within 1 s before or after it", function()
		for _, case in { { -1.1, 0 }, { -0.9, 1 }, { 0.9, 1 }, { 1.1, 0 } } do
			local offset, counted = case[1], case[2]
			DodgeCount.reset()
			if offset < 0 then
				fire(SHOOTER, T + offset, standing(DODGER, AHEAD))
			end
			DodgeCount.dodge(DODGER, T, PING)
			if offset > 0 then
				fire(SHOOTER, T + offset, standing(DODGER, AHEAD))
			end
			expect(`{offset} s: {underFire()}`).toBe(`{offset} s: 0 of {counted}`)
		end
	end)

	it("counts a shot fired before it that reached the server after it (lag)", function()
		DodgeCount.dodge(DODGER, T, PING)
		fire(SHOOTER, T - 0.2, standing(DODGER, AHEAD))
		expect(underFire()).toBe("0 of 1")
	end)

	it("counts the newest shot at the dodger even when an older one arrives after it", function()
		fire(SHOOTER, T - 0.8, standing(DODGER, AHEAD))
		fire(OTHER, T - 1.1, standing(DODGER, AHEAD))
		DodgeCount.dodge(DODGER, T, PING)
		expect(underFire()).toBe("0 of 1")
	end)

	it("needs the shot's line to pass within 8 studs", function()
		for _, case in { { 7.9, 1 }, { 8.1, 0 } } do
			local wide, counted = case[1], case[2]
			DodgeCount.reset()
			DodgeCount.dodge(DODGER, T, PING)
			fire(SHOOTER, T, standing(DODGER, AHEAD + Vector3.new(wide, 0, 0)))
			expect(`{wide} studs: {underFire()}`).toBe(`{wide} studs: 0 of {counted}`)
		end
	end)

	it("measures from where the dodger stood when the shot was fired, as its shooter saw them", function()
		-- Dashes from `from` to `to` at T. The shot is fired 0.05 s or 0.3 s later and sees them 0.1 s before that.
		local function dash(from: Vector3, to: Vector3): ProjectileSim.Target
			return {
				id = DODGER,
				positionAt = function(t: number): Vector3?
					return if t < T then from else to
				end,
			}
		end
		DodgeCount.dodge(DODGER, T, PING)
		fire(SHOOTER, T + 0.3, dash(AHEAD, ASIDE)) -- at the spot they dodged from: they are gone
		expect(underFire()).toBe("0 of 0")
		fire(SHOOTER, T + 0.05, dash(ASIDE, AHEAD)) -- at where they are going: the shooter doesn't see them there yet
		expect(underFire()).toBe("0 of 0")
		fire(SHOOTER, T + 0.3, dash(ASIDE, AHEAD)) -- at them, a dash away from where they dodged
		expect(underFire()).toBe("0 of 1")
	end)

	it("needs a shot by someone else; a bot's counts", function()
		DodgeCount.dodge(DODGER, T, PING)
		fire(DODGER, T, standing(DODGER, AHEAD))
		expect(underFire()).toBe("0 of 0")
		fire(BOT, T, standing(DODGER, AHEAD))
		expect(underFire()).toBe("0 of 1")
	end)

	it("needs a shot that gets there: not stopped by a wall, out of range or fired the other way", function()
		DodgeCount.dodge(DODGER, T, PING)
		fire(SHOOTER, T, standing(DODGER, AHEAD), wallAt(-40))
		fire(SHOOTER, T, standing(DODGER, AHEAD), wallAt(-48)) -- their cover: the shot ends near them, but can't get there
		fire(SHOOTER, T, standing(DODGER, Vector3.new(0, 0, -140)))
		fire(SHOOTER, T, standing(DODGER, Vector3.new(0, 0, 10)))
		expect(underFire()).toBe("0 of 0")
		fire(SHOOTER, T, standing(DODGER, AHEAD), wallAt(-51)) -- the wall behind them stops nothing
		expect(underFire()).toBe("0 of 1")
	end)

	it("follows the same rules when the shot comes first", function()
		local wide = standing(DODGER, AHEAD + Vector3.new(8.1, 0, 0))
		local dashedIn: ProjectileSim.Target = {
			id = DODGER,
			positionAt = function(t: number): Vector3?
				return if t < T - 0.25 then ASIDE else AHEAD
			end,
		}
		fire(SHOOTER, T - 0.2, wide)
		fire(SHOOTER, T - 0.2, dashedIn)
		fire(SHOOTER, T - 0.2, standing(DODGER, AHEAD), wallAt(-40))
		fire(DODGER, T - 0.2, standing(DODGER, AHEAD))
		fire(SHOOTER, T - 0.2, standing(OTHER, AHEAD))
		DodgeCount.dodge(DODGER, T, PING)
		expect(underFire()).toBe("0 of 0")
		DodgeCount.dodge(OTHER, T, PING)
		expect(underFire()).toBe("0 of 1")
	end)

	it("is every dodge within 1 s of the shot, by everyone near its line", function()
		DodgeCount.dodge(DODGER, T, PING)
		DodgeCount.dodge(OTHER, T + 0.1, PING)
		DodgeCount.dodge(DODGER, T + 0.4, PING)
		DodgeCount.shot(shotBy(SHOOTER, T + 0.5), noWalls, { standing(DODGER, AHEAD), standing(OTHER, AHEAD) })
		expect(underFire()).toBe("0 of 3")
	end)

	it("is only the dodger's: a shot at someone else changes nothing", function()
		DodgeCount.dodge(DODGER, T, PING)
		fire(SHOOTER, T, standing(OTHER, AHEAD))
		expect(underFire()).toBe("0 of 0")
	end)
end)

describe("DodgeCount: a dodge that met a shot", function()
	it("counts once, however many shots were fired at it and met it", function()
		DodgeCount.dodge(DODGER, T, PING)
		for i = 1, 3 do
			fire(SHOOTER, T + i / 10, standing(DODGER, AHEAD))
			DodgeCount.met(DODGER, T + i / 10)
		end
		expect(underFire()).toBe("1 of 1")
		expect(allDodges()).toBe("1 of 1")
	end)

	it("counts in all dodges only when the shot was fired more than 1 s before it (a slow noodle)", function()
		fire(SHOOTER, T - 1.5, standing(DODGER, AHEAD))
		DodgeCount.dodge(DODGER, T, PING)
		DodgeCount.met(DODGER, T + 0.1)
		expect(underFire()).toBe("0 of 0")
		expect(allDodges()).toBe("1 of 1")
		fire(SHOOTER, T + 0.5, standing(DODGER, AHEAD)) -- the next shot puts the same dodge under fire
		expect(underFire()).toBe("1 of 1")
	end)

	it("is the dodge whose i-frames the shot landed in, not the newest one", function()
		DodgeCount.dodge(DODGER, T, PING)
		DodgeCount.dodge(DODGER, T + 0.4, PING)
		DodgeCount.met(DODGER, T + 0.1) -- a backdated shot, processed after the second dodge
		fire(SHOOTER, T + 1.2, standing(DODGER, AHEAD)) -- within 1 s of the second dodge only
		expect(underFire()).toBe("0 of 1")
		expect(allDodges()).toBe("1 of 2")
	end)

	it("is no dodge at all when the one it met wasn't counted (made outside a round)", function()
		DodgeCount.dodge(DODGER, T, PING)
		DodgeCount.met(DODGER, T + 0.8)
		DodgeCount.met(OTHER, T + 0.1)
		expect(allDodges()).toBe("0 of 1")
	end)
end)

describe("DodgeCount.line", function()
	it("prints zeros before anyone dodged", function()
		expect(DodgeCount.line()).toBe(
			"[Combat] dodges under fire: 0 of 0 met a shot (0%), at 140+ ms ping 0 of 0 (0%); all dodges 0 of 0 (0%); 0 players"
		)
	end)

	it("keeps every dodge since the server started, and rounds down: under 1 in 5 never reads as 20%", function()
		for i = 1, 6 do -- 10 s apart, so each is long over when the next comes
			local at = T + 10 * i
			local id = if i % 2 == 0 then DODGER else OTHER
			fire(SHOOTER, at, standing(id, AHEAD))
			DodgeCount.dodge(id, at, if i <= 2 then 0.141 else 0.139)
			if i == 3 then
				DodgeCount.met(id, at + 0.2)
			end
		end
		DodgeCount.dodge(SHOOTER, T + 100, 0.15) -- not under fire, so not one of the players or the lagged ones either
		DodgeCount.met(SHOOTER, T + 100.1)
		expect(DodgeCount.line()).toBe(
			"[Combat] dodges under fire: 1 of 6 met a shot (16%), at 140+ ms ping 0 of 2 (0%); all dodges 2 of 7 (28%); 2 players"
		)
	end)
end)

return nil
