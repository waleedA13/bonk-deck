--!strict
-- The card config validator (#5): every mistake in a card file fails loudly with the card id and the field.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local CardValidator = require(ReplicatedStorage.Shared.Cards.CardValidator)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- A valid Upgrade with the given effects (or one stat effect).
local function upgrade(effects: { any }?): { [string]: any }
	return {
		id = "TestCard",
		name = "Test Card",
		rarity = "Mid",
		type = "Upgrade",
		target = "Self",
		effects = effects or { { kind = "stat", stat = "MoveSpeed", mul = 1.2 } },
	}
end

local function curse(effect: { [string]: any }): { [string]: any }
	local card = upgrade({ effect })
	card.type = "Curse"
	card.target = "Leader"
	return card
end

-- Fails the test unless some problem contains `fragment`.
local function expectProblem(card: any, fragment: string)
	local problems = CardValidator.validate(card)
	for _, problem in problems do
		if string.find(problem, fragment, 1, true) then
			return
		end
	end
	expect(`no problem mentions "{fragment}", got: {table.concat(problems, " | ")}`).toBe("")
end

describe("CardValidator.validate accepts", function()
	it("a stat card", function()
		expect(CardValidator.validate(upgrade())).toEqual({})
	end)

	it("one valid effect of every kind", function()
		local examples: { [string]: { [string]: any } } = {
			stat = upgrade({ { kind = "stat", stat = "MaxHealth", add = 25 } }),
			onHit = upgrade({ { kind = "onHit", healFraction = 0.2 } }),
			onDodge = upgrade({ { kind = "onDodge", drop = "BananaPeel", spinSeconds = 1 } }),
			jump = upgrade({ { kind = "jump", airJumps = 1 } }),
			shield = upgrade({ { kind = "shield", amount = 30 } }),
			streak = upgrade({ { kind = "streak", everySeconds = 3, bonus = 0.05, maxBonus = 0.3 } }),
			weapon = upgrade({ { kind = "weapon", weapon = "NoodleSniper" } }),
			heal = upgrade({ { kind = "heal", perSecond = 5, waitSeconds = 1, restartsOn = "Moving" } }),
			healShooting = upgrade({ { kind = "heal", perSecond = 3, waitSeconds = 3, restartsOn = "Shooting" } }),
			lastTwo = upgrade({ { kind = "lastTwo", bonus = 0.35 } }),
			underdog = upgrade({ { kind = "underdog", bonus = 0.15, maxBonus = 0.3 } }),
			glide = upgrade({ { kind = "glide", fallSpeedCut = 0.75 } }),
			farDamage = upgrade({ { kind = "farDamage", bonus = 0.45, beyond = 70 } }),
			bounce = upgrade({ { kind = "bounce", wallBounces = 1 } }),
			curseUses = curse({ kind = "curse", stat = "ReloadTime", mul = 1.5, uses = 2 }),
			curseSeconds = curse({ kind = "curse", mark = "SauceTrail", seconds = 10 }),
			curseHead = curse({ kind = "curse", headScale = 2, seconds = 8 }),
		}
		for name, card in examples do
			expect(`{name}: {table.concat(CardValidator.validate(card), " | ")}`).toBe(`{name}: `)
		end
	end)

	it("a card with a flavour line", function()
		local card = upgrade()
		card.flavour = "Fresh out of the fryer."
		expect(CardValidator.validate(card)).toEqual({})
	end)

	it("a card with an image (#10)", function()
		local card = upgrade()
		card.image = "rbxassetid://123456789"
		expect(CardValidator.validate(card)).toEqual({})
	end)

	it("a character card (#105)", function()
		local card = upgrade()
		card.character = "SirYapsalot"
		expect(CardValidator.validate(card)).toEqual({})
	end)

	it("a card with two stat effects (an upside and a drawback)", function()
		local card = upgrade({
			{ kind = "stat", stat = "FireRate", mul = 1.25 },
			{ kind = "stat", stat = "Damage", mul = 0.9 },
		})
		expect(CardValidator.validate(card)).toEqual({})
	end)
end)

describe("CardValidator.validate rejects", function()
	it("something that isn't a table", function()
		expectProblem("Zoomies", "must be a table")
	end)

	it("a missing or badly formed id", function()
		local card = upgrade()
		card.id = nil
		expectProblem(card, "id")
		card.id = "Extra Crispy"
		expectProblem(card, "id")
	end)

	it("a missing name or one too long for the card frame", function()
		local card = upgrade()
		card.name = ""
		expectProblem(card, "TestCard: name")
		card.name = string.rep("x", 29)
		expectProblem(card, "TestCard: name")
		card.name = "Two\nLines"
		expectProblem(card, "TestCard: name")
	end)

	it("an unknown rarity", function()
		local card = upgrade()
		card.rarity = "Legendary"
		expectProblem(card, "TestCard: rarity")
	end)

	it("an unknown type (Gadgets come in week 2)", function()
		local card = upgrade()
		card.type = "Gadget"
		expectProblem(card, "TestCard: type")
	end)

	it("a target that doesn't match the type", function()
		local card = upgrade()
		card.target = "Leader"
		expectProblem(card, "TestCard: target")
		local cursed = curse({ kind = "curse", mark = "SauceTrail", seconds = 10 })
		cursed.target = "Self"
		expectProblem(cursed, "TestCard: target")
	end)

	it("a flavour line that's empty, too long, or more than one line", function()
		local card = upgrade()
		card.flavour = ""
		expectProblem(card, "TestCard: flavour")
		card.flavour = string.rep("x", 81)
		expectProblem(card, "TestCard: flavour")
		card.flavour = "Crunchy.\nVery crunchy."
		expectProblem(card, "TestCard: flavour")
		card.flavour = "Crunchy.\r"
		expectProblem(card, "TestCard: flavour")
	end)

	it("an image that isn't an rbxassetid:// id", function()
		local bad: { any } = {
			"",
			"86616885794762",
			86616885794762,
			"rbxassetid://",
			"rbxassetid://0",
			"rbxassetid://0123",
			"rbxassetid://12ab",
			"rbxassetid://123 ",
			" rbxassetid://123",
			"rbxassetid://123\n",
			"RBXASSETID://123",
			"rbxassetid://" .. string.rep("1", 20), -- asset ids are int64: 19 digits at most
			"rbxasset://textures/x.png",
			"rbxthumb://type=Asset&id=123&w=150&h=150",
			"https://www.roblox.com/asset/?id=86616885794762",
		}
		for _, image in bad do
			local card = upgrade()
			card.image = image
			expectProblem(card, "TestCard: image")
		end
	end)

	it("a character that isn't one of ours (#105): a skin id, a typo or a wrong type", function()
		for _, character in { "Forge", "sirYapsalot", "", true, 1 } :: { any } do
			local card = upgrade()
			card.character = character
			expectProblem(card, "TestCard: character")
		end
	end)

	it("a hand-written text field: the effect line is generated now", function()
		local card = upgrade()
		card.text = "+20% move speed"
		expectProblem(card, "TestCard: unknown field text")
	end)

	it("a card whose generated effect line is too long for one line", function()
		local card = upgrade({
			{ kind = "stat", stat = "MoveSpeed", mul = 1.2 },
			{ kind = "stat", stat = "JumpHeight", mul = 1.2 },
			{ kind = "stat", stat = "MagSize", mul = 1.2 },
			{ kind = "stat", stat = "FireRate", mul = 1.2 },
			{ kind = "stat", stat = "ReloadTime", mul = 0.8 },
			{ kind = "farDamage", bonus = 0.45, beyond = 70 },
		} :: { any })
		expectProblem(card, "TestCard: effect line")
	end)

	it("a field the format doesn't have (a typo)", function()
		local card = upgrade()
		card.rarety = "Mid"
		expectProblem(card, "TestCard: unknown field rarety")
		expectProblem(upgrade({ { kind = "stat", stat = "Damage", mull = 1.15 } }), "effects[1]: unknown field mull")
	end)

	it("no effects", function()
		expectProblem(upgrade({}), "TestCard: effects")
	end)

	it("an unknown effect kind", function()
		expectProblem(upgrade({ { kind = "teleport" } }), "effects[1].kind")
	end)

	it("a stat that doesn't exist", function()
		expectProblem(upgrade({ { kind = "stat", stat = "Speed", mul = 1.2 } }), "effects[1].stat")
	end)

	it("a stat effect without exactly one of add and mul", function()
		expectProblem(upgrade({ { kind = "stat", stat = "Damage" } }), "effects[1]")
		expectProblem(upgrade({ { kind = "stat", stat = "Damage", add = 5, mul = 1.1 } }), "effects[1]")
	end)

	it("numbers that are zero, negative, NaN or infinite where they can't be", function()
		expectProblem(upgrade({ { kind = "stat", stat = "Damage", mul = 0 } }), "effects[1].mul")
		expectProblem(upgrade({ { kind = "stat", stat = "Damage", mul = 1 } }), "effects[1].mul")
		expectProblem(upgrade({ { kind = "stat", stat = "Damage", mul = 0 / 0 } }), "effects[1].mul")
		expectProblem(upgrade({ { kind = "stat", stat = "MaxHealth", add = math.huge } }), "effects[1].add")
		expectProblem(upgrade({ { kind = "stat", stat = "MaxHealth", add = 0 } }), "effects[1].add")
		expectProblem(upgrade({ { kind = "shield", amount = -30 } }), "effects[1].amount")
		expectProblem(upgrade({ { kind = "onHit", healFraction = 1.5 } }), "effects[1].healFraction")
	end)

	it("a fractional or zero air jump count", function()
		expectProblem(upgrade({ { kind = "jump", airJumps = 0.5 } }), "effects[1].airJumps")
		expectProblem(upgrade({ { kind = "jump", airJumps = 0 } }), "effects[1].airJumps")
	end)

	it("an unknown dodge drop", function()
		expectProblem(upgrade({ { kind = "onDodge", drop = "Lego", spinSeconds = 1 } }), "effects[1].drop")
	end)

	it("a streak whose max is below one step", function()
		local effect = { kind = "streak", everySeconds = 3, bonus = 0.05, maxBonus = 0.01 }
		expectProblem(upgrade({ effect }), "effects[1].maxBonus")
	end)

	it("a weapon card (#177) for a weapon that doesn't exist, for the starter, or with no weapon", function()
		expectProblem(upgrade({ { kind = "weapon", weapon = "GoldenBazooka" } }), "effects[1].weapon")
		expectProblem(upgrade({ { kind = "weapon", weapon = "StarterPistol" } }), "effects[1].weapon")
		expectProblem(upgrade({ { kind = "weapon" } }), "effects[1].weapon is missing")
		expectProblem(upgrade({ { kind = "weapon", weapon = "NoodleSniper", mul = 2 } }), "unknown field mul")
		expectProblem(curse({ kind = "weapon", weapon = "NoodleSniper" }), "effects[1].kind")
	end)

	it("a heal (#105) with a bad rate or wait, an unknown restart, or a wait no round is long enough for", function()
		local function heal(changes: { [string]: any }): any
			local effect: any = { kind = "heal", perSecond = 5, waitSeconds = 1, restartsOn = "Moving" }
			for field, value in changes do
				effect[field] = value
			end
			return effect
		end
		expectProblem(upgrade({ heal({ perSecond = 0 }) }), "effects[1].perSecond")
		expectProblem(upgrade({ heal({ perSecond = 0 / 0 }) }), "effects[1].perSecond")
		expectProblem(upgrade({ heal({ waitSeconds = 0 }) }), "effects[1].waitSeconds")
		expectProblem(upgrade({ heal({ waitSeconds = Config.Round.RoundSeconds }) }), "effects[1].waitSeconds")
		expectProblem(upgrade({ heal({ restartsOn = "Dancing" }) }), "effects[1].restartsOn")
		expectProblem(
			upgrade({ { kind = "heal", perSecond = 5, waitSeconds = 1 } }),
			"effects[1].restartsOn is missing"
		)
		expectProblem(curse(heal({})), "effects[1].kind")
	end)

	it("a last two or underdog effect (#205) with a bad or missing bonus, or a max below one step", function()
		expectProblem(upgrade({ { kind = "lastTwo", bonus = 0 } }), "effects[1].bonus")
		expectProblem(upgrade({ { kind = "lastTwo" } }), "effects[1].bonus is missing")
		expectProblem(upgrade({ { kind = "underdog", bonus = 0 / 0, maxBonus = 0.3 } }), "effects[1].bonus")
		expectProblem(upgrade({ { kind = "underdog", bonus = 0.15 } }), "effects[1].maxBonus is missing")
		expectProblem(upgrade({ { kind = "underdog", bonus = 0.15, maxBonus = 0.1 } }), "effects[1].maxBonus")
		expectProblem(curse({ kind = "lastTwo", bonus = 0.35 }), "effects[1].kind")
		expectProblem(curse({ kind = "underdog", bonus = 0.15, maxBonus = 0.3 }), "effects[1].kind")
	end)

	it("a glide effect (#205) with a bad or missing share, or one that stops the fall", function()
		for _, bad in { 0, -0.75, 0 / 0, 1, 75 } do
			expectProblem(upgrade({ { kind = "glide", fallSpeedCut = bad } }), "effects[1].fallSpeedCut")
		end
		expectProblem(upgrade({ { kind = "glide" } }), "effects[1].fallSpeedCut is missing")
		expectProblem(curse({ kind = "glide", fallSpeedCut = 0.75 }), "effects[1].kind")
	end)

	it("a far damage effect (#310) with a bad or missing bonus or distance", function()
		expectProblem(upgrade({ { kind = "farDamage", bonus = 0, beyond = 70 } }), "effects[1].bonus")
		expectProblem(upgrade({ { kind = "farDamage", beyond = 70 } }), "effects[1].bonus is missing")
		expectProblem(upgrade({ { kind = "farDamage", bonus = 0.45, beyond = 0 / 0 } }), "effects[1].beyond")
		expectProblem(upgrade({ { kind = "farDamage", bonus = 0.45 } }), "effects[1].beyond is missing")
		expectProblem(curse({ kind = "farDamage", bonus = 0.45, beyond = 70 }), "effects[1].kind")
	end)

	it("a bounce effect (#206) without a whole number of walls, 1 or more", function()
		for _, wallBounces in { 0, -1, 0.5, 0 / 0, math.huge, "1" } :: { any } do
			expectProblem(
				upgrade({ { kind = "bounce", wallBounces = wallBounces } }),
				"effects[1].wallBounces must be a whole number, 1 or more"
			)
		end
		expectProblem(upgrade({ { kind = "bounce" } }), "effects[1].wallBounces is missing")
		expectProblem(curse({ kind = "bounce", wallBounces = 1 }), "effects[1].kind")
	end)

	it("the shot speed stat, which left the game with instant hits (#310)", function()
		expectProblem(upgrade({ { kind = "stat", stat = "Projectile" .. "Speed", mul = 1.5 } }), "effects[1].stat")
	end)

	it("a curse effect on an Upgrade, and an Upgrade effect on a Curse", function()
		expectProblem(upgrade({ { kind = "curse", mark = "SauceTrail", seconds = 10 } }), "effects[1].kind")
		expectProblem(curse({ kind = "stat", stat = "Damage", mul = 0.9 }), "effects[1].kind")
	end)

	it("a curse that does nothing, or has an unknown mark", function()
		expectProblem(curse({ kind = "curse", seconds = 10 }), "effects[1]")
		expectProblem(curse({ kind = "curse", mark = "Glitter", seconds = 10 }), "effects[1].mark")
	end)

	it("a curse with a head that isn't bigger, or isn't a number (#106)", function()
		for _, scale in { 1, 0.5, -2, 0 / 0, math.huge, "2" } :: { any } do
			expectProblem(
				curse({ kind = "curse", headScale = scale, seconds = 8 }),
				"effects[1].headScale must be a number above 1"
			)
		end
	end)

	it("a curse without exactly one of seconds and uses", function()
		expectProblem(curse({ kind = "curse", mark = "SauceTrail" }), "effects[1]")
		local both = { kind = "curse", stat = "ReloadTime", mul = 1.5, uses = 2, seconds = 10 }
		expectProblem(curse(both), "effects[1]")
	end)

	it("a curse that outlasts a round, or counts uses with nothing to use", function()
		expectProblem(curse({ kind = "curse", mark = "SauceTrail", seconds = 61 }), "effects[1].seconds")
		expectProblem(curse({ kind = "curse", mark = "SauceTrail", uses = 2 }), "effects[1].uses")
		expectProblem(curse({ kind = "curse", stat = "MoveSpeed", mul = 0.5, uses = 2 }), "effects[1].uses")
	end)
end)

describe("CardValidator.validateAll", function()
	it("passes a list of valid cards whose file names match their ids", function()
		expect(CardValidator.validateAll({ { fileName = "TestCard", card = upgrade() } })).toEqual({})
	end)

	it("rejects a file whose name isn't the card's id", function()
		local problems = CardValidator.validateAll({ { fileName = "Zoomies", card = upgrade() } })
		expect(#problems).toBe(1)
		expect(string.find(problems[1], "Zoomies", 1, true) ~= nil).toBe(true)
	end)

	it("rejects two cards with the same id", function()
		local entries = { { fileName = "TestCard", card = upgrade() }, { fileName = "TestCard", card = upgrade() } }
		local problems = CardValidator.validateAll(entries)
		expect(#problems).toBe(1)
		expect(string.find(problems[1], "TestCard", 1, true) ~= nil).toBe(true)
	end)

	it("rejects two cards for the same character (#105): a skin gives one card", function()
		local one, two = upgrade(), upgrade()
		two.id = "OtherCard"
		one.character, two.character = "SirYapsalot", "SirYapsalot"
		local entries = { { fileName = "TestCard", card = one }, { fileName = "OtherCard", card = two } }
		local problems = CardValidator.validateAll(entries)
		expect(#problems).toBe(1)
		expect(string.find(problems[1], "SirYapsalot", 1, true) ~= nil).toBe(true)
	end)

	it("reports the problems of every card, not just the first", function()
		local bad = upgrade()
		bad.rarity = "Legendary"
		local worse = upgrade()
		worse.id = "OtherCard"
		worse.type = "Gadget"
		local problems = CardValidator.validateAll({
			{ fileName = "TestCard", card = bad },
			{ fileName = "OtherCard", card = worse },
		})
		expect(#problems >= 2).toBe(true)
	end)
end)

return nil
