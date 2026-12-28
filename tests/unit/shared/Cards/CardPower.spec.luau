--!strict
-- CardPower (#26): how much a card helps in a straight fight, from a seeded duel simulation on the real weapon stats,
-- card stacking and hit multipliers. Not a prediction of real matches: it ranks cards against each other.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardPower = require(ReplicatedStorage.Shared.Cards.CardPower)
local Cards = require(ReplicatedStorage.Shared.Cards)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local ModifierStack = require(ServerScriptService.Server.Cards.ModifierStack)
local WeaponStats = require(ServerScriptService.Server.Combat.WeaponStats)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function fighter(weapon: string, cards: { string }?): CardPower.Fighter
	return { weapon = weapon, cards = cards or {} }
end

describe("CardPower.stats", function()
	it("resolves a build's stats the way the server's modifier stack does", function()
		local stats = CardPower.stats(fighter("ChickenBlaster", { "ExtraCrispy", "ExtraCrispy", "ExtraCrispy" }))
		local base = WeaponConfig.Weapons.ChickenBlaster.Damage
		local expected = ModifierStack.resolve(base, {
			{ mul = 1.15, copy = 1 },
			{ mul = 1.15, copy = 2 },
			{ mul = 1.15, copy = 3 },
		})
		expect(stats.Damage).toBeCloseTo(expected, 6)
		expect(stats.maxHealth).toBe(100)
	end)

	it("adds health, shield, heal and air jumps from their cards, and rounds the magazine down", function()
		local stats =
			CardPower.stats(fighter("NoodleSniper", { "ThiccSkin", "BubbleWrapArmor", "VampireFangs", "BiggerMag" }))
		expect(stats.maxHealth).toBe(115)
		expect(stats.shield).toBe(30)
		expect(stats.healFraction).toBeCloseTo(0.2, 6)
		expect(stats.MagSize).toBe(6) -- 4 x 1.5
	end)

	it("puts a Curse's reload penalty on the cursed fighter's next reloads only", function()
		local cursed = CardPower.stats({ weapon = "ChickenBlaster", cards = {}, curses = { "ButterFingers" } })
		expect(cursed.ReloadTime).toBe(WeaponConfig.Weapons.ChickenBlaster.ReloadTime)
		expect(cursed.reloadCurses).toEqual({ { mul = 2, uses = 2 } })
	end)

	it("counts a Curse picked twice once, as the server refreshes it instead of stacking", function()
		local cursed =
			CardPower.stats({ weapon = "ChickenBlaster", cards = {}, curses = { "ButterFingers", "ButterFingers" } })
		expect(cursed.reloadCurses).toEqual({ { mul = 2, uses = 2 } })
	end)

	it("caps a hit's multiplier like the server does", function()
		local CombatConfig = require(ServerScriptService.Server.Combat.CombatConfig) :: any
		expect(CardPower.MaxHitMultiplier).toBe(CombatConfig.MaxHitMultiplier)
	end)

	it("caps a hit's damage like the server does (#205)", function()
		local CombatConfig = require(ServerScriptService.Server.Combat.CombatConfig) :: any
		expect(CombatConfig.MaxHitDamage).toBe(99) -- the owner's number (#113), under a card-free 100 HP
		expect(CardPower.MaxHitDamage).toBe(CombatConfig.MaxHitDamage)
	end)
end)

describe("CardPower.duel", function()
	it("gives two equal fighters an even fight", function()
		for _, weapon in WeaponConfig.Order do
			local share = CardPower.duel(fighter(weapon), fighter(weapon), Random.new(1), 3000)
			expect(share).toBeGreaterThan(0.45)
			expect(share).toBeLessThan(0.55)
		end
	end)

	it("is the same for the same seed", function()
		local a =
			CardPower.duel(fighter("ChickenBlaster", { "FastHands" }), fighter("NoodleSniper"), Random.new(9), 500)
		local b =
			CardPower.duel(fighter("ChickenBlaster", { "FastHands" }), fighter("NoodleSniper"), Random.new(9), 500)
		expect(a).toBe(b)
	end)

	it("needs two hits to down a full health fighter, however many damage cards are held (#205)", function()
		-- Every shot hits the head. The fight stops after 0.3 s, before the Sniper's 2nd noodle and the pistol's
		-- 5th dart, so only a one-shot could end it sooner.
		local cards = {}
		for _ = 1, 3 do
			table.insert(cards, "ExtraCrispy")
			table.insert(cards, "MewingStreak")
		end
		local sniper = fighter("NoodleSniper", cards)
		sniper.carry = { shield = 0, reloads = 0, sinceHit = 60, ammo = 1 } -- the boosted last noodle is loaded
		local options = { hitChance = 1, headChance = 1, streakSeconds = 60, maxSeconds = 0.3 }
		for seed = 1, 20 do
			local result = CardPower.fight(sniper, fighter("StarterPistol"), Random.new(seed), options :: any)
			expect(result).toBe(0.5) -- time is up and nobody is down
		end
	end)

	it("lets a fighter's own hit chance override the shared one", function()
		local sharp = { weapon = "ChickenBlaster", cards = {}, hitChance = 0.8 }
		local share =
			CardPower.duel(sharp, { weapon = "ChickenBlaster", cards = {}, hitChance = 0.3 }, Random.new(3), 2000)
		expect(share).toBeGreaterThan(0.8)
	end)

	it("hands back what each fighter has left after one fight, for the next fight in the same round", function()
		local wrapped = fighter("ChickenBlaster", { "BubbleWrapArmor" })
		wrapped.curses = { "ButterFingers" }
		local result, left = CardPower.fight(wrapped, fighter("ChickenBlaster"), Random.new(4))
		expect(result == 0 or result == 0.5 or result == 1).toBe(true)
		expect(left.shield >= 0 and left.shield <= 30).toBe(true)
		expect(left.reloads >= 0).toBe(true)
		expect(left.sinceHit >= 0).toBe(true)
		wrapped.carry = left
		local _, after = CardPower.fight(wrapped, fighter("ChickenBlaster"), Random.new(5))
		expect(after.shield <= left.shield).toBe(true)
		expect(after.reloads >= left.reloads).toBe(true)
	end)

	it("doesn't give a fighter a fresh shield or fresh curse uses when they carry spent ones", function()
		local spent = fighter("ChickenBlaster", { "BubbleWrapArmor" })
		spent.carry = { shield = 0, reloads = 0, sinceHit = 0, ammo = 12 }
		local fresh = fighter("ChickenBlaster", { "BubbleWrapArmor" })
		expect(CardPower.edge(spent, fresh, fighter("ChickenBlaster"), Random.new(8), 2000)).toBeLessThan(-0.05)
		local cursed = fighter("ChickenBlaster")
		cursed.curses = { "ButterFingers" }
		local used = fighter("ChickenBlaster")
		used.curses = { "ButterFingers" }
		used.carry = { shield = 0, reloads = 2, sinceHit = 0, ammo = 12 }
		expect(CardPower.edge(used, cursed, fighter("ChickenBlaster"), Random.new(9), 3000)).toBeGreaterThan(0)
	end)

	it("carries the ammo left too, so a fight can start part way through a magazine", function()
		local _, left = CardPower.fight(fighter("ChickenBlaster"), fighter("ChickenBlaster"), Random.new(4))
		expect(left.ammo >= 1 and left.ammo <= WeaponConfig.Weapons.ChickenBlaster.MagSize).toBe(true)
	end)
end)

-- #310: the distance the two fighters stand apart. nil: close up, every gun at full damage.
describe("CardPower at a distance (#310)", function()
	local function share(mine: string, theirs: string, studs: number?): number
		local options: any = table.clone(CardPower.Defaults)
		options.distance = studs
		return CardPower.duel(fighter(mine), fighter(theirs), Random.new(12), 2000, options)
	end

	it("takes the damage the server gives at that distance", function()
		local cards = { "RocketNoodles", "ExtraCrispy", "RocketNoodles", "RocketNoodles" }
		local build = {}
		for _, id in cards do
			table.insert(build, Cards.get(id))
		end
		WeaponStats.setBuild(26, CardBuild.new(build :: any))
		for _, id in WeaponConfig.Order do
			local stats = CardPower.stats(fighter(id, cards))
			for _, studs in { 0, 35, 60, 70, 71, 90, 130 } do
				expect(CardPower.damageAt(stats, studs)).toBeCloseTo(WeaponStats.damageAt(26, id, studs), 6)
			end
		end
		WeaponStats.forget(26)
	end)

	it("is the same fight up to the distance where the guns get weaker", function()
		expect(share("ChickenBlaster", "StarterPistol", 35)).toBe(share("ChickenBlaster", "StarterPistol", nil))
	end)

	it("lets the chicken win close up and the sniper far away", function()
		expect(share("ChickenBlaster", "NoodleSniper", 30)).toBeGreaterThan(0.6)
		expect(share("ChickenBlaster", "NoodleSniper", 90)).toBeLessThan(0.4)
	end)
end)

describe("CardPower.edge", function()
	it("is exactly 0 for the same fighter on both sides, as both runs roll the same dice", function()
		local a = fighter("ChickenBlaster", { "ThiccSkin" })
		expect(CardPower.edge(a, a, fighter("NoodleSniper"), Random.new(2), 500)).toBe(0)
	end)

	it("is the first fighter's share of fights minus the second's against the same opponent", function()
		local thicc = fighter("ChickenBlaster", { "ThiccSkin" })
		expect(CardPower.edge(thicc, fighter("ChickenBlaster"), fighter("ChickenBlaster"), Random.new(2), 2000)).toBeGreaterThan(
			0.05
		)
	end)

	it("lets more health win more often", function()
		local share =
			CardPower.duel(fighter("ChickenBlaster", { "ThiccSkin" }), fighter("ChickenBlaster"), Random.new(2), 3000)
		expect(share).toBeGreaterThan(0.6)
	end)
end)

describe("CardPower.cardValue", function()
	it("is nil for a card the duel can't measure (movement, aim, dodge drops, marks, streaks, heals, walls)", function()
		for _, id in
			{
				"MoonShoes",
				"Zoomies",
				"TripleJump",
				"GravityIsOptional",
				"BananaDrop",
				"SauceTrail",
				"MewingStreak",
				"HotSpring",
				"SnackBreak",
				"BouncyBullets",
			}
		do
			expect(CardPower.cardValue(id, Random.new(3), 200)).toBeNil()
		end
	end)

	-- The design note measured these with its own copy of this model: 0.133, and 0.069 one win behind, 0.108 two.
	it("counts Main Character Energy in full: a duel is the last two players (#205)", function()
		local value = CardPower.cardValue("MainCharacterEnergy", Random.new(4), 2000) :: number
		expect(math.abs(value - 0.133) < 0.025).toBe(true)
	end)

	it("counts Underdog Arc's damage by the wins behind, two unless told otherwise (#205)", function()
		local function value(winsBehind: number?): number
			local options: any = table.clone(CardPower.Defaults)
			options.winsBehind = winsBehind
			return CardPower.cardValue("UnderdogArc", Random.new(4), 2000, nil, options) :: number
		end
		expect(value(0)).toBe(0)
		expect(math.abs(value(1) - 0.069) < 0.025).toBe(true)
		expect(math.abs(value(2) - 0.108) < 0.025).toBe(true)
		expect(value(nil)).toBe(value(2))
	end)

	it("is the extra share of duels a card wins against the same build without it", function()
		local value = CardPower.cardValue("ThiccSkin", Random.new(4), 2000) :: number
		expect(value).toBeGreaterThan(0.05)
		expect(value).toBeLessThan(0.5)
	end)

	it("prices Rocket Noodles by the distance (#310): nil without one, nothing up to 70 studs", function()
		local function value(studs: number?): number?
			local options: any = table.clone(CardPower.Defaults)
			options.distance = studs
			return CardPower.cardValue("RocketNoodles", Random.new(4), 1000, nil, options)
		end
		expect(value(nil)).toBeNil() -- so nobody takes "worth 0" for its price
		expect(value(30)).toBe(0)
		expect(value(70)).toBe(0)
		expect(value(90)).toBeGreaterThan(0.05)
	end)

	it("is negative for a Curse on its target, which is what it does to the Leader", function()
		local value = CardPower.cardValue("ButterFingers", Random.new(5), 2000) :: number
		expect(value).toBeLessThan(0)
	end)

	it("measures every Upgrade and Curse in the catalog or says it can't", function()
		for _, card in Cards.all() do
			local value = CardPower.cardValue(card.id, Random.new(6), 50)
			expect(value == nil or typeof(value) == "number").toBe(true)
		end
	end)
end)

describe("CardPower weapon cards (#177)", function()
	it("fires the latest weapon card's weapon, starting from the starter", function()
		expect(CardPower.weaponOf(fighter("StarterPistol"))).toBe("StarterPistol")
		expect(CardPower.weaponOf(fighter("StarterPistol", { "ChickenBlaster" }))).toBe("ChickenBlaster")
		expect(CardPower.weaponOf(fighter("StarterPistol", { "ChickenBlaster", "ThiccSkin", "NoodleSniper" }))).toBe(
			"NoodleSniper"
		)
		local stats = CardPower.stats(fighter("StarterPistol", { "NoodleSniper", "ExtraCrispy" }))
		expect(stats.Damage).toBeCloseTo(35 * 1.15, 6)
		expect(stats.lastShotMultiplier).toBe(2)
	end)

	it("measures both weapon cards", function()
		for _, id in { "ChickenBlaster", "NoodleSniper" } do
			expect(typeof(CardPower.cardValue(id, Random.new(7), 200))).toBe("number")
		end
	end)

	-- At the default 0.5 aim only. At 0.65 aim the pistol v Blaster share is 0.047, under this bar (HANDOFF §7, #177);
	-- left for the balance pass.
	it("lets the pistol still win some straight fights against a card weapon (never useless, over 5%)", function()
		local trials = 2000
		local blaster = CardPower.duel(fighter("StarterPistol"), fighter("ChickenBlaster"), Random.new(11), trials)
		local sniper = CardPower.duel(fighter("StarterPistol"), fighter("NoodleSniper"), Random.new(12), trials)
		expect(`pistol vs Blaster {string.format("%.3f", blaster)} wins some={blaster > 0.05}`).toBe(
			`pistol vs Blaster {string.format("%.3f", blaster)} wins some=true`
		)
		expect(`pistol vs Sniper {string.format("%.3f", sniper)} wins some={sniper > 0.05}`).toBe(
			`pistol vs Sniper {string.format("%.3f", sniper)} wins some=true`
		)
	end)
end)
