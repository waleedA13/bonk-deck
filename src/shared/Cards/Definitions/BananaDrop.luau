--!strict
-- Plan card 7 (#14): each dodge leaves a banana peel; enemies who step on it spin for 1 s. Values from the plan's
-- card table; see ../README.md.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "BananaDrop",
	name = "Banana Drop",
	rarity = "Mid",
	type = "Upgrade",
	target = "Self",
	image = "rbxassetid://120917486691500",
	effects = {
		{ kind = "onDodge", drop = "BananaPeel", spinSeconds = 1 },
	},
}

return card
