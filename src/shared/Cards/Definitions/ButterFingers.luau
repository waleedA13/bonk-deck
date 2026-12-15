--!strict
-- Plan card 15 (#16): a Curse on the Leader. Their next 2 reloads take 50% longer (ReloadTime x1.5), never past the
-- round's end. Combat spends a use when a slowed reload starts.
local CardTypes = require(script.Parent.Parent.CardTypes)

local card: CardTypes.Card = {
	id = "ButterFingers",
	name = "Butter Fingers",
	rarity = "Based",
	type = "Curse",
	target = "Leader",
	effects = {
		{ kind = "curse", stat = "ReloadTime", mul = 1.5, uses = 2 },
	},
}

return card
