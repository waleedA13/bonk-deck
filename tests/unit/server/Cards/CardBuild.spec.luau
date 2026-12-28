--!strict
-- A player's card build (#5): one server handler per Upgrade effect kind. Copies after the 2nd of a card count half.
-- #14 and #15 add one spec per card on top, through these handlers.
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local Cards = require(ReplicatedStorage.Shared.Cards)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- An Upgrade card with these effects (test only; real cards come from the catalog).
local function upgrade(id: string, effects: { any }): any
	return { id = id, name = id, rarity = "Mid", type = "Upgrade", target = "Self", text = id, effects = effects }
end

local function copies(card: any, count: number): { any }
	return table.create(count, card)
end

local FANGS = upgrade("Fangs", { { kind = "onHit", healFraction = 0.2 } })
local PEEL = upgrade("Peel", { { kind = "onDodge", drop = "BananaPeel", spinSeconds = 1 } })
local JUMP = upgrade("Jump", { { kind = "jump", airJumps = 1 } })
local WRAP = upgrade("Wrap", { { kind = "shield", amount = 30 } })
local STREAK = upgrade("Streak", { { kind = "streak", everySeconds = 3, bonus = 0.05, maxBonus = 0.3 } })

describe("stat handler", function()
	it("returns the base stat with no cards", function()
		expect(CardBuild.stat(CardBuild.new({}), "MoveSpeed", 16)).toBe(16)
	end)

	it("runs the catalog's Zoomies and Extra Crispy through the modifier stack", function()
		local build = CardBuild.new({ Cards.get("Zoomies"), Cards.get("ExtraCrispy"), Cards.get("ExtraCrispy") } :: any)
		expect(CardBuild.stat(build, "MoveSpeed", 16)).toBeCloseTo(16 * 1.2, 6)
		expect(CardBuild.stat(build, "Damage", 20)).toBeCloseTo(20 * 1.15 * 1.15, 6)
		expect(CardBuild.stat(build, "MaxHealth", 100)).toBe(100)
	end)

	it("counts copies per card, so the 3rd copy of one card is half and other cards stay full", function()
		local hp = upgrade("Hp", { { kind = "stat", stat = "MaxHealth", add = 25 } })
		local otherHp = upgrade("OtherHp", { { kind = "stat", stat = "MaxHealth", add = 10 } })
		local build = CardBuild.new({ hp, otherHp, hp, hp, otherHp })
		expect(CardBuild.stat(build, "MaxHealth", 100)).toBe(100 + 25 + 25 + 12.5 + 10 + 10)
	end)

	it("applies every stat effect of a card (upside and drawback)", function()
		local spam = upgrade("Spam", {
			{ kind = "stat", stat = "FireRate", mul = 1.25 },
			{ kind = "stat", stat = "Damage", mul = 0.9 },
		})
		local build = CardBuild.new({ spam })
		expect(CardBuild.stat(build, "FireRate", 4)).toBeCloseTo(5, 6)
		expect(CardBuild.stat(build, "Damage", 20)).toBeCloseTo(18, 6)
	end)

	it("ignores Curse cards: those hit the Leader, not the player who picked them", function()
		local curse: any = {
			id = "Butter",
			name = "Butter",
			rarity = "Based",
			type = "Curse",
			target = "Leader",
			text = "x",
			effects = { { kind = "curse", stat = "ReloadTime", mul = 1.5, uses = 2 } },
		}
		expect(CardBuild.stat(CardBuild.new({ curse }), "ReloadTime", 2)).toBe(2)
	end)
end)

describe("onHit handler", function()
	it("heals a fraction of the damage dealt", function()
		expect(CardBuild.healOnHit(CardBuild.new({ FANGS }), 50)).toBeCloseTo(10, 6)
		expect(CardBuild.healOnHit(CardBuild.new({}), 50)).toBe(0)
	end)

	it("stacks copies with the soft cap", function()
		expect(CardBuild.healOnHit(CardBuild.new(copies(FANGS, 3)), 100)).toBeCloseTo(50, 6)
	end)

	it("never heals more than the damage, and ignores bad damage numbers", function()
		expect(CardBuild.healOnHit(CardBuild.new(copies(FANGS, 9)), 10)).toBeCloseTo(10, 6)
		expect(CardBuild.healOnHit(CardBuild.new({ FANGS }), -50)).toBe(0)
		expect(CardBuild.healOnHit(CardBuild.new({ FANGS }), 0 / 0)).toBe(0)
	end)
end)

