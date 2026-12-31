--!strict
-- The saved player profile (#21): its fields, defaults, schema version and migrations. Pure: no yields, and no service
-- but the shared card and deck rules it reads (#104).
-- DataService runs `prepare` on every profile ProfileStore loads, before anything reads or changes it.
--
-- Adding a field: add it to `newTemplate` with its default and to `validate`. Older profiles get the default on
-- their next load. Changing or removing a field: bump CURRENT by adding a step to MIGRATIONS (never edit a step
-- that has shipped) and add a spec with the old shape. A server never loads a profile with a newer schema than it
-- knows, so a rollback can't wipe fields it doesn't understand.
-- Plain values only (numbers, strings, booleans, string-keyed tables, dense arrays): ProfileStore saves JSON.
-- Spec: tests/unit/server/Data/ProfileSchema.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AutoBuild = require(ReplicatedStorage.Shared.Decks.AutoBuild)
local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)

export type Settings = {
	memeMode: boolean, -- Meme Mode (#18): on by default (plan)
}

-- What a visit has counted so far (Analytics.Visit), and `at`, when its last server let go of the player (os.time).
export type Visit = { at: number, matches: number, steps: { string }, events: { string } }

export type PlayerData = {
	schema: number,
	level: number, -- 1 or more
	xp: number, -- XP into the current level
	brainCells: number, -- soft currency; nothing spends it until the week 2 shop
	cosmetics: { [string]: boolean }, -- owned cosmetic ids, each `true`
	settings: Settings, -- #18 adds its fields here
	seenWarmup: boolean, -- the first-match warm-up was shown (#24)
	-- Owned cards by id (#104). Every Config.Deck.StarterCards card is in here from the first load. #107 adds pack
	-- cards and raises `level` and `dupes`.
	ownedCards: { [string]: Types.OwnedCard },
	-- Saved decks (#104), slot 1 first. A player with none gets the starter deck (Auto Build) on load. A saved deck is
	-- kept as saved even when the rules refuse it later; DataService.deckFor plays an Auto Build deck instead.
	decks: { Types.Deck },
	packs: number, -- unopened card packs (#107): one per level gained, never sold
	packPity: number, -- packs opened since the last pity pack (PackRoller)
	-- The skin the player picked (#182): a skin id, or "" for no pick yet (then they wear the DefaultSkin). SkinService
	-- checks it is still a skin they own first.
	equippedSkin: string,
	-- The shop item the player picked for each slot (#450): [slot] = item id, no entry for an empty slot. Who owns an item
	-- is Roblox's to say and never saved; ShopService shows a pick only while they own it.
	equippedShopItems: { [string]: string },
	-- A match has paid this account (#330). While false, the next match the player takes part in pays them even
	-- against bots only, and adds RewardConfig.FirstMatchPacks. DataService.awardMatch sets it in the same step as the
	-- grant, so one save holds both.
	firstMatchPaid: boolean,
	-- In the save only while the player travels between the main place and the Practice Range (#24), so it has no default
	-- in newTemplate. takeVisit checks it instead of validate: nothing in play reads it, so a bad one is dropped and never
	-- keeps a player out.
	visit: Visit?,
}

-- One migration step: changes `data` in place from schema N to N + 1. Must not yield.
export type Migration = ({ [string]: any }) -> ()

-- Why a profile was refused: saved by a newer version of the game (a later server can load it), or invalid (only a
-- bug or a hand edit causes that, and it needs a repair by hand).
export type RefusalKind = "newer" | "invalid"

local ProfileSchema = {}

local function starterOwned(): { [string]: Types.OwnedCard }
	local owned = {}
	for _, id in Config.Deck.StarterCards do
		owned[id] = { level = 1, dupes = 0 }
	end
	return owned
end

-- Step N migrates schema N to N + 1. Never edit a step that has shipped.
local MIGRATIONS: { Migration } = {
	-- 1 -> 2 (#104): owned cards and saved decks. Everyone owns the starter cards; `prepare` then gives a player with
	-- no deck the starter deck.
	function(data)
		if data.ownedCards == nil then
			data.ownedCards = starterOwned()
		end
		if data.decks == nil then
			data.decks = {}
		end
	end,
	-- 2 -> 3 (#107): unopened packs and the pity count. A player who levelled up before packs existed gets one pack
	-- for each level gained, so early players aren't behind. `level` is checked by validate after this step, so a
	-- bad one is refused, never turned into packs.
	function(data)
		if data.packs == nil then
			local level = data.level
			data.packs = if type(level) == "number"
					and level >= 1
					and level < math.huge
				then math.floor(level) - 1
				else 0
		end
		if data.packPity == nil then
			data.packPity = 0
		end
	end,
	-- 3 -> 4 (#177): the two weapon cards joined the starter set, so every save gets both at level 1. A card the save
	-- already has keeps its level. The ids are written out (not read from Config) so this step never changes after
	-- it ships. Owned cards of the wrong shape are left for validate to refuse, never overwritten. Decks are never
	-- touched: a saved deck is kept as saved.
	function(data)
		local owned = data.ownedCards
		if type(owned) == "table" then
			for _, id in { "ChickenBlaster", "NoodleSniper" } do
				if owned[id] == nil then
					owned[id] = { level = 1, dupes = 0 }
				end
			end
		end
	end,
	-- 4 -> 5 (#330): whether a match has paid this account. Only match pay gives XP and nothing takes it away, so XP or
	-- a level above 1 means yes. A bad level or XP is left for validate to refuse.
	function(data)
		if data.firstMatchPaid == nil then
			local level, xp = data.level, data.xp
			data.firstMatchPaid = (type(level) == "number" and level > 1) or (type(xp) == "number" and xp > 0)
		end
	end,
}

ProfileSchema.CURRENT = #MIGRATIONS + 1
-- The real steps, read-only, so specs can run one step on its own.
ProfileSchema.MIGRATIONS = table.freeze(table.clone(MIGRATIONS))

local function newTemplate(): PlayerData
	return {
		schema = ProfileSchema.CURRENT,
		level = 1,
		xp = 0,
		brainCells = 0,
		cosmetics = {},
		settings = { memeMode = true },
		seenWarmup = false,
		-- Reconcile adds any starter card a save is missing, so a card added to the starter set reaches everyone.
		ownedCards = starterOwned(),
		decks = {}, -- empty, so reconcile never fills into a saved deck; prepare adds the starter deck
		packs = 0,
		packPity = 0,
		equippedSkin = "", -- added by #182 with no schema step: older saves get "" on their next load
		equippedShopItems = {}, -- added by #450 the same way
		firstMatchPaid = false,
	}
end

-- The longest skin id a save holds (#182), in bytes; SkinRules.MaxIdLength matches it.
ProfileSchema.MAX_SKIN_ID_LENGTH = 64

-- Whether `value` can be saved as `equippedSkin`: valid UTF-8 of at most MAX_SKIN_ID_LENGTH bytes, and not empty
-- unless `allowEmpty` ("" is "no pick yet", which only the defaults write).
function ProfileSchema.isSkinId(value: unknown, allowEmpty: boolean?): boolean
	if type(value) ~= "string" or #value > ProfileSchema.MAX_SKIN_ID_LENGTH or utf8.len(value) == nil then
		return false
	end
	return allowEmpty == true or value ~= ""
end

-- Whether `slot` and `id` can be saved in `equippedShopItems` (#450): two names under the same limits as a skin id.
-- Whether they are a real slot and item is ShopRules' question: a save may hold one from a newer version.
function ProfileSchema.isShopPick(slot: unknown, id: unknown): boolean
	return ProfileSchema.isSkinId(slot) and ProfileSchema.isSkinId(id)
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

-- True for a table whose keys are exactly 1 to #t.
local function isArray(t: { [any]: any }): boolean
	local n = 0
	for key in t do
		n += 1
		if type(key) ~= "number" then
			return false
		end
	end
	return n == #t
end

local function isStringList(value: any): boolean
	if type(value) ~= "table" or not isArray(value) then
		return false
	end
	for _, item in value do
		if type(item) ~= "string" then
			return false
		end
	end
	return true
end

-- nil when `decks` is a list of { cards = list of card ids }, else why not. Rules are not checked: see deckFor.
local function deckProblem(decks: any): string?
	if type(decks) ~= "table" or not isArray(decks) then
		return "decks is not a list"
	end
	for _, deck in decks do
		if type(deck) ~= "table" or type(deck.cards) ~= "table" or not isArray(deck.cards) then
			return "decks has an entry that isn't { cards = list }"
		end
		for _, id in deck.cards do
			if type(id) ~= "string" then
				return "a deck has a card that isn't an id"
			end
		end
	end
	return nil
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
	if type(data.ownedCards) ~= "table" then
		return "ownedCards is not a table"
	end
	for id, card in data.ownedCards do
		if type(id) ~= "string" or type(card) ~= "table" or not isWholeNumber(card.level, 1) then
			return "ownedCards has an entry that isn't [id] = { level >= 1, dupes >= 0 }"
		end
		if not isWholeNumber(card.dupes, 0) then
			return "ownedCards has an entry that isn't [id] = { level >= 1, dupes >= 0 }"
		end
	end
	if not isWholeNumber(data.packs, 0) then
		return "packs is not a whole number of 0 or more"
	end
	if not isWholeNumber(data.packPity, 0) then
		return "packPity is not a whole number of 0 or more"
	end
	if not ProfileSchema.isSkinId(data.equippedSkin, true) then
		return "equippedSkin is not a skin id"
	end
	if type(data.equippedShopItems) ~= "table" then
		return "equippedShopItems is not a table"
	end
	for slot, id in data.equippedShopItems do
		if not ProfileSchema.isShopPick(slot, id) then
			return "equippedShopItems has an entry that isn't [slot] = item id"
		end
	end
	if type(data.firstMatchPaid) ~= "boolean" then
		return "firstMatchPaid is not a boolean"
	end
	return deckProblem(data.decks)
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
	if #data.decks == 0 then
		-- The starter deck: the same for every new player. nil only if the owned cards can't make a deck, which the
		-- starter set always can (Config.Deck); then deckFor builds one per match.
		local cards = AutoBuild.build(data.ownedCards, "balanced", Random.new(Config.Deck.StarterSeed))
		if cards then
			data.decks[1] = { cards = cards }
		end
	end
	return true, (data :: any) :: PlayerData
end

-- Takes `data.visit` out of the save and returns it (#24): nil when there is none, when its shape is wrong, or when it is
-- more than `maxAge` seconds old at `now` (the player quit on the way).
function ProfileSchema.takeVisit(data: PlayerData, now: number, maxAge: number): Visit?
	local visit = data.visit :: any
	data.visit = nil
	if
		type(visit) ~= "table"
		or not isWholeNumber(visit.at, 0)
		or not isWholeNumber(visit.matches, 0)
		or not isStringList(visit.steps)
		or not isStringList(visit.events)
		or now - visit.at > maxAge
	then
		return nil
	end
	return visit
end

return ProfileSchema
