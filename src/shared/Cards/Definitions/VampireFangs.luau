--!strict
-- Plan card 10 (#14): heal 20% of the damage dealt. Values from the plan's card table; see ../README.md.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "VampireFangs",
	name = "Vampire Fangs (Plastic)",
	rarity = "Based",
	type = "Upgrade",
	target = "Self",
	image = "rbxassetid://109185419039419",
	effects = {
		{ kind = "onHit", healFraction = 0.2 },
	},
}

return card
