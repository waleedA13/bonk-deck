--!strict
-- How copies of a card stack (#5), in one place for the server (ModifierStack, CardBuild), the card text and the
-- draft (#16). The 1st and 2nd copy of a card count in full, later copies count half. Air jumps count whole jumps
-- only, a dodge drop, an underdog bonus and a slow fall (#205) count once, wall bounces (#206) count for the 1st and 2nd
-- copy only, and healing stops at 100% of the damage dealt.
-- Pure. Spec: tests/unit/shared/Cards/Stacking.spec.luau

local CardTypes = require(script.Parent.CardTypes)

local FULL_COPIES = 2
local LATER_COPY_WEIGHT = 0.5

local Stacking = {}

-- How much a card's numbers count for its nth copy.
function Stacking.copyWeight(copy: number): number
	return if copy <= FULL_COPIES then 1 else LATER_COPY_WEIGHT
end

-- The sum of `amount` over copies 1..n, each weighted.
local function total(amount: number, copies: number): number
	local sum = 0
	for copy = 1, copies do
		sum += amount * Stacking.copyWeight(copy)
	end
	return sum
end

-- What the nth copy of a card adds through one Upgrade effect, in that effect's own unit: a stat's change (+25,
-- or 0.2 for x1.2), the heal fraction, whole air jumps, shield HP, the streak's bonus per step, a heal's HP a second,
-- whole wall bounces, the dodge spin and the slow fall's share (1st copy only) or the weapon (1 for the 1st copy only, #177). 0 means this copy adds nothing through this effect.
-- `heldWeapon` (#105): the weapon in slot 2, "" for none, as in the Player attribute `CardWeapon`. A hand can hold a
-- weapon card again after the other one replaced it, so there the weapon held decides, not the copies.
-- `winsBehind` (#105, #205): the player's round wins behind the Leader; 0 makes an underdog bonus worth nothing. nil:
-- not known (a draft pick lasts for later rounds too).
function Stacking.gain(effect: CardTypes.Effect, copy: number, heldWeapon: string?, winsBehind: number?): number
	local weight = Stacking.copyWeight(copy)
	if effect.kind == "stat" then
		return if effect.add then effect.add * weight else ((effect.mul or 1) - 1) * weight
	elseif effect.kind == "onHit" then
		return math.min(1, total(effect.healFraction, copy)) - math.min(1, total(effect.healFraction, copy - 1))
	elseif effect.kind == "onDodge" then
		return if copy == 1 then effect.spinSeconds else 0
	elseif effect.kind == "jump" then
		return math.floor(total(effect.airJumps, copy)) - math.floor(total(effect.airJumps, copy - 1))
	elseif effect.kind == "shield" then
		return effect.amount * weight
	elseif effect.kind == "streak" then
		return effect.bonus * weight
	elseif effect.kind == "heal" then
		return effect.perSecond * weight
	elseif effect.kind == "lastTwo" or effect.kind == "farDamage" then
		return effect.bonus * weight
	elseif effect.kind == "underdog" then
		return if copy == 1 and winsBehind ~= 0 then effect.bonus else 0
	elseif effect.kind == "glide" then
		return if copy == 1 then effect.fallSpeedCut else 0
	elseif effect.kind == "bounce" then
		return if weight == 1 then effect.wallBounces else 0
	elseif effect.kind == "weapon" then
		-- #177: the 1st copy puts the weapon in slot 2 (1: one weapon); a 2nd copy of the weapon you hold adds nothing.
		-- Copies alone can't tell which weapon is held now (the LATEST weapon card wins), so pass `heldWeapon` where a
		-- weapon card can be played again. The draft never re-offers a held card, so it goes by copies.
		if heldWeapon then
			return if effect.weapon == heldWeapon then 0 else 1
		end
		return if copy == 1 then 1 else 0
	end
	error(`Stacking.gain: {effect.kind} effects don't stack on their picker`)
end

-- True when one more copy of `card` would change nothing for a player who already has `ownedCopies` of it, so the
-- draft (#16) doesn't offer it. Curse cards always do something: they land on the Leader.
-- `heldWeapon`, `winsBehind`: as in `gain`.
function Stacking.wouldAddNothing(
	card: CardTypes.Card,
	ownedCopies: number,
	heldWeapon: string?,
	winsBehind: number?
): boolean
	if card.type ~= "Upgrade" then
		return false
	end
	for _, effect in card.effects do
		if Stacking.gain(effect, ownedCopies + 1, heldWeapon, winsBehind) ~= 0 then
			return false
		end
	end
	return true
end

return table.freeze(Stacking)
