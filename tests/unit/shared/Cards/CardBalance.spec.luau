--!strict
-- Card balance guard (#26): the outliers the balance pass fixed must not come back. Each card's worth is measured
-- with CardPower (a seeded duel simulation, so the numbers are the same every run) and checked against loose limits:
--   * no Upgrade is a downgrade (Spam Clicker was, at -10% damage);
--   * a Mid card stays below the limit a Goated card is allowed (Thicc Skin at +25 HP equalled Bubble Wrap Armor);
--   * Bubble Wrap Armor, the Goated benchmark, beats every Mid card;
--   * every Curse hurts the Leader it lands on.
-- The limits are wide on purpose: the duel can't see movement, cover, ambushes or third parties (streak cards aren't
-- measured at all), and it underrates reload cards (a duel rarely lasts past one magazine), so it is a floor and a
-- ceiling, not a target. Changing a card's numbers? Re-run the sweep in HANDOFF §7 (Card balance) and update it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardPower = require(ReplicatedStorage.Shared.Cards.CardPower)
local Cards = require(ReplicatedStorage.Shared.Cards)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local TRIALS = 1500
local SEED = 26

-- The most one copy of a card may be worth, as a share of duels won over a bare fighter, by rarity.
local CEILING = { Mid = 0.13, Based = 0.16, Goated = 0.25, AuraFarmer = 0.3, Brainrot = 0.35 }
-- An Upgrade may measure a little under zero (the duel underrates some), never clearly worse than no card.
local FLOOR = -0.015

-- #177: a weapon card swaps the starter pistol for a whole weapon, a deliberate power spike (TTV, Vee), so the duel
-- prices it far above a stat card of its rarity. It is held to the floor only; its number goes in the vault.
local function isWeaponCard(card: any): boolean
	return card.effects[1] ~= nil and card.effects[1].kind == "weapon"
end

-- #105: a character card is free every round and its rarity is a placeholder, so the rarity limits don't price it. It
-- is held to the floor only, like a weapon card.
local function isCharacterCard(card: any): boolean
	return card.character ~= nil
end

local values: { [string]: number } = {}
for _, card in Cards.all() do
	local value = CardPower.cardValue(card.id, Random.new(SEED), TRIALS)
	if value then
		values[card.id] = value
	end
end

describe("card balance (#26)", function()
	it("measures the cards it can see", function()
		for _, id in { "ThiccSkin", "BubbleWrapArmor", "SpamClicker", "ExtraCrispy", "ButterFingers" } do
			expect(`{id} {typeof(values[id])}`).toBe(`{id} number`)
		end
	end)

	it("has no Upgrade that is a downgrade", function()
		for _, card in Cards.all() do
			local value = values[card.id]
			if card.type == "Upgrade" and value then
				expect(`{card.id} ok={value > FLOOR} ({string.format("%.3f", value)})`).toBe(
					`{card.id} ok=true ({string.format("%.3f", value)})`
				)
			end
		end
	end)

	it("keeps every Upgrade under its rarity's ceiling", function()
		for _, card in Cards.all() do
			local value = values[card.id]
			local ceiling = (CEILING :: any)[card.rarity]
			if
				card.type == "Upgrade"
				and value
				and ceiling
				and not isWeaponCard(card)
				and not isCharacterCard(card)
			then
				expect(`{card.id} ok={value <= ceiling} ({string.format("%.3f", value)})`).toBe(
					`{card.id} ok=true ({string.format("%.3f", value)})`
				)
			end
		end
	end)

	it("lets Bubble Wrap Armor, the Goated benchmark, beat every Mid card", function()
		for _, card in Cards.all() do
			local value = values[card.id]
			if card.rarity == "Mid" and value and not isCharacterCard(card) then
				expect(`{card.id} below={value < values.BubbleWrapArmor}`).toBe(`{card.id} below=true`)
			end
		end
	end)

	it("has every Curse hurt the Leader", function()
		for _, card in Cards.all() do
			local value = values[card.id]
			if card.type == "Curse" and value then
				expect(`{card.id} hurts={value < 0}`).toBe(`{card.id} hurts=true`)
			end
		end
	end)
end)

return nil
