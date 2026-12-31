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
	KnockoutRules.hit(state, { attacker = attacker, victim = victim, headshot = headshot }, ME, 0)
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

local function streakBonk(state: KnockoutRules.State, victim: number, streak: number, now: number): KnockoutRules.Show
	local payload = { victim = victim, attacker = ME, weaponId = GUN, streak = streak }
	return KnockoutRules.knockout(state, payload, ME, now) :: KnockoutRules.Show
end

local function headHit(state: KnockoutRules.State, streak: number?, now: number, attacker: number?): KnockoutRules.Show?
	local payload = { victim = 1, attacker = attacker or ME, weaponId = GUN, headshot = true, headshotStreak = streak }
	return KnockoutRules.hit(state, payload, ME, now)
end

describe("KnockoutRules, streaks (#315)", function()
	it("shows the streak in place of the bonk or the head bonk", function()
		local state = KnockoutRules.new()
		local show = { kind = "Streak", who = { 1 }, weaponId = GUN, streak = 2 }
		expect(streakBonk(state, 1, 2, 0)).toEqual(show)
		headHit(state, nil, 59)
		show.streak = 3
		expect(streakBonk(state, 1, 3, 60)).toEqual(show)
	end)

	it("keeps the double, with the streak on it", function()
		local state = KnockoutRules.new()
		bonk(state, 1, 0)
		expect(streakBonk(state, 2, 2, 1)).toEqual({ kind = "Double", who = { 2, 1 }, weaponId = GUN, streak = 2 })
	end)

	it("counts no streak below 2 or from a count that isn't a number", function()
		local state = KnockoutRules.new()
		expect(streakBonk(state, 1, 1, 0)).toEqual({ kind = "Bonk", who = { 1 }, weaponId = GUN })
		expect(streakBonk(state, 1, "3" :: any, 60)).toEqual({ kind = "Bonk", who = { 1 }, weaponId = GUN })
	end)

	it("shows your headshots in a row from 2", function()
		local state = KnockoutRules.new()
		expect(headHit(state, nil, 0)).toBeNil()
		expect(headHit(state, 2, 1)).toEqual({ kind = "Heads", who = { 1 }, weaponId = GUN, streak = 2 })
		expect(headHit(state, 3, 2, 8)).toBeNil()
	end)

	it("never covers a knockout's pop-up with headshots in a row", function()
		local state = KnockoutRules.new()
		bonk(state, 1, 10)
		expect(headHit(state, 3, 10 + KnockoutRules.POP_UP_SECONDS - 0.1)).toBeNil()
		expect(headHit(state, 4, 10 + KnockoutRules.POP_UP_SECONDS)).never.toBeNil()
	end)

	it("keeps headshots in a row off the card", function()
		local state = KnockoutRules.new()
		KnockoutRules.knockout(state, { victim = ME, attacker = 1, weaponId = GUN }, ME, 0)
		expect(headHit(state, 2, KnockoutRules.CARD_SECONDS - 0.1)).toBeNil()
	end)

	it("leaves the number to the burst, and gives a double the streak as a small line under it", function()
		expect({ KnockoutRules.words({ kind = "Streak", who = { 1 }, streak = 3 }) }).toEqual({ "IN A ROW!" })
		expect({ KnockoutRules.words({ kind = "Heads", who = { 1 }, streak = 2 }) }).toEqual({
			"HEAD BONKS",
			"IN A ROW!",
		})
		expect({ KnockoutRules.words({ kind = "Double", who = { 2, 1 }, streak = 3 }) }).toEqual({
			"DOUBLE BONK!",
			"3 IN A ROW!",
		})
		expect({ KnockoutRules.words({ kind = "Double", who = { 2, 1 } }) }).toEqual({ "DOUBLE BONK!" })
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
		KnockoutRules.hit(state, nil, ME, 0)
		KnockoutRules.hit(state, { attacker = ME }, ME, 0)
	end)
end)

describe("KnockoutRules.sting", function()
	it("is one sound for a knockout from 2 in a row, a bigger one at 3 and at 5 (#315)", function()
		local heard = {}
		for streak = 2, 7 do
			table.insert(heard, KnockoutRules.sting(streak) or "none")
		end
		expect(heard).toEqual({
			"StreakSting",
			"StreakSting3",
			"StreakSting3",
			"StreakSting5",
			"StreakSting5",
			"StreakSting5",
		})
	end)

	it("is none for a knockout that isn't in a row", function()
		expect(KnockoutRules.sting(nil)).toBeNil()
	end)
end)

describe("KnockoutRules.bell", function()
	it("rings once for knockouts on top of each other, and again for the next one", function()
		local state = KnockoutRules.new()
		expect(KnockoutRules.bell(state, 10)).toBe(true)
		expect(KnockoutRules.bell(state, 10)).toBe(false)
		expect(KnockoutRules.bell(state, 10.2)).toBe(false)
		expect(KnockoutRules.bell(state, 10.35)).toBe(true) -- counted from the last ring, not from the last knockout
	end)

	it("has the sting wait for the bell's second, louder ring, and come while the pop-up is up", function()
		expect(KnockoutRules.STING_DELAY).toBeGreaterThan(0.36) -- the bell is that quiet by then, measured in Studio
		expect(KnockoutRules.STING_DELAY).toBeLessThan(KnockoutRules.POP_UP_SECONDS / 2)
	end)
end)

describe("KnockoutRules.quietAfter", function()
	it("has the round's end wait for your bell, longer for a streak's sting after it (#28)", function()
		local bell = KnockoutRules.quietAfter({ kind = "Bonk", who = { BOB } })
		local sting = KnockoutRules.quietAfter({ kind = "Streak", who = { BOB }, streak = 2 })
		expect(bell).toBe(KnockoutRules.STING_DELAY)
		expect(sting).toBeCloseTo(KnockoutRules.STING_DELAY + KnockoutRules.STING_SECONDS)
	end)

	it("has it wait for the card's sound when you are the one who is out", function()
		expect(KnockoutRules.quietAfter({ kind = "Card", who = {} })).toBe(KnockoutRules.CARD_SOUND_SECONDS)
	end)
end)

describe("KnockoutRules.words", function()
	it("names each pop-up", function()
		expect((KnockoutRules.words({ kind = "Bonk", who = { 1 } }))).toBe("BONKED!")
		expect((KnockoutRules.words({ kind = "Head", who = { 1 } }))).toBe("HEAD BONK!")
		expect((KnockoutRules.words({ kind = "Double", who = { 2, 1 } }))).toBe("DOUBLE BONK!")
	end)

	it("says who or what bonked you, and only that you are out when nothing did", function()
		expect((KnockoutRules.words({ kind = "Card", who = { 1 }, weaponId = GUN }))).toBe("BONKED BY")
		expect((KnockoutRules.words({ kind = "Card", who = {}, weaponId = "FoodLauncher" }))).toBe("BONKED BY")
		expect((KnockoutRules.words({ kind = "Card", who = {} }))).toBe("KNOCKED OUT!")
	end)
end)

describe("KnockoutRules.gun", function()
	it("names a weapon as its config does, and a map gun by its id in words", function()
		expect(KnockoutRules.gun("NoodleSniper")).toBe("Pool Noodle Sniper")
		expect(KnockoutRules.gun("FoodLauncher")).toBe("Food Launcher")
		expect(KnockoutRules.gun("GnomeTurret")).toBe("Gnome Turret")
	end)
end)
