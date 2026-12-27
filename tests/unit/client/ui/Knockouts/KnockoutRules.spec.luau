--!strict
-- Which pop-up your own knockout makes, and who is on the card when you are the one knocked out.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local KnockoutRules = require(StarterPlayer.StarterPlayerScripts.Client.ui.Knockouts.KnockoutRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local ME = 7
local GUN = "ChickenBlaster"

local function hit(state: KnockoutRules.State, attacker: number, victim: number, headshot: boolean?)
	KnockoutRules.hit(state, { attacker = attacker, victim = victim, headshot = headshot }, ME)
end

local function bonk(state: KnockoutRules.State, victim: number, now: number): KnockoutRules.Show?
	return KnockoutRules.knockout(state, { victim = victim, attacker = ME, weaponId = GUN }, ME, now)
end

describe("KnockoutRules.knockout, when you knock someone out", function()
	it("shows a bonk with who it was", function()
		local state = KnockoutRules.new()
		hit(state, ME, 1)
		expect(bonk(state, 1, 0)).toEqual({ kind = "Bonk", who = { 1 }, weaponId = GUN })
	end)

	it("stays quiet for somebody else's knockout", function()
		local state = KnockoutRules.new()
		expect(KnockoutRules.knockout(state, { victim = 1, attacker = 2, weaponId = GUN }, ME, 0)).toBeNil()
		expect(KnockoutRules.knockout(state, { victim = 1 }, ME, 0)).toBeNil()
	end)

	it("shows a head bonk when your last hit on them was a headshot", function()
		local state = KnockoutRules.new()
		hit(state, ME, 1, true)
		expect(bonk(state, 1, 0)).toEqual({ kind = "Head", who = { 1 }, weaponId = GUN })
	end)

	it("shows a plain bonk when the headshot was an earlier hit, on somebody else, or not yours", function()
		local state = KnockoutRules.new()
		hit(state, ME, 1, true)
		hit(state, ME, 1)
		hit(state, 3, 1, true)
		hit(state, ME, 2, true)
		expect((bonk(state, 1, 0) :: KnockoutRules.Show).kind).toBe("Bonk")
	end)

	it("forgets a headshot once it was used", function()
		local state = KnockoutRules.new()
		hit(state, ME, 1, true)
		bonk(state, 1, 0)
		expect((bonk(state, 1, 60) :: KnockoutRules.Show).kind).toBe("Bonk")
	end)

	it("shows a double with both of them, newest first, up to DOUBLE_WINDOW apart", function()
		local state = KnockoutRules.new()
		bonk(state, 1, 10)
		expect(bonk(state, 2, 10 + KnockoutRules.DOUBLE_WINDOW)).toEqual({
			kind = "Double",
			who = { 2, 1 },
			weaponId = GUN,
		})
	end)

	it("shows a single again when the window is over", function()
		local state = KnockoutRules.new()
		bonk(state, 1, 10)
		local show = bonk(state, 2, 10 + KnockoutRules.DOUBLE_WINDOW + 0.1) :: KnockoutRules.Show
		expect(show.kind).toBe("Bonk")
		expect(show.who).toEqual({ 2 })
	end)

	it("shows the double, not the head bonk, when it is both", function()
		local state = KnockoutRules.new()
		bonk(state, 1, 0)
		hit(state, ME, 2, true)
		expect((bonk(state, 2, 1) :: KnockoutRules.Show).kind).toBe("Double")
	end)
end)

describe("KnockoutRules.knockout, when you are knocked out", function()
	it("shows the card with who did it and their gun", function()
		local state = KnockoutRules.new()
		expect(KnockoutRules.knockout(state, { victim = ME, attacker = -3, weaponId = GUN }, ME, 0)).toEqual({
			kind = "Card",
			who = { -3 },
			weaponId = GUN,
		})
	end)

	it("shows nobody for the storm, a fall, a map gun nobody shot, or yourself", function()
		local state = KnockoutRules.new()
		expect(KnockoutRules.knockout(state, { victim = ME }, ME, 0)).toEqual({ kind = "Card", who = {} })
		expect(KnockoutRules.knockout(state, { victim = ME, weaponId = "FoodLauncher" }, ME, 0)).toEqual({
			kind = "Card",
			who = {},
			weaponId = "FoodLauncher",
		})
		expect((KnockoutRules.knockout(state, { victim = ME, attacker = ME }, ME, 0) :: KnockoutRules.Show).who).toEqual({})
	end)

	it("keeps your own late knockout off the card, and shows pop-ups again after it", function()
		local state = KnockoutRules.new()
		KnockoutRules.knockout(state, { victim = ME, attacker = 1, weaponId = GUN }, ME, 0)
		expect(bonk(state, 1, KnockoutRules.CARD_SECONDS - 0.1)).toBeNil()
		expect(bonk(state, 2, 60)).never.toBeNil()
	end)
end)

describe("KnockoutRules.knockout with a payload that isn't one", function()
	it("shows nothing", function()
		local state = KnockoutRules.new()
		expect(KnockoutRules.knockout(state, nil, ME, 0)).toBeNil()
		expect(KnockoutRules.knockout(state, { victim = "7" }, ME, 0)).toBeNil()
		KnockoutRules.hit(state, nil, ME)
		KnockoutRules.hit(state, { attacker = ME }, ME)
	end)
end)

describe("KnockoutRules.words", function()
	it("names each pop-up", function()
		expect(KnockoutRules.words({ kind = "Bonk", who = { 1 } })).toBe("BONKED!")
		expect(KnockoutRules.words({ kind = "Head", who = { 1 } })).toBe("HEAD BONK!")
		expect(KnockoutRules.words({ kind = "Double", who = { 2, 1 } })).toBe("DOUBLE BONK!")
	end)

	it("says who or what bonked you, and only that you are out when nothing did", function()
		expect(KnockoutRules.words({ kind = "Card", who = { 1 }, weaponId = GUN })).toBe("BONKED BY")
		expect(KnockoutRules.words({ kind = "Card", who = {}, weaponId = "FoodLauncher" })).toBe("BONKED BY")
		expect(KnockoutRules.words({ kind = "Card", who = {} })).toBe("KNOCKED OUT!")
	end)
end)

describe("KnockoutRules.gun", function()
	it("names a weapon as its config does, and a map gun by its id in words", function()
		expect(KnockoutRules.gun("NoodleSniper")).toBe("Pool Noodle Sniper")
		expect(KnockoutRules.gun("FoodLauncher")).toBe("Food Launcher")
		expect(KnockoutRules.gun("GnomeTurret")).toBe("Gnome Turret")
	end)
end)
