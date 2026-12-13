--!strict
-- The saved player profile (#21): its fields, defaults, schema version and migrations. Pure: no services, no yields.
-- DataService runs `prepare` on every profile ProfileStore loads, before anything reads or changes it.
--
-- Adding a field: add it to `newTemplate` with its default and to `validate`. Older profiles get the default on
-- their next load. Changing or removing a field: bump CURRENT by adding a step to MIGRATIONS (never edit a step
-- that has shipped) and add a spec with the old shape. A server never loads a profile with a newer schema than it
-- knows, so a rollback can't wipe fields it doesn't understand.
-- Plain values only (numbers, strings, booleans, string-keyed tables, dense arrays): ProfileStore saves JSON.
-- Spec: tests/unit/server/Data/ProfileSchema.spec.luau

export type Settings = {
	memeMode: boolean, -- Meme Mode (#18): on by default (plan)
}

export type PlayerData = {
	schema: number,
	level: number, -- 1 or more
	xp: number, -- XP into the current level
	brainCells: number, -- soft currency; nothing spends it until the week 2 shop
	cosmetics: { [string]: boolean }, -- owned cosmetic ids, each `true`
	settings: Settings, -- #18 adds its fields here
	seenWarmup: boolean, -- the first-match warm-up was shown (#24)
}

-- One migration step: changes `data` in place from schema N to N + 1. Must not yield.
export type Migration = ({ [string]: any }) -> ()

-- Why a profile was refused: saved by a newer version of the game (a later server can load it), or invalid (only a
-- bug or a hand edit causes that, and it needs a repair by hand).
export type RefusalKind = "newer" | "invalid"

local ProfileSchema = {}

-- Step N migrates schema N to N + 1. Empty: schema 1 is the first version that ships.
local MIGRATIONS: { Migration } = {}

ProfileSchema.CURRENT = #MIGRATIONS + 1

local function newTemplate(): PlayerData
	return {
		schema = ProfileSchema.CURRENT,
		level = 1,
		xp = 0,
		brainCells = 0,
		cosmetics = {},
		settings = { memeMode = true },
		seenWarmup = false,
	}
end

-- A fresh copy of the defaults. Every player gets their own; there is no shared default table.
function ProfileSchema.template(): PlayerData
	return newTemplate()
end

local function deepCopy<T>(value: T): T
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value :: any do
		copy[k] = deepCopy(v)
	end
	return copy :: any
end

-- A deep copy of plain data (nested tables copied, other values as they are).
ProfileSchema.copy = deepCopy

local function isWholeNumber(value: any, min: number): boolean
	return type(value) == "number"
		and value == value
		and value >= min
		and value < math.huge
		and value == math.floor(value)
end

-- Fills in missing string-keyed fields from `template`, nested tables too. Never overwrites a saved value.
local function reconcile(target: { [string]: any }, template: { [string]: any })
	for key, default in template do
		local current = target[key]
		if current == nil then
			target[key] = deepCopy(default)
		elseif type(current) == "table" and type(default) == "table" then
			reconcile(current, default)
		end
	end
end

-- nil when `data` is a valid PlayerData, else why not.
local function validate(data: { [string]: any }): string?
	if not isWholeNumber(data.level, 1) then
		return "level is not a whole number of 1 or more"
	end
	if not isWholeNumber(data.xp, 0) then
		return "xp is not a whole number of 0 or more"
	end
	if not isWholeNumber(data.brainCells, 0) then
		return "brainCells is not a whole number of 0 or more"
	end
	if type(data.cosmetics) ~= "table" then
		return "cosmetics is not a table"
	end
	for id, owned in data.cosmetics do
		if type(id) ~= "string" or owned ~= true then
			return "cosmetics has an entry that isn't [id] = true"
		end
	end
	if type(data.settings) ~= "table" then
		return "settings is not a table"
	end
	if type(data.settings.memeMode) ~= "boolean" then
		return "settings.memeMode is not a boolean"
	end
	if type(data.seenWarmup) ~= "boolean" then
		return "seenWarmup is not a boolean"
	end
	return nil
end

-- Runs `migrations` on a copy of `raw` from its saved schema (1 when missing) up to #migrations + 1.
-- Returns true and the migrated copy, or false, why and the RefusalKind. Never changes `raw`.
function ProfileSchema.migrate(
	raw: unknown,
	migrations: { Migration }
): (boolean, { [string]: any } | string, RefusalKind?)
	if type(raw) ~= "table" then
		return false, "profile data is not a table", "invalid" :: RefusalKind
	end
	local current = #migrations + 1
	local data = deepCopy(raw :: { [string]: any })
	local schema = if data.schema == nil then 1 else data.schema
	if not isWholeNumber(schema, 1) then
		return false, "schema is not a whole number of 1 or more", "invalid" :: RefusalKind
	end
	if schema > current then
		return false, `profile schema {schema} is newer than this server's {current}`, "newer" :: RefusalKind
	end
	for step = schema, current - 1 do
		local migration = migrations[step]
		local ok, err = pcall(function(): nil
			migration(data)
			return nil
		end)
		if not ok then
			return false, `migration {step} to {step + 1} failed: {err}`, "invalid" :: RefusalKind
		end
	end
	data.schema = current
	return true, data
end

-- Turns what ProfileStore loaded into a PlayerData: migrate, fill in new fields, validate. Returns true and a new
-- table, or false, why the profile must not be used and the RefusalKind. Never changes `raw`.
function ProfileSchema.prepare(raw: unknown): (boolean, PlayerData | string, RefusalKind?)
	local ok, result, kind = ProfileSchema.migrate(raw, MIGRATIONS)
	if not ok then
		return false, result :: string, (kind :: any) :: RefusalKind?
	end
	local data = result :: { [string]: any }
	reconcile(data, newTemplate() :: any)
	local problem = validate(data)
	if problem then
		return false, problem, "invalid" :: RefusalKind
	end
	return true, (data :: any) :: PlayerData
end

return ProfileSchema
