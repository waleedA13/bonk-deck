--!strict
-- Skin picks (#182), pure: the EquipSkin payload, which skins a player owns, the rate limit, which skin a player wears
-- and which models in ReplicatedStorage.Skins count as skins. No services, no yields.
-- Ownership at launch: every usable skin in the game is owned by everyone (HANDOFF §7). The week 2 shop changes
-- `owned`, and nothing else here.
-- Spec: tests/unit/server/Skins/SkinRules.spec.luau

local ProfileSchema = require(script.Parent.Parent.Data.ProfileSchema)
local ShotRules = require(script.Parent.Parent.Combat.ShotRules)

local SkinRules = {}

-- The id for "no skin": the player's own Roblox look. The main menu's Characters page sends it for YOUR AVATAR
-- (HANDOFF §7, 2026-12-15). Always allowed; never a model name.
SkinRules.Avatar = "Avatar"

-- The longest skin id, in bytes: the same cap the save holds.
SkinRules.MaxIdLength = ProfileSchema.MAX_SKIN_ID_LENGTH

-- EquipSkin rate limit, like PickWeapon: a player tapping through the portraits sends about 2 a second.
SkinRules.RequestsPerSecond = 4

export type Limit = ShotRules.Limit
export type Reject = "RateLimited" | "BadPayload" | "NotOwned"

-- What SkinService reads off a model in ReplicatedStorage.Skins to decide whether it is a usable skin.
export type ModelFacts = {
	name: string,
	isModel: boolean,
	humanoids: number, -- Humanoids anywhere in the model
	rigType: string, -- the Humanoid's RigType name ("" with no Humanoid)
	hasRoot: boolean, -- a HumanoidRootPart that is a BasePart
	hasHead: boolean, -- a Head that is a BasePart
	scripts: number, -- Scripts, LocalScripts and ModuleScripts anywhere in it
}

function SkinRules.newLimit(): Limit
	return ShotRules.newLimit()
end

-- The skin id in an EquipSkin payload: a string of 1 to MaxIdLength bytes of valid UTF-8. nil: refuse.
function SkinRules.parse(payload: unknown): string?
	if type(payload) ~= "string" or not ProfileSchema.isSkinId(payload) then
		return nil
	end
	return payload
end

-- The skins a player owns, as a set, from the usable skin ids in the game. Launch rule: all of them.
function SkinRules.owned(available: { string }): { [string]: boolean }
	local set = {}
	for _, id in available do
		set[id] = true
	end
	return set
end

-- The `OwnedSkins` Player attribute: the owned ids, sorted, joined by commas ("" for none).
function SkinRules.ownedAttribute(owned: { [string]: boolean }): string
	local ids = {}
	for id in owned do
		table.insert(ids, id)
	end
	table.sort(ids)
	return table.concat(ids, ",")
end

-- Whether a player who owns `owned` may wear `id`: an owned skin or their own avatar.
function SkinRules.canWear(id: string, owned: { [string]: boolean }): boolean
	return id == SkinRules.Avatar or owned[id] == true
end

-- What a player wears: their saved pick while they can still wear it; otherwise (no pick yet, "" in an old save, or
-- a skin gone from the game) the folder's DefaultSkin when they own it; otherwise their own avatar.
function SkinRules.resolve(saved: string?, owned: { [string]: boolean }, default: string?): string
	if saved and saved ~= "" and SkinRules.canWear(saved, owned) then
		return saved
	end
	if default and owned[default] then
		return default
	end
	return SkinRules.Avatar
end

-- One EquipSkin request: the rate limit first (bad payloads count too), then the payload, then ownership. Returns the
-- id to wear, or nil and why. `now` is in seconds (os.clock); a NaN clock is refused.
function SkinRules.request(
	limit: Limit,
	payload: unknown,
	now: number,
	owned: { [string]: boolean }
): (string?, Reject?)
	if now ~= now or not ShotRules.allowRequest(limit, now, SkinRules.RequestsPerSecond) then
		return nil, "RateLimited"
	end
	local id = SkinRules.parse(payload)
	if id == nil then
		return nil, "BadPayload"
	end
	if not SkinRules.canWear(id, owned) then
		return nil, "NotOwned"
	end
	return id, nil
end

-- nil when a model in the Skins folder can be a player's body, else why not. A skin keeps the shared hit zones
-- because they are built round its HumanoidRootPart and Head (CombatConfig), so it needs both. No scripts: a skin's
-- copy spawns as a player's character, and code in it would run. Its name must work as an id and in OwnedSkins.
function SkinRules.modelProblem(facts: ModelFacts): string?
	if not facts.isModel then
		return "not a Model"
	end
	if facts.name == SkinRules.Avatar then
		return `"{SkinRules.Avatar}" is the id for no skin`
	end
	if not ProfileSchema.isSkinId(facts.name) or string.find(facts.name, ",", 1, true) then
		return "its name can't be a skin id (1 to 64 bytes, no commas)"
	end
	if facts.humanoids ~= 1 then
		return `has {facts.humanoids} Humanoids, needs 1`
	end
	if facts.rigType ~= "R15" then
		return `its Humanoid is {facts.rigType}, needs R15`
	end
	if not facts.hasRoot then
		return "has no HumanoidRootPart"
	end
	if not facts.hasHead then
		return "has no Head"
	end
	if facts.scripts > 0 then
		return `has {facts.scripts} scripts, needs none`
	end
	return nil
end

return SkinRules