describe("onDodge handler", function()
	it("drops nothing with no card", function()
		expect(CardBuild.dodgeDrops(CardBuild.new({}))).toEqual({})
	end)

	it("drops one peel per dodge that spins an enemy for the card's time", function()
		expect(CardBuild.dodgeDrops(CardBuild.new({ PEEL }))).toEqual({ { drop = "BananaPeel", spinSeconds = 1 } })
	end)

	it("doesn't make the spin longer with more copies (no stacking control loss)", function()
		expect(CardBuild.dodgeDrops(CardBuild.new(copies(PEEL, 3)))).toEqual({
			{ drop = "BananaPeel", spinSeconds = 1 },
		})
	end)
end)

describe("jump handler", function()
	it("adds air jumps, whole numbers only, soft cap rounded down", function()
		expect(CardBuild.airJumps(CardBuild.new({}))).toBe(0)
		expect(CardBuild.airJumps(CardBuild.new({ JUMP }))).toBe(1)
		expect(CardBuild.airJumps(CardBuild.new(copies(JUMP, 2)))).toBe(2)
		expect(CardBuild.airJumps(CardBuild.new(copies(JUMP, 3)))).toBe(2)
		expect(CardBuild.airJumps(CardBuild.new(copies(JUMP, 4)))).toBe(3)
	end)
end)

describe("shield handler", function()
	it("gives the card's shield at round start, stacking with the soft cap", function()
		expect(CardBuild.roundStartShield(CardBuild.new({}))).toBe(0)
		expect(CardBuild.roundStartShield(CardBuild.new({ WRAP }))).toBe(30)
		expect(CardBuild.roundStartShield(CardBuild.new(copies(WRAP, 3)))).toBe(75)
	end)

	it("takes damage before health", function()
		local toHealth, shieldLeft = CardBuild.absorb(30, 20)
		expect(toHealth).toBe(0)
		expect(shieldLeft).toBe(10)
		toHealth, shieldLeft = CardBuild.absorb(10, 25)
		expect(toHealth).toBe(15)
		expect(shieldLeft).toBe(0)
		toHealth, shieldLeft = CardBuild.absorb(0, 25)
		expect(toHealth).toBe(25)
		expect(shieldLeft).toBe(0)
	end)

	it("ignores bad damage numbers", function()
		local toHealth, shieldLeft = CardBuild.absorb(30, -5)
		expect(toHealth).toBe(0)
		expect(shieldLeft).toBe(30)
		toHealth, shieldLeft = CardBuild.absorb(30, 0 / 0)
		expect(toHealth).toBe(0)
		expect(shieldLeft).toBe(30)
	end)
end)

describe("a hit into a shield is still a hit (person's decision, for #4 and #12)", function()
	it("returns the damage dealt, shield part included, for Vampire Fangs", function()
		local toHealth, shieldLeft, dealt = CardBuild.absorb(30, 20)
		expect(toHealth).toBe(0)
		expect(shieldLeft).toBe(10)
		expect(dealt).toBe(20)
		expect(CardBuild.healOnHit(CardBuild.new({ FANGS }), dealt)).toBeCloseTo(4, 6)
		local _, _, splitDealt = CardBuild.absorb(10, 25)
		expect(splitDealt).toBe(25)
	end)

	it("restarts Mewing Streak on any hit: the time since the last hit is 0 right after it", function()
		local build = CardBuild.new({ STREAK })
		expect(CardBuild.streakMultiplier(build, 30)).toBeCloseTo(1.3, 6)
		local _, _, dealt = CardBuild.absorb(30, 5)
		expect(dealt > 0).toBe(true)
		expect(CardBuild.streakMultiplier(build, 0)).toBe(1)
	end)

	it("deals nothing for a bad damage number, so nothing heals and the streak keeps going", function()
		local _, _, dealt = CardBuild.absorb(30, 0 / 0)
		expect(dealt).toBe(0)
	end)
end)

