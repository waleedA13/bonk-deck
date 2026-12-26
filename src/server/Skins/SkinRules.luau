--!strict
-- Skin picks (#182), pure: the EquipSkin payload, which skins a player owns, the rate limit, which skin a player wears
-- and which models in ReplicatedStorage.Skins count as skins. No services, no yields.
-- Ownership at launch: every usable skin in the game is owned by everyone (HANDOFF §7). The week 2 shop changes
-- `owned`, and nothing else here.
-- Spec: tests/unit/server/Skins/SkinRules.spec.luau

local ProjectileSim = require(script.Parent.Parent.Combat.ProjectileSim)
local ProfileSchema = require(script.Parent.Parent.Data.ProfileSchema)
local ShotRules = require(script.Parent.Parent.Combat.ShotRules)

local SkinRules = {}

-- The id the main menu's old YOUR AVATAR tile sent. Not a skin: a pick of it is refused, and a save that holds it
-- shows and spawns the DefaultSkin (players never wear their own avatar in a match, HANDOFF §7). Kept so no skin
-- model can take the name.
SkinRules.Avatar = "Avatar"

-- The longest skin id, in bytes: the same cap the save holds.
SkinRules.MaxIdLength = ProfileSchema.MAX_SKIN_ID_LENGTH

-- EquipSkin rate limit, like PickWeapon: a player tapping through the portraits sends about 2 a second.
SkinRules.RequestsPerSecond = 4

-- Hit zone fit (`fitWarnings`): the zones are fixed sizes round the root (CombatConfig), sized on the default R15
-- body. Its root stands this high over the floor (HipHeight 2.19 plus half the 2-stud root, measured in Studio
-- 2026-12-21; RoundService's ROOT_ABOVE_PAD of 3 is the same body rounded). A skin whose root is further off than
-- FitTolerance gets a warning at start. The head zone follows each skin's own head height (#307).
SkinRules.DefaultRootHeight = 3.19
SkinRules.FitTolerance = 0.5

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
	archivable: boolean, -- the model and everything in it: Clone() skips the rest, and gives nil for the model
	headOffset: number?, -- the Head's centre above the root's, in studs (nil with no Head); combat's head zone (#307)
	rootHeight: number, -- the root's centre over the floor: Humanoid.HipHeight plus half the root's height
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

-- Whether a player who owns `owned` may pick `id`: owned skins only.
function SkinRules.canWear(id: string, owned: { [string]: boolean }): boolean
	return owned[id] == true
end

-- The skin to spawn when there is no pick to use: the folder's DefaultSkin when owned, else the first owned skin by
-- name; nil when the game has no skins.
local function fallback(owned: { [string]: boolean }, default: string?): string?
	if default and owned[default] then
		return default
	end
	local first: string? = nil
	for id in owned do
		if first == nil or id < first then
			first = id
		end
	end
	return first
end

-- The player's pick (EquippedSkin): their saved pick while they can still wear it; otherwise (no
-- pick yet, "" in an old save, an old "Avatar" or a skin gone from the game) the fallback skin.
-- nil: no skins in the game.
function SkinRules.resolve(saved: string?, owned: { [string]: boolean }, default: string?): string?
	if saved and saved ~= "" and SkinRules.canWear(saved, owned) then
		return saved
	end
	return fallback(owned, default)
end

-- The skin a pick spawns in: an owned skin as itself; nothing or anything else in the fallback skin (never
-- the player's own avatar). nil: no skins in the game, so the place's own StarterCharacter (if any) spawns.
function SkinRules.body(pick: string?, owned: { [string]: boolean }, default: string?): string?
	if pick and owned[pick] then
		return pick
	end
	return fallback(owned, default)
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

-- nil when a model in the Skins folder can be a player's body, else why not. Combat builds the
-- hit zones round its HumanoidRootPart, the head zone at its Head's height (#307), so it needs both. No scripts: a skin's
-- copy spawns as a player's character, and code in it would run. Its name must work as an id and in OwnedSkins.
function SkinRules.modelProblem(facts: ModelFacts): string?
	if not facts.isModel then
		return "not a Model"
	end
	if facts.name == SkinRules.Avatar then
		return `"{SkinRules.Avatar}" is the menu's old id for the avatar pick`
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
	if not facts.archivable then
		return "it, or a part of it, isn't Archivable, so it can't be copied to spawn"
	end
	return nil
end

-- Warnings, not refusals, for a usable skin the hit zones don't fit: its head can't be measured or its head zone would
-- leave the body capsule (ProjectileSim.headOffset then moves the zone), or its root stands more than FitTolerance off,
-- so the capsule would sink into the floor or float off it. {} when it fits.
function SkinRules.fitWarnings(facts: ModelFacts): { string }
	local warnings = {}
	local head = facts.headOffset
	local used = ProjectileSim.headOffset(head)
	if head ~= used then
		local measured = if head then string.format("%.2f above the root", head) else "not measured"
		table.insert(warnings, string.format("its head is %s, so its head zone sits at %.2f", measured, used))
	end
	if math.abs(facts.rootHeight - SkinRules.DefaultRootHeight) > SkinRules.FitTolerance then
		table.insert(
			warnings,
			string.format(
				"its root stands %.2f over the floor, the hit zones expect %.2f",
				facts.rootHeight,
				SkinRules.DefaultRootHeight
			)
		)
	end
	return warnings
end

return SkinRules
