--!strict
-- The combat controls (#4, #12) on the Input Action System: one InputContext "Combat" under the Player's
-- PlayerScripts (as Server Authority requires; fine without it too) with Bool actions:
--   Fire        left mouse, gamepad right trigger
--   Dodge       Shift (plan), gamepad B (plan)
--   Scope       right mouse, gamepad left trigger (Noodle Sniper zoom, client only)
--   Weapon1/2/3 keys 1 to 3: the held weapons in slot order (#177, shared/Weapons/WeaponSlots: the starter pistol,
--               then the weapon card's weapon; the Practice Range holds all three)
--   NextWeapon  gamepad Y (cycles the held weapons)
--   Reload      R, gamepad X (#351); on touch a tap on the ammo count (#347, ui/ReloadBox)
-- Touch (#18): add an InputBinding with its UIButton to Combat.Fire and Combat.Dodge (the plan's fire and dodge
-- buttons). The sniper's touch aim button presses Scope (#313). The weapon bar's slots tap Weapon1 to Weapon3 (#82); #178 adds the touch swap button, which presses NextWeapon (Input/TouchControls).
-- Semi-automatic weapons (#177, WeaponConfig `semiAuto`) fire once per press, except on touch where holding repeats:
-- BlasterController reads this context's Fire action through FireGate.wantsShot.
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
	Weapon3: InputAction,
	NextWeapon: InputAction,
	Reload: InputAction,
}

local BINDINGS: { [string]: { Enum.KeyCode } } = {
	Fire = { Enum.KeyCode.MouseLeftButton, Enum.KeyCode.ButtonR2 },
	Dodge = { Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonB },
	Scope = { Enum.KeyCode.MouseRightButton, Enum.KeyCode.ButtonL2 },
	Weapon1 = { Enum.KeyCode.One },
	Weapon2 = { Enum.KeyCode.Two },
	Weapon3 = { Enum.KeyCode.Three },
	NextWeapon = { Enum.KeyCode.ButtonY },
	Reload = { Enum.KeyCode.R, Enum.KeyCode.ButtonX },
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
