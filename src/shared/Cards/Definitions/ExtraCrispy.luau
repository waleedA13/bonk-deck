--!strict
-- Example card: a plain stat Upgrade (plan card 3). Copy this file to add a card; see ../README.md.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "ExtraCrispy",
	name = "Extra Crispy",
	rarity = "Mid",
	type = "Upgrade",
	target = "Self",
	text = "+15% damage",
	effects = {
		{ kind = "stat", stat = "Damage", mul = 1.15 },
	},
}

return card
