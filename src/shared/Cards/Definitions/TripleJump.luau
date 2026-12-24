--!strict
-- Plan card 8 (#14): one extra jump in the air. Values from the plan's card table; see ../README.md.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "TripleJump",
	name = "Triple Jump",
	rarity = "Based",
	type = "Upgrade",
	target = "Self",
	image = "rbxassetid://134240813696396",
	effects = {
		{ kind = "jump", airJumps = 1 },
	},
}

return card
