--!strict
-- The Practice Range rules (#24): which place is the range, the two teleport requests (rate limit, empty payload,
-- the player's state), the rack's next weapon and reach, and the range's no-damage shield.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local RangeRules = require(ServerScriptService.Server.Range.RangeRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local PLACES = {
	[100] = { Start = 1001, Range = 1002 },
	[200] = { Start = 2001, Range = 0 }, -- the range place isn't made yet
}

describe("RangeRules.placesFor", function()
	it("gives the experience's start and range place ids", function()
		expect(RangeRules.placesFor(PLACES, 100)).toEqual({ Start = 1001, Range = 1002 })
	end)

	it("gives zeros for an experience it doesn't know (the CI place, an unpublished file)", function()
		expect(RangeRules.placesFor(PLACES, 999)).toEqual({ Start = 0, Range = 0 })
		expect(RangeRules.placesFor(PLACES, 0)).toEqual({ Start = 0, Range = 0 })
	end)
end)

describe("RangeRules.isRange", function()
	it("is the range only in the experience's configured range place", function()
		expect(RangeRules.isRange(PLACES, 100, 1002, false, nil)).toBe(true)
		expect(RangeRules.isRange(PLACES, 100, 1001, false, nil)).toBe(false)
	end)

	it("never treats place id 0 as the range, even where the range id isn't set", function()
		expect(RangeRules.isRange(PLACES, 200, 0, false, nil)).toBe(false)
		expect(RangeRules.isRange(PLACES, 999, 0, false, nil)).toBe(false)
	end)

	it("lets a Studio session play as the range through the workspace flag", function()
		expect(RangeRules.isRange(PLACES, 0, 0, true, true)).toBe(true)
		expect(RangeRules.isRange(PLACES, 0, 0, true, false)).toBe(false)
		expect(RangeRules.isRange(PLACES, 0, 0, true, nil)).toBe(false)
		expect(RangeRules.isRange(PLACES, 0, 0, true, "true")).toBe(false)
	end)

	it("ignores the workspace flag outside Studio", function()
		expect(RangeRules.isRange(PLACES, 100, 1001, false, true)).toBe(false)
	end)
end)

describe("RangeRules.tellClients", function()
	-- `PracticeRange` is the name HudController, MenuController and RangeEntry spell out
	local function told(gameId: number, inRange: boolean): (unknown, unknown)
		local world = Instance.new("Folder")
		RangeRules.tellClients(world, PLACES, gameId, inRange)
		return world:GetAttribute("PracticeRange"), world:GetAttribute("PracticeRangeOpen")
	end

	it("tells the range's clients where they are, so the main menu and the match HUD stay closed", function()
		local inRange = told(100, true)
		expect(inRange).toBe(true)
	end)

	it("tells the main place's clients they are not in the range, and that there is one to go to", function()
		local inRange, open = told(100, false)
		expect(inRange).toBe(false)
		expect(open).toBe(true)
	end)

	it("says there is none where the range place isn't made (Live for now, a local file)", function()
		for _, gameId in { 200, 999, 0 } do
			local inRange, open = told(gameId, false)
			expect(inRange).toBe(false)
			expect(open).toBe(false)
		end
	end)
end)

describe("RangeRules.parse", function()
	it("takes only an empty request (the client fires with no arguments)", function()
		expect(RangeRules.parse(nil)).toBe(true)
	end)

	it("refuses anything sent with it", function()
		local bad: { any } = { false, true, 0, 0 / 0, "go", {}, { place = 1 }, Instance.new("Folder") }
		for i = 1, 8 do
			expect(RangeRules.parse(bad[i])).toBe(false)
		end
	end)
end)

describe("RangeRules.allow", function()
	it("lets one request through per cooldown", function()
		local limit = RangeRules.newLimit()
		expect(RangeRules.allow(limit, 10)).toBe(true)
		expect(RangeRules.allow(limit, 10 + RangeRules.CooldownSeconds / 2)).toBe(false)
		expect(RangeRules.allow(limit, 10 + RangeRules.CooldownSeconds)).toBe(true)
	end)

	it("allows two a second, so the client's 1.1 s gap survives network jitter", function()
		-- Range.RangeEntry sends at most one request per 1.1 s; the limit counts arrival times, which bunch up
		expect(RangeRules.CooldownSeconds).toBeLessThanOrEqual(0.5)
	end)

	it("refuses a NaN or infinite clock and keeps the limit as it was", function()
		local limit = RangeRules.newLimit()
		expect(RangeRules.allow(limit, 0 / 0)).toBe(false)
		expect(RangeRules.allow(limit, math.huge)).toBe(false)
		expect(RangeRules.allow(limit, -math.huge)).toBe(false)
		expect(RangeRules.allow(limit, 5)).toBe(true)
	end)
end)

