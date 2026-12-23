--!strict
-- Which weapons a player holds (#177), pure and shared. Everyone holds the starter (WeaponConfig.DefaultWeaponId) on
-- key 1; a weapon card puts its weapon in slot 2 (key 2), and another weapon card replaces it. The Practice Range
-- holds every weapon, on keys 1 to 3 in WeaponConfig.Order.
-- The server decides what is held (Combat/WeaponStats, from the card build) and publishes the slot 2 weapon as the
-- player's `CardWeapon` attribute ("" for none) and the range's all-weapons flag as workspace `AllWeaponsHeld`; the
-- client reads both through `list` to know what keys 1 to 3 mean. The server still refuses a pick it didn't grant.
-- Spec: tests/unit/shared/Weapons/WeaponSlots.spec.luau

local WeaponConfig = require(script.Parent.WeaponConfig)

local WeaponSlots = {}

-- `value` as a card weapon: a weapon in the config other than the starter, else nil. Checks anything, so it can read
-- an attribute or a card effect straight.
function WeaponSlots.cardWeapon(value: unknown): WeaponConfig.WeaponId?
	if type(value) ~= "string" or value == WeaponConfig.DefaultWeaponId then
		return nil
	end
	return if WeaponConfig.Weapons[value] then value else nil
end

-- The held weapons, slot 1 first: the starter and the card weapon, or every weapon when `allHeld`.
function WeaponSlots.list(cardWeapon: unknown, allHeld: boolean?): { WeaponConfig.WeaponId }
	if allHeld then
		return table.clone(WeaponConfig.Order)
	end
	local slots = { WeaponConfig.DefaultWeaponId }
	local card = WeaponSlots.cardWeapon(cardWeapon)
	if card then
		table.insert(slots, card)
	end
	return slots
end

-- The weapon on number key `key`, or nil for an empty slot.
function WeaponSlots.forKey(slots: { WeaponConfig.WeaponId }, key: number): WeaponConfig.WeaponId?
	return slots[key]
end

-- The weapon after `held` (gamepad Y): the next slot, wrapping; the first slot when `held` isn't held.
function WeaponSlots.nextOf(slots: { WeaponConfig.WeaponId }, held: string): WeaponConfig.WeaponId
	local index = table.find(slots, held) or 0
	return slots[index % #slots + 1]
end

return table.freeze(WeaponSlots)
