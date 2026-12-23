--!strict
-- A pack card (#205, values from the owner on #113): only packs give it.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "MainCharacterEnergy",
	name = "Main Character Energy",
	rarity = "Based",
	type = "Upgrade",
	target = "Self",
	image = "rbxassetid://97853673001334",
	effects = {
		{ kind = "lastTwo", bonus = 0.35 },
	},
}

return card