describe("RangeRules.open", function()
	local function state(overrides: { [string]: any }?): RangeRules.OpenState
		local s: { [string]: any } = { rangePlaceId = 1002, entered = false, busy = false }
		for key, value in (overrides or {}) :: { [string]: any } do
			s[key] = value
		end
		return s :: any
	end

	it("sends a player in the menu to the range", function()
		expect(RangeRules.open(RangeRules.newLimit(), nil, state(), 1)).toBe(nil)
	end)

	it("checks the rate limit first, before the payload", function()
		local limit = RangeRules.newLimit()
		expect(RangeRules.open(limit, "junk", state(), 1)).toBe("BadPayload")
		expect(RangeRules.open(limit, nil, state(), 1 + RangeRules.CooldownSeconds / 2)).toBe("RateLimited")
	end)

	it("refuses a payload", function()
		expect(RangeRules.open(RangeRules.newLimit(), { place = 1 }, state(), 1)).toBe("BadPayload")
	end)

	it("drops a second request while a teleport is on its way", function()
		expect(RangeRules.open(RangeRules.newLimit(), nil, state({ busy = true }), 1)).toBe("Busy")
	end)

	it("refuses while the range place isn't set up", function()
		expect(RangeRules.open(RangeRules.newLimit(), nil, state({ rangePlaceId = 0 }), 1)).toBe("NotReady")
	end)

	it("refuses a player who pressed PLAY (in the match or waiting for a seat)", function()
		expect(RangeRules.open(RangeRules.newLimit(), nil, state({ entered = true }), 1)).toBe("InMatch")
	end)
end)

describe("RangeRules.leave", function()
	it("sends a player in the range back to the start place", function()
		expect(RangeRules.leave(RangeRules.newLimit(), nil, { startPlaceId = 1001, busy = false }, 1)).toBe(nil)
	end)

	it("rate limits, refuses a payload, drops repeats in flight and needs a start place", function()
		local limit = RangeRules.newLimit()
		expect(RangeRules.leave(limit, nil, { startPlaceId = 1001, busy = false }, 1)).toBe(nil)
		expect(RangeRules.leave(limit, nil, { startPlaceId = 1001, busy = false }, 1 + RangeRules.CooldownSeconds / 2)).toBe(
			"RateLimited"
		)
		expect(RangeRules.leave(RangeRules.newLimit(), 1, { startPlaceId = 1001, busy = false }, 1)).toBe("BadPayload")
		expect(RangeRules.leave(RangeRules.newLimit(), nil, { startPlaceId = 1001, busy = true }, 1)).toBe("Busy")
		expect(RangeRules.leave(RangeRules.newLimit(), nil, { startPlaceId = 0, busy = false }, 1)).toBe("NotReady")
	end)
end)

describe("RangeRules.clientReason", function()
	it("answers only the refusals an honest client can get", function()
		expect(RangeRules.clientReason("NotReady")).toBe("NotReady")
		expect(RangeRules.clientReason("InMatch")).toBe("InMatch")
		expect(RangeRules.clientReason("RateLimited")).toBe(nil)
		expect(RangeRules.clientReason("BadPayload")).toBe(nil)
	end)

	it("keeps quiet on a repeat while a teleport is on its way: the menu stays closed while the trip lands", function()
		expect(RangeRules.clientReason("Busy")).toBe(nil)
	end)
end)