describe("heal handler (#105)", function()
	local STILL = upgrade("Still", { { kind = "heal", perSecond = 5, waitSeconds = 1, restartsOn = "Moving" } })
	local SNACK = upgrade("Snack", { { kind = "heal", perSecond = 3, waitSeconds = 3, restartsOn = "Shooting" } })

	it("is 0 with no cards and until the wait is over", function()
		expect(CardBuild.healTick(CardBuild.new({}), 60, 60, 0.5)).toBe(0)
		expect(CardBuild.healTick(CardBuild.new({ STILL }), 1, 60, 0.5)).toBe(0)
	end)

	it("heals a tick's worth, or only the part of the tick after the wait", function()
		local build = CardBuild.new({ STILL })
		expect(CardBuild.healTick(build, 60, 60, 0.5)).toBeCloseTo(2.5, 6)
		expect(CardBuild.healTick(build, 1.2, 60, 0.5)).toBeCloseTo(1, 6)
	end)

	it("counts each card from its own restart: moving for one, shooting for the other", function()
		local build = CardBuild.new({ STILL, SNACK })
		expect(CardBuild.healTick(build, 60, 0, 0.5)).toBeCloseTo(2.5, 6)
		expect(CardBuild.healTick(build, 0, 60, 0.5)).toBeCloseTo(1.5, 6)
		expect(CardBuild.healTick(build, 60, 60, 0.5)).toBeCloseTo(4, 6)
	end)

	it("counts the 3rd copy's rate half, and grows the rate with the level", function()
		expect(CardBuild.healTick(CardBuild.new(copies(SNACK, 3)), 0, 60, 1)).toBeCloseTo(7.5, 6)
		expect(CardBuild.healTick(CardBuild.new({ SNACK }, { Snack = 5 }), 0, 60, 1)).toBeCloseTo(3.24, 6)
	end)

	it("heals nothing for bad times", function()
		local build = CardBuild.new({ STILL })
		expect(CardBuild.healTick(build, 0 / 0, 0 / 0, 0.5)).toBe(0)
		expect(CardBuild.healTick(build, -5, 60, 0.5)).toBe(0)
		expect(CardBuild.healTick(build, 60, 60, 0 / 0)).toBe(0)
	end)
end)

describe("lastTwo handler (#205)", function()
	local FINALE = upgrade("Finale", { { kind = "lastTwo", bonus = 0.35 } })

	it("is x1 with no card, and for any count but exactly 2", function()
		expect(CardBuild.lastTwoMultiplier(CardBuild.new({}), 2)).toBe(1)
		for _, count in { 0, 1, 3, 6 } do
			expect(CardBuild.lastTwoMultiplier(CardBuild.new({ FINALE }), count)).toBe(1)
		end
	end)

	it("adds up copies with the soft cap, and grows with the level", function()
		expect(CardBuild.lastTwoMultiplier(CardBuild.new(copies(FINALE, 2)), 2)).toBeCloseTo(1.7, 6)
		expect(CardBuild.lastTwoMultiplier(CardBuild.new(copies(FINALE, 3)), 2)).toBeCloseTo(1.875, 6)
		expect(CardBuild.lastTwoMultiplier(CardBuild.new({ FINALE }, { Finale = 5 }), 2)).toBeCloseTo(1.378, 6)
	end)
end)

