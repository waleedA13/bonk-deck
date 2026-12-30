--!strict
-- On touch the sniper's scope (#312) fills the middle of the screen, where a phone's HUD has its ammo, weapons and timer.
-- While you look through it, nothing of the HUD lies in the glass:
--   WeaponBar        the ammo box goes to the right, between the settings gear and SWAP; the slots go (SWAP stays)
--   HudController    the health bar and the played cards end before the glass; the round timer goes
--   KillFeed         goes
-- It follows the ring itself, so all of it is back when you stop aiming, swap or get knocked out. On a computer and a
-- gamepad the HUD stays as it is. Spec: tests/unit/client/ui/ScopedHud.spec.luau

local ScopedHud = {}

ScopedHud.RING = "BonkScope" -- the ring's gui (vfx/Viewmodel/ScopeRing), drawn only while you look through it

function ScopedHud.on(_playerGui: Instance, _input: Enum.PreferredInput): boolean
	return false
end

-- The closed glass's radius in px on a screen this high.
function ScopedHud.glass(_height: number): number
	return 0
end

return table.freeze(ScopedHud)
