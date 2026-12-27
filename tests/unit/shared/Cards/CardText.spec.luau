--!strict
-- The generated effect line (#5): built from the card's data, number first, so it always matches what the card does
-- and Roblox can translate it. The 15 launch cards are the plan's table (vault Ideas/Bonk Deck Merged Plan.md).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardText = require(ReplicatedStorage.Shared.Cards.CardText)
local CardValidator = require(ReplicatedStorage.Shared.Cards.CardValidator)
local Config = require(ReplicatedStorage.Shared.Config)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- With hands on a Curse is thrown at any player (#106), so its line can't say "the Leader".
local WHO = if Config.Hands.Enabled then "the target" else "the Leader"

local function card(id: string, rarity: string, type: string, effects: { any }): any
	local target = if type == "Curse" then "Leader" else "Self"
	return { id = id, name = id, rarity = rarity, type = type, target = target, effects = effects }
end

-- The plan's 15 launch cards as config, with the line each one must show.
local LAUNCH: { { card: any, line: string } } = {
	{
		card = card("Zoomies", "Mid", "Upgrade", { { kind = "stat", stat = "MoveSpeed", mul = 1.2 } }),
		line = "+20% move speed",
	},
	{
		card = card("MoonShoes", "Mid", "Upgrade", { { kind = "stat", stat = "JumpHeight", mul = 1.4 } }),
		line = "+40% jump height",
	},
	{
		card = card("ExtraCrispy", "Mid", "Upgrade", { { kind = "stat", stat = "Damage", mul = 1.15 } }),
		line = "+15% damage",
	},
	{
		card = card("ThiccSkin", "Mid", "Upgrade", { { kind = "stat", stat = "MaxHealth", add = 25 } }),
		line = "+25 max HP",
	},
	{
		card = card("SpamClicker", "Mid", "Upgrade", {
			{ kind = "stat", stat = "FireRate", mul = 1.25 },
			{ kind = "stat", stat = "Damage", mul = 0.9 },
		}),
		line = "+25% fire rate, -10% damage",
	},
	{
		card = card("BiggerMag", "Mid", "Upgrade", {
			{ kind = "stat", stat = "MagSize", mul = 1.5 },
			{ kind = "stat", stat = "ReloadTime", mul = 1.1 },
		}),
		line = "+50% ammo, +10% reload time",
	},
	{
		card = card("BananaDrop", "Mid", "Upgrade", { { kind = "onDodge", drop = "BananaPeel", spinSeconds = 1 } }),
		line = "1 s spin for enemies who step on your dodge's banana peel",
	},
	{
		card = card("TripleJump", "Based", "Upgrade", { { kind = "jump", airJumps = 1 } }),
		line = "+1 air jump",
	},
	{
		card = card("FastHands", "Based", "Upgrade", { { kind = "stat", stat = "ReloadTime", mul = 0.6 } }),
		line = "-40% reload time",
	},
	{
		card = card("VampireFangs", "Based", "Upgrade", { { kind = "onHit", healFraction = 0.2 } }),
		line = "20% of the damage you deal heals you",
	},
	{
		card = card("RocketNoodles", "Based", "Upgrade", { { kind = "farDamage", bonus = 0.45, beyond = 70 } }),
		line = "+45% damage to players more than 70 studs away",
	},
	{
		card = card("BubbleWrapArmor", "Goated", "Upgrade", { { kind = "shield", amount = 30 } }),
		line = "+30 shield HP at round start",
	},
	{
		card = card("MewingStreak", "Goated", "Upgrade", {
			{ kind = "streak", everySeconds = 3, bonus = 0.05, maxBonus = 0.3 },
		}),
		line = "+5% damage per 3 s without being hit, max +30%",
	},
	{
		card = card("SauceTrail", "Based", "Curse", { { kind = "curse", mark = "SauceTrail", seconds = 10 } }),
		line = `10 s: {WHO} leaves a sauce trail`,
	},
	{
		card = card("ButterFingers", "Based", "Curse", {
			{ kind = "curse", stat = "ReloadTime", mul = 1.5, uses = 2 },
		}),
		line = `+50% reload time on {WHO}'s next 2 reloads`,
	},
}

local function launchCard(id: string): any
	for _, entry in LAUNCH do
		if entry.card.id == id then
			return entry.card
		end
	end
	error(`no launch card {id}`)
end

describe("CardText.effectLine for the 15 launch cards", function()
	it("has all 15, and each one is a valid card", function()
		expect(#LAUNCH).toBe(15)
		for _, entry in LAUNCH do
			expect(`{entry.card.id}: {table.concat(CardValidator.validate(entry.card), " | ")}`).toBe(
				`{entry.card.id}: `
			)
		end
	end)

	for _, entry in LAUNCH do
		it(`writes {entry.card.id} as "{entry.line}"`, function()
			expect(CardText.effectLine(entry.card)).toBe(entry.line)
		end)
	end
end)

describe("CardText soft-cap wording (copies after the 2nd)", function()
	it("shows full value for the 2nd copy and half for the 3rd", function()
		local zoomies = launchCard("Zoomies")
		expect(CardText.effectLine(zoomies, 2)).toBe("+20% move speed")
		expect(CardText.effectLine(zoomies, 3)).toBe("+10% move speed")
		expect(CardText.isHalfValue(zoomies, 2)).toBe(false)
		expect(CardText.isHalfValue(zoomies, 3)).toBe(true)
	end)

	it("halves adds, drawbacks, heals, shields and streaks", function()
		expect(CardText.effectLine(launchCard("ThiccSkin"), 3)).toBe("+12.5 max HP")
		expect(CardText.effectLine(launchCard("SpamClicker"), 3)).toBe("+12.5% fire rate, -5% damage")
		expect(CardText.effectLine(launchCard("VampireFangs"), 3)).toBe("10% of the damage you deal heals you")
		expect(CardText.effectLine(launchCard("BubbleWrapArmor"), 4)).toBe("+15 shield HP at round start")
		expect(CardText.effectLine(launchCard("MewingStreak"), 3)).toBe(
			"+2.5% damage per 3 s without being hit, max +15%"
		)
	end)

	it("shows what a later air jump or dodge drop really adds", function()
		local tripleJump = launchCard("TripleJump")
		expect(CardText.effectLine(tripleJump, 3)).toBe("No extra effect from another copy")
		expect(CardText.effectLine(tripleJump, 4)).toBe("+1 air jump")
		expect(CardText.isHalfValue(tripleJump, 4)).toBe(false)
		expect(CardText.effectLine(launchCard("BananaDrop"), 2)).toBe("No extra effect from another copy")
	end)

	it("never halves a Curse: a repeat refreshes it at full strength", function()
		local butter = launchCard("ButterFingers")
		expect(CardText.effectLine(butter, 3)).toBe(`+50% reload time on {WHO}'s next 2 reloads`)
		expect(CardText.isHalfValue(butter, 3)).toBe(false)
	end)
end)

describe("CardText other curse shapes", function()
	it("says the Leader while Curses are picked, and the target once they are thrown (#106)", function()
		expect(CardText.cursed(false)).toBe("the Leader")
		expect(CardText.cursed(true)).toBe("the target")
	end)

	it("writes a timed stat curse and a single use", function()
		local heavy = card("Heavy", "Based", "Curse", { { kind = "curse", stat = "MoveSpeed", add = -4, seconds = 5 } })
		expect(CardText.effectLine(heavy)).toBe(`-4 move speed on {WHO} for 5 s`)
		local once = card("Once", "Based", "Curse", { { kind = "curse", stat = "ReloadTime", mul = 2, uses = 1 } })
		expect(CardText.effectLine(once)).toBe(`+100% reload time on {WHO}'s next reload`)
	end)

	it("writes a bigger head, alone and next to a mark or a stat (#106)", function()
		local head = card("Head", "Based", "Curse", { { kind = "curse", headScale = 1.5, seconds = 8 } })
		expect(CardText.effectLine(head)).toBe(`8 s: {WHO}'s head is 1.5x as big`)
		local marked = { kind = "curse", mark = "SauceTrail", headScale = 2, seconds = 8 }
		expect(CardText.effectLine(card("Marked", "Based", "Curse", { marked }))).toBe(
			`8 s: {WHO} leaves a sauce trail and {WHO}'s head is 2x as big`
		)
		local slow = { kind = "curse", stat = "MoveSpeed", mul = 0.5, headScale = 2, seconds = 8 }
		expect(CardText.effectLine(card("Slow", "Based", "Curse", { slow }))).toBe(
			`-50% move speed on {WHO} for 8 s, and {WHO}'s head is 2x as big`
		)
	end)
end)

describe("CardText healing cards (#105)", function()
	local function healCard(perSecond: number, waitSeconds: number, restartsOn: string): any
		local effect = { kind = "heal", perSecond = perSecond, waitSeconds = waitSeconds, restartsOn = restartsOn }
		return card("Heal", "Mid", "Upgrade", { effect })
	end

	it("starts with the rate and names the wait and what restarts it", function()
		expect(CardText.effectLine(healCard(5, 1, "Moving"))).toBe("+5 HP per second after 1 s standing still")
		expect(CardText.effectLine(healCard(3, 3, "Shooting"))).toBe("+3 HP per second after 3 s without shooting")
	end)

	it("halves the rate on a 3rd copy, never the wait", function()
		local snack = healCard(3, 3, "Shooting")
		expect(CardText.effectLine(snack, 3)).toBe("+1.5 HP per second after 3 s without shooting")
		expect(CardText.isHalfValue(snack, 3)).toBe(true)
	end)
end)

describe("CardText round cards (#205)", function()
	local finale = card("Finale", "Based", "Upgrade", { { kind = "lastTwo", bonus = 0.35 } })
	local arc = card("Arc", "Goated", "Upgrade", { { kind = "underdog", bonus = 0.15, maxBonus = 0.3 } })

	it("starts with the bonus and says when it counts", function()
		expect(CardText.effectLine(finale)).toBe("+35% damage while only 2 players are left")
		expect(CardText.effectLine(arc)).toBe("+15% damage and move speed per round behind, max +30%")
	end)

	it("halves the last two bonus on a 3rd copy", function()
		expect(CardText.effectLine(finale, 3)).toBe("+17.5% damage while only 2 players are left")
		expect(CardText.isHalfValue(finale, 3)).toBe(true)
	end)

	it("says a 2nd underdog copy adds nothing, never at half value", function()
		expect(CardText.effectLine(arc, 2)).toBe("No extra effect from another copy")
		expect(CardText.isHalfValue(arc, 3)).toBe(false)
	end)
end)

describe("CardText slow fall cards (#205)", function()
	local feather = card("Feather", "Goated", "Upgrade", { { kind = "glide", fallSpeedCut = 0.75 } })

	it("starts with the number and says which button", function()
		expect(CardText.effectLine(feather)).toBe("-75% fall speed while you hold jump")
	end)

	it("says a 2nd copy adds nothing, never at half value", function()
		expect(CardText.effectLine(feather, 2)).toBe("No extra effect from another copy")
		expect(CardText.isHalfValue(feather, 3)).toBe(false)
	end)
end)

describe("CardText far damage cards (#310)", function()
	local rocket = card("Rocket", "Based", "Upgrade", { { kind = "farDamage", bonus = 0.45, beyond = 70 } })

	it("halves the bonus on a 3rd copy, never the distance", function()
		expect(CardText.effectLine(rocket, 2)).toBe("+45% damage to players more than 70 studs away")
		expect(CardText.effectLine(rocket, 3)).toBe("+22.5% damage to players more than 70 studs away")
		expect(CardText.isHalfValue(rocket, 3)).toBe(true)
	end)
end)

describe("CardText bounce cards (#206)", function()
	local bouncy = card("Bouncy", "Based", "Upgrade", { { kind = "bounce", wallBounces = 1 } })

	it("starts with the number of walls", function()
		expect(CardText.effectLine(bouncy)).toBe("+1 wall bounce for your shots")
		expect(CardText.effectLine(bouncy, 2)).toBe("+1 wall bounce for your shots")
		local double = card("Double", "Based", "Upgrade", { { kind = "bounce", wallBounces = 2 } })
		expect(CardText.effectLine(double)).toBe("+2 wall bounces for your shots")
	end)

	it("says a 3rd copy adds nothing, never at half value", function()
		expect(CardText.effectLine(bouncy, 3)).toBe("No extra effect from another copy")
		expect(CardText.isHalfValue(bouncy, 3)).toBe(false)
	end)
end)

describe("CardText.farLine (#310)", function()
	it("says how weak a gun gets far away and from where, and nothing for one that never does", function()
		expect(CardText.farLine("StarterPistol")).toBe("40% damage past 80 studs")
		expect(CardText.farLine("ChickenBlaster")).toBe("40% damage past 90 studs")
		expect(CardText.farLine("NoodleSniper")).toBe(nil)
		expect(CardText.farLine("NotAWeapon")).toBe(nil)
	end)
end)

describe("CardText weapon cards (#177)", function()
	local function weaponCard(weapon: string): any
		return card(weapon, "Based", "Upgrade", { { kind = "weapon", weapon = weapon } })
	end

	it("names the weapon with its exact numbers from WeaponConfig, number first", function()
		expect(CardText.effectLine(weaponCard("ChickenBlaster"))).toBe(
			"Weapon: 20 damage, 4 shots/s, 12 ammo, 40% damage past 90 studs"
		)
	end)

	it("adds the last-shot multiplier when the weapon has one (the 2x last noodle)", function()
		expect(CardText.effectLine(weaponCard("NoodleSniper"))).toBe(
			"Weapon: 35 damage, 0.8 shots/s, 4 ammo, last shot x2"
		)
	end)

	it("says a 2nd copy adds nothing, never at half value", function()
		expect(CardText.effectLine(weaponCard("NoodleSniper"), 2)).toBe("No extra effect from another copy")
		expect(CardText.isHalfValue(weaponCard("NoodleSniper"), 3)).toBe(false)
	end)
end)

return nil
