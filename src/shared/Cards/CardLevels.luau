--!strict
-- Card levels (#107). A duplicate from a pack adds a level, up to Config.Packs.MaxCardLevel; past that it turns into
-- Brain Cells. Level 1 is the card as written: every starter card starts there, so levels never change the
-- starting balance. Each level after 1 adds Config.Packs.LevelBonus (2%) of the card's own effect: Zoomies' +20%
-- move speed is +21.6% at level 5.
-- What grows: stat changes (the change, not the stat: x1.2 becomes x1.216, x0.8 becomes x0.784, +25 becomes +27),
-- heals (a healing card's rate, never its wait), shields, the slow fall's share (x0.25 fall speed becomes
-- x0.19), the far damage bonus (never its distance), and the streak, last two and underdog bonuses with their maxes. What doesn't: whole air jumps and wall bounces (2% of a jump is no jump), the banana spin (more
-- control loss on other players is not an upgrade we want) and Curses (they hit other players).
-- Pure and shared: the server builds with it (CardBuild), the UI can show a levelled card's numbers.
-- Spec: tests/unit/shared/Cards/CardLevels.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardTypes = require(script.Parent.CardTypes)
local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)

local CardLevels = {}

-- How much of a card's effect counts at `level`: 1 at level 1, 1.08 at level 5. A level past the top counts as the
-- top; anything that isn't a number of 1 or more (NaN included) counts as level 1.
function CardLevels.scale(level: number): number
	if type(level) ~= "number" or not (level >= 1) then
		return 1
	end
	local whole = math.min(math.floor(level), Config.Packs.MaxCardLevel)
	return 1 + Config.Packs.LevelBonus * (whole - 1)
end

-- `effect` at `level`, as a new table when anything changes; the given effect is never changed.
function CardLevels.effect(effect: CardTypes.Effect, level: number): CardTypes.Effect
	local s = CardLevels.scale(level)
	if s == 1 then
		return effect
	end
	if effect.kind == "stat" then
		local stat = effect :: CardTypes.StatEffect
		return {
			kind = "stat",
			stat = stat.stat,
			add = if stat.add then stat.add * s else nil,
			mul = if stat.mul then 1 + (stat.mul - 1) * s else nil,
		}
	elseif effect.kind == "onHit" then
		return { kind = "onHit", healFraction = (effect :: CardTypes.OnHitEffect).healFraction * s }
	elseif effect.kind == "shield" then
		return { kind = "shield", amount = (effect :: CardTypes.ShieldEffect).amount * s }
	elseif effect.kind == "streak" then
		local streak = effect :: CardTypes.StreakEffect
		return {
			kind = "streak",
			everySeconds = streak.everySeconds,
			bonus = streak.bonus * s,
			maxBonus = streak.maxBonus * s,
		}
	elseif effect.kind == "heal" then
		local heal = effect :: CardTypes.HealEffect
		return {
			kind = "heal",
			perSecond = heal.perSecond * s,
			waitSeconds = heal.waitSeconds,
			restartsOn = heal.restartsOn,
		}
	elseif effect.kind == "lastTwo" then
		return { kind = "lastTwo", bonus = (effect :: CardTypes.LastTwoEffect).bonus * s }
	elseif effect.kind == "underdog" then
		local underdog = effect :: CardTypes.UnderdogEffect
		return { kind = "underdog", bonus = underdog.bonus * s, maxBonus = underdog.maxBonus * s }
	elseif effect.kind == "glide" then
		return { kind = "glide", fallSpeedCut = (effect :: CardTypes.GlideEffect).fallSpeedCut * s }
	elseif effect.kind == "farDamage" then
		local far = effect :: CardTypes.FarDamageEffect
		return { kind = "farDamage", bonus = far.bonus * s, beyond = far.beyond }
	end
	return effect
end

-- One copy of a card from a pack, given the player's saved record for it (nil when they don't own it). Returns the
-- new record and the Brain Cells the copy turned into. Never changes `owned`.
function CardLevels.receive(owned: Types.OwnedCard?): (Types.OwnedCard, number)
	if owned == nil then
		return { level = 1, dupes = 0 }, 0
	end
	if owned.level < Config.Packs.MaxCardLevel then
		return { level = owned.level + 1, dupes = owned.dupes + 1 }, 0
	end
	return { level = owned.level, dupes = owned.dupes + 1 }, Config.Packs.MaxLevelDupeBrainCells
end

return table.freeze(CardLevels)
