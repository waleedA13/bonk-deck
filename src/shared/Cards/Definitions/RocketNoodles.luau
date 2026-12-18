--!strict
-- Plan card 11 (#14): projectiles 50% faster. Values from the plan's card table; see ../README.md.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "RocketNoodles",
	name = "Rocket Noodles",
	rarity = "Based",
	type = "Upgrade",
	target = "Self",
	image = "rbxassetid://95551545236466",
	effects = {
		{ kind = "stat", stat = "ProjectileSpeed", mul = 1.5 },
	},
}

return card