describe("underdog handler (#205)", function()
	local ARC = upgrade("Arc", { { kind = "underdog", bonus = 0.15, maxBonus = 0.3 } })

	it("is 0 with no card, and for a player who isn't behind", function()
		expect(CardBuild.underdogBonus(CardBuild.new({}), 2)).toBe(0)
		expect(CardBuild.underdogBonus(CardBuild.new({ ARC }), 0)).toBe(0)
	end)

	it("adds the bonus per win behind, up to the max", function()
		local build = CardBuild.new({ ARC })
		expect(CardBuild.underdogBonus(build, 1)).toBeCloseTo(0.15, 6)
		expect(CardBuild.underdogBonus(build, 2)).toBeCloseTo(0.3, 6)
		expect(CardBuild.underdogBonus(build, 4)).toBeCloseTo(0.3, 6)
	end)

	it("counts only the 1st copy, and grows the bonus and its max with the level", function()
		expect(CardBuild.underdogBonus(CardBuild.new(copies(ARC, 3)), 1)).toBeCloseTo(0.15, 6)
		local top = CardBuild.new({ ARC }, { Arc = 5 })
		expect(CardBuild.underdogBonus(top, 1)).toBeCloseTo(0.162, 6)
		expect(CardBuild.underdogBonus(top, 3)).toBeCloseTo(0.324, 6)
	end)

	it("gives nothing for a bad count", function()
		expect(CardBuild.underdogBonus(CardBuild.new({ ARC }), -1)).toBe(0)
		expect(CardBuild.underdogBonus(CardBuild.new({ ARC }), 0 / 0)).toBe(0)
	end)
end)

describe("farDamage handler (#310)", function()
	local ROCKET = upgrade("Rocket", { { kind = "farDamage", bonus = 0.45, beyond = 70 } })

	it("is x1 with no card, and up to and at the card's distance", function()
		expect(CardBuild.farDamageMultiplier(CardBuild.new({}), 200)).toBe(1)
		for _, studs in { 0, 30, 70 } do
			expect(CardBuild.farDamageMultiplier(CardBuild.new({ ROCKET }), studs)).toBe(1)
		end
	end)

	it("counts past it, adds up copies with the soft cap, and grows with the level", function()
		expect(CardBuild.farDamageMultiplier(CardBuild.new({ ROCKET }), 70.01)).toBeCloseTo(1.45, 6)
		expect(CardBuild.farDamageMultiplier(CardBuild.new(copies(ROCKET, 2)), 120)).toBeCloseTo(1.9, 6)
		expect(CardBuild.farDamageMultiplier(CardBuild.new(copies(ROCKET, 3)), 120)).toBeCloseTo(2.125, 6)
		expect(CardBuild.farDamageMultiplier(CardBuild.new({ ROCKET }, { Rocket = 5 }), 120)).toBeCloseTo(1.486, 6)
	end)
end)

describe("bounce handler (#206)", function()
	local BOUNCY = upgrade("Bouncy", { { kind = "bounce", wallBounces = 1 } })

	it("turns a shot off no wall with no card, 1 with one copy, and 2 with more", function()
		expect(CardBuild.wallBounces(CardBuild.new({}))).toBe(0)
		for count, walls in { 1, 2, 2, 2 } do
			expect(`{count}: {CardBuild.wallBounces(CardBuild.new(copies(BOUNCY, count)))}`).toBe(`{count}: {walls}`)
		end
	end)

	it("doesn't grow with the level", function()
		expect(CardBuild.wallBounces(CardBuild.new(copies(BOUNCY, 2), { Bouncy = 5 }))).toBe(2)
	end)
end)

describe("glide handler (#205)", function()
	local FEATHER = upgrade("Feather", { { kind = "glide", fallSpeedCut = 0.75 } })

	it("is 0 with no card, and the card's share with it", function()
		expect(CardBuild.fallSpeedCut(CardBuild.new({}))).toBe(0)
		expect(CardBuild.fallSpeedCut(CardBuild.new({ FEATHER }))).toBe(0.75)
	end)

	it("counts only the 1st copy, and grows with the level", function()
		expect(CardBuild.fallSpeedCut(CardBuild.new(copies(FEATHER, 3)))).toBe(0.75)
		expect(CardBuild.fallSpeedCut(CardBuild.new({ FEATHER }, { Feather = 5 }))).toBeCloseTo(0.81, 6)
	end)
end)

