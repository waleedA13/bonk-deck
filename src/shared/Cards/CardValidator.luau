--!strict
-- Checks card configs against the format in CardTypes and returns every problem it finds, each naming the card id
-- and the field, so a broken card fails loudly when the catalog loads (and in the specs) instead of in a match.
-- Spec: tests/unit/shared/Cards/CardValidator.spec.luau

local Config = require(script.Parent.Parent.Config)
local CardText = require(script.Parent.CardText)
local CardTypes = require(script.Parent.CardTypes)
local WeaponSlots = require(script.Parent.Parent.Weapons.WeaponSlots)

type Check = (value: any) -> string? -- a problem, or nil when the value is fine
type FieldRule = { required: boolean, check: Check }

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

local function positive(value: any): string?
	return if isFiniteNumber(value) and value > 0 then nil else "must be a number above 0"
end

-- A multiplier: above 0 and not 1 (x1 would do nothing).
local function multiplier(value: any): string?
	return if isFiniteNumber(value) and value > 0 and value ~= 1 then nil else "must be a number above 0 other than 1"
end

-- Times as big: above 1.
local function bigger(value: any): string?
	return if isFiniteNumber(value) and value > 1 then nil else "must be a number above 1"
end

local function nonZero(value: any): string?
	return if isFiniteNumber(value) and value ~= 0 then nil else "must be a number other than 0"
end

local function fraction(value: any): string?
	return if isFiniteNumber(value) and value > 0 and value <= 1 then nil else "must be above 0 and at most 1"
end

-- A share that leaves something over: above 0 and under 1.
local function partOf(value: any): string?
	return if isFiniteNumber(value) and value > 0 and value < 1 then nil else "must be above 0 and under 1"
end

local function wholeNumber(value: any): string?
	return if isFiniteNumber(value) and value >= 1 and value % 1 == 0 then nil else "must be a whole number, 1 or more"
end

local function oneOf(list: { string }): Check
	return function(value: any): string?
		return if table.find(list, value) then nil else `must be one of {table.concat(list, ", ")}`
	end
end

local function required(check: Check): FieldRule
	return { required = true, check = check }
end

local function optional(check: Check): FieldRule
	return { required = false, check = check }
end

local STAT = oneOf(CardTypes.Stats)

-- #177: a weapon a card can give: in WeaponConfig, and not the starter everyone already holds.
local function cardWeapon(value: any): string?
	return if WeaponSlots.cardWeapon(value) then nil else "must be a weapon id from WeaponConfig other than the starter"
end

-- The fields of each effect kind, besides `kind`.
local EFFECT_FIELDS: { [string]: { [string]: FieldRule } } = {
	stat = { stat = required(STAT), add = optional(nonZero), mul = optional(multiplier) },
	onHit = { healFraction = required(fraction) },
	onDodge = { drop = required(oneOf(CardTypes.DodgeDrops)), spinSeconds = required(positive) },
	jump = { airJumps = required(wholeNumber) },
	shield = { amount = required(positive) },
	streak = { everySeconds = required(positive), bonus = required(positive), maxBonus = required(positive) },
	weapon = { weapon = required(cardWeapon) },
	heal = {
		perSecond = required(positive),
		waitSeconds = required(positive),
		restartsOn = required(oneOf(CardTypes.HealRestarts)),
	},
	lastTwo = { bonus = required(positive) },
	underdog = { bonus = required(positive), maxBonus = required(positive) },
	glide = { fallSpeedCut = required(partOf) },
	farDamage = { bonus = required(positive), beyond = required(positive) },
	bounce = { wallBounces = required(wholeNumber) },
	curse = {
		stat = optional(STAT),
		add = optional(nonZero),
		mul = optional(multiplier),
		mark = optional(oneOf(CardTypes.CurseMarks)),
		headScale = optional(bigger),
		seconds = optional(positive),
		uses = optional(wholeNumber),
	},
}

-- Rules that look at more than one field. Each returns problems as { field or "", message }.
local function exactlyOne(effect: any, a: string, b: string): boolean
	return (effect[a] ~= nil) ~= (effect[b] ~= nil)
