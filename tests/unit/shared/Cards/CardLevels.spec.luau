--!strict
-- Card levels (#107): a duplicate from a pack adds a level, up to Config.Packs.MaxCardLevel; each level past 1 adds
-- Config.Packs.LevelBonus (2%) of the card's own effect; a duplicate past the top level turns into Brain Cells.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardLevels = require(ReplicatedStorage.Shared.Cards.CardLevels)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("CardLevels.scale", function()
	it("leaves level 1 as written and adds 2% of the effect for each level after it, up to level 5", function()
		expect(CardLevels.scale(1)).toBe(1)
		expect(CardLevels.scale(2)).toBeCloseTo(1.02, 9)
		expect(CardLevels.scale(3)).toBeCloseTo(1.04, 9)
		expect(CardLevels.scale(4)).toBeCloseTo(1.06, 9)
		expect(CardLevels.scale(5)).toBeCloseTo(1.08, 9)
	end)

	it("treats a level past the top as the top, and anything that isn't a level as level 1", function()
		expect(CardLevels.scale(9)).toBeCloseTo(1.08, 9)
		for _, bad in { 0, -3, 0 / 0, math.huge, -math.huge } do
			expect(CardLevels.scale(bad)).toBe(if bad == math.huge then CardLevels.scale(5) else 1)
		end
		expect(CardLevels.scale(2.5)).toBeCloseTo(1.02, 9)
		expect(CardLevels.scale(("3" :: any) :: number)).toBe(1)
	end)
end)

describe("CardLevels.effect", function()
	it("grows a stat card's change, not the stat: Zoomies' +20% move speed is +21.6% at level 5", function()
		local zoomies = (Cards.get("Zoomies") :: Cards.Card).effects[1] :: any
		local levelled = CardLevels.effect(zoomies, 5) :: any
		expect(levelled.kind).toBe("stat")
		expect(levelled.stat).toBe("MoveSpeed")
		expect(levelled.mul).toBeCloseTo(1.216, 9)
		expect(zoomies.mul).toBe(1.2)
	end)

	it("grows a drawback or a faster reload the same way, and an added amount by 2% of itself", function()
		local faster = CardLevels.effect({ kind = "stat", stat = "ReloadTime", mul = 0.8 }, 5) :: any
		expect(faster.mul).toBeCloseTo(0.784, 9)
		local added = CardLevels.effect({ kind = "stat", stat = "MaxHealth", add = 25 }, 3) :: any
		expect(added.add).toBeCloseTo(26, 9)
		expect(added.mul).toBe(nil)
	end)

	it("grows heals, shields and streak bonuses, but not the streak's timing", function()
		expect((CardLevels.effect({ kind = "onHit", healFraction = 0.2 }, 5) :: any).healFraction).toBeCloseTo(0.216, 9)
		expect((CardLevels.effect({ kind = "shield", amount = 30 }, 2) :: any).amount).toBeCloseTo(30.6, 9)
		local streak = CardLevels.effect({ kind = "streak", everySeconds = 3, bonus = 0.05, maxBonus = 0.3 }, 5) :: any
		expect(streak.everySeconds).toBe(3)
		expect(streak.bonus).toBeCloseTo(0.054, 9)
		expect(streak.maxBonus).toBeCloseTo(0.324, 9)
	end)

	it("leaves whole air jumps, wall bounces, the banana spin and Curses as written at every level", function()
		local fixed: { any } = {
			{ kind = "jump", airJumps = 1 },
			{ kind = "bounce", wallBounces = 1 },
			{ kind = "onDodge", drop = "BananaPeel", spinSeconds = 1 },
			{ kind = "curse", stat = "ReloadTime", mul = 1.5, uses = 2 },
			{ kind = "weapon", weapon = "NoodleSniper" }, -- #177: a levelled weapon card is the same weapon
		}
		for _, effect in fixed do
			expect(CardLevels.effect(effect, 5)).toEqual(effect)
		end
	end)

	it("grows a heal's rate (#105), never its wait or what restarts it", function()
		local heal: any = { kind = "heal", perSecond = 5, waitSeconds = 1, restartsOn = "Moving" }
		local top = CardLevels.effect(heal, 5) :: any
		expect(top.perSecond).toBeCloseTo(5.4, 9)
		expect(top.waitSeconds).toBe(1)
		expect(top.restartsOn).toBe("Moving")
	end)

	it("grows the last two and underdog bonuses (#205), and the underdog's max with them", function()
		local lastTwo: any = { kind = "lastTwo", bonus = 0.35 }
		expect((CardLevels.effect(lastTwo, 5) :: any).bonus).toBeCloseTo(0.378, 9)
		local underdog: any = { kind = "underdog", bonus = 0.15, maxBonus = 0.3 }
		local top = CardLevels.effect(underdog, 5) :: any
		expect(top.kind).toBe("underdog")
		expect(top.bonus).toBeCloseTo(0.162, 9)
		expect(top.maxBonus).toBeCloseTo(0.324, 9)
	end)

	it("grows a slow fall (#205): -75% is -81% at level 5", function()
		local top = CardLevels.effect({ kind = "glide", fallSpeedCut = 0.75 } :: any, 5) :: any
		expect(top.kind).toBe("glide")
		expect(top.fallSpeedCut).toBeCloseTo(0.81, 9)
	end)

	it("grows a far damage bonus (#310), never the distance: +45% is +48.6% at level 5", function()
		local top = CardLevels.effect({ kind = "farDamage", bonus = 0.45, beyond = 70 } :: any, 5) :: any
		expect(top.kind).toBe("farDamage")
		expect(top.bonus).toBeCloseTo(0.486, 9)
		expect(top.beyond).toBe(70)
	end)

	it("never changes the effect it is given, so the frozen catalog is safe", function()
		for _, card in Cards.all() do
			for _, effect in card.effects do
				expect(function()
					CardLevels.effect(effect, 5)
				end).never.toThrow()
			end
		end
		local effect = { kind = "shield", amount = 30 }
		CardLevels.effect(effect :: any, 4)
		expect(effect.amount).toBe(30)
	end)
end)

describe("CardLevels.receive", function()
	it("adds a card the player doesn't own at level 1", function()
		local card, brainCells = CardLevels.receive(nil)
		expect(card).toEqual({ level = 1, dupes = 0 })
		expect(brainCells).toBe(0)
	end)

	it("levels an owned card up by one per duplicate and counts the duplicate", function()
		local before = { level = 1, dupes = 0 }
		local card, brainCells = CardLevels.receive(before)
		expect(card).toEqual({ level = 2, dupes = 1 })
		expect(brainCells).toBe(0)
		expect(before).toEqual({ level = 1, dupes = 0 })
		expect((CardLevels.receive({ level = 4, dupes = 3 }))).toEqual({ level = 5, dupes = 4 })
	end)

	it("turns a duplicate of a top-level card into Brain Cells", function()
		local card, brainCells = CardLevels.receive({ level = Config.Packs.MaxCardLevel, dupes = 4 })
		expect(card).toEqual({ level = Config.Packs.MaxCardLevel, dupes = 5 })
		expect(brainCells).toBe(Config.Packs.MaxLevelDupeBrainCells)
	end)
end)

return nil
