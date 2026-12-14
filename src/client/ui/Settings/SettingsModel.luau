--!strict
-- Player settings (#18): the list, the defaults and the maths. Pure: no instances, no services.
-- Every value is a whole number: sliders run 0..STEPS, toggles are 0 or 1.
-- Spec: tests/unit/client/ui/Settings/SettingsModel.spec.luau

local SettingsModel = {}

SettingsModel.STEPS = 10

export type Item = {
	id: string,
	label: string,
	kind: "Slider" | "Toggle",
	default: number,
}

SettingsModel.ITEMS = {
	{ id = "Music", label = "MUSIC", kind = "Slider", default = 8 },
	{ id = "Sfx", label = "SOUND FX", kind = "Slider", default = 8 },
	{ id = "Sensitivity", label = "LOOK SPEED", kind = "Slider", default = 5 },
	{ id = "MemeMode", label = "MEME MODE", kind = "Toggle", default = 1 },
	{ id = "ReducedMotion", label = "LESS MOTION", kind = "Toggle", default = 0 },
} :: { Item }

-- The player attribute other client code reads a setting from ("SettingMusic" and so on).
function SettingsModel.attribute(id: string): string
	return "Setting" .. id
end

function SettingsModel.defaults(): { [string]: number }
	local values = {}
	for _, item in SettingsModel.ITEMS do
		values[item.id] = item.default
	end
	return values
end

-- One press: sliders move by `delta` and stop at the ends, toggles flip.
function SettingsModel.step(item: Item, value: number, delta: number): number
	if item.kind == "Toggle" then
		return if value == 0 then 1 else 0
	end
	return math.clamp(value + delta, 0, SettingsModel.STEPS)
end

-- Slider value to a 0..1 volume.
function SettingsModel.volume(value: number): number
	return math.clamp(value, 0, SettingsModel.STEPS) / SettingsModel.STEPS
end

-- Slider value to a look-speed multiplier: 0 is 0.2x, the middle is exactly 1x, the top is 2x.
function SettingsModel.sensitivity(value: number): number
	local v = math.clamp(value, 0, SettingsModel.STEPS)
	local mid = SettingsModel.STEPS / 2
	return if v <= mid then 0.2 + 0.8 * v / mid else 1 + (v - mid) / mid
end

return SettingsModel
