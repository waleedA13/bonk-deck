--!strict
-- The card catalog (#5). Loads every card file in Definitions/, checks them all with CardValidator and stops with
-- the full list of problems if any card is broken, so a bad config never reaches a match. Read-only after load.
-- Server and client both use it: the server for rules, the client for names, rarity and the effect line (CardText).
-- How to add a card: README.md in this folder. Spec: tests/unit/shared/Cards/Cards.spec.luau

local CardTypes = require(script.CardTypes)
local CardValidator = require(script.CardValidator)

export type Card = CardTypes.Card

local function deepFreeze(value: any): any
	if type(value) == "table" and not table.isfrozen(value) then
		for _, child in value do
			deepFreeze(child)
		end
		table.freeze(value)
	end
	return value
end

local entries: { CardValidator.Entry } = {}
local problems: { string } = {}
for _, child in script.Definitions:GetChildren() do
	if child:IsA("ModuleScript") then
		table.insert(entries, { fileName = child.Name, card = (require :: any)(child) })
	else
		table.insert(problems, `{child.Name}: Definitions/ may only hold card files (.luau)`)
	end
end
for _, problem in CardValidator.validateAll(entries) do
	table.insert(problems, problem)
end
if #problems > 0 then
	-- One line: some runners (jest-roblox) only show an error's first line.
	error(`Card configs are broken ({#problems}): {table.concat(problems, " | ")}`, 0)
end

local byId: { [string]: Card } = {}
local all: { Card } = {}
for _, entry in entries do
	local card = deepFreeze(entry.card) :: Card
	byId[card.id] = card
	table.insert(all, card)
end
table.sort(all, function(a, b)
	return a.id < b.id
end)
table.freeze(all)

local Cards = {}

function Cards.get(id: string): Card?
	return byId[id]
end

-- Only says the card exists. It does NOT validate a draft pick: #16 accepts a `PickCard` id only if it is in that
-- player's own server-stored offers, while the draft is open, within the player's pick count.
function Cards.has(id: string): boolean
	return byId[id] ~= nil
end

-- Every card, sorted by id. Read-only.
function Cards.all(): { Card }
	return all
end

return table.freeze(Cards)