describe("RangeRules.trySpawn", function()
	-- A LoadCharacterAsync that throws `failures` times, then works, for a player wanted for `wantedFor` checks.
	local function fakeSpawn(failures: number, wantedFor: number?)
		local loads, waits, checks = 0, {}, 0
		local deps: RangeRules.SpawnDeps = {
			load = function()
				loads += 1
				if loads <= failures then
					error("appearance fetch failed")
				end
			end,
			wait = function(seconds: number)
				table.insert(waits, seconds)
			end,
			wanted = function(): boolean
				checks += 1
				return wantedFor == nil or checks <= wantedFor
			end,
		}
		return deps, function()
			return loads, waits
		end
	end

	it("spawns once when the first load works", function()
		local deps, counts = fakeSpawn(0)
		expect(RangeRules.trySpawn(deps)).toBe("Spawned")
		local loads, waits = counts()
		expect(loads).toBe(1)
		expect(waits).toEqual({})
	end)

	it("loads again after a throw, waiting longer each time", function()
		local deps, counts = fakeSpawn(2)
		expect(RangeRules.trySpawn(deps)).toBe("Spawned")
		local loads, waits = counts()
		expect(loads).toBe(3)
		expect(waits).toEqual({ RangeRules.SpawnBackoff[1], RangeRules.SpawnBackoff[2] })
	end)

	it("gives up after its tries, so the caller can send the player home", function()
		local deps, counts = fakeSpawn(math.huge)
		expect(RangeRules.trySpawn(deps)).toBe("Failed")
		local loads, waits = counts()
		expect(loads).toBe(RangeRules.SpawnTries)
		expect(#waits).toBe(RangeRules.SpawnTries - 1)
	end)

	it("stops without a word once the player left or already has a body", function()
		local deps, counts = fakeSpawn(math.huge, 1)
		expect(RangeRules.trySpawn(deps)).toBe("Cancelled")
		local loads = counts()
		expect(loads).toBe(1)
	end)
end)

describe("RangeRules.nextRackWeapon", function()
	local RACK = { "ChickenBlaster", "NoodleSniper" }

	it("hands out the next rack weapon after the held one, wrapping", function()
		expect(RangeRules.nextRackWeapon("ChickenBlaster", RACK)).toBe("NoodleSniper")
		expect(RangeRules.nextRackWeapon("NoodleSniper", RACK)).toBe("ChickenBlaster")
	end)

	it("hands out the first rack weapon when the held one isn't on the rack (the starter)", function()
		expect(RangeRules.nextRackWeapon("StarterPistol", RACK)).toBe("ChickenBlaster")
	end)
end)

describe("RangeRules.inReach", function()
	it("is in reach within the distance, measured on the server's positions", function()
		expect(RangeRules.inReach(Vector3.new(0, 0, 0), Vector3.new(3, 0, 4), 5)).toBe(true)
		expect(RangeRules.inReach(Vector3.new(0, 0, 0), Vector3.new(3, 0, 4.1), 5)).toBe(false)
	end)

	it("is out of reach for a position that isn't finite", function()
		expect(RangeRules.inReach(Vector3.new(0 / 0, 0, 0), Vector3.zero, 5)).toBe(false)
		expect(RangeRules.inReach(Vector3.new(math.huge, 0, 0), Vector3.zero, 5)).toBe(false)
	end)
end)

describe("RangeRules.shield", function()
	-- A bare character in the Workspace. It needs a HumanoidRootPart: Humanoid:TakeDamage only spares a character
	-- (checked in the runner: the same model without one takes the damage despite its force field).
	local function dummy(): (Model, Humanoid)
		local model = Instance.new("Model")
		model.Name = "RangeShieldDummy"
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Anchored = true
		root.Parent = model
		local humanoid = Instance.new("Humanoid")
		humanoid.Parent = model
		model.Parent = workspace
		return model, humanoid
	end

	it("puts one hidden force field on the character", function()
		local model = dummy()
		RangeRules.shield(model)
		RangeRules.shield(model)
		local fields = {}
		for _, child in model:GetChildren() do
			if child:IsA("ForceField") then
				table.insert(fields, child)
			end
		end
		expect(#fields).toBe(1)
		expect((fields[1] :: ForceField).Visible).toBe(false)
		model:Destroy()
	end)

	it("adds its own field next to a spawn's timed one, which goes away later", function()
		local model = dummy()
		local spawnField = Instance.new("ForceField")
		spawnField.Parent = model
		RangeRules.shield(model)
		spawnField:Destroy()
		expect(model:FindFirstChildOfClass("ForceField")).never.toBe(nil)
		model:Destroy()
	end)

	it("makes the character take no damage", function()
		local model, humanoid = dummy()
		RangeRules.shield(model)
		humanoid:TakeDamage(60)
		expect(humanoid.Health).toBe(humanoid.MaxHealth)
		model:Destroy()
	end)
end)

describe("RangeRules.firstSpawnReady", function()
	it("waits for the save, so the first body is the saved skin", function()
		expect(RangeRules.firstSpawnReady(false, 0)).toBe(false)
		expect(RangeRules.firstSpawnReady(false, RangeRules.FirstSpawnWaitSeconds - 0.1)).toBe(false)
	end)

	it("spawns as soon as the save has loaded or failed", function()
		expect(RangeRules.firstSpawnReady(true, 0)).toBe(true)
	end)

	it("outlasts ProfileStore's 5 s pause before it reads again a save the last server still held", function()
		expect(RangeRules.firstSpawnReady(false, 6.5)).toBe(false)
	end)

	it("never waits longer than 8 s", function()
		expect(RangeRules.firstSpawnReady(false, 8)).toBe(true)
	end)

	it("spawns on a clock that isn't a finite number, rather than wait forever", function()
		expect(RangeRules.firstSpawnReady(false, 0 / 0)).toBe(true)
		expect(RangeRules.firstSpawnReady(false, math.huge)).toBe(true)
	end)
end)
