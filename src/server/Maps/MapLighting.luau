--!strict
-- Each map's look on Lighting (#139). MapService calls `apply(model)` when a map loads: the map's `Look` data
-- (MapLook) goes on Lighting, and whatever the map doesn't set comes back to the place's own look. The place's own
-- look (Cafeteria Clash's, HANDOFF §6) is read from Lighting once, before the first map's look goes on, so the
-- values saved in the place stay the only copy. The place's own ColorCorrectionEffect (`CafeteriaGrade`),
-- Atmosphere and BloomEffect carry each map's values; an effect only a map has is added for that map and taken
-- away after. The server alone sets the look; it replicates to everyone.
-- Spec: tests/integration/MapLighting.spec.luau (rules: tests/unit/server/Maps/MapLook.spec.luau)
local Lighting = game:GetService("Lighting")

local MapLook = require(script.Parent.MapLook)

type Kind = string -- "grade", "atmosphere" or "bloom"

local MapLighting = {}

local CLASSES: { [Kind]: string } = {
	grade = "ColorCorrectionEffect",
	atmosphere = "Atmosphere",
	bloom = "BloomEffect",
}
local PROPS: { [Kind]: { [string]: MapLook.Kind } } = {
	grade = MapLook.GRADE,
	atmosphere = MapLook.ATMOSPHERE,
	bloom = MapLook.BLOOM,
}
local KINDS: { Kind } = { "grade", "atmosphere", "bloom" }
local GRADE_NAME = "CafeteriaGrade" -- the place's grade, when there are several

local placeLook: MapLook.Look? = nil -- nil until the first apply
local placeEffects: { [Kind]: Instance } = {} -- the place's own effect objects
local added: { [Kind]: Instance } = {} -- effects added for the map in play

local function placeEffect(kind: Kind): Instance?
	if kind == "grade" then
		local named = Lighting:FindFirstChild(GRADE_NAME)
		if named and named:IsA("ColorCorrectionEffect") then
			return named
		end
	end
	return Lighting:FindFirstChildOfClass(CLASSES[kind])
end

local function readProps(instance: Instance, props: { [string]: MapLook.Kind }): { [string]: any }
	local values: { [string]: any } = {}
	for name in props do
		values[name] = (instance :: any)[name]
	end
	return values
end

-- The place's own look, from Lighting as saved.
local function capture(): MapLook.Look
	local look: MapLook.Look = { lighting = readProps(Lighting, MapLook.LIGHTING) :: any }
	table.clear(placeEffects)
	for _, kind in KINDS do
		local instance = placeEffect(kind)
		if instance then
			placeEffects[kind] = instance;
			(look :: any)[kind] = readProps(instance, PROPS[kind])
		end
	end
	return look
end

-- A map's look data: its `Look` Configuration's attributes and the effect of each kind inside it. Also lists
-- what in the `Look` is read as nothing (a wrong class, a second effect of a kind, anything else inside).
local function read(model: Model, problems: { string }): MapLook.Data?
	local look = model:FindFirstChild("Look")
	if look == nil then
		return nil
	elseif not look:IsA("Configuration") then
		table.insert(problems, `Look must be a Configuration, not a {look.ClassName}, ignored`)
		return nil
	end
	local data: MapLook.Data = { attributes = look:GetAttributes() }
	for _, child in look:GetChildren() do
		local kind: Kind? = nil
		for _, k in KINDS do
			if child.ClassName == CLASSES[k] then
				kind = k
			end
		end
		if kind == nil then
			table.insert(problems, `Look: {child.ClassName} {child.Name} isn't a map setting, ignored`)
		elseif (data :: any)[kind] then
			table.insert(problems, `Look: a second {child.ClassName} ({child.Name}), ignored`)
		else
			(data :: any)[kind] = readProps(child, PROPS[kind])
		end
	end
	return data
end

local function write(look: MapLook.Look)
	for name, value in look.lighting do
		(Lighting :: any)[name] = value
	end
	for _, kind in KINDS do
		local values = (look :: any)[kind] :: { [string]: any }?
		-- an effect taken off Lighting since (by anything else) is forgotten, and a new one made if needed
		for _, tracked in { placeEffects, added } do
			local instance = tracked[kind]
			if instance and instance.Parent ~= Lighting then
				tracked[kind] = nil
			end
		end
		local existing: Instance? = placeEffects[kind] or added[kind]
		if values then
			local instance: Instance
			if existing then
				instance = existing
			else
				instance = Instance.new(CLASSES[kind])
				instance.Name = `Map{CLASSES[kind]}`
				added[kind] = instance
			end
			for name, value in values do
				(instance :: any)[name] = value
			end
			instance.Parent = Lighting
		elseif added[kind] then
			added[kind]:Destroy()
			added[kind] = nil
		end
	end
end

-- Puts `model`'s look on Lighting (nil: the place's own look). Warns once per load if its look data is wrong;
-- every bad value keeps the place's own.
function MapLighting.apply(model: Model?)
	local default = placeLook or capture()
	placeLook = default
	local problems: { string } = {}
	local data = if model then read(model, problems) else nil
	local look, valueProblems = MapLook.resolve(data, default)
	table.move(valueProblems, 1, #valueProblems, #problems + 1, problems)
	if #problems > 0 and model then
		warn(`[Maps] {model.Name} look: {table.concat(problems, "; ")}`)
	end
	write(look)
end

-- Specs only: puts the place's own look back and forgets it (the next apply reads Lighting again).
function MapLighting.reset()
	if placeLook then
		MapLighting.apply(nil)
	end
	placeLook = nil
	table.clear(placeEffects)
	for _, instance in added do
		instance:Destroy()
	end
	table.clear(added)
end

return MapLighting
