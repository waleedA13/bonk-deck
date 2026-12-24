--!strict
-- Plan card 14 (#16): a Curse on the Leader. The server only records the mark (Curse.marks); clients draw the
-- trail (#23). It runs 10 s from the round start, never past the round's end.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "SauceTrail",
	name = "Sauce Trail",
	rarity = "Based",
	type = "Curse",
	target = "Leader",
	image = "rbxassetid://125574828348657",
	effects = {
		{ kind = "curse", mark = "SauceTrail", seconds = 10 },
	},
}

return card
