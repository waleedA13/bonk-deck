--!strict
-- #106: a Curse (owner: Based, 8 s, placeholder for #26). The target's head is twice as big, the drawn one and the
-- server's head zone, so headshots on them are easier; body shots are not (#114). It comes from packs only.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "MelonHead",
	name = "Melon Head",
	rarity = "Based",
	type = "Curse",
	target = "Leader",
	image = "rbxassetid://132135126963744",
	effects = {
		{ kind = "curse", headScale = 2, seconds = 8 },
	},
}

return card
