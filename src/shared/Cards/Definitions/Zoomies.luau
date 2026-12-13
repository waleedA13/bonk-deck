--!strict
-- Example card: a plain stat Upgrade (plan card 1). Copy this file to add a card; see ../README.md.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "Zoomies",
	name = "Zoomies",
	rarity = "Mid",
	type = "Upgrade",
	target = "Self",
	text = "+20% move speed",
	effects = {
		{ kind = "stat", stat = "MoveSpeed", mul = 1.2 },
	},
}

return card
