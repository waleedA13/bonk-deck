--!strict
-- Example card: a plain stat Upgrade with a flavour line (plan card 3). Copy this file to add a card; see ../README.md.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "ExtraCrispy",
	name = "Extra Crispy",
	rarity = "Mid",
	type = "Upgrade",
	target = "Self",
	flavour = "Fresh out of the fryer.", -- optional: one hand-written line; the effect line is generated
	image = "rbxassetid://131710422547449",
	effects = {
		{ kind = "stat", stat = "Damage", mul = 1.15 },
	},
}

return card
