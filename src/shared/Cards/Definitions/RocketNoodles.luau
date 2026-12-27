--!strict
-- Plan card 11 (#14). Shots land at once since #309, so faster shots became damage at long range (#310, waleedA13's
-- values). Players own this id: keep it, the name and the rarity. See ../README.md.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "RocketNoodles",
	name = "Rocket Noodles",
	rarity = "Based",
	type = "Upgrade",
	target = "Self",
	image = "rbxassetid://97962165118761",
	effects = {
		{ kind = "farDamage", bonus = 0.45, beyond = 70 },
	},
}

return card
