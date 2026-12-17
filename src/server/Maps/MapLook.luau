--!strict
-- A map's look (#139), pure: its look data turned into the property sets the server writes to Lighting. A map's
-- look data is a `Look` Configuration on its Model (HANDOFF §6 "Map Models"): attributes named after the Lighting
-- properties in `LIGHTING`, and optionally one ColorCorrectionEffect, Atmosphere and BloomEffect inside it.
-- An effect a map brings is taken whole (every property as it stands on it); for the attributes, anything a map
-- doesn't set comes from the default, the place's own look (Cafeteria Clash's), so a swap always
-- writes every one of these properties and leaves nothing from the map before.
-- MapLighting reads the data and writes the result. Spec: tests/unit/server/Maps/MapLook.spec.luau
local MapLook = {}

export type Kind = "number" | "Color3" | "boolean"
export type Value = number | Color3 | boolean

export type Grade = {
	Enabled: boolean?,
	Brightness: number,
	Contrast: number,
	Saturation: number,
	TintColor: Color3,
}
export type Atmosphere = {
	Density: number,
	Offset: number,
	Color: Color3,
	Decay: Color3,
	Glare: number,
	Haze: number,
}
export type Bloom = { Enabled: boolean?, Intensity: number, Size: number, Threshold: number }

export type Look = {
	lighting: { [string]: Value }, -- every name in LIGHTING
	grade: Grade?, -- nil: no ColorCorrectionEffect
	atmosphere: Atmosphere?,
	bloom: Bloom?,
}

-- What a map brings, as read from its `Look` (nil fields: not set). Values are unchecked.
export type Data = {
	attributes: { [string]: any }?,
	grade: { [string]: any }?,
	atmosphere: { [string]: any }?,
	bloom: { [string]: any }?,
}

-- The Lighting properties a map may set, by type. Anything else on Lighting stays global.
MapLook.LIGHTING = table.freeze({
	ClockTime = "number",
	GeographicLatitude = "number",
	ColorShift_Top = "Color3",
	ColorShift_Bottom = "Color3",
	Brightness = "number",
	Ambient = "Color3",
	OutdoorAmbient = "Color3",
	ExposureCompensation = "number",
} :: { [string]: Kind })

-- The properties read from each effect.
-- `Enabled` lets a map turn the place's grade or bloom off (Atmosphere has no `Enabled`: Density 0 turns it off).
MapLook.GRADE = table.freeze({
	Enabled = "boolean",
	Brightness = "number",
	Contrast = "number",
	Saturation = "number",
	TintColor = "Color3",
} :: { [string]: Kind })
MapLook.ATMOSPHERE = table.freeze({
	Density = "number",
	Offset = "number",
	Color = "Color3",
	Decay = "Color3",
	Glare = "number",
	Haze = "number",
} :: { [string]: Kind })
MapLook.BLOOM = table.freeze({
	Enabled = "boolean",
	Intensity = "number",
	Size = "number",
	Threshold = "number",
} :: { [string]: Kind })

-- An effect a map adds where the place has none starts from these (no change to the picture).
local NEUTRAL: { [string]: { [string]: Value } } = {
	grade = { Enabled = true, Brightness = 0, Contrast = 0, Saturation = 0, TintColor = Color3.new(1, 1, 1) },
	atmosphere = {
		Density = 0,
		Offset = 0,
		Color = Color3.new(1, 1, 1),
		Decay = Color3.new(1, 1, 1),
		Glare = 0,
		Haze = 0,
	},
	bloom = { Enabled = true, Intensity = 0, Size = 24, Threshold = 2 },
}

local function valid(value: any, kind: Kind): boolean
	if kind == "number" then
		return typeof(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
	end
	return typeof(value) == kind
end

-- Copies `base` and lays the valid values of `given` over it, per the property list `kinds`.
local function merge(
	base: { [string]: Value },
	given: { [string]: any }?,
	kinds: { [string]: Kind },
	where: string,
	problems: { string }
): { [string]: Value }
	local out = table.clone(base)
	if given then
		for name, value in given do
			local kind = kinds[name]
			if kind == nil then
				table.insert(problems, `{where}: unknown property {name}, ignored`)
			elseif not valid(value, kind :: Kind) then
				table.insert(problems, `{where}: {name} must be a {if kind == "number" then "finite number" else kind}`)
			else
				out[name] = value
			end
		end
	end
	return out
end

local function effect(
	key: string,
	base: { [string]: Value }?,
	given: { [string]: any }?,
	kinds: { [string]: Kind },
	where: string,
	problems: { string }
): { [string]: Value }?
	if given == nil then
		return if base then table.clone(base) else nil
	end
	return merge(base or NEUTRAL[key], given, kinds, where, problems)
end

-- The look a map plays with: `data` (nil: the map has none) over `default`. Also returns what was wrong with the
-- data (each bad value keeps the default), for a warning world / art can act on.
function MapLook.resolve(data: Data?, default: Look): (Look, { string })
	local problems: { string } = {}
	local given: Data = data or {}
	local look: Look = {
		lighting = merge(default.lighting, given.attributes, MapLook.LIGHTING, "Look", problems),
		grade = effect(
			"grade",
			default.grade :: any,
			given.grade,
			MapLook.GRADE,
			"Look ColorCorrectionEffect",
			problems
		) :: any,
		atmosphere = effect(
			"atmosphere",
			default.atmosphere :: any,
			given.atmosphere,
			MapLook.ATMOSPHERE,
			"Look Atmosphere",
			problems
		) :: any,
		bloom = effect("bloom", default.bloom :: any, given.bloom, MapLook.BLOOM, "Look BloomEffect", problems) :: any,
	}
	table.sort(problems)
	return look, problems
end

return table.freeze(MapLook)