end

local function maxAtLeastBonus(effect: any): { { string } }
	local ok = type(effect.maxBonus) ~= "number" or type(effect.bonus) ~= "number" or effect.maxBonus >= effect.bonus
	return if ok then {} else { { ".maxBonus", "must be at least bonus" } }
end

local CROSS_CHECKS: { [string]: (effect: any) -> { { string } } } = {
	stat = function(effect)
		return if exactlyOne(effect, "add", "mul") then {} else { { "", "needs exactly one of add and mul" } }
	end,
	streak = maxAtLeastBonus,
	underdog = maxAtLeastBonus,
	heal = function(effect)
		local tooLong = type(effect.waitSeconds) == "number" and effect.waitSeconds >= Config.Round.RoundSeconds
		return if tooLong
			then { { ".waitSeconds", `must be under {Config.Round.RoundSeconds} (one round), or it never heals` } }
			else {}
	end,
	curse = function(effect)
		local problems = {}
		if effect.stat == nil and effect.mark == nil and effect.headScale == nil then
			table.insert(problems, { "", "needs a stat, a mark or a headScale" })
		end
		if effect.stat ~= nil and not exactlyOne(effect, "add", "mul") then
			table.insert(problems, { "", "a curse stat needs exactly one of add and mul" })
		elseif effect.stat == nil and (effect.add ~= nil or effect.mul ~= nil) then
			table.insert(problems, { "", "add and mul need a stat" })
		end
		if not exactlyOne(effect, "seconds", "uses") then
			table.insert(problems, { "", "needs exactly one of seconds and uses" })
		end
		if effect.uses ~= nil and not table.find(CardTypes.CountedStats, effect.stat) then
			local counted = table.concat(CardTypes.CountedStats, ", ")
			table.insert(problems, { ".uses", `needs stat {counted}: combat only counts uses of that` })
		end
		if type(effect.seconds) == "number" and effect.seconds > Config.Round.RoundSeconds then
			table.insert(problems, { ".seconds", `must be at most {Config.Round.RoundSeconds} (one round)` })
		end
		return problems
	end,
}

local CARD_FIELDS = { "id", "name", "rarity", "type", "target", "flavour", "image", "character", "effects" }

-- "rbxassetid://" and an asset id: digits only, not starting with 0, at most 19 (asset ids are int64).
local function isAssetId(value: any): boolean
	local digits = if type(value) == "string" then string.match(value, "^rbxassetid://([1-9]%d*)$") else nil
	return digits ~= nil and #digits <= 19
end

