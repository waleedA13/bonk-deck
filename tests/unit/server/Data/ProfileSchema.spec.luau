--!strict
-- The saved player profile (#21): template defaults, the migrations hook, and what a load refuses. `prepare` must
-- never change the table it's given: when it refuses, DataService ends the session and ProfileStore writes that
-- same table back, so a half-migrated copy must never reach it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local AutoBuild = require(ReplicatedStorage.Shared.Decks.AutoBuild)
local Config = require(ReplicatedStorage.Shared.Config)
local DeckRules = require(ReplicatedStorage.Shared.Decks.DeckRules)
local ProfileSchema = require(ServerScriptService.Server.Data.ProfileSchema)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- The starter cards (the 15 launch cards, #104, and the 2 weapon cards, #177), each owned at level 1 with no duplicates.
local function starterOwned(): { [string]: { level: number, dupes: number } }
	local owned = {}
	for _, id in Config.Deck.StarterCards do
		owned[id] = { level = 1, dupes = 0 }
	end
	return owned
end

-- The Auto Build deck every new player starts with.
local function starterDeck(): { string }
	return AutoBuild.build(starterOwned(), "balanced", Random.new(Config.Deck.StarterSeed)) :: { string }
end

describe("ProfileSchema.template", function()
	it("starts a new player at level 1 with nothing earned, Meme Mode on and the warm-up not seen", function()
		expect(ProfileSchema.template()).toEqual({
			schema = 5,
			level = 1,
			xp = 0,
			brainCells = 0,
			cosmetics = {},
			settings = { memeMode = true },
			seenWarmup = false,
			ownedCards = starterOwned(),
			decks = {},
			packs = 0,
			packPity = 0,
			equippedSkin = "",
			equippedShopItems = {},
			firstMatchPaid = false,
		})
		expect(ProfileSchema.CURRENT).toBe(5)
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
	it("loads a new profile as the template plus the starter deck", function()
		local ok, data = ProfileSchema.prepare(ProfileSchema.template())
		expect(ok).toBe(true)
		local expected = ProfileSchema.template()
		expected.decks = { { cards = starterDeck() } }
		expect(data).toEqual(expected)
	end)

	it("fills in fields added since the profile was saved, nested ones too, without touching saved values", function()
		-- A profile saved before `seenWarmup` and the settings table existed.
		local ok, data = ProfileSchema.prepare({ schema = 1, level = 4, xp = 30, brainCells = 120, cosmetics = {} })
		expect(ok).toBe(true)
		expect(data).toEqual({
			schema = 5,
			level = 4,
			xp = 30,
			brainCells = 120,
			cosmetics = {},
			settings = { memeMode = true },
			seenWarmup = false,
			ownedCards = starterOwned(),
			decks = { { cards = starterDeck() } },
			packs = 3, -- one pack for each level gained before packs existed (#107)
			packPity = 0,
			equippedSkin = "", -- no pick yet (#182)
			equippedShopItems = {},
			firstMatchPaid = true, -- level 4: a match was paid before (#330)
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

describe("ProfileSchema owned cards and decks (#104)", function()
	-- Real shapes saved before #104: schema 1 as #21 shipped it, and a profile from before the schema field.
	local OLD_SHAPES: { { [string]: any } } = {
		{
			schema = 1,
			level = 4,
			xp = 30,
			brainCells = 120,
			cosmetics = { GoldenChicken = true },
			settings = { memeMode = false },
			seenWarmup = true,
		},
		{ level = 2, xp = 5, brainCells = 0, cosmetics = {} },
	}

	it("migrates an old save to the current schema with the starter cards and a legal starter deck", function()
		for _, raw in OLD_SHAPES do
			local before = ProfileSchema.copy(raw)
			local ok, result = ProfileSchema.prepare(raw)
			expect(ok).toBe(true)
			local data = result :: ProfileSchema.PlayerData
			expect(data.schema).toBe(ProfileSchema.CURRENT)
			expect(data.level).toBe(raw.level)
			expect(data.brainCells).toBe(raw.brainCells)
			expect(data.cosmetics).toEqual(raw.cosmetics)
			expect(data.ownedCards).toEqual(starterOwned())
			expect(#data.decks).toBe(1)
			expect(data.decks[1].cards).toEqual(starterDeck())
			expect((DeckRules.check(data.decks[1].cards, data.ownedCards))).toBe(true)
			expect(raw).toEqual(before)
		end
		local ok, result = ProfileSchema.prepare(OLD_SHAPES[1])
		expect(ok).toBe(true)
		expect((result :: ProfileSchema.PlayerData).settings.memeMode).toBe(false)
		expect((result :: ProfileSchema.PlayerData).seenWarmup).toBe(true)
	end)

	it("keeps a saved deck as it is, even one the rules refuse now, so the player can fix it", function()
		local legal = { cards = starterDeck() }
		local short = { cards = { "Zoomies", "Zoomies", "ExtraCrispy" } }
		for _, saved in { legal, short } do
			local ok, result = ProfileSchema.prepare({ schema = 2, decks = { ProfileSchema.copy(saved) } })
			expect(ok).toBe(true)
			expect((result :: ProfileSchema.PlayerData).decks).toEqual({ saved })
		end
	end)

	it("gives a player with no deck the starter deck", function()
		local ok, result = ProfileSchema.prepare({ schema = 2, decks = {} })
		expect(ok).toBe(true)
		expect((result :: ProfileSchema.PlayerData).decks).toEqual({ { cards = starterDeck() } })
	end)

	it("grants any starter card a save is missing and keeps the levels of cards it has", function()
		local ok, result = ProfileSchema.prepare({
			schema = 2,
			ownedCards = { Zoomies = { level = 3, dupes = 2 }, PackCard = { level = 1, dupes = 0 } },
		})
		expect(ok).toBe(true)
		local expected = starterOwned()
		expected.Zoomies = { level = 3, dupes = 2 }
		expected.PackCard = { level = 1, dupes = 0 }
		expect((result :: ProfileSchema.PlayerData).ownedCards).toEqual(expected)
	end)

	it("refuses owned cards or decks of the wrong shape instead of overwriting them", function()
		local bad: { { [string]: any } } = {
			{ schema = 2, ownedCards = "all" },
			{ schema = 2, ownedCards = { "Zoomies" } },
			{ schema = 2, ownedCards = { Zoomies = true } },
			{ schema = 2, ownedCards = { Zoomies = { level = 0, dupes = 0 } } },
			{ schema = 2, ownedCards = { Zoomies = { level = 1.5, dupes = 0 } } },
			{ schema = 2, ownedCards = { Zoomies = { level = 1, dupes = -1 } } },
			{ schema = 2, ownedCards = { Zoomies = { level = 0 / 0, dupes = 0 } } },
			{ schema = 2, decks = "deck" },
			{ schema = 2, decks = { Main = { cards = {} } } },
			{ schema = 2, decks = { {} } },
			{ schema = 2, decks = { { cards = "Zoomies" } } },
			{ schema = 2, decks = { { cards = { 1, 2 } } } },
			{ schema = 2, decks = { { cards = { Zoomies = 3 } } } },
		}
		for i, raw in bad do
			local before = ProfileSchema.copy(raw)
			local ok, _, kind = ProfileSchema.prepare(raw)
			expect(`{i} ok={ok} kind={kind}`).toBe(`{i} ok=false kind=invalid`)
			expect(raw).toEqual(before)
		end
	end)
end)

describe("ProfileSchema packs (#107)", function()
	-- A save as #104 shipped it: schema 2, owned cards and a deck, no packs yet.
	local function schema2(level: number): { [string]: any }
		local owned = starterOwned()
		owned.Zoomies = { level = 3, dupes = 2 }
		return {
			schema = 2,
			level = level,
			xp = 40,
			brainCells = 75,
			cosmetics = {},
			settings = { memeMode = true },
			seenWarmup = true,
			ownedCards = owned,
			decks = { { cards = starterDeck() } },
		}
	end

	it("moves a schema 2 save past schema 3 with one unopened pack for each level gained, keeping the rest", function()
		local raw = schema2(6)
		local before = ProfileSchema.copy(raw)
		local ok, result = ProfileSchema.prepare(raw)
		expect(ok).toBe(true)
		local data = result :: ProfileSchema.PlayerData
		expect(data.schema).toBe(ProfileSchema.CURRENT)
		expect(data.packs).toBe(5)
		expect(data.packPity).toBe(0)
		expect(data.ownedCards.Zoomies).toEqual({ level = 3, dupes = 2 })
		expect(data.decks).toEqual(before.decks)
		expect(data.brainCells).toBe(75)
		expect(raw).toEqual(before)
	end)

	it("gives level 1 no packs, and schema 1 and schema-less saves their levels' packs", function()
		local ok, result = ProfileSchema.prepare(schema2(1))
		expect(ok).toBe(true)
		expect((result :: ProfileSchema.PlayerData).packs).toBe(0)
		local olds: { { [string]: any } } =
			{ { schema = 1, level = 4, xp = 0, brainCells = 0, cosmetics = {} }, { level = 2 } }
		for _, raw in olds do
			local ok2, result2 = ProfileSchema.prepare(raw)
			expect(ok2).toBe(true)
			expect((result2 :: ProfileSchema.PlayerData).packs).toBe(raw.level - 1)
			expect((result2 :: ProfileSchema.PlayerData).packPity).toBe(0)
		end
	end)

	it("keeps a schema 3 save's packs and pity count as saved, granting nothing again", function()
		local raw = schema2(6)
		raw.schema = 3
		raw.packs = 1
		raw.packPity = 7
		local ok, result = ProfileSchema.prepare(raw)
		expect(ok).toBe(true)
		expect((result :: ProfileSchema.PlayerData).packs).toBe(1)
		expect((result :: ProfileSchema.PlayerData).packPity).toBe(7)
	end)

	it("refuses packs or a pity count that isn't a whole number of 0 or more instead of overwriting them", function()
		local bad: { { [string]: any } } = {
			{ schema = 3, packs = -1 },
			{ schema = 3, packs = 1.5 },
			{ schema = 3, packs = 0 / 0 },
			{ schema = 3, packs = math.huge },
			{ schema = 3, packs = "2" },
			{ schema = 3, packPity = -1 },
			{ schema = 3, packPity = 0.5 },
		}
		for i, raw in bad do
			local before = ProfileSchema.copy(raw)
			local ok, _, kind = ProfileSchema.prepare(raw)
			expect(`{i} ok={ok} kind={kind}`).toBe(`{i} ok=false kind=invalid`)
			expect(raw).toEqual(before)
		end
	end)

	it("makes a schema 2 server refuse a schema 3 save as newer, so a rollback can't drop packs", function()
		local raw = schema2(6)
		raw.schema = 3
		raw.packs = 4
		local knowsSchema2: { ProfileSchema.Migration } = { function() end }
		local ok, _, kind = ProfileSchema.migrate(raw, knowsSchema2)
		expect(ok).toBe(false)
		expect(kind).toBe("newer")
	end)
end)

describe("ProfileSchema weapon cards in older saves (#177)", function()
	-- A real schema 3 save (#107): the 15 launch cards, some levelled, a saved deck, packs.
	local function schema3(): { [string]: any }
		local owned = {}
		for _, id in Config.Deck.StarterCards do
			if id ~= "ChickenBlaster" and id ~= "NoodleSniper" then
				owned[id] = { level = 1, dupes = 0 }
			end
		end
		owned.Zoomies = { level = 4, dupes = 3 }
		return {
			schema = 3,
			level = 6,
			xp = 12,
			brainCells = 40,
			cosmetics = { GoldenChicken = true },
			settings = { memeMode = false },
			seenWarmup = true,
			ownedCards = owned,
			decks = { { cards = { "Zoomies", "Zoomies", "ExtraCrispy" } } },
			packs = 2,
			packPity = 5,
		}
	end

	it("gives a schema 3 save both weapon cards at level 1, touching nothing else", function()
		local raw = schema3()
		local before = ProfileSchema.copy(raw)
		local ok, result = ProfileSchema.prepare(raw)
		expect(ok).toBe(true)
		local data = result :: ProfileSchema.PlayerData
		expect(data.schema).toBe(ProfileSchema.CURRENT)
		expect(data.ownedCards.ChickenBlaster).toEqual({ level = 1, dupes = 0 })
		expect(data.ownedCards.NoodleSniper).toEqual({ level = 1, dupes = 0 })
		expect(data.ownedCards.Zoomies).toEqual({ level = 4, dupes = 3 })
		expect(data.decks).toEqual(before.decks) -- a saved deck is never changed on load
		expect(data.packs).toBe(2)
		expect(data.packPity).toBe(5)
		expect(data.level).toBe(6)
		expect(data.settings.memeMode).toBe(false)
		expect(raw).toEqual(before) -- prepare never changes what ProfileStore loaded
	end)

	it("runs the step itself, not only the template fill, so the grant is versioned", function()
		local ok, result = ProfileSchema.migrate(schema3(), {
			function() end,
			function() end,
			ProfileSchema.MIGRATIONS[3],
		})
		expect(ok).toBe(true)
		expect((result :: any).ownedCards.ChickenBlaster).toEqual({ level = 1, dupes = 0 })
		expect((result :: any).ownedCards.NoodleSniper).toEqual({ level = 1, dupes = 0 })
	end)

	it("keeps a weapon card a save already has as it is", function()
		local raw = schema3()
		raw.ownedCards.NoodleSniper = { level = 2, dupes = 1 }
		local ok, result = ProfileSchema.prepare(raw)
		expect(ok).toBe(true)
		expect((result :: ProfileSchema.PlayerData).ownedCards.NoodleSniper).toEqual({ level = 2, dupes = 1 })
		expect((result :: ProfileSchema.PlayerData).ownedCards.ChickenBlaster).toEqual({ level = 1, dupes = 0 })
	end)

	it("gives schema 1, schema 2 and schema-less saves both weapon cards too", function()
		local olds: { { [string]: any } } = {
			{ schema = 1, level = 3, xp = 0, brainCells = 0, cosmetics = {} },
			{ schema = 2, ownedCards = { Zoomies = { level = 2, dupes = 1 } }, decks = {} },
			{ level = 2 },
		}
		for i, raw in olds do
			local ok, result = ProfileSchema.prepare(raw)
			expect(`{i} ok={ok}`).toBe(`{i} ok=true`)
			local owned = (result :: ProfileSchema.PlayerData).ownedCards
			expect(owned.ChickenBlaster).toEqual({ level = 1, dupes = 0 })
			expect(owned.NoodleSniper).toEqual({ level = 1, dupes = 0 })
		end
	end)

	it("leaves owned cards of the wrong shape for validate to refuse, never overwriting them", function()
		local raw = schema3()
		raw.ownedCards = "all"
		local ok, _, kind = ProfileSchema.prepare(raw)
		expect(ok).toBe(false)
		expect(kind).toBe("invalid")
	end)

	it("makes a schema 3 server refuse a schema 4 save as newer, so a rollback can't drop the weapon cards", function()
		local raw = schema3()
		raw.schema = 4
		local knowsSchema3: { ProfileSchema.Migration } = { function() end, function() end }
		local ok, _, kind = ProfileSchema.migrate(raw, knowsSchema3)
		expect(ok).toBe(false)
		expect(kind).toBe("newer")
	end)
end)

describe("ProfileSchema equipped skin (#182)", function()
	-- Saves from before #182, one per schema that has shipped: none of them has `equippedSkin`.
	local function oldSaves(): { { [string]: any } }
		return {
			{ level = 2 },
			{ schema = 1, level = 3, xp = 0, brainCells = 10, cosmetics = {} },
			{ schema = 2, level = 1, ownedCards = starterOwned(), decks = { { cards = starterDeck() } } },
			{ schema = 3, level = 4, packs = 1, packPity = 2 },
		}
	end

	it('loads every older save with no equippedSkin as "" (no pick: SkinService wears the DefaultSkin)', function()
		for i, raw in oldSaves() do
			local before = ProfileSchema.copy(raw)
			local ok, result = ProfileSchema.prepare(raw)
			expect(`{i} ok={ok}`).toBe(`{i} ok=true`)
			local data = result :: ProfileSchema.PlayerData
			expect(data.equippedSkin).toBe("")
			expect(data.level).toBe(raw.level)
			expect(raw).toEqual(before)
		end
	end)

	it("keeps a saved pick as it is", function()
		local ok, result = ProfileSchema.prepare({ schema = 3, equippedSkin = "CapyBaraBa" })
		expect(ok).toBe(true)
		expect((result :: ProfileSchema.PlayerData).equippedSkin).toBe("CapyBaraBa")
	end)

	it("survives a server that doesn't know the field, so a rollback can't drop the pick", function()
		local raw = { schema = 3, level = 2, equippedSkin = "CapyBaraBa" }
		local knowsSchema3: { ProfileSchema.Migration } = { function() end, function() end }
		local ok, result = ProfileSchema.migrate(raw, knowsSchema3)
		expect(ok).toBe(true)
		expect((result :: { [string]: any }).equippedSkin).toBe("CapyBaraBa")
	end)

	it("refuses an equippedSkin that isn't a short UTF-8 string instead of overwriting it", function()
		local bad: { any } = { 5, true, {}, string.rep("a", 65), "\255" }
		for i, value in bad do
			local raw = { schema = 3, equippedSkin = value }
			local ok, _, kind = ProfileSchema.prepare(raw)
			expect(`{i} ok={ok} kind={kind}`).toBe(`{i} ok=false kind=invalid`)
		end
	end)
end)

describe("ProfileSchema equipped shop items (#450)", function()
	it("loads a save of every schema so far without the field as nothing equipped, and changes nothing else", function()
		for schema = 1, 5 do
			local raw = { schema = schema, level = 3, xp = 5, brainCells = 12, equippedSkin = "CapyBaraBa" }
			local before = ProfileSchema.copy(raw)
			local ok, result = ProfileSchema.prepare(raw)
			expect(`{schema} ok={ok}`).toBe(`{schema} ok=true`)
			local data = result :: ProfileSchema.PlayerData
			expect(data.equippedShopItems).toEqual({})
			expect({ data.level, data.xp, data.brainCells }).toEqual({ 3, 5, 12 })
			expect(data.equippedSkin).toBe("CapyBaraBa")
			expect(raw).toEqual(before)
		end
	end)

	it("keeps the saved picks as they are, one from a newer version too", function()
		local picks = { KnockoutEffect = "PopQuiz", FutureSlot = "FutureItem" }
		local ok, result = ProfileSchema.prepare({ schema = 5, equippedShopItems = picks })
		expect(ok).toBe(true)
		expect((result :: ProfileSchema.PlayerData).equippedShopItems).toEqual(picks)
	end)

	it("needs no new schema, so a server from before the shop still loads the save and keeps the picks", function()
		expect(ProfileSchema.CURRENT).toBe(5)
		local saved = ProfileSchema.template()
		saved.equippedShopItems.WinCrown = "BigCheese"
		local ok, result = ProfileSchema.migrate(saved, ProfileSchema.MIGRATIONS :: any)
		expect(ok).toBe(true)
		expect((result :: { [string]: any }).equippedShopItems).toEqual({ WinCrown = "BigCheese" })
	end)

	it("refuses picks that aren't [slot] = item id instead of overwriting them", function()
		local bad: { any } = {
			5,
			"PopQuiz",
			{ "PopQuiz" },
			{ KnockoutEffect = 5 },
			{ KnockoutEffect = "" },
			{ KnockoutEffect = string.rep("a", 65) },
			{ [string.rep("a", 65)] = "PopQuiz" },
			{ KnockoutEffect = "\255" },
		}
		for i, value in bad do
			local ok, _, kind = ProfileSchema.prepare({ schema = 5, equippedShopItems = value })
			expect(`{i} ok={ok} kind={kind}`).toBe(`{i} ok=false kind=invalid`)
		end
	end)
end)

describe("ProfileSchema first match paid (#330)", function()
	-- XP comes only from match pay and is never taken away, so XP or a level above 1 means a match was paid before.
	local function paidAfter(raw: { [string]: any }): boolean
		local before = ProfileSchema.copy(raw)
		local ok, result = ProfileSchema.prepare(raw)
		expect(ok).toBe(true)
		expect(raw).toEqual(before) -- prepare never changes what ProfileStore loaded
		return (result :: ProfileSchema.PlayerData).firstMatchPaid
	end

	it("marks every older save that was already paid for a match, so it can't collect a second first match", function()
		for _, schema in { 1, 2, 3, 4 } do
			expect(paidAfter({ schema = schema, level = 1, xp = 70 })).toBe(true)
			expect(paidAfter({ schema = schema, level = 3, xp = 0 })).toBe(true)
		end
		expect(paidAfter({ level = 2 })).toBe(true) -- a save from before the schema field
	end)

	it("leaves the first match open for an older save no match ever paid", function()
		for _, schema in { 1, 2, 3, 4 } do
			expect(paidAfter({ schema = schema, level = 1, xp = 0 })).toBe(false)
		end
		-- seenWarmup is no sign of pay: a Practice Range visit sets it too
		expect(paidAfter({ schema = 4, level = 1, xp = 0, seenWarmup = true })).toBe(false)
		expect(paidAfter({})).toBe(false)
	end)

	it("keeps the mark of a current save as it is", function()
		expect(paidAfter({ schema = 5, level = 1, xp = 0, firstMatchPaid = true })).toBe(true)
		expect(paidAfter({ schema = 5, level = 1, xp = 0, firstMatchPaid = false })).toBe(false)
	end)

	it("refuses a mark that isn't a boolean, and a bad level or XP, instead of overwriting them", function()
		local bad: { { [string]: any } } = {
			{ schema = 5, firstMatchPaid = "yes" },
			{ schema = 5, firstMatchPaid = 1 },
			{ schema = 4, xp = "70" },
			{ schema = 4, xp = 0 / 0 },
			{ schema = 4, level = {} },
		}
		for i, raw in bad do
			local ok, _, kind = ProfileSchema.prepare(raw)
			expect(`{i} ok={ok} kind={kind}`).toBe(`{i} ok=false kind=invalid`)
		end
	end)
end)

-- The counts of a visit that is between two servers (#24). Not in the template: a save has it only then. Nothing in play
-- reads it, so a bad one is dropped and never keeps a player out.
describe("ProfileSchema.takeVisit (#24)", function()
	local function load(visit: any): ProfileSchema.PlayerData
		local ok, result = ProfileSchema.prepare({ schema = 5, level = 2, xp = 10, visit = visit })
		expect(ok).toBe(true)
		return result :: ProfileSchema.PlayerData
	end

	it("takes the visit out of the save", function()
		local data = load({ at = 100, matches = 1, steps = { "Joined" }, events = {} })
		local visit = ProfileSchema.takeVisit(data, 130, 60)
		expect(visit).toEqual({ at = 100, matches = 1, steps = { "Joined" }, events = {} })
		expect(data.visit).toBe(nil)
		expect(ProfileSchema.takeVisit(data, 130, 60)).toBe(nil)
	end)

	it("gives nothing for a save without one, and for one that is too old", function()
		expect(ProfileSchema.takeVisit(load(nil), 130, 60)).toBe(nil)
		local old = load({ at = 69, matches = 1, steps = { "Joined" }, events = {} })
		expect(ProfileSchema.takeVisit(old, 130, 60)).toBe(nil)
		expect(old.visit).toBe(nil)
	end)

	it("drops a visit of the wrong shape and still loads the save", function()
		local bad: { any } = {
			"Joined",
			{},
			{ at = 100, matches = 1, steps = { "Joined" } },
			{ at = "100", matches = 1, steps = {}, events = {} },
			{ at = 100, matches = -1, steps = {}, events = {} },
			{ at = 100, matches = 0 / 0, steps = {}, events = {} },
			{ at = 100, matches = 1, steps = "Joined", events = {} },
			{ at = 100, matches = 1, steps = { Joined = true }, events = {} },
			{ at = 100, matches = 1, steps = {}, events = { 5 } },
		}
		for i, visit in bad do
			local data = load(visit)
			expect(`{i} {ProfileSchema.takeVisit(data, 100, 60)}`).toBe(`{i} nil`)
			expect(data.visit).toBe(nil)
			expect(data.level).toBe(2)
		end
	end)
end)

return nil
