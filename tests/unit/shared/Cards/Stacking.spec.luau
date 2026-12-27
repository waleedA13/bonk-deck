--!strict
-- What each copy of a card adds (#5), and which picks would add nothing (the draft, #16, never offers those).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Stacking = require(ReplicatedStorage.Shared.Cards.Stacking)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function upgrade(effects: { any }): any
	return { id = "Test", name = "Test", rarity = "Mid", type = "Upgrade", target = "Self", effects = effects }
end

local ZOOMIES = upgrade({ { kind = "stat", stat = "MoveSpeed", mul = 1.2 } })
local BANANA = upgrade({ { kind = "onDodge", drop = "BananaPeel", spinSeconds = 1 } })
local TRIPLE_JUMP = upgrade({ { kind = "jump", airJumps = 1 } })
local FANGS = upgrade({ { kind = "onHit", healFraction = 0.2 } })
local SNIPER = upgrade({ { kind = "weapon", weapon = "NoodleSniper" } })

describe("Stacking.copyWeight", function()
	it("is 1 for the first two copies and 0.5 after", function()
		expect(Stacking.copyWeight(1)).toBe(1)
		expect(Stacking.copyWeight(2)).toBe(1)
		expect(Stacking.copyWeight(3)).toBe(0.5)
	end)
end)

describe("Stacking.gain", function()
	it("gives a stat's change, halved from the 3rd copy", function()
		expect(Stacking.gain(ZOOMIES.effects[1], 2)).toBeCloseTo(0.2, 6)
		expect(Stacking.gain(ZOOMIES.effects[1], 3)).toBeCloseTo(0.1, 6)
		expect(Stacking.gain({ kind = "stat", stat = "MaxHealth", add = 25 } :: any, 3)).toBe(12.5)
	end)

	it("gives whole air jumps only: the 3rd Triple Jump adds 0, the 4th adds 1", function()
		local effect = TRIPLE_JUMP.effects[1]
		expect(Stacking.gain(effect, 1)).toBe(1)
		expect(Stacking.gain(effect, 2)).toBe(1)
		expect(Stacking.gain(effect, 3)).toBe(0)
		expect(Stacking.gain(effect, 4)).toBe(1)
	end)

	it("gives a dodge drop only once", function()
		expect(Stacking.gain(BANANA.effects[1], 1)).toBe(1)
		expect(Stacking.gain(BANANA.effects[1], 2)).toBe(0)
	end)

	it("stops healing gains at 100% of damage", function()
		local full = { kind = "onHit", healFraction = 1 } :: any
		expect(Stacking.gain(full, 1)).toBe(1)
		expect(Stacking.gain(full, 2)).toBe(0)
		expect(Stacking.gain(FANGS.effects[1], 3)).toBeCloseTo(0.1, 6)
	end)
end)

describe("Stacking.wouldAddNothing", function()
	it("is false for a first copy and for stat cards at any count", function()
		expect(Stacking.wouldAddNothing(BANANA, 0)).toBe(false)
		expect(Stacking.wouldAddNothing(ZOOMIES, 0)).toBe(false)
		expect(Stacking.wouldAddNothing(ZOOMIES, 6)).toBe(false)
	end)

	it("is true for a 2nd Banana Drop", function()
		expect(Stacking.wouldAddNothing(BANANA, 1)).toBe(true)
	end)

	it("is true for a 3rd Triple Jump and false for the 2nd and 4th", function()
		expect(Stacking.wouldAddNothing(TRIPLE_JUMP, 1)).toBe(false)
		expect(Stacking.wouldAddNothing(TRIPLE_JUMP, 2)).toBe(true)
		expect(Stacking.wouldAddNothing(TRIPLE_JUMP, 3)).toBe(false)
	end)

	it("is true for a 2nd copy of a weapon card (#177): you already hold that weapon", function()
		expect(Stacking.gain(SNIPER.effects[1], 1)).toBe(1)
		expect(Stacking.gain(SNIPER.effects[1], 2)).toBe(0)
		expect(Stacking.wouldAddNothing(SNIPER, 0)).toBe(false)
		expect(Stacking.wouldAddNothing(SNIPER, 1)).toBe(true)
		expect(Stacking.wouldAddNothing(SNIPER, 2)).toBe(true)
	end)

	it(
		"goes by the weapon in slot 2 when it is told (#105): any other weapon card adds one, whatever was played",
		function()
			expect(Stacking.gain(SNIPER.effects[1], 1, "NoodleSniper")).toBe(0)
			expect(Stacking.gain(SNIPER.effects[1], 2, "ChickenBlaster")).toBe(1)
			expect(Stacking.gain(SNIPER.effects[1], 2, "")).toBe(1) -- the CardWeapon attribute's "none"
			expect(Stacking.wouldAddNothing(SNIPER, 0, "NoodleSniper")).toBe(true)
			expect(Stacking.wouldAddNothing(SNIPER, 1, "ChickenBlaster")).toBe(false)
			expect(Stacking.wouldAddNothing(ZOOMIES, 1, "NoodleSniper")).toBe(false)
		end
	)

	it("adds up a heal's rate (#105): full for 2 copies, half from the 3rd", function()
		local heal = upgrade({ { kind = "heal", perSecond = 3, waitSeconds = 3, restartsOn = "Shooting" } })
		expect(Stacking.gain(heal.effects[1], 1)).toBe(3)
		expect(Stacking.gain(heal.effects[1], 2)).toBe(3)
		expect(Stacking.gain(heal.effects[1], 3)).toBe(1.5)
		expect(Stacking.wouldAddNothing(heal, 5)).toBe(false)
	end)

	it("adds up the last two bonus (#205): full for 2 copies, half from the 3rd", function()
		local finale = upgrade({ { kind = "lastTwo", bonus = 0.35 } })
		expect(Stacking.gain(finale.effects[1], 2)).toBeCloseTo(0.35, 6)
		expect(Stacking.gain(finale.effects[1], 3)).toBeCloseTo(0.175, 6)
	end)

	it("adds up a far damage bonus (#310): full for 2 copies, half from the 3rd", function()
		local rocket = upgrade({ { kind = "farDamage", bonus = 0.45, beyond = 70 } })
		expect(Stacking.gain(rocket.effects[1], 2)).toBeCloseTo(0.45, 6)
		expect(Stacking.gain(rocket.effects[1], 3)).toBeCloseTo(0.225, 6)
		expect(Stacking.wouldAddNothing(rocket, 5)).toBe(false)
	end)

	it("counts only the first 2 copies of a bounce card (#206)", function()
		local bouncy = upgrade({ { kind = "bounce", wallBounces = 1 } })
		for copy, walls in { 1, 1, 0, 0, 0 } do
			expect(`{copy}: {Stacking.gain(bouncy.effects[1], copy)}`).toBe(`{copy}: {walls}`)
		end
		expect(Stacking.wouldAddNothing(bouncy, 1)).toBe(false)
		expect(Stacking.wouldAddNothing(bouncy, 2)).toBe(true)
	end)

	it("counts only the 1st copy of an underdog card (#205)", function()
		local arc = upgrade({ { kind = "underdog", bonus = 0.15, maxBonus = 0.3 } })
		expect(Stacking.gain(arc.effects[1], 1)).toBeCloseTo(0.15, 6)
		expect(Stacking.wouldAddNothing(arc, 0)).toBe(false)
		expect(Stacking.wouldAddNothing(arc, 1)).toBe(true)
	end)

	it("counts an underdog card as nothing when it is told the player isn't behind (#105)", function()
		local arc = upgrade({ { kind = "underdog", bonus = 0.15, maxBonus = 0.3 } })
		expect(Stacking.wouldAddNothing(arc, 0, "", 0)).toBe(true)
		expect(Stacking.wouldAddNothing(arc, 0, "", 1)).toBe(false)
		expect(Stacking.wouldAddNothing(arc, 1, "", 2)).toBe(true)
		expect(Stacking.wouldAddNothing(ZOOMIES, 0, "", 0)).toBe(false)
	end)

	it("counts only the 1st copy of a glide card (#205)", function()
		local feather = upgrade({ { kind = "glide", fallSpeedCut = 0.75 } })
		expect(Stacking.gain(feather.effects[1], 1)).toBe(0.75)
		expect(Stacking.wouldAddNothing(feather, 0)).toBe(false)
		expect(Stacking.wouldAddNothing(feather, 1)).toBe(true)
	end)

	it("is false when any one effect of the card still adds something", function()
		local mixed = upgrade({
			{ kind = "onDodge", drop = "BananaPeel", spinSeconds = 1 },
			{ kind = "stat", stat = "MoveSpeed", mul = 1.1 },
		})
		expect(Stacking.wouldAddNothing(mixed, 1)).toBe(false)
	end)

	it("is false for a Curse card: it lands on the Leader, not on the picker", function()
		local curse = {
			id = "Trail",
			name = "Trail",
			rarity = "Based",
			type = "Curse",
			target = "Leader",
			effects = { { kind = "curse", mark = "SauceTrail", seconds = 10 } },
		}
		expect(Stacking.wouldAddNothing(curse :: any, 3)).toBe(false)
	end)
end)

return nil
