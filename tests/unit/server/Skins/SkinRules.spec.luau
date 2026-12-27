--!strict
-- Skin picks (#182), pure rules: the EquipSkin payload, who owns which skin, the rate limit, which skin a player
-- wears (old saves with no pick wear the folder's DefaultSkin) and which models count as skins.
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CombatConfig = require(ServerScriptService.Server.Combat.CombatConfig)
local SkinRules = require(ServerScriptService.Server.Skins.SkinRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- One request's outcome as "id/why", so a nil id and its reason compare in one line.
local function outcome(id: string?, why: string?): string
	return `{id}/{why}`
end

local OWNED = { SirYapsalot = true, CapyBaraBa = true }

describe("SkinRules.parse", function()
	it("takes a skin id: a short string", function()
		expect(SkinRules.parse("SirYapsalot")).toBe("SirYapsalot")
		expect(SkinRules.parse("Avatar")).toBe("Avatar")
		expect(SkinRules.parse(string.rep("a", SkinRules.MaxIdLength))).toBe(string.rep("a", SkinRules.MaxIdLength))
	end)

	it("refuses anything else: other types, empty, too long or not UTF-8", function()
		local bad: { any } = {
			123,
			true,
			{ "SirYapsalot" },
			{ id = "SirYapsalot" },
			Vector3.zero,
			"",
			string.rep("a", SkinRules.MaxIdLength + 1),
			"\255\254",
		}
		for i, payload in bad do
			expect(`{i}: {SkinRules.parse(payload)}`).toBe(`{i}: nil`)
		end
		expect(SkinRules.parse(nil)).toBe(nil)
	end)
end)

describe("SkinRules.owned", function()
	it("owns every skin in the game at launch (HANDOFF §7)", function()
		expect(SkinRules.owned({ "SirYapsalot", "CapyBaraBa" })).toEqual(OWNED)
		expect(SkinRules.owned({})).toEqual({})
	end)

	it("writes the OwnedSkins attribute as the ids joined by commas, sorted", function()
		expect(SkinRules.ownedAttribute(OWNED)).toBe("CapyBaraBa,SirYapsalot")
		expect(SkinRules.ownedAttribute({})).toBe("")
	end)
end)

describe("SkinRules.canWear", function()
	it("lets a player wear an owned skin and nothing else, the old avatar pick included", function()
		expect(SkinRules.canWear("SirYapsalot", OWNED)).toBe(true)
		expect(SkinRules.canWear(SkinRules.Avatar, OWNED)).toBe(false)
		expect(SkinRules.canWear("LilRizzler", OWNED)).toBe(false)
		expect(SkinRules.canWear("", OWNED)).toBe(false)
	end)
end)

describe("SkinRules.resolve", function()
	it("wears the saved pick while the player can still wear it", function()
		expect(SkinRules.resolve("CapyBaraBa", OWNED, "SirYapsalot")).toBe("CapyBaraBa")
	end)

	it("turns a saved Avatar, from when the menu had YOUR AVATAR, into the DefaultSkin", function()
		expect(SkinRules.resolve(SkinRules.Avatar, OWNED, "SirYapsalot")).toBe("SirYapsalot")
		expect(SkinRules.resolve(SkinRules.Avatar, OWNED, nil)).toBe("CapyBaraBa")
		expect(SkinRules.resolve(SkinRules.Avatar, {}, nil)).toBe(nil)
	end)

	it("gives an old save with no pick, or a pick no longer in the game, the folder's DefaultSkin", function()
		expect(SkinRules.resolve("", OWNED, "SirYapsalot")).toBe("SirYapsalot")
		expect(SkinRules.resolve(nil, OWNED, "SirYapsalot")).toBe("SirYapsalot")
		expect(SkinRules.resolve("RetiredSkin", OWNED, "SirYapsalot")).toBe("SirYapsalot")
	end)

	it("falls back to the first owned skin, never the avatar, when there is no usable DefaultSkin", function()
		expect(SkinRules.resolve("", OWNED, nil)).toBe("CapyBaraBa")
		expect(SkinRules.resolve("", OWNED, "NotInTheGame")).toBe("CapyBaraBa")
	end)

	it("gives nothing when the game has no skins and there is no pick to show", function()
		expect(SkinRules.resolve("", {}, nil)).toBe(nil)
		expect(SkinRules.resolve("SirYapsalot", {}, "SirYapsalot")).toBe(nil)
	end)
end)

describe("SkinRules.body", function()
	it("spawns an owned pick in that skin", function()
		expect(SkinRules.body("CapyBaraBa", OWNED, "SirYapsalot")).toBe("CapyBaraBa")
	end)

	it("spawns the avatar pick, and anything not owned, in the DefaultSkin: no own avatar in a match", function()
		expect(SkinRules.body(SkinRules.Avatar, OWNED, "SirYapsalot")).toBe("SirYapsalot")
		expect(SkinRules.body("LilRizzler", OWNED, "SirYapsalot")).toBe("SirYapsalot")
		expect(SkinRules.body(nil, OWNED, "SirYapsalot")).toBe("SirYapsalot")
		expect(SkinRules.body(SkinRules.Avatar, OWNED, nil)).toBe("CapyBaraBa")
	end)

	it("gives no skin when the game has none (the place's own StarterCharacter, if any, spawns)", function()
		expect(SkinRules.body(SkinRules.Avatar, {}, "SirYapsalot")).toBe(nil)
	end)
end)

describe("SkinRules.request", function()
	it("takes an owned skin and refuses the avatar", function()
		local limit = SkinRules.newLimit()
		expect((SkinRules.request(limit, "CapyBaraBa", 10, OWNED))).toBe("CapyBaraBa")
		expect(outcome(SkinRules.request(limit, SkinRules.Avatar, 10.1, OWNED))).toBe("nil/NotOwned")
	end)

	it("drops a wrong type and a skin the player doesn't own, saying why", function()
		local limit = SkinRules.newLimit()
		expect(outcome(SkinRules.request(limit, 5, 1, OWNED))).toBe("nil/BadPayload")
		expect(outcome(SkinRules.request(limit, "LilRizzler", 1, OWNED))).toBe("nil/NotOwned")
	end)

	it("drops spam past RequestsPerSecond in one second, bad payloads counted too, then opens again", function()
		local limit = SkinRules.newLimit()
		expect(SkinRules.RequestsPerSecond).toBe(4)
		expect((SkinRules.request(limit, 1, 0, OWNED))).toBe(nil)
		for i = 2, SkinRules.RequestsPerSecond do
			expect(`{i}: {SkinRules.request(limit, "SirYapsalot", 0.1 * i, OWNED)}`).toBe(`{i}: SirYapsalot`)
		end
		expect(outcome(SkinRules.request(limit, "SirYapsalot", 0.9, OWNED))).toBe("nil/RateLimited")
		expect((SkinRules.request(limit, "SirYapsalot", 1.01, OWNED))).toBe("SirYapsalot")
	end)

	it("refuses a NaN clock instead of letting it reset the window", function()
		local limit = SkinRules.newLimit()
		expect(outcome(SkinRules.request(limit, "SirYapsalot", 0 / 0, OWNED))).toBe("nil/RateLimited")
	end)
end)

describe("SkinRules.modelProblem", function()
	local function facts(overrides: { [string]: any }?): SkinRules.ModelFacts
		local f: { [string]: any } = {
			name = "SirYapsalot",
			isModel = true,
			humanoids = 1,
			rigType = "R15",
			hasRoot = true,
			hasHead = true,
			scripts = 0,
			archivable = true,
			headOffset = CombatConfig.HeadOffset,
			rootHeight = SkinRules.DefaultRootHeight,
		}
		for key, value in (overrides or {}) :: { [string]: any } do
			f[key] = value
		end
		return (f :: any) :: SkinRules.ModelFacts
	end

	it("accepts an R15 character model with a root and a head and no scripts", function()
		expect(SkinRules.modelProblem(facts())).toBe(nil)
	end)

	it("refuses anything that would spawn wrong, change the hit zones or run code", function()
		local bad: { { [string]: any } } = {
			{ isModel = false },
			{ humanoids = 0 },
			{ humanoids = 2 },
			{ rigType = "R6" },
			{ hasRoot = false }, -- hit zones are built round the HumanoidRootPart
			{ hasHead = false }, -- no head zone: no headshots on this skin
			{ scripts = 1 },
			{ archivable = false }, -- Clone() gives nil: nothing to spawn
			{ name = "Avatar" }, -- the menu's old avatar id, never a skin's name
			{ name = "Sir,Yapsalot" }, -- would split the OwnedSkins attribute
			{ name = "" },
			{ name = string.rep("a", SkinRules.MaxIdLength + 1) },
		}
		for i, override in bad do
			expect(`{i}: {SkinRules.modelProblem(facts(override)) ~= nil}`).toBe(`{i}: true`)
		end
	end)

	it("warns, without refusing, when the root stands more than 0.5 studs off the hit zones", function()
		expect(SkinRules.fitWarnings(facts())).toEqual({})
		expect(#SkinRules.fitWarnings(facts({ rootHeight = SkinRules.DefaultRootHeight - 0.45 }))).toBe(0)
		expect(#SkinRules.fitWarnings(facts({ rootHeight = SkinRules.DefaultRootHeight - 0.6 }))).toBe(1)
		expect(SkinRules.modelProblem(facts({ headOffset = 0, rootHeight = 9 }))).toBe(nil)
	end)

	-- #307: the head zone follows each skin's head, so a head that is only lower or higher than the default is fine.
	it("doesn't warn for any skin in the game, whose heads sit 0.75 to 1.05 above the root", function()
		for _, head in { 1.04, 1.03, 1.05, 0.93, 0.94, 0.92, 0.75, 2.11 } do
			expect(`{head}: {#SkinRules.fitWarnings(facts({ headOffset = head, rootHeight = 3 }))}`).toBe(`{head}: 0`)
		end
	end)

	it("warns when the head can't be measured or its zone doesn't fit the body capsule", function()
		local unmeasured = facts()
		unmeasured.headOffset = nil
		expect(#SkinRules.fitWarnings(unmeasured)).toBe(1)
		for _, head in { 0 / 0, math.huge, 0.5, -1, 2.5 } do
			expect(`{head}: {#SkinRules.fitWarnings(facts({ headOffset = head }))}`).toBe(`{head}: 1`)
		end
	end)
end)

return nil
