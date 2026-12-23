--!strict
-- The weapon strip's logic (#82), pure: which slots show and with which key, which is held, and the ammo text.
-- WeaponBar draws what these return. Spec: tests/unit/client/ui/WeaponBarModel.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local WeaponBarModel = {}

export type Slot = { id: string, key: string, held: boolean, shown: boolean }

-- One slot per weapon in WeaponConfig.Order (#177). A weapon in `heldList` (the held weapons in slot order, from
-- shared/Weapons/WeaponSlots) is shown with its number key; the rest are hidden: the starter alone before a weapon
-- card, the starter and the card weapon after one, all three in the Practice Range.
function WeaponBarModel.slots(heldId: string?, heldList: { string }): { Slot }
	local slots = {}
	for _, id in WeaponConfig.Order do
		local index = table.find(heldList, id)
		table.insert(slots, {
			id = id,
			key = if index then tostring(index) else "",
			held = id == heldId,
			shown = index ~= nil,
		})
	end
	return slots
end

local function rounds(n: unknown): string
	return if typeof(n) == "number" and n == n then tostring(math.max(math.floor(n), 0)) else "-"
end

-- The big count and the small magazine size, as text.
function WeaponBarModel.ammo(ammo: unknown, magSize: unknown): (string, string)
	return rounds(ammo), rounds(magSize)
end

function WeaponBarModel.name(id: string?): string
	local config = id and WeaponConfig.Weapons[id]
	return if config then config.displayName else ""
end

-- The last quarter of the magazine (and empty) tints the count, so a reload never surprises you.
function WeaponBarModel.lowAmmo(ammo: unknown, magSize: unknown): boolean
	if typeof(ammo) ~= "number" or typeof(magSize) ~= "number" or magSize <= 0 then
		return false
	end
	return ammo <= magSize / 4
end

-- The number keys under the weapons: not on touch, where you tap the weapon.
function WeaponBarModel.showsKeys(input: Enum.PreferredInput): boolean
	return input ~= Enum.PreferredInput.Touch
end

return WeaponBarModel
