--!strict
-- The weapon strip's logic (#82), pure: which slots show, which is held or locked, and the ammo text.
-- WeaponBar draws what these return. Spec: tests/unit/client/ui/WeaponBarModel.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local WeaponBarModel = {}

export type Slot = { id: string, key: string, held: boolean, locked: boolean }

-- One slot per weapon in pick order, keyed by its number key. Once picks close (#13, workspace `WeaponPicksOpen`
-- false) only the held weapon can be used, so the others lock; nil means open, as the combat controller reads it.
function WeaponBarModel.slots(heldId: string?, picksOpen: boolean?): { Slot }
	local slots = {}
	for i, id in WeaponConfig.PickOrder do
		local held = id == heldId
		table.insert(slots, { id = id, key = tostring(i), held = held, locked = not held and picksOpen == false })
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

return WeaponBarModel
