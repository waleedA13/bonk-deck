--!strict
-- BotSkins (#430): which of our skins each bot wears. Everyone in a match looks different as far as the skins go
-- round, and a bot in a leaver's slot goes on in the leaver's skin. Stand-in models: the real ones are place content.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local BotSkins = require(ServerScriptService.Server.Bots.BotSkins)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local BOTS = { -2001, -2002, -2003, -2004, -2005 }
local ME = BOTS[1]
local SEVEN = { "A", "B", "C", "D", "E", "F", "G" }

-- A Skins folder as SkinService leaves it at start: every skin it can use carries its head height (#307).
local function folderOf(names: { string }): Folder
	local folder = Instance.new("Folder")
	for _, name in names do
		local skin = Instance.new("Model")
		skin.Name = name
		skin:SetAttribute("HeadOffset", 1.6)
		skin.Parent = folder
	end
	return folder
end

-- The match's players, by what each one wears.
local function wearing(skins: { string }): { Player }
	local players: { any } = {}
	for _, skin in skins do
		table.insert(players, {
			GetAttribute = function(_self: any, name: string): any
				return if name == "EquippedSkin" then skin else nil
			end,
		})
	end
	return players
end

local function nameOf(body: Model?): string?
	return if body then body.Name else nil
end

-- A new body for every bot, by the names of the skins, sorted.
local function dressAll(folder: Folder, players: { Player }, rng: Random): { string }
	local names = {}
	for _, id in BOTS do
		table.insert(names, nameOf(BotSkins.body(id, folder, players, rng)) or "none")
	end
	table.sort(names)
	return names
end

afterEach(function()
	for _, id in BOTS do
		BotSkins.forget(id)
	end
end)

describe("BotSkins.body", function()
	it("dresses five bots in the five skins that the match's two players don't wear", function()
		local folder = folderOf(SEVEN)
		for seed = 1, 10 do
			expect(dressAll(folder, wearing({ "A", "D" }), Random.new(seed))).toEqual({ "B", "C", "E", "F", "G" })
			for _, id in BOTS do
				BotSkins.forget(id)
			end
		end
	end)

	it("counts the default skin for a player whose save hasn't loaded: they spawn in it", function()
		local folder = folderOf(SEVEN)
		folder:SetAttribute("DefaultSkin", "D")
		local players = wearing({ "A" })
		table.insert(players, { GetAttribute = function() end } :: any)
		for seed = 1, 10 do
			expect(dressAll(folder, players, Random.new(seed))).toEqual({ "B", "C", "E", "F", "G" })
			for _, id in BOTS do
				BotSkins.forget(id)
			end
		end
	end)

	it("hands out a copy, with the head height combat reads (#307)", function()
		local folder = folderOf({ "A" })
		local body = BotSkins.body(ME, folder, {}, Random.new(1))
		assert(body, "expected a body")
		expect(body == folder:FindFirstChild("A")).toBe(false)
		expect(body.Parent).toBeNil()
		expect(body:GetAttribute("HeadOffset")).toBe(1.6)
	end)

	it("keeps a bot's skin from life to life, until a player wears it too", function()
		local folder, rng = folderOf(SEVEN), Random.new(3)
		local first = nameOf(BotSkins.body(ME, folder, wearing({ "A" }), rng)) :: string
		expect(first).never.toBeNil()
		for _ = 1, 10 do
			expect(nameOf(BotSkins.body(ME, folder, wearing({ "A" }), rng))).toBe(first)
		end
		expect(BotSkins.of(ME)).toBe(first)
		local second = nameOf(BotSkins.body(ME, folder, wearing({ "A", first }), rng)) :: string
		expect(second).never.toBeNil()
		expect(table.find({ "A", first }, second)).toBeNil()
		expect(BotSkins.of(ME)).toBe(second)
	end)

	it("shares the skins out evenly when there are more fighters than skins, and changes nobody after that", function()
		local folder, rng = folderOf({ "A", "B" }), Random.new(4)
		local names = dressAll(folder, wearing({ "A" }), rng)
		expect(names).toEqual({ "A", "A", "B", "B", "B" })
		local worn = {}
		for i, id in BOTS do
			worn[i] = BotSkins.of(id) :: string
		end
		dressAll(folder, wearing({ "A" }), rng)
		for i, id in BOTS do
			expect(BotSkins.of(id)).toBe(worn[i])
		end
	end)

	it("leaves out a model that is no usable skin, and gives none when nothing is left", function()
		local folder = folderOf({ "A" })
		Instance.new("Model").Parent = folder -- SkinService warned about it and gave it no head height
		for seed = 1, 10 do
			expect(nameOf(BotSkins.body(ME, folder, wearing({ "A" }), Random.new(seed)))).toBe("A")
		end
		expect(BotSkins.body(ME, folderOf({}), {}, Random.new(1))).toBeNil()
		expect(BotSkins.of(ME)).toBeNil() -- the plain body from here on
		expect(BotSkins.body(ME, nil, {}, Random.new(1))).toBeNil()
	end)
end)

describe("BotSkins.choose", function()
	it("settles the skin of the body that comes next, before it is there: its card is dealt first", function()
		local folder, rng = folderOf(SEVEN), Random.new(6)
		for _ = 1, 10 do
			BotSkins.give(ME, "A")
			local players = wearing({ "A", "D" }) -- a player who came in since then wears it too
			local skin = BotSkins.choose(ME, folder, players, rng)
			assert(skin, "expected a skin")
			expect(table.find({ "A", "D" }, skin)).toBeNil()
			expect(BotSkins.of(ME)).toBe(skin)
			expect(nameOf(BotSkins.body(ME, folder, players, rng))).toBe(skin)
		end
	end)

	it("gives none where the place has no usable skin", function()
		BotSkins.give(ME, "A")
		expect(BotSkins.choose(ME, folderOf({}), {}, Random.new(1))).toBeNil()
		expect(BotSkins.of(ME)).toBeNil()
	end)
end)

describe("BotSkins.give", function()
	it("has a bot in a leaver's slot go on in the leaver's skin", function()
		local folder = folderOf(SEVEN)
		for seed = 1, 10 do
			BotSkins.give(ME, "C")
			expect(BotSkins.of(ME)).toBe("C") -- known before its first body: its cards may be dealt first
			expect(nameOf(BotSkins.body(ME, folder, wearing({ "A" }), Random.new(seed)))).toBe("C")
		end
	end)
end)

describe("BotSkins.forget", function()
	it("frees the skin of a bot that is gone", function()
		local folder, rng = folderOf({ "A", "B" }), Random.new(5)
		BotSkins.give(BOTS[2], "A")
		expect(nameOf(BotSkins.body(ME, folder, {}, rng))).toBe("B")
		BotSkins.forget(BOTS[2])
		expect(BotSkins.of(BOTS[2])).toBeNil()
		expect(nameOf(BotSkins.body(ME, folder, wearing({ "B" }), rng))).toBe("A")
	end)
end)
