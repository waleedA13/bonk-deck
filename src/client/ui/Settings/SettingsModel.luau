--!strict
-- Player settings (#18): the list, the tabs, the defaults and the maths. Pure: no instances, no services.
-- One settings screen for the whole game: the match HUD's gear and the main menu's Settings page (#52) open the
-- same panel (SettingsPanel). Values are in the units players know: field of view in degrees, sensitivity as a
-- multiplier (1.00 is normal), volumes 0 to 100, toggles 0 or 1. No aim assist (the person's call, 2026-12-14).
-- Each setting lives on the local Player as an attribute ("SettingMusic" and so on) for the code that owns the
-- thing it controls: #23 reads the volumes, the HUD and draft screen read Meme Mode, Input reads the rest.
-- shortcut: settings last for the session (local attributes); save them in #21's profile `settings` field once
-- hatimthegoat-ui adds the fields and a save remote (HANDOFF Known issues).
-- Spec: tests/unit/client/ui/Settings/SettingsModel.spec.luau

local SettingsModel = {}

export type Item = {
	id: string,
	tab: string,
	label: string,
	kind: "Slider" | "Toggle",
	min: number,
	max: number,
	step: number,
	default: number,
	touchOnly: boolean?, -- shown only when the player is on touch, the only place it does anything
}

local function slider(
	id: string,
	tab: string,
	label: string,
	min: number,
	max: number,
	step: number,
	default: number
): Item
	return { id = id, tab = tab, label = label, kind = "Slider", min = min, max = max, step = step, default = default }
end

local function toggle(id: string, tab: string, label: string, default: number, touchOnly: boolean?): Item
	return {
		id = id,
		tab = tab,
		label = label,
		kind = "Toggle",
		min = 0,
		max = 1,
		step = 1,
		default = default,
		touchOnly = touchOnly,
	}
end

SettingsModel.ITEMS = {
	-- Starts above the Noodle Sniper's 35 degree scope: AimController tells scoped from normal by that number.
	slider("FieldOfView", "Game", "Field of view", 60, 110, 1, 70),
	slider("Sensitivity", "Game", "Sensitivity", 0.1, 3, 0.05, 1),
	slider("ScopeSensitivity", "Game", "Scope sensitivity", 0.1, 3, 0.05, 1),
	toggle("MemeMode", "Game", "Meme Mode", 1),
	toggle("AutoFire", "Game", "Auto fire", 1, true), -- AimController auto-fires on touch only
	slider("Master", "Audio", "Master volume", 0, 100, 5, 100),
	slider("Music", "Audio", "Music", 0, 100, 5, 80),
	slider("Sfx", "Audio", "Sound effects", 0, 100, 5, 80),
	slider("Announcer", "Audio", "Announcer", 0, 100, 5, 80),
} :: { Item }

SettingsModel.TABS = { "Game", "Audio" }

local byId: { [string]: Item } = {}
for _, item in SettingsModel.ITEMS do
	byId[item.id] = item
end

function SettingsModel.item(id: string): Item?
	return byId[id]
end

-- The rows of a tab, in order, for the device the player is using.
function SettingsModel.itemsIn(tab: string, device: Enum.PreferredInput): { Item }
	local items = {}
	for _, item in SettingsModel.ITEMS do
		if item.tab == tab and (not item.touchOnly or device == Enum.PreferredInput.Touch) then
			table.insert(items, item)
		end
	end
	return items
end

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

local function snap(item: Item, value: number): number
	local onStep = item.min + math.round((math.clamp(value, item.min, item.max) - item.min) / item.step) * item.step
	return math.round(onStep * 100) / 100 -- 0.1 + 18 * 0.05 isn't exactly 1 in floating point
end

-- A setting's value from whatever an attribute holds: junk gives the default, numbers are clamped onto a step.
function SettingsModel.read(id: string, raw: any): number
	local item = byId[id]
	assert(item, `unknown setting {id}`)
	if typeof(raw) ~= "number" or raw ~= raw then
		return item.default
	end
	return snap(item, raw)
end

-- `delta` steps along: sliders stop at the ends, toggles flip.
function SettingsModel.step(item: Item, value: number, delta: number): number
	if item.kind == "Toggle" then
		return if value == 0 then 1 else 0
	end
	return snap(item, value + delta * item.step)
end

-- The value at a place on the slider bar (0 is the left end, 1 the right), and the place of a value.
function SettingsModel.fromFraction(item: Item, fraction: number): number
	return snap(item, item.min + math.clamp(fraction, 0, 1) * (item.max - item.min))
end

function SettingsModel.fraction(item: Item, value: number): number
	return (value - item.min) / (item.max - item.min)
end

function SettingsModel.text(item: Item, value: number): string
	if item.kind == "Toggle" then
		return if value == 1 then "ON" else "OFF"
	end
	return if item.step < 1 then string.format("%.2f", value) else tostring(value)
end

-- A 0..1 volume for a SoundGroup or AudioFader, under the master volume.
function SettingsModel.volume(value: number, master: number): number
	return math.clamp(value / 100, 0, 1) * math.clamp(master / 100, 0, 1)
end

return SettingsModel
