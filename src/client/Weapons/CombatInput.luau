--!strict
-- The combat controls (#4, #12) on the Input Action System: one InputContext "Combat" under the Player's
-- PlayerScripts (as Server Authority requires; fine without it too) with Bool actions:
--   Fire        left mouse, gamepad right trigger
--   Dodge       Shift (plan), gamepad B (plan)
--   Scope       right mouse, gamepad left trigger (Noodle Sniper zoom, client only)
--   Weapon1/2   keys 1 and 2 (WeaponConfig.PickOrder)
--   NextWeapon  gamepad Y (cycles PickOrder)
-- Touch (#18): add an InputBinding with its UIButton to Combat.Fire and Combat.Dodge (the plan's fire and dodge
-- buttons). Scope and weapon picks have no touch button at launch: #18 decides (a scope toggle, a pick in the
-- lobby or draft screen). Nothing else needs to change.
-- Typing in chat or any focused TextBox fires none of these (checked in Studio, #12): the keys arrive as
-- game-processed and the Input Action System skips them.
-- Keys 1 and 2 are also the default Backpack hotbar keys: harmless with no Tools; if the weapon becomes a Tool,
-- disable the Backpack CoreGui or use a view model (#12 review N8).

local Players = game:GetService("Players")

local CombatInput = {}

export type Actions = {
	Fire: InputAction,
	Dodge: InputAction,
	Scope: InputAction,
	Weapon1: InputAction,
	Weapon2: InputAction,
	NextWeapon: InputAction,
}

local BINDINGS: { [string]: { Enum.KeyCode } } = {
	Fire = { Enum.KeyCode.MouseLeftButton, Enum.KeyCode.ButtonR2 },
	Dodge = { Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonB },
	Scope = { Enum.KeyCode.MouseRightButton, Enum.KeyCode.ButtonL2 },
	Weapon1 = { Enum.KeyCode.One },
	Weapon2 = { Enum.KeyCode.Two },
	NextWeapon = { Enum.KeyCode.ButtonY },
}

local built: Actions? = nil

-- Builds the context once and returns its actions (both controllers call it).
function CombatInput.get(): Actions
	if built then
		return built
	end
	local context = Instance.new("InputContext")
	context.Name = "Combat"
	local actions = {}
	for name, keys in BINDINGS do
		local action = Instance.new("InputAction")
		action.Name = name
		action.Type = Enum.InputActionType.Bool
		for _, key in keys do
			local binding = Instance.new("InputBinding")
			binding.KeyCode = key
			binding.Parent = action
		end
		action.Parent = context
		actions[name] = action
	end
	context.Parent = Players.LocalPlayer:WaitForChild("PlayerScripts")
	built = actions :: any
	return actions :: any
end

return CombatInput