local function isNonEmptyString(value: any, maxLength: number): boolean
	return type(value) == "string"
		and #value > 0
		and (utf8.len(value) or #value) <= maxLength
		and not string.find(value, "[\r\n]")
end

local function isArray(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	local count = 0
	for _ in value do
		count += 1
	end
	return count == #value
end

local function validateEffect(problems: { string }, prefix: string, cardType: any, effect: any)
	if type(effect) ~= "table" then
		table.insert(problems, `{prefix} must be a table`)
		return
	end
	local fields = EFFECT_FIELDS[effect.kind]
	local allowed = if cardType == "Curse" then effect.kind == "curse" else effect.kind ~= "curse"
	if not fields or not allowed then
		local kinds = if cardType == "Curse"
			then "curse"
			else "stat, onHit, onDodge, jump, shield, streak, weapon, heal, lastTwo, underdog, glide, farDamage, bounce"
		table.insert(problems, `{prefix}.kind must be one of {kinds} on a {cardType} card`)
		return
	end
	for field, rule in fields do
		local value = effect[field]
		if value == nil then
			if rule.required then
				table.insert(problems, `{prefix}.{field} is missing`)
			end
		else
			local problem = rule.check(value)
			if problem then
				table.insert(problems, `{prefix}.{field} {problem}`)
			end
		end
	end
	for field in effect do
		if field ~= "kind" and fields[field] == nil then
			table.insert(problems, `{prefix}: unknown field {field}`)
		end
	end
	local cross = CROSS_CHECKS[effect.kind]
	if cross then
		for _, problem in cross(effect) do
			table.insert(problems, `{prefix}{problem[1]} {problem[2]}`)
		end
	end
end

local CardValidator = {}

-- Every problem with one card config, or an empty list when it's valid.
function CardValidator.validate(card: unknown): { string }
	local problems: { string } = {}
	if type(card) ~= "table" then
		return { "a card must be a table (each card file returns one)" }
	end
	local c = card :: any
	local validId = type(c.id) == "string" and string.match(c.id, "^%u%w*$") ~= nil
	local label = if validId then c.id else "<card with a bad id>"
	if not validId then
		table.insert(problems, `{label}: id must be a PascalCase word like ExtraCrispy`)
	end
	if not isNonEmptyString(c.name, CardTypes.NameMaxLength) then
		table.insert(problems, `{label}: name must be one line of 1 to {CardTypes.NameMaxLength} characters`)
	end
	if not table.find(CardTypes.Rarities, c.rarity) then
		table.insert(problems, `{label}: rarity must be one of {table.concat(CardTypes.Rarities, ", ")}`)
	end
	local expectedTarget = CardTypes.TargetOf[c.type]
	if not expectedTarget then
		table.insert(problems, `{label}: type must be one of {table.concat(CardTypes.CardTypes, ", ")}`)
	elseif c.target ~= expectedTarget then
		table.insert(problems, `{label}: target must be {expectedTarget} on a {c.type} card`)
	end
	if c.flavour ~= nil and not isNonEmptyString(c.flavour, CardTypes.TextMaxLength) then
		table.insert(problems, `{label}: flavour must be one line of 1 to {CardTypes.TextMaxLength} characters`)
	end
	if c.image ~= nil and not isAssetId(c.image) then
		table.insert(problems, `{label}: image must be an "rbxassetid://<id>" string`)
	end
	if c.character ~= nil and not table.find(CardTypes.Characters, c.character) then
		table.insert(problems, `{label}: character must be one of {table.concat(CardTypes.Characters, ", ")}`)
	end
	if not isArray(c.effects) or #c.effects == 0 then
		table.insert(problems, `{label}: effects must be a list with at least one effect`)
	else
		for index, effect in c.effects do
			validateEffect(problems, `{label}: effects[{index}]`, c.type, effect)
		end
	end
	for field in c do
		if not table.find(CARD_FIELDS, field) then
			table.insert(problems, `{label}: unknown field {field}`)
		end
	end
	-- Only a card that passed everything above can be put into words.
	if #problems == 0 then
		local line = CardText.effectLine(c)
		if (utf8.len(line) or #line) > CardTypes.TextMaxLength then
			table.insert(problems, `{label}: effect line is over {CardTypes.TextMaxLength} characters: "{line}"`)
		end
	end
	return problems
end

export type Entry = { fileName: string, card: unknown }

-- Every problem across all card files: each card's own, a file name that isn't its card's id, repeated ids, and two
-- cards for one character.
function CardValidator.validateAll(entries: { Entry }): { string }
	local problems: { string } = {}
	local seen: { [string]: boolean } = {}
	local cardOf: { [any]: any } = {} -- by character
	for _, entry in entries do
		for _, problem in CardValidator.validate(entry.card) do
			table.insert(problems, problem)
		end
		local id = if type(entry.card) == "table" then (entry.card :: any).id else nil
		if type(id) == "string" then
			if id ~= entry.fileName then
				table.insert(problems, `{entry.fileName}: the file name must match the card's id ({id})`)
			end
			if seen[id] then
				table.insert(problems, `{id}: two cards use this id`)
			end
			seen[id] = true
			local character = (entry.card :: any).character
			if character ~= nil then
				if cardOf[character] then
					table.insert(problems, `{id}: {character} already has a card ({cardOf[character]})`)
				end
				cardOf[character] = id
			end
		end
	end
	return problems
end

return table.freeze(CardValidator)