describe("streak handler", function()
	it("is x1 with no card or before the first step", function()
		expect(CardBuild.streakMultiplier(CardBuild.new({}), 60)).toBe(1)
		expect(CardBuild.streakMultiplier(CardBuild.new({ STREAK }), 0)).toBe(1)
		expect(CardBuild.streakMultiplier(CardBuild.new({ STREAK }), 2.9)).toBe(1)
	end)

	it("adds the bonus for every full step without damage, up to the max", function()
		local build = CardBuild.new({ STREAK })
		expect(CardBuild.streakMultiplier(build, 3)).toBeCloseTo(1.05, 6)
		expect(CardBuild.streakMultiplier(build, 9.5)).toBeCloseTo(1.15, 6)
		expect(CardBuild.streakMultiplier(build, 18)).toBeCloseTo(1.3, 6)
		expect(CardBuild.streakMultiplier(build, 600)).toBeCloseTo(1.3, 6)
	end)

	it("stacks copies with the soft cap", function()
		expect(CardBuild.streakMultiplier(CardBuild.new(copies(STREAK, 3)), 600)).toBeCloseTo(1.75, 6)
	end)

	it("treats bad times as no streak", function()
		expect(CardBuild.streakMultiplier(CardBuild.new({ STREAK }), -9)).toBe(1)
		expect(CardBuild.streakMultiplier(CardBuild.new({ STREAK }), 0 / 0)).toBe(1)
	end)
end)

describe("card levels (#107)", function()
	it("grows each card by its own level, copies keeping the soft cap", function()
		local zoomies = Cards.get("Zoomies") :: any
		local crispy = Cards.get("ExtraCrispy") :: any
		local build = CardBuild.new({ zoomies, crispy }, { Zoomies = 5 })
		expect(CardBuild.stat(build, "MoveSpeed", 16)).toBeCloseTo(16 * 1.216, 6)
		expect(CardBuild.stat(build, "Damage", 20)).toBeCloseTo(20 * 1.15, 6)
		expect(CardBuild.roundStartShield(CardBuild.new(copies(WRAP, 3), { Wrap = 3 }))).toBeCloseTo(75 * 1.04, 6)
		expect(CardBuild.healOnHit(CardBuild.new({ FANGS }, { Fangs = 5 }), 100)).toBeCloseTo(21.6, 6)
		expect(CardBuild.streakMultiplier(CardBuild.new({ STREAK }, { Streak = 5 }), 600)).toBeCloseTo(1.324, 6)
	end)

	it("plays every card at level 1 with no levels given (bots) and leaves whole air jumps whole", function()
		local zoomies = Cards.get("Zoomies") :: any
		expect(CardBuild.stat(CardBuild.new({ zoomies }), "MoveSpeed", 16)).toBeCloseTo(16 * 1.2, 6)
		expect(CardBuild.stat(CardBuild.new({ zoomies }, {}), "MoveSpeed", 16)).toBeCloseTo(16 * 1.2, 6)
		expect(CardBuild.airJumps(CardBuild.new(copies(JUMP, 2), { Jump = 5 }))).toBe(2)
	end)
end)

describe("weapon handler (#177)", function()
	local BLASTER = upgrade("Blaster", { { kind = "weapon", weapon = "ChickenBlaster" } })
	local SNIPER = upgrade("Sniper", { { kind = "weapon", weapon = "NoodleSniper" } })

	it("holds no card weapon with no weapon card", function()
		expect(CardBuild.weapon(CardBuild.new({}))).toBe(nil)
		expect(CardBuild.weapon(CardBuild.new({ FANGS, WRAP }))).toBe(nil)
	end)

	it("puts a weapon card's weapon in slot 2", function()
		expect(CardBuild.weapon(CardBuild.new({ SNIPER }))).toBe("NoodleSniper")
		expect(CardBuild.weapon(CardBuild.new({ FANGS, BLASTER }))).toBe("ChickenBlaster")
	end)

	it("lets the later weapon card replace slot 2, and a 2nd copy change nothing", function()
		expect(CardBuild.weapon(CardBuild.new({ BLASTER, SNIPER }))).toBe("NoodleSniper")
		expect(CardBuild.weapon(CardBuild.new({ SNIPER, BLASTER }))).toBe("ChickenBlaster")
		expect(CardBuild.weapon(CardBuild.new({ SNIPER, SNIPER }))).toBe("NoodleSniper")
	end)

	it("changes no stat: the weapon's own numbers come from WeaponConfig", function()
		local build = CardBuild.new({ SNIPER }, { Sniper = 5 })
		expect(CardBuild.stat(build, "Damage", 20)).toBe(20)
		expect(CardBuild.weapon(build)).toBe("NoodleSniper")
	end)
end)

return nil
