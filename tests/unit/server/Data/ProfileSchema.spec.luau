--!strict
-- The saved player profile (#21): template defaults, the migrations hook, and what a load refuses. `prepare` must
-- never change the table it's given: when it refuses, DataService ends the session and ProfileStore writes that
-- same table back, so a half-migrated copy must never reach it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ProfileSchema = require(ServerScriptService.Server.Data.ProfileSchema)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("ProfileSchema.template", function()
	it("starts a new player at level 1 with nothing earned, Meme Mode on and the warm-up not seen", function()
		expect(ProfileSchema.template()).toEqual({
			schema = 1,
			level = 1,
			xp = 0,
			brainCells = 0,
			cosmetics = {},
			settings = { memeMode = true },
			seenWarmup = false,
		})
		expect(ProfileSchema.CURRENT).toBe(1)
	end)

	it("hands every player their own copy, nested tables included", function()
		local a = ProfileSchema.template()
		local b = ProfileSchema.template()
		expect(a).never.toBe(b)
		expect(a.cosmetics).never.toBe(b.cosmetics)
		expect(a.settings).never.toBe(b.settings)
		a.settings.memeMode = false
		expect(b.settings.memeMode).toBe(true)
	end)
end)

describe("ProfileSchema.migrate", function()
	-- A made-up history for the hook itself: v1 stored "coins", v2 renamed it, v3 added a counter.
	local MIGRATIONS: { ProfileSchema.Migration } = {
		function(data) -- 1 -> 2
			data.brainCells = data.coins
			data.coins = nil
		end,
		function(data) -- 2 -> 3
			data.matches = 0
		end,
	}

	it("runs every step from the saved schema up to the current one, in order", function()
		local ok, result = ProfileSchema.migrate({ schema = 1, coins = 40 }, MIGRATIONS)
		expect(ok).toBe(true)
		expect(result).toEqual({ schema = 3, brainCells = 40, matches = 0 })
	end)

	it("starts from the saved schema, skipping steps already applied", function()
		local ok, result = ProfileSchema.migrate({ schema = 2, brainCells = 5 }, MIGRATIONS)
		expect(ok).toBe(true)
		expect(result).toEqual({ schema = 3, brainCells = 5, matches = 0 })
	end)

	it("treats a profile with no schema field as schema 1", function()
		local ok, result = ProfileSchema.migrate({ coins = 7 }, MIGRATIONS)
		expect(ok).toBe(true)
		expect(result).toEqual({ schema = 3, brainCells = 7, matches = 0 })
	end)

	it("never changes the table it was given", function()
		local raw = { schema = 1, coins = 40 }
		ProfileSchema.migrate(raw, MIGRATIONS)
		expect(raw).toEqual({ schema = 1, coins = 40 })
	end)

	it("refuses a profile saved by a newer version of the game", function()
		local raw = { schema = 4, brainCells = 9, futureField = true }
		local ok, reason, kind = ProfileSchema.migrate(raw, MIGRATIONS)
		expect(ok).toBe(false)
		expect(reason).toMatch("newer")
		expect(kind).toBe("newer")
		expect(raw).toEqual({ schema = 4, brainCells = 9, futureField = true })
	end)

	it("refuses when a step fails, leaving the original untouched", function()
		local raw = { schema = 1, coins = 40 }
		local ok, reason = ProfileSchema.migrate(raw, {
			function(data)
				data.coins = nil
				error("broken step")
			end,
		})
		expect(ok).toBe(false)
		expect(reason).toMatch("broken step")
		expect(select(3, ProfileSchema.migrate({ schema = 1 }, { error :: any }))).toBe("invalid")
		expect(raw).toEqual({ schema = 1, coins = 40 })
	end)

	it("refuses data that isn't a table or has a bad schema number", function()
		expect((ProfileSchema.migrate("nope", MIGRATIONS))).toBe(false)
		expect((ProfileSchema.migrate({ schema = 0 }, MIGRATIONS))).toBe(false)
		expect((ProfileSchema.migrate({ schema = 1.5 }, MIGRATIONS))).toBe(false)
		expect((ProfileSchema.migrate({ schema = "1" }, MIGRATIONS))).toBe(false)
	end)
end)

describe("ProfileSchema.prepare", function()
	it("loads a new profile as the template", function()
		local ok, data = ProfileSchema.prepare(ProfileSchema.template())
		expect(ok).toBe(true)
		expect(data).toEqual(ProfileSchema.template())
	end)

	it("fills in fields added since the profile was saved, nested ones too, without touching saved values", function()
		-- A profile saved before `seenWarmup` and the settings table existed.
		local ok, data = ProfileSchema.prepare({ schema = 1, level = 4, xp = 30, brainCells = 120, cosmetics = {} })
		expect(ok).toBe(true)
		expect(data).toEqual({
			schema = 1,
			level = 4,
			xp = 30,
			brainCells = 120,
			cosmetics = {},
			settings = { memeMode = true },
			seenWarmup = false,
		})
		local ok2, data2 = ProfileSchema.prepare({ schema = 1, settings = { memeMode = false } })
		expect(ok2).toBe(true)
		expect((data2 :: ProfileSchema.PlayerData).settings.memeMode).toBe(false)
	end)

	it("keeps owned cosmetics", function()
		local ok, data = ProfileSchema.prepare({ schema = 1, cosmetics = { GoldenChicken = true } })
		expect(ok).toBe(true)
		expect((data :: ProfileSchema.PlayerData).cosmetics).toEqual({ GoldenChicken = true })
	end)

	it("refuses saved values of the wrong type or out of range instead of overwriting them", function()
		local bad: { { [string]: any } } = {
			{ schema = 1, brainCells = -1 },
			{ schema = 1, brainCells = 0 / 0 },
			{ schema = 1, brainCells = math.huge },
			{ schema = 1, brainCells = 2.5 },
			{ schema = 1, xp = "10" },
			{ schema = 1, level = 0 },
			{ schema = 1, seenWarmup = "yes" },
			{ schema = 1, settings = { memeMode = 1 } },
			{ schema = 1, settings = "on" },
			{ schema = 1, cosmetics = { "GoldenChicken" } },
			{ schema = 1, cosmetics = { GoldenChicken = 1 } },
		}
		for _, raw in bad do
			local before = table.clone(raw)
			local ok, reason, kind = ProfileSchema.prepare(raw)
			expect(ok).toBe(false)
			expect(typeof(reason)).toBe("string")
			expect(kind).toBe("invalid")
			expect(raw).toEqual(before)
		end
	end)

	it("refuses a profile from a newer version of the game", function()
		local ok, reason, kind = ProfileSchema.prepare({ schema = ProfileSchema.CURRENT + 1 })
		expect(ok).toBe(false)
		expect(reason).toMatch("newer")
		expect(kind).toBe("newer")
	end)
end)

describe("ProfileSchema.copy", function()
	it("copies nested tables, so changing the copy never changes the original", function()
		local original = { a = 1, nested = { b = { c = 2 } } }
		local copy = ProfileSchema.copy(original)
		expect(copy).toEqual(original)
		copy.nested.b.c = 3
		expect(original.nested.b.c).toBe(2)
		expect(ProfileSchema.copy(5)).toBe(5)
	end)
end)
